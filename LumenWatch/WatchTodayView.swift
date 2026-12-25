import SwiftUI

struct WatchTodayView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme

    private var items: [WatchAgendaItem] {
        WatchDailyEngine.agenda(snapshot: session.snapshot, on: .now)
    }

    private var dueToday: [WatchAssignment] {
        session.snapshot.pendingAssignments.filter { Calendar.current.isDateInToday($0.dueDate) }
    }

    var body: some View {
        List {
            if items.isEmpty && dueToday.isEmpty {
                Text(session.hasData ? "今天没有安排" : "还没有同步到日程")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            }

            ForEach(items) { item in
                WatchAgendaRow(item: item, clock24h: session.snapshot.clock24h)
            }

            if !dueToday.isEmpty {
                Section("今日截止") {
                    ForEach(dueToday) { assignment in
                        WatchAssignmentRow(assignment: assignment, clock24h: session.snapshot.clock24h)
                    }
                }
            }
        }
        .navigationTitle("今日日程")
    }
}

struct WatchAgendaRow: View {
    @Environment(\.colorScheme) private var scheme
    let item: WatchAgendaItem
    let clock24h: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(WatchPalette.accent(item.accentKey, scheme: scheme))
                .frame(width: 3, height: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(WatchPalette.ink(scheme))
                    .lineLimit(2)
                Text("\(item.kind) · \(WatchDailyEngine.timeRange(item.startMinute, item.endMinute, clock24h: clock24h))")
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
                if !item.detail.isEmpty, item.detail != item.kind {
                    Text(item.detail)
                        .font(.caption2)
                        .foregroundStyle(WatchPalette.inkTertiary(scheme))
                        .lineLimit(2)
                }
            }
        }
        .padding(.vertical, 2)
    }
}
