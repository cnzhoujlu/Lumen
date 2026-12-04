import Foundation
import SwiftData

// MARK: - Account sync
//
// CloudBase PostgreSQL is the source of truth across devices. This service pulls
// every synced table, applies the newer row (last-write-wins on updated_at),
// then pushes the local snapshot back with PostgREST upserts. Deletions travel
// through `lumen_tombstones`.
//
// Deliberately excluded: Mistake and StudyResource (device-local only).

@MainActor
final class CloudSyncService {
    static let shared = CloudSyncService()

    enum Table {
        static let semester = "lumen_semester"
        static let periods = "lumen_period_slots"
        static let preferences = "lumen_preferences"
        static let profiles = "lumen_profiles"
        static let devices = "lumen_devices"
        static let courses = "lumen_courses"
        static let courseSlots = "lumen_course_slots"
        static let assignments = "lumen_assignments"
        static let exams = "lumen_exams"
        static let notices = "lumen_notices"
        static let schedules = "lumen_schedules"
        static let tombstones = "lumen_tombstones"
        static let studyData = "lumen_study_data"
    }

    struct LumenProfile: Equatable, Sendable {
        var username: String
        var avatarKey: String
        var updatedAt: Date
    }

    struct LumenDevice: Identifiable, Equatable, Sendable {
        var deviceID: String
        var platform: String
        var provider: String
        var lastSeenAt: Date

        var id: String { deviceID }

        var isCurrent: Bool { deviceID == DeviceIdentity.current }
    }

    enum SyncError: LocalizedError {
        case unauthorized
        case server(String)

        var errorDescription: String? {
            switch self {
            case .unauthorized: return "登录已过期，请重新登录后同步"
            case .server(let message): return message
            }
        }
    }

    private let config = CloudbaseConfig.live
    private let urlSession: URLSession
    private var running = false
    private(set) var lastError: String?

    init() {
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.timeoutIntervalForRequest = 25
        sessionConfig.timeoutIntervalForResource = 40
        urlSession = URLSession(configuration: sessionConfig)
    }

    private let ownerKey = "lumen.sync.owner"

    func sync(context: ModelContext, userID: String, provider: String = "") async {
        guard !running else { return }
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return }
        guard EntitlementStore.shared.canUse(.cloudSync) else { return }

        // One account per installation: never push local rows into a different
        // CloudBase user. Signing out and back in as the same user still works.
        if let storedOwner = UserDefaults.standard.string(forKey: ownerKey), storedOwner != userID {
            lastError = "本机已有其他账号的数据，请先在设置中清空本地数据再切换账号"
            return
        }

        running = true
        defer { running = false }
        lastError = nil

        // A fresh install has local default semester/periods/preferences created
        // just now; on the first sync the account's remote values must win even
        // though their timestamps are older.
        let adoptRemoteDefaults = UserDefaults.standard.string(forKey: ownerKey) == nil

        do {
            try await pullAll(
                context: context,
                token: token,
                adoptRemoteDefaults: adoptRemoteDefaults
            )
            try await pushAll(context: context, token: token, userID: userID, provider: provider)
            await syncStudyData(context: context, token: token, userID: userID)
            try? context.save()
            UserDefaults.standard.set(userID, forKey: ownerKey)
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    // MARK: Profile & devices

    func loadProfile(userID: String) async -> LumenProfile? {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return nil }
        guard let rows = try? await get(Table.profiles, token: token),
              let row = rows.first else { return nil }
        return LumenProfile(
            username: string(row["username"], fallback: "Lumen 用户"),
            avatarKey: string(row["avatar_key"], fallback: "avatar-1"),
            updatedAt: date(row["updated_at"]) ?? .now
        )
    }

