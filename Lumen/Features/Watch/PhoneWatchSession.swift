import Foundation
import SwiftData
import WatchConnectivity
import WidgetKit

/// iPhone side of Watch sync. SwiftData remains the source of truth; this
/// publishes a daily snapshot and applies completion toggles from the Watch.
@MainActor
final class PhoneWatchSession: NSObject, ObservableObject {
    static let shared = PhoneWatchSession()

    @Published private(set) var activationState: WCSessionActivationState = .notActivated
    @Published private(set) var isPaired = false
    @Published private(set) var isWatchAppInstalled = false
    @Published private(set) var isReachable = false
    @Published private(set) var lastSyncAt: Date?
    @Published private(set) var lastError: String?
    @Published private(set) var lastSnapshot: WatchDailySnapshot?

    private var container: ModelContainer?
    private var saveObserver: NSObjectProtocol?
    private var started = false

    func start(container: ModelContainer) {
        self.container = container
        guard !started else {
            publishSnapshot()
            return
        }
        started = true
        lastSyncAt = WatchSnapshotStore.lastSyncDate()
        lastSnapshot = WatchSnapshotStore.read()

        saveObserver = NotificationCenter.default.addObserver(
            forName: ModelContext.didSave,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                self?.publishSnapshot()
            }
        }

