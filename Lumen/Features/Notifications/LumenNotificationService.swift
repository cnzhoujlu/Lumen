import Foundation
import SwiftData
import UserNotifications

final class LumenNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LumenNotificationDelegate()
    static let categoryID = "lumen.reminder"
    static let snoozeActionID = "lumen.snooze"
    static let snoozeMinutesKey = "lumen.notifications.snoozeMinutes"

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        defer { completionHandler() }
        guard response.actionIdentifier == Self.snoozeActionID else { return }
        let minutes = max(UserDefaults.standard.integer(forKey: Self.snoozeMinutesKey), 5)
        let original = response.notification.request.content
        let content = UNMutableNotificationContent()
        content.title = original.title
        content.body = original.body
        content.sound = original.sound
        content.userInfo = original.userInfo
        content.threadIdentifier = original.threadIdentifier
        content.categoryIdentifier = original.categoryIdentifier
        content.interruptionLevel = original.interruptionLevel
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(minutes * 60), repeats: false)
        let request = UNNotificationRequest(
            identifier: "lumen.snooze.\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        center.add(request)
    }
}

/// Local notification scheduler. All reminders are scheduled on-device; no
/// CloudBase or other server is involved.
@MainActor
final class LumenNotificationService {
    static let shared = LumenNotificationService()

    private let center = UNUserNotificationCenter.current()
    private let prefix = "lumen."

    private init() {
        center.delegate = LumenNotificationDelegate.shared
        registerCategories()
    }

    private func registerCategories() {
        let snooze = UNNotificationAction(
            identifier: LumenNotificationDelegate.snoozeActionID,
            title: "稍后提醒",
            options: []
        )
        let category = UNNotificationCategory(
            identifier: LumenNotificationDelegate.categoryID,
            actions: [snooze],
            intentIdentifiers: [],
            options: []
        )
        center.setNotificationCategories([category])
    }

    func requestAuthorization() async -> Bool {
        do {
            return try await center.requestAuthorization(options: [.alert, .badge, .sound])
        } catch {
            return false
        }
    }

