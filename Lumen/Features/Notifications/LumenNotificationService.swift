import Foundation
import SwiftData
import UserNotifications

final class LumenNotificationDelegate: NSObject, UNUserNotificationCenterDelegate {
    static let shared = LumenNotificationDelegate()

    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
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

        let now = Date()
        let horizon = now.addingTimeInterval(60 * 24 * 60 * 60)
        var requests: [UNNotificationRequest] = []

        if prefs.assignmentNotificationsEnabled {
            let assignments = (try? context.fetch(FetchDescriptor<Assignment>())) ?? []
            for assignment in assignments where !assignment.done {
                let offsets = (assignment.reminderOffsets?.isEmpty == false ? assignment.reminderOffsets : nil) ?? prefs.assignmentTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: assignment.dueDateTime),
                          date > now, date < horizon else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "作业提醒"
                    content.body = [assignment.title, assignment.effectiveCourseName, "\(ReminderText.offsetLabel(offset))后截止"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    content.sound = .default
                    content.userInfo = ["kind": "assignment", "id": assignment.id]
                    requests.append(request(id: "assignment.\(assignment.id).\(offset)", content: content, date: date))
                }
            }
        }

        if prefs.examNotificationsEnabled {
            let exams = (try? context.fetch(FetchDescriptor<Exam>())) ?? []
            for exam in exams where !exam.done {
                let offsets = (exam.reminderOffsets?.isEmpty == false ? exam.reminderOffsets : nil) ?? prefs.examTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: exam.startDateTime),
                          date > now, date < horizon else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "考试提醒"
                    content.body = [exam.title, exam.effectiveCourseName, "\(ReminderText.offsetLabel(offset))后开始"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    content.sound = .default
                    content.userInfo = ["kind": "exam", "id": exam.id]
                    requests.append(request(id: "exam.\(exam.id).\(offset)", content: content, date: date))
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
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: start),
                          date > now, date < horizon else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "日程提醒"
                    content.body = [item.title, item.location, "\(ReminderText.offsetLabel(offset))后开始"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    content.sound = .default
                    content.userInfo = ["kind": "schedule", "id": item.id]
                    requests.append(request(id: "schedule.\(item.id).\(offset)", content: content, date: date))
                }
            }
        }

        if prefs.noticeNotificationsEnabled {
            let notices = (try? context.fetch(FetchDescriptor<Notice>())) ?? []
            for notice in notices where !notice.read {
                guard let deadline = notice.deadlineDateTime else { continue }
                let offsets = (notice.reminderOffsets?.isEmpty == false ? notice.reminderOffsets : nil) ?? prefs.noticeTemplateMinutes
                for offset in offsets {
                    guard let date = Calendar.current.date(byAdding: .minute, value: -offset, to: deadline),
                          date > now, date < horizon else { continue }
                    let content = UNMutableNotificationContent()
                    content.title = "提醒截止"
                    content.body = [notice.title, "\(ReminderText.offsetLabel(offset))后截止"]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    content.sound = .default
                    content.userInfo = ["kind": "notice", "id": notice.id]
                    requests.append(request(id: "notice.\(notice.id).\(offset)", content: content, date: date))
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
