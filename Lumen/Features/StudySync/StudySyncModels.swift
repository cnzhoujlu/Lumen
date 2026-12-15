import Foundation
import UIKit
import SwiftData

// MARK: - Pairing

enum StudySyncProtocol {
    static let version = 2
    static let appName = "Lumen"
}

struct StudySyncPairing: Codable, Equatable {
    var host: String
    var port: Int
    var token: String
    var version: Int
    var lastSyncedAt: Date?
    var lastSummary: StudySyncSummary?
    var lastTotals: StudySyncTotals?
    var lastToPhone: StudySyncToPhone?
    var lastDeviceName: String?
    var lastStrategy: String?
    var lastRevision: Int?
    var needsRepair: Bool

    init(
        host: String,
        port: Int,
        token: String,
        version: Int,
        lastSyncedAt: Date? = nil,
        lastSummary: StudySyncSummary? = nil,
        lastTotals: StudySyncTotals? = nil,
        lastToPhone: StudySyncToPhone? = nil,
        lastDeviceName: String? = nil,
        lastStrategy: String? = nil,
        lastRevision: Int? = nil,
        needsRepair: Bool = false
    ) {
        self.host = host
        self.port = port
        self.token = token
        self.version = version
        self.lastSyncedAt = lastSyncedAt
        self.lastSummary = lastSummary
        self.lastTotals = lastTotals
        self.lastToPhone = lastToPhone
        self.lastDeviceName = lastDeviceName
        self.lastStrategy = lastStrategy
        self.lastRevision = lastRevision
        self.needsRepair = needsRepair
    }

    var address: String {
        "\(host):\(port)"
    }
}

// MARK: - QR

struct StudySyncQR: Equatable {
    let host: String
    let port: Int
    let token: String
    let version: Int
}

enum StudySyncQRCode {
    static func parse(_ raw: String) -> StudySyncQR? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: trimmed),
              components.scheme?.lowercased() == "lumen-studybuddy",
              components.host?.lowercased() == "pair" else {
            return nil
        }

        var query: [String: String] = [:]
        for item in components.queryItems ?? [] {
            if let value = item.value, !value.isEmpty {
                query[item.name] = value
            }
        }

        guard let host = query["host"],
              isValidIPv4(host),
              let portText = query["port"],
              let port = Int(portText),
              (1...65535).contains(port),
              let token = query["token"],
              isValidToken(token) else {
            return nil
        }

        let versionText = query["v"] ?? "\(StudySyncProtocol.version)"
        guard let version = Int(versionText) else { return nil }
        return StudySyncQR(host: host, port: port, token: token, version: version)
    }

    private static func isValidIPv4(_ host: String) -> Bool {
        let parts = host.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4 else { return false }
        return parts.allSatisfy { part in
            guard !part.isEmpty, part.count <= 3, let value = Int(part), (0...255).contains(value) else {
                return false
            }
            if part.count > 1, part.first == "0" { return false }
            return true
        }
    }

    private static func isValidToken(_ token: String) -> Bool {
        token.count == 32 && token.allSatisfy { "0123456789abcdefABCDEF".contains($0) }
    }
}

// MARK: - Date formatting

enum StudySyncDates {
    private static let isoFormatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private static let isoParserWithoutFraction: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()

    private static let displayFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy年M月d日 HH:mm"
        return formatter
    }()

    /// Local calendar day, not a UTC-truncated date.
    static func localDateString(_ date: Date) -> String {
        let components = Calendar.current.dateComponents([.year, .month, .day], from: date)
        return String(
            format: "%04d-%02d-%02d",
            components.year ?? 0,
            components.month ?? 0,
            components.day ?? 0
        )
    }

    /// Parses a `YYYY-MM-DD` calendar day in the device's local time zone.
    static func parseLocalDate(_ value: String) -> Date? {
        let parts = value.split(separator: "-", omittingEmptySubsequences: false)
        guard parts.count == 3,
              let year = Int(parts[0]),
              let month = Int(parts[1]),
              let day = Int(parts[2]) else {
            return nil
        }
        var components = DateComponents()
        components.year = year
        components.month = month
        components.day = day
        guard let date = Calendar.current.date(from: components) else { return nil }
        let check = Calendar.current.dateComponents([.year, .month, .day], from: date)
        guard check.year == year, check.month == month, check.day == day else { return nil }
        return Calendar.current.startOfDay(for: date)
    }

    static func iso8601(_ date: Date) -> String {
        isoFormatter.string(from: date)
    }

    static func parseISO8601(_ value: String?) -> Date? {
        guard let value, !value.isEmpty else { return nil }
        if let date = isoFormatter.date(from: value) { return date }
        return isoParserWithoutFraction.date(from: value)
    }

    static func displayTime(_ date: Date) -> String {
        displayFormatter.string(from: date)
    }
}