    func saveProfile(_ profile: LumenProfile, userID: String) async throws {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            throw SyncError.unauthorized
        }
        try await post(
            Table.profiles,
            rows: [[
                "owner_id": userID,
                "username": profile.username,
                "avatar_key": profile.avatarKey,
                "updated_at": iso(.now),
                "device_id": DeviceIdentity.current
            ]],
            token: token,
            onConflict: "owner_id"
        )
    }

    func devices() async -> [LumenDevice] {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return [] }
        guard let rows = try? await get(Table.devices, token: token) else { return [] }

        return rows.compactMap { row in
            let id = string(row["device_id"])
            guard !id.isEmpty else { return nil }
            return LumenDevice(
                deviceID: id,
                platform: string(row["platform"], fallback: "ios"),
                provider: string(row["provider"]),
                lastSeenAt: date(row["last_seen_at"]) ?? .distantPast
            )
        }
        .sorted { $0.lastSeenAt > $1.lastSeenAt }
    }

    func removeDevice(_ deviceID: String) async throws {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            throw SyncError.unauthorized
        }
        _ = try await rpc(
            "lumen_device_remove",
            body: ["p_device_id": deviceID],
            token: token
        )
    }

    /// Server-side gate: PostgreSQL checks the three-device limit and records an
    /// audit row. The client only interprets the response.
    func canUseAccount(userID: String, provider: String) async -> Bool {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return true }
        guard let result = try? await rpc(
            "lumen_device_gate",
            body: [
                "p_device_id": DeviceIdentity.current,
                "p_platform": "ios",
                "p_provider": provider
            ],
            token: token
        ) else {
            return true
        }

        let allowed = result["allowed"] as? Bool ?? true
        if !allowed {
            lastError = result["message"] as? String
        }
        return allowed
    }

    func developerAuth(password: String) async -> (Bool, String) {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            return (false, "登录已过期，请重新登录")
        }
        guard let result = try? await rpc(
            "lumen_dev_auth",
            body: ["p_password": password],
            token: token
        ) else {
            return (false, "无法连接服务器，请稍后重试")
        }
        return (
            result["ok"] as? Bool ?? false,
            result["message"] as? String ?? ""
        )
    }

    func isDeveloperAccount() async -> Bool {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return false }
        guard let result = try? await rpc(
            "lumen_is_developer",
            body: [:],
            token: token
        ) else {
            return false
        }
        return result["developer"] as? Bool ?? false
    }

    func requestAccountDeletion() async -> (Bool, String, Date?) {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            return (false, "登录已过期，请重新登录", nil)
        }
        guard let result = try? await rpc("lumen_request_account_deletion", body: [:], token: token) else {
            return (false, "无法连接服务器，请稍后重试", nil)
        }
        return (
            result["ok"] as? Bool ?? false,
            result["message"] as? String ?? "",
            date(result["delete_after"])
        )
    }

    func cancelAccountDeletion() async -> (Bool, String) {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            return (false, "登录已过期，请重新登录")
        }
        guard let result = try? await rpc("lumen_cancel_account_deletion", body: [:], token: token) else {
            return (false, "无法连接服务器，请稍后重试")
        }
        return (result["ok"] as? Bool ?? false, result["message"] as? String ?? "")
    }

    func accountDeletionStatus() async -> (Bool, Date?) {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else { return (false, nil) }
        guard let result = try? await rpc("lumen_account_deletion_status", body: [:], token: token) else {
            return (false, nil)
        }
        return (result["pending"] as? Bool ?? false, date(result["delete_after"]))
    }

    func clearCloudData(category: String) async -> (Bool, String) {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            return (false, "登录已过期，请重新登录")
        }
        guard let result = try? await rpc(
            "lumen_clear_cloud_data",
            body: ["p_category": category],
            token: token
        ) else {
            return (false, "无法连接服务器，请稍后重试")
        }
        return (result["ok"] as? Bool ?? false, result["message"] as? String ?? "")
    }

    func validateUsername(_ username: String) async -> String? {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            return "登录已过期，请重新登录"
        }
        guard let result = try? await rpc(
            "lumen_validate_username",
            body: ["p_username": username],
            token: token
        ) else {
            if let local = UsernamePolicy.localSensitiveError(username) {
                return local
            }
            return "无法连接服务器，请稍后重试"
        }
        if result["ok"] as? Bool == true { return nil }
        return result["message"] as? String ?? "这个用户名不可用"
    }

    // MARK: Study data (GPA / ledger, opt-in only)

    private func syncStudyData(context: ModelContext, token: String, userID: String) async {
        guard let prefs = try? context.fetch(FetchDescriptor<AppPreferences>()).first else { return }
        guard prefs.gpaSyncEnabled || prefs.ledgerSyncEnabled || prefs.cineSyncEnabled else { return }

        let gpaRecords = (try? context.fetch(FetchDescriptor<GPARecord>())) ?? []
        let ledgerRecords = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        let cineRecords = (try? context.fetch(FetchDescriptor<CineEntry>())) ?? []
        let existing = (try? await get(Table.studyData, token: token))?.first

        if prefs.gpaSyncEnabled, gpaRecords.isEmpty,
           let rows = existing?["gpa"] as? [[String: Any]] {
            for row in rows {
                context.insert(
                    GPARecord(
                        id: string(row["id"], fallback: UUID().uuidString),
                        courseName: string(row["courseName"]),
                        credits: double(row["credits"]),
                        score: double(row["score"]),
                        gradePoint: double(row["gradePoint"]),
                        semester: string(row["semester"])
                    )
                )
            }
        }

        if prefs.ledgerSyncEnabled, ledgerRecords.isEmpty,
           let rows = existing?["ledger"] as? [[String: Any]] {
            for row in rows {
                context.insert(
                    LedgerEntry(
                        id: string(row["id"], fallback: UUID().uuidString),
                        title: string(row["title"]),
                        amount: double(row["amount"]),
                        isIncome: boolean(row["isIncome"]),
                        category: string(row["category"], fallback: "其他"),
                        note: string(row["note"]),
                        date: date(row["date"]) ?? .now,
                        paymentMethod: string(row["paymentMethod"], fallback: "微信"),
                        tags: string(row["tags"])
                    )
                )
            }
        }

        if prefs.cineSyncEnabled,
           let rows = existing?["cine"] as? [[String: Any]] {
            let existingIDs = Set(cineRecords.map(\.id))
            for row in rows {
                let entry = cineEntry(from: row)
                if !existingIDs.contains(entry.id) {
                    context.insert(entry)
                }
            }
        }

        let gpaForPush = (try? context.fetch(FetchDescriptor<GPARecord>())) ?? []
        let ledgerForPush = (try? context.fetch(FetchDescriptor<LedgerEntry>())) ?? []
        let cineForPush = (try? context.fetch(FetchDescriptor<CineEntry>())) ?? []
        try? context.save()

        var payload: [String: Any] = [
            "owner_id": userID,
            "updated_at": iso(.now)
        ]
        if prefs.gpaSyncEnabled {
            payload["gpa"] = gpaForPush.map { record in
                [
                    "id": record.id,
                    "courseName": record.courseName,
                    "credits": record.credits,
                    "score": record.score,
                    "gradePoint": record.gradePoint,
                    "semester": record.semester,
                    "updatedAt": iso(record.updatedAt)
                ] as [String: Any]
            }
        }
        if prefs.ledgerSyncEnabled {
            payload["ledger"] = ledgerForPush.map { entry in
                [
                    "id": entry.id,
                    "title": entry.title,
                    "amount": entry.amount,
                    "isIncome": entry.isIncome,
                    "category": entry.category,
                    "note": entry.note,
                    "date": iso(entry.date),
                    "paymentMethod": entry.paymentMethod,
                    "tags": entry.tags,
                    "updatedAt": iso(entry.updatedAt)
                ] as [String: Any]
            }
        }
        if prefs.cineSyncEnabled {
            // Poster file names are deliberately excluded from cloud data.
            payload["cine"] = cineForPush.map(cinePayload)
        }

        try? await post(
            Table.studyData,
            rows: [payload],
            token: token,
            onConflict: "owner_id"
        )
    }

    private func cineEntry(from row: [String: Any]) -> CineEntry {
        CineEntry(
            id: string(row["id"], fallback: UUID().uuidString),
            title: string(row["title"]),
            alias: string(row["alias"]),
            year: integer(row["year"], fallback: Calendar.current.component(.year, from: .now)),
            nation: string(row["nation"]),
            mediaType: string(row["mediaTypeRaw"], fallback: "mov"),
            directors: row["directors"] as? [String] ?? [],
            actors: row["actors"] as? [String] ?? [],
            tags: row["tags"] as? [String] ?? [],
            presetRating: (row["presetRating"] as? NSNumber)?.doubleValue,
            watchDate: date(row["watchDate"]),
            watchMethod: string(row["watchMethod"]),
            userRating: (row["userRating"] as? NSNumber)?.doubleValue,
            watchCount: max(integer(row["watchCount"], fallback: 1), 1),
            notes: string(row["notes"]),
            createdAt: date(row["createdAt"]) ?? .now,
            updatedAt: date(row["updatedAt"]) ?? .now
        )
    }

    private func cinePayload(_ entry: CineEntry) -> [String: Any] {
        var payload: [String: Any] = [
            "id": entry.id,
            "title": entry.title,
            "alias": entry.alias,
            "year": entry.year,
            "nation": entry.nation,
            "mediaTypeRaw": entry.mediaTypeRaw,
            "directors": entry.directors,
            "actors": entry.actors,
            "tags": entry.tags,
            "watchMethod": entry.watchMethod,
            "watchCount": entry.watchCount,
            "notes": entry.notes,
            "createdAt": iso(entry.createdAt),
            "updatedAt": iso(entry.updatedAt)
        ]
        if let presetRating = entry.presetRating { payload["presetRating"] = presetRating }
        if let watchDate = entry.watchDate { payload["watchDate"] = iso(watchDate) }
        if let userRating = entry.userRating { payload["userRating"] = userRating }
        return payload
    }

    // MARK: Pull

    private func pullAll(
        context: ModelContext,
        token: String,
        adoptRemoteDefaults: Bool
    ) async throws {
        let semesterRows = try await get(Table.semester, token: token)
        applySemester(semesterRows, context: context, force: adoptRemoteDefaults)

        let periodRows = try await get(Table.periods, token: token)
        applyPeriods(periodRows, context: context, force: adoptRemoteDefaults)

        let courseRows = try await get(Table.courses, token: token)
        applyCourses(courseRows, context: context)

        let slotRows = try await get(Table.courseSlots, token: token)
        applyCourseSlots(slotRows, context: context)

        let assignmentRows = try await get(Table.assignments, token: token)
        applyAssignments(assignmentRows, context: context)

        let examRows = try await get(Table.exams, token: token)
        applyExams(examRows, context: context)

        let noticeRows = try await get(Table.notices, token: token)
        applyNotices(noticeRows, context: context)

        let scheduleRows = try await get(Table.schedules, token: token)
        applySchedules(scheduleRows, context: context)

        let preferenceRows = try await get(Table.preferences, token: token)
        applyPreferences(preferenceRows, context: context, force: adoptRemoteDefaults)

        let tombstoneRows = try await get(Table.tombstones, token: token)
        applyTombstones(tombstoneRows, context: context)

        // A row deleted locally may have been re-created by the pull above.
        // Apply local tombstones as well, before pushing.
        for entry in SyncTombstones.all() {
            deleteLocal(table: entry.table, id: entry.id, context: context)
        }

        try? context.save()
    }

    private func applySemester(_ rows: [[String: Any]], context: ModelContext, force: Bool = false) {
        guard let row = rows.first else { return }
        let locals = (try? context.fetch(FetchDescriptor<Semester>())) ?? []
        let remoteDate = date(row["updated_at"]) ?? .distantPast
        let remoteSemesters = row["semesters"] as? [[String: Any]] ?? []

        if remoteSemesters.isEmpty {
            // Backwards compatibility with the single-semester record.
            if let local = locals.active {
                guard force || remoteDate > local.updatedAt else { return }
                local.name = string(row["name"], fallback: local.name.isEmpty ? "我的学期" : local.name)
                local.startDate = date(row["start_date"]) ?? local.startDate
                local.totalWeeks = integer(row["total_weeks"], fallback: local.totalWeeks)
                local.updatedAt = remoteDate
            } else {
                context.insert(
                    Semester(
                        name: string(row["name"], fallback: "我的学期"),
                        startDate: date(row["start_date"]) ?? .now,
                        totalWeeks: integer(row["total_weeks"], fallback: 18),
                        isCurrent: true,
                        updatedAt: remoteDate
                    )
                )
            }
            return
        }

        for item in remoteSemesters {
            let id = string(item["id"])
            guard !id.isEmpty else { continue }
            let itemDate = date(item["updated_at"]) ?? remoteDate
            if let local = locals.first(where: { $0.id == id }) {
                guard force || itemDate > local.updatedAt else { continue }
                local.name = string(item["name"], fallback: local.name.isEmpty ? "我的学期" : local.name)
                local.startDate = date(item["start_date"]) ?? local.startDate
                local.totalWeeks = integer(item["total_weeks"], fallback: local.totalWeeks)
                local.isCurrent = boolean(item["is_current"], fallback: local.isCurrent)
                local.updatedAt = itemDate
            } else {
                context.insert(
                    Semester(
                        id: id,
                        name: string(item["name"], fallback: "我的学期"),
                        startDate: date(item["start_date"]) ?? .now,
                        totalWeeks: integer(item["total_weeks"], fallback: 18),
                        isCurrent: boolean(item["is_current"], fallback: false),
                        updatedAt: itemDate
                    )
                )
            }
        }

        // A remote record may predate `is_current`; make sure one is active.
        if !locals.contains(where: \.isCurrent) {
            locals.sorted(by: { $0.startDate < $1.startDate }).first?.isCurrent = true
        }
    }

    private func dedupeSingletons(_ context: ModelContext) {
        let preferences = (try? context.fetch(FetchDescriptor<AppPreferences>())) ?? []
        for item in preferences.sorted(by: { $0.updatedAt > $1.updatedAt }).dropFirst() {
            context.delete(item)
        }
    }

    private func applyPeriods(_ rows: [[String: Any]], context: ModelContext, force: Bool = false) {
        dedupePeriods(context)
        let locals = (try? context.fetch(FetchDescriptor<PeriodSlot>())) ?? []
        var byIndex: [Int: PeriodSlot] = [:]
        for item in locals { byIndex[item.index] = item }

        for row in rows {
            let index = integer(row["slot_index"], fallback: 0)
            guard index > 0 else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast
            if let local = byIndex[index] {
                guard force || remoteDate > local.updatedAt else { continue }
                local.startMinute = integer(row["start_minute"], fallback: local.startMinute)
                local.endMinute = integer(row["end_minute"], fallback: local.endMinute)
                local.updatedAt = remoteDate
            } else {
                context.insert(
                    PeriodSlot(
                        index: index,
                        startMinute: integer(row["start_minute"], fallback: 8 * 60),
                        endMinute: integer(row["end_minute"], fallback: 8 * 60 + 45),
                        updatedAt: remoteDate
                    )
                )
            }
        }
    }

    private func dedupePeriods(_ context: ModelContext) {
        let periods = (try? context.fetch(FetchDescriptor<PeriodSlot>())) ?? []
        var byIndex: [Int: PeriodSlot] = [:]
        for period in periods.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            if byIndex[period.index] != nil {
                context.delete(period)
            } else {
                byIndex[period.index] = period
            }
        }
    }

    private func applyCourses(_ rows: [[String: Any]], context: ModelContext) {
        let locals = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var byID: [String: Course] = [:]
        for item in locals { byID[item.id] = item }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.name = string(row["name"], fallback: local.name)
                local.teacher = string(row["teacher"], fallback: local.teacher)
                local.colorKey = string(row["color_key"], fallback: local.colorKey)
                local.colorHex = string(row["color_hex"], fallback: local.colorHex)
                local.updatedAt = remoteDate
            } else {
                let course = Course(
                    id: id,
                    name: string(row["name"], fallback: "未命名课程"),
                    teacher: string(row["teacher"]),
                    colorKey: string(row["color_key"], fallback: "blue"),
                    colorHex: string(row["color_hex"]),
                    source: EntrySource(rawValue: string(row["source"])) ?? .manual,
                    createdAt: date(row["created_at"]) ?? .now,
                    updatedAt: remoteDate
                )
                context.insert(course)
            }
        }
    }

    private func applyCourseSlots(_ rows: [[String: Any]], context: ModelContext) {
        dedupeLocalCourseSlots(context)

        let locals = (try? context.fetch(FetchDescriptor<CourseSlot>())) ?? []
        var byID: [String: CourseSlot] = [:]
        for item in locals { byID[item.id] = item }
        var bySignature: [String: CourseSlot] = [:]
        for item in locals { bySignature[slotSignature(item)] = item }

        let courses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var coursesByID: [String: Course] = [:]
        for course in courses { coursesByID[course.id] = course }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast
            let courseID = string(row["course_id"])

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.weekdays = intArray(row["weekdays"])
                local.startPeriod = integer(row["start_period"], fallback: local.startPeriod)
                local.endPeriod = integer(row["end_period"], fallback: local.endPeriod)
                local.startWeek = integer(row["start_week"], fallback: local.startWeek)
                local.endWeek = integer(row["end_week"], fallback: local.endWeek)
                local.parityRaw = string(row["parity"], fallback: local.parityRaw)
                local.room = string(row["room"], fallback: local.room)
                local.teacher = string(row["teacher"], fallback: local.teacher)
                local.course = coursesByID[courseID]
                local.updatedAt = remoteDate
            } else {
                let candidate = CourseSlot(
                    id: id,
                    weekdays: intArray(row["weekdays"]),
                    startPeriod: integer(row["start_period"], fallback: 1),
                    endPeriod: integer(row["end_period"], fallback: 2),
                    startWeek: integer(row["start_week"], fallback: 1),
                    endWeek: integer(row["end_week"], fallback: 16),
                    parity: WeekParity(rawValue: string(row["parity"])) ?? .all,
                    room: string(row["room"]),
                    teacher: string(row["teacher"]),
                    course: coursesByID[courseID],
                    updatedAt: remoteDate
                )

                // An older edit created a new slot id but the old remote row was
                // not deleted yet. Do not insert a second visual copy; clean the
                // stale remote row through the tombstone queue instead.
                if let existing = bySignature[slotSignature(candidate)] {
                    byID[existing.id] = existing
                    SyncTombstones.record("course_slots", id: id)
                    continue
                }

                context.insert(candidate)
                byID[id] = candidate
                bySignature[slotSignature(candidate)] = candidate
            }
        }
    }

    private func dedupeLocalCourseSlots(_ context: ModelContext) {
        let slots = (try? context.fetch(FetchDescriptor<CourseSlot>())) ?? []
        var seen: [String: CourseSlot] = [:]
        for slot in slots.sorted(by: { $0.updatedAt > $1.updatedAt }) {
            let key = slotSignature(slot)
            if seen[key] != nil {
                SyncTombstones.record("course_slots", id: slot.id)
                context.delete(slot)
            } else {
                seen[key] = slot
            }
        }
    }

    private func slotSignature(_ slot: CourseSlot) -> String {
        [
            slot.course?.id ?? "",
            slot.weekdays.sorted().map(String.init).joined(separator: ","),
            String(slot.startPeriod),
            String(slot.endPeriod),
            String(slot.startWeek),
            String(slot.endWeek),
            slot.parityRaw,
            slot.room.trimmingCharacters(in: .whitespacesAndNewlines),
            slot.teacher.trimmingCharacters(in: .whitespacesAndNewlines)
        ].joined(separator: "|")
    }

    private func applyAssignments(_ rows: [[String: Any]], context: ModelContext) {
        let locals = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        var byID: [String: Assignment] = [:]
        for item in locals { byID[item.id] = item }

        let courses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var coursesByID: [String: Course] = [:]
        for course in courses { coursesByID[course.id] = course }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast
            let courseID = string(row["course_id"])

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.title = string(row["title"], fallback: local.title)
                local.courseName = string(row["course_name"], fallback: local.courseName)
                local.course = coursesByID[courseID]
                local.dueDate = date(row["due_date"]) ?? local.dueDate
                local.dueMinute = integer(row["due_minute"], fallback: local.dueMinute)
                local.dueSecond = integer(row["due_second"], fallback: local.dueSecond)
                local.notes = string(row["notes"], fallback: local.notes)
                local.done = boolean(row["done"], fallback: local.done)
                local.reminderOffsets = optionalIntArray(row["reminder_offsets"])
                local.sourceRaw = string(row["source"], fallback: local.sourceRaw)
                local.externalKey = optionalString(row["external_key"])
                local.sourcePlatform = string(row["source_platform"], fallback: local.sourcePlatform)
                local.sourcePackage = string(row["source_package"], fallback: local.sourcePackage)
                local.importedFromScreenshot = boolean(row["imported_from_screenshot"], fallback: local.importedFromScreenshot)
                local.showOnHome = boolean(row["show_on_home"], fallback: local.showOnHome)
                local.updatedAt = remoteDate
            } else {
                let item = Assignment(
                    id: id,
                    title: string(row["title"], fallback: "未命名作业"),
                    courseName: string(row["course_name"]),
                    dueDate: date(row["due_date"]) ?? .now,
                    dueMinute: integer(row["due_minute"], fallback: 1439),
                    dueSecond: integer(row["due_second"]),
                    notes: string(row["notes"]),
                    source: EntrySource(rawValue: string(row["source"])) ?? .manual,
                    externalKey: optionalString(row["external_key"]),
                    done: boolean(row["done"]),
                    reminderOffsets: optionalIntArray(row["reminder_offsets"]),
                    sourcePlatform: string(row["source_platform"]),
                    sourcePackage: string(row["source_package"]),
                    importedFromScreenshot: boolean(row["imported_from_screenshot"]),
                    showOnHome: boolean(row["show_on_home"], fallback: true),
                    createdAt: date(row["created_at"]) ?? .now,
                    updatedAt: remoteDate,
                    course: coursesByID[courseID]
                )
                context.insert(item)
            }
        }
    }

    private func applyExams(_ rows: [[String: Any]], context: ModelContext) {
        let locals = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
        var byID: [String: Exam] = [:]
        for item in locals { byID[item.id] = item }

        let courses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        var coursesByID: [String: Course] = [:]
        for course in courses { coursesByID[course.id] = course }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast
            let courseID = string(row["course_id"])

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.title = string(row["title"], fallback: local.title)
                local.courseName = string(row["course_name"], fallback: local.courseName)
                local.course = coursesByID[courseID]
                local.date = date(row["exam_date"]) ?? local.date
                local.startMinute = integer(row["start_minute"], fallback: local.startMinute)
                local.endMinute = integer(row["end_minute"], fallback: local.endMinute)
                local.location = string(row["location"], fallback: local.location)
                local.notes = string(row["notes"], fallback: local.notes)
                local.done = boolean(row["done"], fallback: local.done)
                local.openBook = optionalBool(row["open_book"])
                local.deliveryModeRaw = string(row["delivery_mode"], fallback: local.deliveryModeRaw)
                local.scoreTypeRaw = string(row["score_type"], fallback: local.scoreTypeRaw)
                local.scoreNote = string(row["score_note"], fallback: local.scoreNote)
                local.showOnHome = boolean(row["show_on_home"], fallback: local.showOnHome)
                local.colorHex = string(row["color_hex"], fallback: local.colorHex)
                local.updatedAt = remoteDate
            } else {
                let item = Exam(
                    id: id,
                    title: string(row["title"], fallback: "未命名考试"),
                    courseName: string(row["course_name"]),
                    date: date(row["exam_date"]) ?? .now,
                    startMinute: integer(row["start_minute"], fallback: 9 * 60),
                    endMinute: integer(row["end_minute"], fallback: 11 * 60),
                    location: string(row["location"]),
                    notes: string(row["notes"]),
                    source: EntrySource(rawValue: string(row["source"])) ?? .manual,
                    externalKey: optionalString(row["external_key"]),
                    done: boolean(row["done"]),
                    reminderOffsets: optionalIntArray(row["reminder_offsets"]),
                    openBook: optionalBool(row["open_book"]),
                    deliveryMode: ExamDeliveryMode(rawValue: string(row["delivery_mode"])) ?? .offline,
                    scoreType: ExamScoreType(rawValue: string(row["score_type"])) ?? .raw,
                    scoreNote: string(row["score_note"]),
                    showOnHome: boolean(row["show_on_home"], fallback: true),
                    colorHex: string(row["color_hex"]),
                    createdAt: date(row["created_at"]) ?? .now,
                    updatedAt: remoteDate,
                    course: coursesByID[courseID]
                )
                context.insert(item)
            }
        }
    }

    private func applyNotices(_ rows: [[String: Any]], context: ModelContext) {
        let locals = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
        var byID: [String: Notice] = [:]
        for item in locals { byID[item.id] = item }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.title = string(row["title"], fallback: local.title)
                local.summary = string(row["summary"], fallback: local.summary)
                local.read = boolean(row["is_read"], fallback: local.read)
                local.deadlineDate = date(row["deadline_date"])
                local.deadlineMinute = optionalInt(row["deadline_minute"])
                local.urgencyLevel = integer(row["urgency"], fallback: local.urgencyLevel)
                local.showOnHome = boolean(row["show_on_home"], fallback: local.showOnHome)
                local.updatedAt = remoteDate
            } else {
                let item = Notice(
                    id: id,
                    title: string(row["title"], fallback: "未命名通知"),
                    summary: string(row["summary"]),
                    createdAt: date(row["created_at"]) ?? .now,
                    read: boolean(row["is_read"]),
                    deadlineDate: date(row["deadline_date"]),
                    deadlineMinute: optionalInt(row["deadline_minute"]),
                    urgencyLevel: integer(row["urgency"], fallback: 1),
                    showOnHome: boolean(row["show_on_home"], fallback: true),
                    updatedAt: remoteDate
                )
                context.insert(item)
            }
        }
    }

    private func applySchedules(_ rows: [[String: Any]], context: ModelContext) {
        let locals = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
        var byID: [String: ScheduleItem] = [:]
        for item in locals { byID[item.id] = item }

        for row in rows {
            let id = string(row["id"])
            guard !id.isEmpty else { continue }
            let remoteDate = date(row["updated_at"]) ?? .distantPast

            if let local = byID[id] {
                guard remoteDate > local.updatedAt else { continue }
                local.title = string(row["title"], fallback: local.title)
                local.date = date(row["schedule_date"]) ?? local.date
                local.startMinute = integer(row["start_minute"], fallback: local.startMinute)
                local.endMinute = integer(row["end_minute"], fallback: local.endMinute)
                local.location = string(row["location"], fallback: local.location)
                local.notes = string(row["notes"], fallback: local.notes)
                local.categoryRaw = string(row["category"], fallback: local.categoryRaw)
                local.tags = stringArray(row["tags"])
                local.colorHex = string(row["color_hex"], fallback: local.colorHex)
                local.imageFileNames = stringArray(row["image_file_names"])
                local.linkURL = string(row["link_url"], fallback: local.linkURL)
                local.updatedAt = remoteDate
            } else {
                let item = ScheduleItem(
                    id: id,
                    title: string(row["title"], fallback: "未命名日程"),
                    date: date(row["schedule_date"]) ?? .now,
                    startMinute: integer(row["start_minute"], fallback: 9 * 60),
                    endMinute: integer(row["end_minute"], fallback: 10 * 60),
                    location: string(row["location"]),
                    notes: string(row["notes"]),
                    category: ScheduleCategory(rawValue: string(row["category"])) ?? .study,
                    tags: stringArray(row["tags"]),
                    colorHex: string(row["color_hex"]),
                    imageFileNames: stringArray(row["image_file_names"]),
                    linkURL: string(row["link_url"]),
                    createdAt: date(row["created_at"]) ?? .now,
                    updatedAt: remoteDate
                )
                context.insert(item)
            }
        }
    }

    private func applyPreferences(_ rows: [[String: Any]], context: ModelContext, force: Bool = false) {
        guard let row = rows.first,
              let payload = row["payload"] as? [String: Any] else { return }
        dedupeSingletons(context)
        let remoteDate = date(row["updated_at"]) ?? .distantPast
        let locals = (try? context.fetch(FetchDescriptor<AppPreferences>())) ?? []
        guard let prefs = locals.first else { return }
        guard force || remoteDate > prefs.updatedAt else { return }

        prefs.clock24h = boolean(payload["clock24h"], fallback: prefs.clock24h)
        prefs.defaultTimelineModeRaw = string(payload["defaultTimelineModeRaw"], fallback: prefs.defaultTimelineModeRaw)
        prefs.showCompletedAssignments = boolean(payload["showCompletedAssignments"], fallback: prefs.showCompletedAssignments)
        prefs.assignmentUrgentHours = integer(payload["assignmentUrgentHours"], fallback: prefs.assignmentUrgentHours)
        prefs.examUrgentHours = integer(payload["examUrgentHours"], fallback: prefs.examUrgentHours)
        prefs.assignmentLayoutRaw = string(payload["assignmentLayoutRaw"], fallback: prefs.assignmentLayoutRaw)
        prefs.examLayoutRaw = string(payload["examLayoutRaw"], fallback: prefs.examLayoutRaw)
        prefs.showSecondsForLongCountdowns = boolean(payload["showSecondsForLongCountdowns"], fallback: prefs.showSecondsForLongCountdowns)
        prefs.useChineseCountdownUnits = boolean(payload["useChineseCountdownUnits"], fallback: prefs.useChineseCountdownUnits)
        prefs.notificationsEnabled = boolean(payload["notificationsEnabled"], fallback: prefs.notificationsEnabled)
        prefs.assignmentNotificationsEnabled = boolean(payload["assignmentNotificationsEnabled"], fallback: prefs.assignmentNotificationsEnabled)
        prefs.examNotificationsEnabled = boolean(payload["examNotificationsEnabled"], fallback: prefs.examNotificationsEnabled)
        prefs.scheduleNotificationsEnabled = boolean(payload["scheduleNotificationsEnabled"], fallback: prefs.scheduleNotificationsEnabled)
        prefs.noticeNotificationsEnabled = boolean(payload["noticeNotificationsEnabled"], fallback: prefs.noticeNotificationsEnabled)
        prefs.assignmentTemplateMinutes = intArray(payload["assignmentTemplateMinutes"])
        prefs.examTemplateMinutes = intArray(payload["examTemplateMinutes"])
        prefs.scheduleTemplateMinutes = intArray(payload["scheduleTemplateMinutes"])
        prefs.noticeTemplateMinutes = intArray(payload["noticeTemplateMinutes"])
        prefs.quietHoursEnabled = boolean(payload["quietHoursEnabled"], fallback: prefs.quietHoursEnabled)
        prefs.quietStartMinute = integer(payload["quietStartMinute"], fallback: prefs.quietStartMinute)
        prefs.quietEndMinute = integer(payload["quietEndMinute"], fallback: prefs.quietEndMinute)
        prefs.weekendQuiet = boolean(payload["weekendQuiet"], fallback: prefs.weekendQuiet)
        prefs.examFullScreen = boolean(payload["examFullScreen"], fallback: prefs.examFullScreen)
        prefs.hideCourseOnLockScreen = boolean(payload["hideCourseOnLockScreen"], fallback: prefs.hideCourseOnLockScreen)
        prefs.groupNotifications = boolean(payload["groupNotifications"], fallback: prefs.groupNotifications)
        prefs.defaultSnoozeMinutes = integer(payload["defaultSnoozeMinutes"], fallback: prefs.defaultSnoozeMinutes)
        prefs.setupGuideSeen = boolean(payload["setupGuideSeen"], fallback: prefs.setupGuideSeen)
        prefs.languageCode = string(payload["languageCode"], fallback: prefs.languageCode)
        prefs.timelineBackgroundImage = string(payload["timelineBackgroundImage"], fallback: prefs.timelineBackgroundImage)
        prefs.timelineBackgroundOpacity = double(payload["timelineBackgroundOpacity"], fallback: prefs.timelineBackgroundOpacity)
        prefs.entrySortKeyRaw = string(payload["entrySortKeyRaw"], fallback: prefs.entrySortKeyRaw)
        prefs.entrySortAscending = boolean(payload["entrySortAscending"], fallback: prefs.entrySortAscending)
        prefs.appearanceRaw = string(payload["appearanceRaw"], fallback: prefs.appearanceRaw)
        prefs.openResourcesExternally = boolean(payload["openResourcesExternally"], fallback: prefs.openResourcesExternally)
        prefs.gpaSyncEnabled = boolean(payload["gpaSyncEnabled"], fallback: prefs.gpaSyncEnabled)
        prefs.ledgerSyncEnabled = boolean(payload["ledgerSyncEnabled"], fallback: prefs.ledgerSyncEnabled)
        prefs.focusPlanMinutes = integer(payload["focusPlanMinutes"], fallback: prefs.focusPlanMinutes)
        prefs.focusGlobalGraceSeconds = integer(payload["focusGlobalGraceSeconds"], fallback: prefs.focusGlobalGraceSeconds)
        prefs.focusBreakSeconds = integer(payload["focusBreakSeconds"], fallback: prefs.focusBreakSeconds)
        prefs.focusAutoForgive = boolean(payload["focusAutoForgive"], fallback: prefs.focusAutoForgive)
        prefs.focusLeftWidget = string(payload["focusLeftWidget"], fallback: prefs.focusLeftWidget)
        prefs.focusCenterWidget = string(payload["focusCenterWidget"], fallback: prefs.focusCenterWidget)
        prefs.focusRightWidget = string(payload["focusRightWidget"], fallback: prefs.focusRightWidget)
        prefs.focusClock24h = boolean(payload["focusClock24h"], fallback: prefs.focusClock24h)
        prefs.focusShowSeconds = boolean(payload["focusShowSeconds"], fallback: prefs.focusShowSeconds)
        prefs.focusAccentKey = string(payload["focusAccentKey"], fallback: prefs.focusAccentKey)
        prefs.focusBackgroundKey = string(payload["focusBackgroundKey"], fallback: prefs.focusBackgroundKey)
        prefs.updatedAt = remoteDate
    }

    private func applyTombstones(_ rows: [[String: Any]], context: ModelContext) {
        for row in rows {
            let table = string(row["table_name"])
            let id = string(row["row_id"])
            guard !table.isEmpty, !id.isEmpty else { continue }
            deleteLocal(table: table, id: id, context: context)
        }
    }

    private func deleteLocal(table: String, id: String, context: ModelContext) {
        switch table {
        case "courses":
            let items = (try? context.fetch(FetchDescriptor<Course>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        case "course_slots":
            let items = (try? context.fetch(FetchDescriptor<CourseSlot>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        case "period_slots":
            guard let index = Int(id) else { return }
            let periods = (try? context.fetch(FetchDescriptor<PeriodSlot>())) ?? []
            for item in periods where item.index == index { context.delete(item) }
        case "assignments":
            let items = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        case "exams":
            let items = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        case "notices":
            let items = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        case "schedules":
            let items = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
            if let item = items.first(where: { $0.id == id }) { context.delete(item) }
        default:
            break
        }
    }

    // MARK: Push

    private func pushAll(context: ModelContext, token: String, userID: String, provider: String) async throws {
        let deviceID = DeviceIdentity.current
        try await pushPendingTombstones(token: token, userID: userID, deviceID: deviceID)

        let courses = (try? context.fetch(FetchDescriptor<Course>())) ?? []
        if !courses.isEmpty {
            try await post(
                Table.courses,
                rows: courses.map { row in
                    [
                        "id": row.id,
                        "name": row.name,
                        "teacher": row.teacher,
                        "color_key": row.colorKey,
                        "color_hex": row.colorHex,
                        "source": row.source.rawValue,
                        "created_at": iso(row.createdAt),
                        "updated_at": iso(row.updatedAt),
                        "device_id": deviceID
                    ]
                },
                token: token,
                onConflict: "id"
            )
        }

        let slots = (try? context.fetch(FetchDescriptor<CourseSlot>())) ?? []
        if !slots.isEmpty {
            try await post(
                Table.courseSlots,
                rows: slots.map { slot in
                    [
                        "id": slot.id,
                        "course_id": slot.course?.id ?? "",
                        "weekdays": slot.weekdays,
                        "start_period": slot.startPeriod,
                        "end_period": slot.endPeriod,
                        "start_week": slot.startWeek,
                        "end_week": slot.endWeek,
                        "parity": slot.parityRaw,
                        "room": slot.room,
                        "teacher": slot.teacher,
                        "updated_at": iso(slot.updatedAt),
                        "device_id": deviceID
                    ]
                },
                token: token,
                onConflict: "id"
            )
        }

        let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        if !assignments.isEmpty {
            try await post(
                Table.assignments,
                rows: assignments.map { item in
                    [
                        "id": item.id,
                        "title": item.title,
                        "course_name": item.effectiveCourseName,
                        "course_id": nullable(item.course?.id),
                        "due_date": day(item.dueDate),
                        "due_minute": item.dueMinute,
                        "due_second": item.dueSecond,
                        "notes": item.notes,
                        "done": item.done,
                        "reminder_offsets": nullable(item.reminderOffsets),
                        "source": item.source.rawValue,
                        "external_key": nullable(item.externalKey),
                        "source_platform": item.sourcePlatform,
                        "source_package": item.sourcePackage,
                        "imported_from_screenshot": item.importedFromScreenshot,
                        "show_on_home": item.showOnHome,
                        "created_at": iso(item.createdAt),
                        "updated_at": iso(item.updatedAt),
                        "device_id": deviceID
                    ] as [String: Any]
                },
                token: token,
                onConflict: "id"
            )
        }

        let exams = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
        if !exams.isEmpty {
            try await post(
                Table.exams,
                rows: exams.map { item in
                    [
                        "id": item.id,
                        "title": item.title,
                        "course_name": item.effectiveCourseName,
                        "course_id": nullable(item.course?.id),
                        "exam_date": day(item.date),
                        "start_minute": item.startMinute,
                        "end_minute": item.endMinute,
                        "location": item.location,
                        "notes": item.notes,
                        "done": item.done,
                        "open_book": nullable(item.openBook),
                        "delivery_mode": item.deliveryModeRaw,
                        "score_type": item.scoreTypeRaw,
                        "score_note": item.scoreNote,
                        "show_on_home": item.showOnHome,
                        "color_hex": item.colorHex,
                        "created_at": iso(item.createdAt),
                        "updated_at": iso(item.updatedAt),
                        "device_id": deviceID
                    ] as [String: Any]
                },
                token: token,
                onConflict: "id"
            )
        }

        let notices = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
        if !notices.isEmpty {
            try await post(
                Table.notices,
                rows: notices.map { item in
                    [
                        "id": item.id,
                        "title": item.title,
                        "summary": item.summary,
                        "is_read": item.read,
                        "deadline_date": nullable(item.deadlineDate.map { day($0) }),
                        "deadline_minute": nullable(item.deadlineMinute),
                        "urgency": item.urgencyLevel,
                        "show_on_home": item.showOnHome,
                        "created_at": iso(item.createdAt),
                        "updated_at": iso(item.updatedAt),
                        "device_id": deviceID
                    ] as [String: Any]
                },
                token: token,
                onConflict: "id"
            )
        }

        let schedules = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
        if !schedules.isEmpty {
            try await post(
                Table.schedules,
                rows: schedules.map { item in
                    [
                        "id": item.id,
                        "title": item.title,
                        "schedule_date": day(item.date),
                        "start_minute": item.startMinute,
                        "end_minute": item.endMinute,
                        "location": item.location,
                        "notes": item.notes,
                        "category": item.categoryRaw,
                        "tags": item.tags,
                        "color_hex": item.colorHex,
                        "image_file_names": item.imageFileNames,
                        "link_url": item.linkURL,
                        "created_at": iso(item.createdAt),
                        "updated_at": iso(item.updatedAt),
                        "device_id": deviceID
                    ] as [String: Any]
                },
                token: token,
                onConflict: "id"
            )
        }

        let semesters = (try? context.fetch(FetchDescriptor<Semester>())) ?? []
        if let semester = semesters.active {
            let packed = semesters.map { item in
                [
                    "id": item.id,
                    "name": item.name,
                    "start_date": day(item.startDate),
                    "total_weeks": item.totalWeeks,
                    "is_current": item.isCurrent,
                    "updated_at": iso(item.updatedAt)
                ] as [String: Any]
            }
            try await post(
                Table.semester,
                rows: [[
                    "owner_id": userID,
                    "name": semester.name,
                    "start_date": day(semester.startDate),
                    "total_weeks": semester.totalWeeks,
                    "semesters": packed,
                    "updated_at": iso(semesters.map(\.updatedAt).max() ?? semester.updatedAt),
                    "device_id": deviceID
                ]],
                token: token,
                onConflict: "owner_id"
            )
        }

        let periods = (try? context.fetch(FetchDescriptor<PeriodSlot>())) ?? []
        if !periods.isEmpty {
            try await post(
                Table.periods,
                rows: periods.map { slot in
                    [
                        "owner_id": userID,
                        "slot_index": slot.index,
                        "start_minute": slot.startMinute,
                        "end_minute": slot.endMinute,
                        "updated_at": iso(slot.updatedAt),
                        "device_id": deviceID
                    ]
                },
                token: token,
                onConflict: "owner_id,slot_index"
            )

            // Removing a period locally must also remove the old remote row,
            // otherwise the next pull resurrects it.
            let indexes = periods.map(\.index).sorted()
            if !indexes.isEmpty {
                let list = indexes.map(String.init).joined(separator: ",")
                try? await delete(
                    Table.periods,
                    query: [URLQueryItem(name: "slot_index", value: "not.in.(\(list))")],
                    token: token
                )
            }
        }

        let preferences = (try? context.fetch(FetchDescriptor<AppPreferences>()))?.first
        if let preferences {
            try await post(
                Table.preferences,
                rows: [[
                    "owner_id": userID,
                    "payload": preferencesPayload(preferences),
                    "updated_at": iso(preferences.updatedAt),
                    "device_id": deviceID
                ]],
                token: token,
                onConflict: "owner_id"
            )
        }
    }

    private func pushPendingTombstones(token: String, userID: String, deviceID: String) async throws {
        let pending = SyncTombstones.all()
        guard !pending.isEmpty else { return }
        try await post(
            Table.tombstones,
            rows: pending.map { entry in
                [
                    "owner_id": userID,
                    "table_name": entry.table,
                    "row_id": entry.id,
                    "deleted_at": iso(entry.deletedAt),
                    "device_id": deviceID
                ]
            },
            token: token,
            onConflict: "owner_id,table_name,row_id"
        )

        // Tombstones delete local copies on other devices; also remove the
        // remote row itself so deleted course slots cannot be pulled back.
        for entry in pending {
            if entry.table == "period_slots" {
                try await delete(
                    Table.periods,
                    query: [URLQueryItem(name: "slot_index", value: "eq.\(entry.id)")],
                    token: token
                )
                continue
            }
            let table: String
            switch entry.table {
            case "courses": table = Table.courses
            case "course_slots": table = Table.courseSlots
            case "assignments": table = Table.assignments
            case "exams": table = Table.exams
            case "notices": table = Table.notices
            case "schedules": table = Table.schedules
            default: continue
            }
            try await delete(
                table,
                query: [URLQueryItem(name: "id", value: "eq.\(entry.id)")],
                token: token
            )
        }

        SyncTombstones.remove(pending)
    }

    private func preferencesPayload(_ prefs: AppPreferences) -> [String: Any] {
        [
            "clock24h": prefs.clock24h,
            "defaultTimelineModeRaw": prefs.defaultTimelineModeRaw,
            "showCompletedAssignments": prefs.showCompletedAssignments,
            "assignmentUrgentHours": prefs.assignmentUrgentHours,
            "examUrgentHours": prefs.examUrgentHours,
            "assignmentLayoutRaw": prefs.assignmentLayoutRaw,
            "examLayoutRaw": prefs.examLayoutRaw,
            "showSecondsForLongCountdowns": prefs.showSecondsForLongCountdowns,
            "useChineseCountdownUnits": prefs.useChineseCountdownUnits,
            "notificationsEnabled": prefs.notificationsEnabled,
            "assignmentNotificationsEnabled": prefs.assignmentNotificationsEnabled,
            "examNotificationsEnabled": prefs.examNotificationsEnabled,
            "scheduleNotificationsEnabled": prefs.scheduleNotificationsEnabled,
            "noticeNotificationsEnabled": prefs.noticeNotificationsEnabled,
            "assignmentTemplateMinutes": prefs.assignmentTemplateMinutes,
            "examTemplateMinutes": prefs.examTemplateMinutes,
            "scheduleTemplateMinutes": prefs.scheduleTemplateMinutes,
            "noticeTemplateMinutes": prefs.noticeTemplateMinutes,
            "quietHoursEnabled": prefs.quietHoursEnabled,
            "quietStartMinute": prefs.quietStartMinute,
            "quietEndMinute": prefs.quietEndMinute,
            "weekendQuiet": prefs.weekendQuiet,
            "examFullScreen": prefs.examFullScreen,
            "hideCourseOnLockScreen": prefs.hideCourseOnLockScreen,
            "groupNotifications": prefs.groupNotifications,
            "defaultSnoozeMinutes": prefs.defaultSnoozeMinutes,
            "setupGuideSeen": prefs.setupGuideSeen,
            "languageCode": prefs.languageCode,
            "timelineBackgroundImage": prefs.timelineBackgroundImage,
            "timelineBackgroundOpacity": prefs.timelineBackgroundOpacity,
            "entrySortKeyRaw": prefs.entrySortKeyRaw,
            "entrySortAscending": prefs.entrySortAscending,
            "appearanceRaw": prefs.appearanceRaw,
            "openResourcesExternally": prefs.openResourcesExternally,
            "gpaSyncEnabled": prefs.gpaSyncEnabled,
            "ledgerSyncEnabled": prefs.ledgerSyncEnabled,
            "focusPlanMinutes": prefs.focusPlanMinutes,
            "focusGlobalGraceSeconds": prefs.focusGlobalGraceSeconds,
            "focusBreakSeconds": prefs.focusBreakSeconds,
            "focusAutoForgive": prefs.focusAutoForgive,
            "focusLeftWidget": prefs.focusLeftWidget,
            "focusCenterWidget": prefs.focusCenterWidget,
            "focusRightWidget": prefs.focusRightWidget,
            "focusClock24h": prefs.focusClock24h,
            "focusShowSeconds": prefs.focusShowSeconds,
            "focusAccentKey": prefs.focusAccentKey,
            "focusBackgroundKey": prefs.focusBackgroundKey
        ]
    }

    // MARK: HTTP

    private func get(_ table: String, token: String) async throws -> [[String: Any]] {
        await DeveloperRuntime.delay()
        var components = URLComponents(url: tableURL(table), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "select", value: "*")
        ]
        guard let url = components.url else { throw SyncError.server("无效的同步地址") }

        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await urlSession.data(for: request)
        try validate(response: response, data: data)

        guard let array = try JSONSerialization.jsonObject(with: data) as? [[String: Any]] else {
            return []
        }
        return array
    }

    private func post(
        _ table: String,
        rows: [[String: Any]],
        token: String,
        onConflict: String
    ) async throws {
        guard !rows.isEmpty else { return }
        await DeveloperRuntime.delay()

        var components = URLComponents(url: tableURL(table), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "on_conflict", value: onConflict)]
        guard let url = components.url else { throw SyncError.server("无效的同步地址") }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        request.httpBody = try JSONSerialization.data(withJSONObject: rows)

        let (data, response) = try await urlSession.data(for: request)
        try validate(response: response, data: data)
    }

    private func rpc(
        _ function: String,
        body: [String: Any],
        token: String
    ) async throws -> [String: Any] {
        await DeveloperRuntime.delay()
        var url = config.baseURL
        url.appendPathComponent("v1")
        url.appendPathComponent("rdb")
        url.appendPathComponent("rest")
        url.appendPathComponent("rpc")
        url.appendPathComponent(function)

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await urlSession.data(for: request)
        try validate(response: response, data: data)

        if let object = try? JSONSerialization.jsonObject(with: data),
           let dict = object as? [String: Any] {
            return dict
        }
        if let object = try? JSONSerialization.jsonObject(with: data),
           let array = object as? [[String: Any]],
           let first = array.first {
            return first
        }
        return [:]
    }

    private func delete(
        _ table: String,
        query: [URLQueryItem],
        token: String
    ) async throws {
        await DeveloperRuntime.delay()
        var components = URLComponents(url: tableURL(table), resolvingAgainstBaseURL: false)!
        components.queryItems = query
        guard let url = components.url else { throw SyncError.server("无效的同步地址") }

        var request = URLRequest(url: url)
        request.httpMethod = "DELETE"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await urlSession.data(for: request)
        try validate(response: response, data: data)
    }

    private func tableURL(_ table: String) -> URL {
        var url = config.baseURL
        url.appendPathComponent("v1")
        url.appendPathComponent("rdb")
        url.appendPathComponent("rest")
        url.appendPathComponent(table)
        return url
    }

    private func validate(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw SyncError.server("同步请求失败")
        }
        guard (200..<300).contains(http.statusCode) else {
            if http.statusCode == 401 {
                throw SyncError.unauthorized
            }
            if let object = try? JSONSerialization.jsonObject(with: data),
               let body = object as? [String: Any] {
                if let message = body["message"] as? String {
                    throw SyncError.server(message)
                }
                if let details = body["details"] as? String {
                    throw SyncError.server(details)
                }
            }
            throw SyncError.server("同步失败（HTTP \(http.statusCode)）")
        }
    }

    // MARK: Value helpers

    private func iso(_ date: Date) -> String {
        SyncDate.iso.string(from: date)
    }

    private func day(_ date: Date) -> String {
        SyncDate.day.string(from: date)
    }

    private func string(_ value: Any?, fallback: String = "") -> String {
        if let value = value as? String { return value }
        return fallback
    }

    private func nullable(_ value: Any?) -> Any {
        guard let value else { return NSNull() }
        return value
    }

    private func optionalString(_ value: Any?) -> String? {
        guard let value = value as? String, !value.isEmpty else { return nil }
        return value
    }

    private func integer(_ value: Any?, fallback: Int = 0) -> Int {
        if let value = value as? Int { return value }
        if let value = value as? Double { return Int(value) }
        if let value = value as? NSNumber { return value.intValue }
        if let value = value as? String, let parsed = Int(value) { return parsed }
        return fallback
    }

    private func optionalInt(_ value: Any?) -> Int? {
        guard !(value is NSNull), value != nil else { return nil }
        return integer(value)
    }

    private func double(_ value: Any?, fallback: Double = 0) -> Double {
        if let value = value as? Double { return value }
        if let value = value as? Int { return Double(value) }
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String, let parsed = Double(value) { return parsed }
        return fallback
    }

    private func boolean(_ value: Any?, fallback: Bool = false) -> Bool {
        if let value = value as? Bool { return value }
        if let value = value as? NSNumber { return value.boolValue }
        return fallback
    }

    private func optionalBool(_ value: Any?) -> Bool? {
        guard !(value is NSNull), value != nil else { return nil }
        return boolean(value)
    }

    private func intArray(_ value: Any?) -> [Int] {
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { element in
            if let value = element as? Int { return value }
            if let value = element as? NSNumber { return value.intValue }
            if let value = element as? String { return Int(value) }
            return nil
        }
    }

    private func optionalIntArray(_ value: Any?) -> [Int]? {
        guard !(value is NSNull), value != nil else { return nil }
        return intArray(value)
    }

    private func stringArray(_ value: Any?) -> [String] {
        guard let array = value as? [Any] else { return [] }
        return array.compactMap { $0 as? String }
    }

    private func date(_ value: Any?) -> Date? {
        guard let raw = value as? String else { return nil }
        return SyncDate.parse(raw)
    }
}

