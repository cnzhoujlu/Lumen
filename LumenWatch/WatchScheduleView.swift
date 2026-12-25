import SwiftUI

struct WatchScheduleView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    @State private var dayOffset = 0

    private var date: Date {
        Calendar.current.date(byAdding: .day, value: dayOffset, to: Calendar.current.startOfDay(for: .now)) ?? .now
    }

    private var items: [WatchAgendaItem] {
        WatchDailyEngine.agenda(snapshot: session.snapshot, on: date)
    }

    var body: some View {
        List {
            HStack {
                Button {
                    dayOffset -= 1
                } label: {
                    Image(systemName: "chevron.left")
                }
                .buttonStyle(.plain)

                Spacer()
                VStack(spacing: 1) {
                    Text(dayOffset == 0 ? "今天" : WatchDailyEngine.weekdayLabel(date))
                        .font(.headline)
                    Text(WatchDailyEngine.shortDate(date))
                        .font(.caption2)
                        .foregroundStyle(WatchPalette.inkSecondary(scheme))
                }
                Spacer()

                Button {
                    dayOffset += 1
                } label: {
                    Image(systemName: "chevron.right")
                }
                .buttonStyle(.plain)
            }
            .listRowBackground(Color.clear)

            if items.isEmpty {
                Text("这一天没有课或日程")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                ForEach(items) { item in
                    WatchAgendaRow(item: item, clock24h: session.snapshot.clock24h)
                }
            }
        }
        .navigationTitle("课表")
    }
}