// MARK: - Response models

struct StudySyncSummaryCounts: Codable, Equatable {
    var added: Int
    var updated: Int
    var removed: Int
    var unchanged: Int
    var skipped: Int

    init(added: Int = 0, updated: Int = 0, removed: Int = 0, unchanged: Int = 0, skipped: Int = 0) {
        self.added = added
        self.updated = updated
        self.removed = removed
        self.unchanged = unchanged
        self.skipped = skipped
    }

    enum CodingKeys: String, CodingKey {
        case added, updated, removed, unchanged, skipped
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        added = try container.decodeIfPresent(Int.self, forKey: .added) ?? 0
        updated = try container.decodeIfPresent(Int.self, forKey: .updated) ?? 0
        removed = try container.decodeIfPresent(Int.self, forKey: .removed) ?? 0
        unchanged = try container.decodeIfPresent(Int.self, forKey: .unchanged) ?? 0
        skipped = try container.decodeIfPresent(Int.self, forKey: .skipped) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(added, forKey: .added)
        try container.encode(updated, forKey: .updated)
        try container.encode(removed, forKey: .removed)
        try container.encode(unchanged, forKey: .unchanged)
        try container.encode(skipped, forKey: .skipped)
    }
}

struct StudySyncSummary: Codable, Equatable {
    var semesters: StudySyncSummaryCounts
    var courses: StudySyncSummaryCounts
    var exams: StudySyncSummaryCounts
    var assignments: StudySyncSummaryCounts

    init(
        semesters: StudySyncSummaryCounts = .init(),
        courses: StudySyncSummaryCounts = .init(),
        exams: StudySyncSummaryCounts = .init(),
        assignments: StudySyncSummaryCounts = .init()
    ) {
        self.semesters = semesters
        self.courses = courses
        self.exams = exams
        self.assignments = assignments
    }

    enum CodingKeys: String, CodingKey {
        case semesters, courses, exams, assignments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        semesters = try container.decodeIfPresent(StudySyncSummaryCounts.self, forKey: .semesters) ?? .init()
        courses = try container.decodeIfPresent(StudySyncSummaryCounts.self, forKey: .courses) ?? .init()
        exams = try container.decodeIfPresent(StudySyncSummaryCounts.self, forKey: .exams) ?? .init()
        assignments = try container.decodeIfPresent(StudySyncSummaryCounts.self, forKey: .assignments) ?? .init()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(semesters, forKey: .semesters)
        try container.encode(courses, forKey: .courses)
        try container.encode(exams, forKey: .exams)
        try container.encode(assignments, forKey: .assignments)
    }
}

struct StudySyncTotals: Codable, Equatable {
    var semesters: Int
    var courses: Int
    var exams: Int
    var assignments: Int

    init(semesters: Int = 0, courses: Int = 0, exams: Int = 0, assignments: Int = 0) {
        self.semesters = semesters
        self.courses = courses
        self.exams = exams
        self.assignments = assignments
    }

    enum CodingKeys: String, CodingKey {
        case semesters, courses, exams, assignments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        semesters = try container.decodeIfPresent(Int.self, forKey: .semesters) ?? 0
        courses = try container.decodeIfPresent(Int.self, forKey: .courses) ?? 0
        exams = try container.decodeIfPresent(Int.self, forKey: .exams) ?? 0
        assignments = try container.decodeIfPresent(Int.self, forKey: .assignments) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(semesters, forKey: .semesters)
        try container.encode(courses, forKey: .courses)
        try container.encode(exams, forKey: .exams)
        try container.encode(assignments, forKey: .assignments)
    }
}

