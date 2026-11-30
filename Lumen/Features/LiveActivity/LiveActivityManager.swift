import Foundation
import ActivityKit
import SwiftUI
import SwiftData

// MARK: - Live Activity
//
// Starts a lock-screen + Dynamic Island countdown for the next deadline. The UI
// lives in the widget extension; the app only owns the attributes and lifecycle.

@MainActor
final class LiveActivityManager {
    static let shared = LiveActivityManager()

    private var activity: Activity<CountdownAttributes>?

    var isRunning: Bool {
        activity != nil || !Activity<CountdownAttributes>.activities.isEmpty
    }

    func start(title: String, subtitle: String, target: Date, kind: String = "deadline") {
        guard target > .now else { return }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        stop()

        let attributes = CountdownAttributes(kind: kind)
        let state = CountdownAttributes.ContentState(title: title, subtitle: subtitle, target: target)
        let content = ActivityContent(state: state, staleDate: target)

        do {
            activity = try Activity.request(attributes: attributes, content: content, pushType: nil)
            WidgetSnapshotStore.write(
                CountdownSnapshot(
                    title: title,
                    subtitle: subtitle,
                    target: target,
                    accent: kind == "exam" ? "violet" : "blue"
                )
            )
        } catch {
            activity = nil
        }
    }

    func stop() {
        let running = activity ?? Activity<CountdownAttributes>.activities.first
        activity = nil
        Task {
            await running?.end(nil, dismissalPolicy: .immediate)
        }
    }
}

// MARK: - Settings section

struct LiveActivitySettingsSection: View {
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]

    @State private var running = false

    private var nextDeadline: (title: String, subtitle: String, target: Date, kind: String)? {
        let assignment = assignments
            .filter { !$0.done && $0.dueDateTime > .now }
            .min { $0.dueDateTime < $1.dueDateTime }
        let exam = exams
            .filter { !$0.done && $0.startDateTime > .now }
            .min { $0.startDateTime < $1.startDateTime }

        switch (assignment, exam) {
        case let (assignment?, exam?):
            if assignment.dueDateTime <= exam.startDateTime {
                return (assignment.title, "作业 · \(assignment.effectiveCourseName)", assignment.dueDateTime, "assignment")
            }
            return (exam.title, "考试 · \(exam.effectiveCourseName)", exam.startDateTime, "exam")
        case let (assignment?, nil):
            return (assignment.title, "作业 · \(assignment.effectiveCourseName)", assignment.dueDateTime, "assignment")
        case let (nil, exam?):
            return (exam.title, "考试 · \(exam.effectiveCourseName)", exam.startDateTime, "exam")
        default:
            return nil
        }
    }

    var body: some View {
        Section {
            Button {
                toggle()
            } label: {
                Label(
                    running ? "停止锁屏倒计时" : "在锁屏 / 灵动岛显示倒计时",
                    systemImage: "bolt.badge.clock"
                )
            }
            .disabled(!running && nextDeadline == nil)
            .accessibilityIdentifier("liveactivity.toggle")

            if let nextDeadline {
                Text("将显示：\(nextDeadline.title) · \(nextDeadline.target.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        } header: {
            Text("锁屏与灵动岛")
        } footer: {
            Text("倒计时会同时出现在锁屏实时活动和灵动岛；结束后自动消失。")
        }
        .onAppear {
            running = LiveActivityManager.shared.isRunning
        }
    }

    private func toggle() {
        if running {
            LiveActivityManager.shared.stop()
            running = false
            return
        }
        guard let nextDeadline else { return }
        LiveActivityManager.shared.start(
            title: nextDeadline.title,
            subtitle: nextDeadline.subtitle,
            target: nextDeadline.target,
            kind: nextDeadline.kind
        )
        running = LiveActivityManager.shared.isRunning
    }
}