// MARK: - Dates

enum SyncDate {
    static let iso: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        return formatter
    }()

    static let isoFractional: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    static let day: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        // Calendar dates are local dates. Formatting a local midnight in UTC
        // produced the previous day for Asia/Shanghai users.
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter
    }()

    static let parsers: [DateFormatter] = {
        let formats = [
            "yyyy-MM-dd'T'HH:mm:ss.SSSSSSXXXXX",
            "yyyy-MM-dd'T'HH:mm:ssXXXXX",
            "yyyy-MM-dd HH:mm:ssXXXXX",
            "yyyy-MM-dd'T'HH:mm:ss.SSSXXXXX",
            "yyyy-MM-dd"
        ]
        return formats.map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            // A date-only value ("2026-12-01") means that calendar day in the
            // user's time zone; ISO timestamps carry their own offset.
            formatter.timeZone = .autoupdatingCurrent
            formatter.dateFormat = format
            return formatter
        }
    }()

    static func parse(_ raw: String) -> Date? {
        // Date-only columns are calendar dates, not UTC instants. Parse them
        // in the local zone before trying ISO timestamps.
        if raw.count == 10, let date = day.date(from: raw) {
            return date
        }
        if let date = iso.date(from: raw) ?? isoFractional.date(from: raw) {
            return date
        }
        for parser in parsers {
            if let date = parser.date(from: raw) {
                return date
            }
        }
        return nil
    }
}