struct StudySyncToPhoneCounts: Codable, Equatable {
    var updated: Int
    var removed: Int

    init(updated: Int = 0, removed: Int = 0) {
        self.updated = updated
        self.removed = removed
    }

    enum CodingKeys: String, CodingKey {
        case updated, removed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        updated = try container.decodeIfPresent(Int.self, forKey: .updated) ?? 0
        removed = try container.decodeIfPresent(Int.self, forKey: .removed) ?? 0
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(updated, forKey: .updated)
        try container.encode(removed, forKey: .removed)
    }
}

struct StudySyncToPhone: Codable, Equatable {
    var semesters: StudySyncToPhoneCounts
    var courses: StudySyncToPhoneCounts
    var exams: StudySyncToPhoneCounts
    var assignments: StudySyncToPhoneCounts

    init(
        semesters: StudySyncToPhoneCounts = .init(),
        courses: StudySyncToPhoneCounts = .init(),
        exams: StudySyncToPhoneCounts = .init(),
        assignments: StudySyncToPhoneCounts = .init()
    ) {
        self.semesters = semesters
        self.courses = courses
        self.exams = exams
        self.assignments = assignments
    }

    enum CodingKeys: String, CodingKey {
        case semesters, courses, exams, assignments
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        semesters = try container.decodeIfPresent(StudySyncToPhoneCounts.self, forKey: .semesters) ?? .init()
        courses = try container.decodeIfPresent(StudySyncToPhoneCounts.self, forKey: .courses) ?? .init()
        exams = try container.decodeIfPresent(StudySyncToPhoneCounts.self, forKey: .exams) ?? .init()
        assignments = try container.decodeIfPresent(StudySyncToPhoneCounts.self, forKey: .assignments) ?? .init()
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(semesters, forKey: .semesters)
        try container.encode(courses, forKey: .courses)
        try container.encode(exams, forKey: .exams)
        try container.encode(assignments, forKey: .assignments)
    }
}

struct StudySyncHealthResponse: Decodable {
    let ok: Bool
    let app: String?
    let name: String?
    let protocolVersion: Int?
    let version: String?

    enum CodingKeys: String, CodingKey {
        case ok, app, name, version
        case protocolVersion = "protocol"
    }
}

struct StudySyncStatusResponse: Decodable {
    let ok: Bool
    let protocolVersion: Int?
    let data: StudySyncStatusData?
    let error: StudySyncErrorBody?

    enum CodingKeys: String, CodingKey {
        case ok, data, error
        case protocolVersion = "protocol"
    }
}

struct StudySyncStatusData: Decodable {
    let app: String?
    let version: String?
    let totals: StudySyncTotals?
    let lastSync: StudySyncLastSync?
    let serverTime: String?
}

struct StudySyncLastSync: Decodable {
    let at: String?
    let deviceName: String?
    let strategy: String?
    let totals: StudySyncTotals?
    let toPhone: StudySyncToPhone?
}

struct StudySyncSyncResponse: Decodable {
    let ok: Bool
    let protocolVersion: Int?
    let data: StudySyncSyncData?
    let error: StudySyncErrorBody?

    enum CodingKeys: String, CodingKey {
        case ok, data, error
        case protocolVersion = "protocol"
    }
}

struct StudySyncSyncData: Decodable {
    let syncId: String?
    let strategy: String?
    let syncedAt: String?
    let deviceName: String?
    let summary: StudySyncSummary?
    let toPhone: StudySyncToPhone?
    let totals: StudySyncTotals?
    let revision: Int?
    let snapshot: StudySyncSnapshotDTO?
    let tombstones: [StudySyncTombstoneDTO]?
}

struct StudySyncErrorEnvelope: Decodable {
    let ok: Bool?
    let error: StudySyncErrorBody?
}