        guard WCSession.isSupported() else {
            lastError = "这台设备不支持 Apple Watch 同步"
            return
        }
        let session = WCSession.default
        session.delegate = self
        session.activate()
        refreshSessionFlags(session)
        publishSnapshot()
    }

    func syncNow() {
        publishSnapshot(forceMessage: true)
    }

    func publishSnapshot(forceMessage: Bool = false) {
        guard let container else { return }
        let snapshot = Self.makeSnapshot(container: container)
        lastSnapshot = snapshot
        WatchSnapshotStore.write(snapshot)
        lastSyncAt = snapshot.generatedAt
        lastError = nil

        guard WCSession.isSupported() else { return }
        let session = WCSession.default
        refreshSessionFlags(session)
        guard session.activationState == .activated else { return }
        #if os(iOS)
        guard session.isPaired else {
            lastError = nil
            return
        }
        #endif

        do {
            let data = try JSONEncoder().encode(snapshot)
            try session.updateApplicationContext([WatchSyncKeys.snapshot: data])
            if forceMessage, session.isReachable {
                session.sendMessage([WatchSyncKeys.snapshot: data], replyHandler: nil) { [weak self] error in
                    Task { @MainActor in
                        self?.lastError = Self.friendlyError(error)
                    }
                }
            }
        } catch {
            lastError = Self.friendlyError(error)
        }
    }

    private func refreshSessionFlags(_ session: WCSession) {
        activationState = session.activationState
        isReachable = session.isReachable
        #if os(iOS)
        isPaired = session.isPaired
        isWatchAppInstalled = session.isWatchAppInstalled
        #endif
    }

    private func apply(_ mutation: WatchMutation) {
        guard let container else { return }
        let context = ModelContext(container)
        switch mutation {
        case let .setAssignmentDone(id, done, updatedAt):
            let targetID = id
            let descriptor = FetchDescriptor<Assignment>(predicate: #Predicate { $0.id == targetID })
            if let assignment = try? context.fetch(descriptor).first {
                assignment.done = done
                assignment.updatedAt = updatedAt
            }
        case let .setExamDone(id, done, updatedAt):
            let targetID = id
            let descriptor = FetchDescriptor<Exam>(predicate: #Predicate { $0.id == targetID })
            if let exam = try? context.fetch(descriptor).first {
                exam.done = done
                exam.updatedAt = updatedAt
            }
        }
        try? context.save()
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
        WidgetCenter.shared.reloadAllTimelines()
        publishSnapshot()
    }

    private static func friendlyError(_ error: Error) -> String {
        let text = error.localizedDescription
        if text.localizedCaseInsensitiveContains("not paired") {
            return "尚未配对 Apple Watch"
        }
        if text.localizedCaseInsensitiveContains("not installed") {
            return "手表上还没有安装 Lumen"
        }
        return text
    }

    static func makeSnapshot(container: ModelContainer) -> WatchDailySnapshot {
        let context = ModelContext(container)
        let semesters = (try? context.fetch(FetchDescriptor<Semester>())) ?? []
        let periods = ((try? context.fetch(FetchDescriptor<PeriodSlot>())) ?? []).sorted { $0.index < $1.index }
        let courses = ((try? context.fetch(FetchDescriptor<Course>())) ?? []).sorted { $0.name < $1.name }
        let schedules = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
        let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
        let exams = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
        let notices = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
        let prefs = (try? context.fetch(FetchDescriptor<AppPreferences>()))?.first
        let semester = semesters.active
        let now = Date()
        let weekLabel: String
        if let week = semester?.week(of: now) {
            weekLabel = "第 \(week) 周"
        } else {
            weekLabel = "学期未设置"
        }

        return WatchDailySnapshot(
            generatedAt: now,
            clock24h: prefs?.clock24h ?? true,
            languageCode: prefs?.languageCode ?? "zh-Hans",
            weekLabel: weekLabel,
            semesterName: semester?.name ?? "",
            semesterStart: semester?.startDate,
            semesterWeeks: semester?.totalWeeks ?? 18,
            periods: periods.map { WatchPeriod(index: $0.index, startMinute: $0.startMinute, endMinute: $0.endMinute) },
            courses: courses.map { course in
                WatchCourse(
                    id: course.id,
                    name: course.name,
                    teacher: course.teacher,
                    colorKey: course.colorKey,
                    slots: course.orderedSlots.map { slot in
                        WatchCourseSlot(
                            id: slot.id,
                            weekdays: slot.weekdays,
                            startPeriod: slot.startPeriod,
                            endPeriod: slot.endPeriod,
                            startWeek: slot.startWeek,
                            endWeek: slot.endWeek,
                            parity: slot.parityRaw,
                            room: slot.room,
                            teacher: slot.teacher
                        )
                    }
                )
            },
            schedules: schedules.map { item in
                WatchSchedule(
                    id: item.id,
                    title: item.title,
                    date: item.date,
                    startMinute: item.startMinute,
                    endMinute: item.endMinute,
                    location: item.location,
                    notes: item.notes,
                    category: item.category.label,
                    accentKey: item.category.accentKey
                )
            },
            assignments: assignments.map { assignment in
                WatchAssignment(
                    id: assignment.id,
                    title: assignment.title,
                    courseName: assignment.effectiveCourseName,
                    dueDate: assignment.dueDate,
                    dueMinute: assignment.dueMinute,
                    dueSecond: assignment.dueSecond,
                    notes: assignment.notes,
                    done: assignment.done,
                    updatedAt: assignment.updatedAt,
                    showOnHome: assignment.showOnHome
                )
            },
            exams: exams.map { exam in
                WatchExam(
                    id: exam.id,
                    title: exam.title,
                    courseName: exam.effectiveCourseName,
                    date: exam.date,
                    startMinute: exam.startMinute,
                    endMinute: exam.endMinute,
                    location: exam.location,
                    notes: exam.notes,
                    done: exam.done,
                    updatedAt: exam.updatedAt,
                    showOnHome: exam.showOnHome
                )
            },
            notices: notices.map { notice in
                WatchNotice(
                    id: notice.id,
                    title: notice.title,
                    deadlineDate: notice.deadlineDate,
                    deadlineMinute: notice.deadlineMinute,
                    urgencyLevel: notice.urgencyLevel,
                    showOnHome: notice.showOnHome
                )
            }
        )
    }
}

extension PhoneWatchSession: WCSessionDelegate {
    nonisolated func session(_ session: WCSession, activationDidCompleteWith activationState: WCSessionActivationState, error: Error?) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
            if let error {
                self.lastError = Self.friendlyError(error)
            }
            self.publishSnapshot()
        }
    }

    nonisolated func sessionDidBecomeInactive(_ session: WCSession) {}

    nonisolated func sessionDidDeactivate(_ session: WCSession) {
        session.activate()
    }

    nonisolated func sessionReachabilityDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
            if session.isReachable {
                self.publishSnapshot(forceMessage: true)
            }
        }
    }

    nonisolated func sessionWatchStateDidChange(_ session: WCSession) {
        Task { @MainActor in
            self.refreshSessionFlags(session)
            self.publishSnapshot()
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any]) {
        handleIncoming(message)
    }

    nonisolated func session(_ session: WCSession, didReceiveMessage message: [String: Any], replyHandler: @escaping ([String: Any]) -> Void) {
        handleIncoming(message)
        Task { @MainActor in
            if let snapshot = self.lastSnapshot, let data = try? JSONEncoder().encode(snapshot) {
                replyHandler([WatchSyncKeys.snapshot: data])
            } else {
                replyHandler([:])
            }
        }
    }

    nonisolated func session(_ session: WCSession, didReceiveUserInfo userInfo: [String: Any] = [:]) {
        handleIncoming(userInfo)
    }

    nonisolated private func handleIncoming(_ payload: [String: Any]) {
        if payload[WatchSyncKeys.request] as? String == WatchSyncKeys.requestSnapshot {
            Task { @MainActor in
                self.publishSnapshot(forceMessage: true)
            }
        }
        if let data = payload[WatchSyncKeys.mutation] as? Data,
           let mutation = try? JSONDecoder().decode(WatchMutation.self, from: data) {
            Task { @MainActor in
                self.apply(mutation)
            }
        }
    }
}