// MARK: - Device identity

enum DeviceIdentity {
    static var current: String {
        let key = "lumen.auth.deviceId"
        if let value = UserDefaults.standard.string(forKey: key), !value.isEmpty {
            return value
        }
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
}

// MARK: - Tombstones

enum SyncTombstones {
    struct Entry: Codable, Equatable {
        let table: String
        let id: String
        let deletedAt: Date
    }

    private static let key = "lumen.sync.tombstones"

    static func record(_ table: String, id: String) {
        guard !id.isEmpty else { return }
        var entries = all()
        entries.removeAll { $0.table == table && $0.id == id }
        entries.append(Entry(table: table, id: id, deletedAt: .now))
        if let data = try? JSONEncoder().encode(entries) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    static func all() -> [Entry] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let entries = try? JSONDecoder().decode([Entry].self, from: data) else {
            return []
        }
        return entries
    }

    static func remove(_ entries: [Entry]) {
        let keys = Set(entries.map { "\($0.table)|\($0.id)" })
        let remaining = all().filter { !keys.contains("\($0.table)|\($0.id)") }
        if let data = try? JSONEncoder().encode(remaining) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }
}

// MARK: - Developer runtime

enum DeveloperRuntime {
    static let latencyKey = "lumen.dev.latency"
    static let logLevelKey = "lumen.dev.logLevel"

    static var latency: Double {
        UserDefaults.standard.double(forKey: latencyKey)
    }

    static var logLevel: String {
        UserDefaults.standard.string(forKey: logLevelKey) ?? "info"
    }

    static func delay() async {
        let value = latency
        guard value > 0 else { return }
        try? await Task.sleep(nanoseconds: UInt64(value * 1_000_000_000))
    }
}