struct StudySyncErrorBody: Decodable {
    let code: String?
    let message: String?
}

// MARK: - Payload

struct StudySyncPayload: Encodable {
    let protocolVersion: Int
    let app: String
    let deviceName: String
    let strategy: String
    let sentAt: String
    let semesters: [StudySyncSemesterDTO]
    let courses: [StudySyncCourseDTO]
    let exams: [StudySyncExamDTO]
    let assignments: [StudySyncAssignmentDTO]
    let tombstones: [StudySyncTombstoneDTO]

    enum CodingKeys: String, CodingKey {
        case protocolVersion = "protocol"
        case app, deviceName, strategy, sentAt, semesters, courses, exams, assignments, tombstones
    }
}

struct StudySyncSemesterDTO: Codable {
    let id: String
    let name: String
    let startDate: String
    let totalWeeks: Int
    let isCurrent: Bool
    let createdAt: String
    let updatedAt: String
}

struct StudySyncCourseDTO: Codable {
    let id: String
    let name: String
    let teacher: String
    let colorKey: String
    let colorHex: String
    let source: String
    let createdAt: String
    let updatedAt: String
}

struct StudySyncExamDTO: Codable {
    let id: String
    let title: String
    let courseId: String?
    let courseName: String
    let date: String
    let startMinute: Int
    let endMinute: Int
    let location: String
    let notes: String
    let done: Bool
    let openBook: Bool?
    let deliveryMode: String
    let scoreType: String
    let scoreNote: String
    let showOnHome: Bool
    let createdAt: String
    let updatedAt: String
}

struct StudySyncAssignmentDTO: Codable {
    let id: String
    let title: String
    let courseId: String?
    let courseName: String
    let dueDate: String
    let dueMinute: Int
    let dueSecond: Int
    let notes: String
    let done: Bool
    let showOnHome: Bool
    let createdAt: String
    let updatedAt: String
}

struct StudySyncTombstoneDTO: Codable {
    let table: String
    let id: String
    let deletedAt: String
}

struct StudySyncSnapshotDTO: Codable {
    let semesters: [StudySyncSemesterDTO]
    let courses: [StudySyncCourseDTO]
    let exams: [StudySyncExamDTO]
    let assignments: [StudySyncAssignmentDTO]
}

