import SwiftUI

struct WatchAssignmentsView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    @State private var showDone = false

    private var items: [WatchAssignment] {
        if showDone {
            return session.snapshot.assignments.sorted { $0.dueDateTime < $1.dueDateTime }
        }
        return session.snapshot.pendingAssignments
    }

    var body: some View {
        List {
            Toggle("显示已完成", isOn: $showDone)
                .font(.caption)

            if items.isEmpty {
                Text(session.hasData ? "没有待完成的作业" : "还没有同步到作业")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                ForEach(items) { assignment in
                    WatchAssignmentRow(assignment: assignment, clock24h: session.snapshot.clock24h)
                }
            }
        }
        .navigationTitle("作业")
    }
}

struct WatchAssignmentRow: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    let assignment: WatchAssignment
    let clock24h: Bool

    private var overdue: Bool { assignment.dueDateTime < .now && !assignment.done }

    var body: some View {
        Button {
            session.setAssignmentDone(id: assignment.id, done: !assignment.done)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Image(systemName: assignment.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(assignment.done ? WatchPalette.mint(scheme) : WatchPalette.inkTertiary(scheme))
                VStack(alignment: .leading, spacing: 2) {
                    Text(assignment.title)
                        .font(.headline)
                        .foregroundStyle(assignment.done ? WatchPalette.inkTertiary(scheme) : WatchPalette.ink(scheme))
                        .strikethrough(assignment.done)
                        .lineLimit(2)
                    if !assignment.courseName.isEmpty {
                        Text(assignment.courseName)
                            .font(.caption2)
                            .foregroundStyle(WatchPalette.inkSecondary(scheme))
                    }
                    Text(dueText)
                        .font(.caption2)
                        .foregroundStyle(overdue ? WatchPalette.coral(scheme) : WatchPalette.inkSecondary(scheme))
                }
            }
        }
        .buttonStyle(.plain)
        .accessibilityLabel(assignment.done ? "标记为未完成" : "标记为已完成")
    }

    private var dueText: String {
        let day: String
        if Calendar.current.isDateInToday(assignment.dueDate) { day = "今天" }
        else if Calendar.current.isDateInTomorrow(assignment.dueDate) { day = "明天" }
        else { day = WatchDailyEngine.shortDate(assignment.dueDate) }
        return "\(day) \(WatchDailyEngine.timeLabel(assignment.dueMinute, clock24h: clock24h))"
    }
}