    func refresh(context: ModelContext) async {
        let prefs = (try? context.fetch(FetchDescriptor<AppPreferences>()))?.first
        let center = self.center
        let pendingIDs = await pendingIdentifiers()
        center.removePendingNotificationRequests(withIdentifiers: pendingIDs)

        guard let prefs, prefs.notificationsEnabled else { return }
        let settings = await center.notificationSettings()
        guard settings.authorizationStatus == .authorized || settings.authorizationStatus == .provisional else { return }

        UserDefaults.standard.set(prefs.defaultSnoozeMinutes, forKey: LumenNotificationDelegate.snoozeMinutesKey)

        let now = Date()
        let horizon = now.addingTimeInterval(60 * 24 * 60 * 60)
        var requests: [UNNotificationRequest] = []

        if prefs.assignmentNotificationsEnabled {
            let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
            for assignment in assignments where !assignment.done {
                let offsets = (assignment.reminderOffsets?.isEmpty == false ? assignment.reminderOffsets : nil) ?? prefs.assignmentTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: assignment.dueDateTime) else { continue }
                    let fire = prefs.deferredNotificationDate(date)
                    guard fire > now, fire < horizon else { continue }
                    let content = makeContent(
                        prefs: prefs,
                        kind: "assignment",
                        id: assignment.id,
                        title: "作业提醒",
                        body: [assignment.title, assignment.effectiveCourseName, "\(ReminderText.offsetLabel(offset))后截止"]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "),
                        hiddenBody: "有一项作业即将截止，点击查看详情。",
                        exam: false
                    )
                    requests.append(request(id: "assignment.\(assignment.id).\(offset)", content: content, date: fire))
                }
            }
        }

        if prefs.examNotificationsEnabled {
            let exams = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
            for exam in exams where !exam.done {
                let offsets = (exam.reminderOffsets?.isEmpty == false ? exam.reminderOffsets : nil) ?? prefs.examTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: exam.startDateTime) else { continue }
                    let fire = prefs.deferredNotificationDate(date)
                    guard fire > now, fire < horizon else { continue }
                    let content = makeContent(
                        prefs: prefs,
                        kind: "exam",
                        id: exam.id,
                        title: "考试提醒",
                        body: [exam.title, exam.effectiveCourseName, "\(ReminderText.offsetLabel(offset))后开始"]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "),
                        hiddenBody: "有一场考试即将开始，点击查看详情。",
                        exam: true
                    )
                    requests.append(request(id: "exam.\(exam.id).\(offset)", content: content, date: fire))
                }
            }
        }

        if prefs.scheduleNotificationsEnabled {
            let schedules = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
            for item in schedules {
                let start = Calendar.current.date(
                    bySettingHour: item.startMinute / 60,
                    minute: item.startMinute % 60,
                    second: 0,
                    of: item.date
                ) ?? item.date
                let offsets = (item.reminderOffsets?.isEmpty == false ? item.reminderOffsets : nil) ?? prefs.scheduleTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: start) else { continue }
                    let fire = prefs.deferredNotificationDate(date)
                    guard fire > now, fire < horizon else { continue }
                    let content = makeContent(
                        prefs: prefs,
                        kind: "schedule",
                        id: item.id,
                        title: "日程提醒",
                        body: [item.title, item.location, "\(ReminderText.offsetLabel(offset))后开始"]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "),
                        hiddenBody: "有一节日程即将开始，点击查看详情。",
                        exam: false
                    )
                    requests.append(request(id: "schedule.\(item.id).\(offset)", content: content, date: fire))
                }
            }
        }

        if prefs.noticeNotificationsEnabled {
            let notices = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
            for notice in notices where !notice.read {
                guard let deadline = notice.deadlineDateTime else { continue }
                let offsets = (notice.reminderOffsets?.isEmpty == false ? notice.reminderOffsets : nil) ?? prefs.noticeTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: deadline) else { continue }
                    let fire = prefs.deferredNotificationDate(date)
                    guard fire > now, fire < horizon else { continue }
                    let content = makeContent(
                        prefs: prefs,
                        kind: "notice",
                        id: notice.id,
                        title: "提醒截止",
                        body: [notice.title, "\(ReminderText.offsetLabel(offset))后截止"]
                            .filter { !$0.isEmpty }
                            .joined(separator: " · "),
                        hiddenBody: "有一条提醒即将截止，点击查看详情。",
                        exam: false
                    )
                    requests.append(request(id: "notice.\(notice.id).\(offset)", content: content, date: fire))
                }
            }
        }

        for request in requests.prefix(60) {
            try? await center.add(request)
        }
    }

    func sendTest(kind: Int, after seconds: TimeInterval) async -> Bool {
        let granted = await requestAuthorization()
        guard granted else { return false }
        let content = UNMutableNotificationContent()
        content.sound = .default
        switch kind {
        case 1:
            content.title = "作业提醒（测试）"
            content.body = "高等数学作业 · 1 小时后截止"
        case 2:
            content.title = "考试提醒（测试）"
            content.body = "线性代数 · 30 分钟后开始 · 教学楼 A203"
        default:
            content.title = "Lumen 通知测试"
            content.body = "如果你看到这条通知，本地通知链路正常。"
        }
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, seconds), repeats: false)
        let request = UNNotificationRequest(identifier: "\(prefix)test.\(UUID().uuidString)", content: content, trigger: trigger)
        do {
            try await center.add(request)
            return true
        } catch {
            return false
        }
    }

    private func makeContent(
        prefs: AppPreferences,
        kind: String,
        id: String,
        title: String,
        body: String,
        hiddenBody: String,
        exam: Bool
    ) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        if prefs.hideCourseOnLockScreen {
            content.title = "Lumen 学习提醒"
            content.body = hiddenBody
        } else {
            content.title = title
            content.body = body
        }
        content.sound = .default
        content.userInfo = ["kind": kind, "id": id]
        content.categoryIdentifier = LumenNotificationDelegate.categoryID
        if prefs.groupNotifications {
            content.threadIdentifier = "lumen.\(kind)"
        }
        if exam && prefs.examFullScreen {
            content.interruptionLevel = .timeSensitive
        }
        return content
    }

    private func request(id: String, content: UNMutableNotificationContent, date: Date) -> UNNotificationRequest {
        let components = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
        return UNNotificationRequest(identifier: prefix + id, content: content, trigger: trigger)
    }

    private func pendingIdentifiers() async -> [String] {
        await withCheckedContinuation { continuation in
            center.getPendingNotificationRequests { requests in
                continuation.resume(returning: requests.map(\.identifier).filter { $0.hasPrefix(self.prefix) })
            }
        }
    }
}