@MainActor
enum StudySyncPayloadBuilder {
    static func make(context: ModelContext) -> StudySyncPayload {
        let semesters = ((try? context.fetch(FetchDescriptor<Semester>())) ?? [])
            .sorted { $0.id < $1.id }
        let courses = ((try? context.fetch(FetchDescriptor<Course>())) ?? [])
            .sorted { $0.id < $1.id }
        let exams = ((try? context.fetch(FetchDescriptor<Exam>())) ?? [])
            .sorted { $0.id < $1.id }
        let assignments = ((try? context.fetch(FetchDescriptor<Assignment>())) ?? [])
            .sorted { $0.id < $1.id }

        let deviceName = sanitizedDeviceName(UIDevice.current.name)

        let allowedTables: Set<String> = ["semesters", "courses", "exams", "assignments"]
        let tombstones = SyncTombstones.all()
            .filter { allowedTables.contains($0.table) }
            .sorted { lhs, rhs in
                if lhs.table != rhs.table { return lhs.table < rhs.table }
                if lhs.id != rhs.id { return lhs.id < rhs.id }
                return lhs.deletedAt < rhs.deletedAt
            }
            .map {
                StudySyncTombstoneDTO(
                    table: $0.table,
                    id: $0.id,
                    deletedAt: StudySyncDates.iso8601($0.deletedAt)
                )
            }

        return StudySyncPayload(
            protocolVersion: StudySyncProtocol.version,
            app: StudySyncProtocol.appName,
            deviceName: deviceName,
            strategy: "merge",
            sentAt: StudySyncDates.iso8601(Date()),
            semesters: semesters.map {
                StudySyncSemesterDTO(
                    id: $0.id,
                    name: $0.name,
                    startDate: StudySyncDates.localDateString($0.startDate),
                    totalWeeks: $0.totalWeeks,
                    isCurrent: $0.isCurrent,
                    createdAt: StudySyncDates.iso8601($0.createdAt),
                    updatedAt: StudySyncDates.iso8601($0.updatedAt)
                )
            },
            courses: courses.map {
                StudySyncCourseDTO(
                    id: $0.id,
                    name: $0.name,
                    teacher: $0.teacher,
                    colorKey: $0.colorKey,
                    colorHex: $0.colorHex,
                    source: $0.source.rawValue,
                    createdAt: StudySyncDates.iso8601($0.createdAt),
                    updatedAt: StudySyncDates.iso8601($0.updatedAt)
                )
            },
            exams: exams.map {
                StudySyncExamDTO(
                    id: $0.id,
                    title: $0.title,
                    courseId: $0.course?.id,
                    courseName: $0.effectiveCourseName,
                    date: StudySyncDates.localDateString($0.date),
                    startMinute: $0.startMinute,
                    endMinute: $0.endMinute,
                    location: $0.location,
                    notes: $0.notes,
                    done: $0.done,
                    openBook: $0.openBook,
                    deliveryMode: $0.deliveryModeRaw,
                    scoreType: $0.scoreTypeRaw,
                    scoreNote: $0.scoreNote,
                    showOnHome: $0.showOnHome,
                    createdAt: StudySyncDates.iso8601($0.createdAt),
                    updatedAt: StudySyncDates.iso8601($0.updatedAt)
                )
            },
            assignments: assignments.map {
                StudySyncAssignmentDTO(
                    id: $0.id,
                    title: $0.title,
                    courseId: $0.course?.id,
                    courseName: $0.effectiveCourseName,
                    dueDate: StudySyncDates.localDateString($0.dueDate),
                    dueMinute: $0.dueMinute,
                    dueSecond: $0.dueSecond,
                    notes: $0.notes,
                    done: $0.done,
                    showOnHome: $0.showOnHome,
                    createdAt: StudySyncDates.iso8601($0.createdAt),
                    updatedAt: StudySyncDates.iso8601($0.updatedAt)
                )
            },
            tombstones: tombstones
        )
    }

    private static func sanitizedDeviceName(_ raw: String) -> String {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let value = trimmed.isEmpty ? "iPhone" : trimmed
        return String(value.prefix(60))
    }
}

// MARK: - Failures

enum StudySyncMessages {
    static let network = "无法连接电脑端，请确认 Lumen Studybuddy 已打开、手机和电脑在同一 Wi-Fi，允许 Lumen 访问本地网络，并检查电脑防火墙是否放行。"
    static let unauthorized = "配对已失效，请在电脑端「学期和课程 → 扫码双端同步」重新展示二维码并重新扫码。"
    static let invalidQR = "二维码格式不正确，请扫描 Lumen Studybuddy「学期和课程 → 扫码双端同步」显示的二维码。"
    static let unsupportedVersion = "二维码协议版本不受支持，请更新手机端或电脑端后重试。"
    static let protocolMismatch = "电脑端协议版本不一致，请更新 Lumen Studybuddy 或手机端后重试。"
    static let healthNotReady = "电脑端未准备好接收同步，请稍后重试。"
    static let payloadTooLarge = "同步数据超过 4 MB 上限，请减少数据后重试。"
    static let invalidResponse = "电脑端返回了无法识别的响应。"
    static let decoding = "电脑端返回的数据无法解析，请确认 Lumen Studybuddy 版本。"
    static let notPaired = "还没有配对电脑端，请先扫码连接。"
    static let oldPairing = "当前配对来自旧版同步协议，请重新扫码连接电脑端。"
}

struct StudySyncFailure: Error {
    enum Kind: Equatable {
        case invalidQRCode
        case unsupportedVersion
        case notPaired
        case network
        case unauthorized
        case server
        case protocolMismatch
        case payloadTooLarge
        case invalidResponse
        case decoding
        case verification
        case cancelled
    }

    let kind: Kind
    let message: String

    init(kind: Kind, message: String) {
        self.kind = kind
        self.message = message
    }
}
