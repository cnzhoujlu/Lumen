import Combine
import SwiftUI

struct WatchRootView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    @State private var now = Date()

    var body: some View {
        NavigationStack {
            List {
                todayHero
                if let urgent = WatchDailyEngine.mostUrgent(snapshot: session.snapshot, now: now) {
                    urgentCard(urgent)
                }
                moduleLink("今日日程", subtitle: todaySubtitle, symbol: "calendar", tint: WatchPalette.accent(scheme)) {
                    WatchTodayView()
                }
                moduleLink("作业", subtitle: "\(session.snapshot.pendingAssignments.count) 项待完成", symbol: "checkmark.seal", tint: WatchPalette.accent(scheme)) {
                    WatchAssignmentsView()
                }
                moduleLink("考试", subtitle: "\(session.snapshot.pendingExams.count) 项待完成", symbol: "graduationcap", tint: WatchPalette.violet(scheme)) {
                    WatchExamsView()
                }
                moduleLink("课程", subtitle: "\(session.snapshot.courses.count) 门", symbol: "books.vertical", tint: WatchPalette.mint(scheme)) {
                    WatchCoursesView()
                }
                moduleLink("课表", subtitle: session.snapshot.weekLabel, symbol: "calendar.day.timeline.left", tint: WatchPalette.amber(scheme)) {
                    WatchScheduleView()
                }
                moduleLink("同步", subtitle: syncSubtitle, symbol: "arrow.triangle.2.circlepath", tint: WatchPalette.accent(scheme)) {
                    WatchSyncView()
                }
            }
            .navigationTitle("Lumen")
        }
        .tint(WatchPalette.accent(scheme))
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    private func urgentCard(_ item: WatchUrgentItem) -> some View {
        NavigationLink {
            if item.kind == .assignment {
                WatchAssignmentsView()
            } else {
                WatchExamsView()
            }
        } label: {
            VStack(alignment: .leading, spacing: 4) {
                Text(item.kind == .assignment ? "最紧迫 · 作业" : "最紧迫 · 考试")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WatchPalette.accent(item.accentKey, scheme: scheme))
                Text(item.title)
                    .font(.headline)
                    .foregroundStyle(WatchPalette.ink(scheme))
                    .lineLimit(2)
                if !item.detail.isEmpty {
                    Text(item.detail)
                        .font(.caption2)
                        .foregroundStyle(WatchPalette.inkSecondary(scheme))
                        .lineLimit(1)
                }
                Text(WatchDailyEngine.remainingLabel(to: item.target, now: now))
                    .font(.system(.title3, design: .rounded).weight(.bold))
                    .foregroundStyle(WatchPalette.accent(item.accentKey, scheme: scheme))
                    .monospacedDigit()
                Text(WatchDailyEngine.deadlineLabel(item.target, clock24h: session.snapshot.clock24h))
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
                    .monospacedDigit()
            }
            .padding(.vertical, 4)
        }
        .listRowBackground(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(WatchPalette.accent(item.accentKey, scheme: scheme).opacity(0.16))
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(item.kind == .assignment ? "最紧迫作业" : "最紧迫考试") \(item.title)")
    }

    private var todayHero: some View {
        let pair = WatchDailyEngine.currentAndNext(snapshot: session.snapshot, now: .now)
        return VStack(alignment: .leading, spacing: 4) {
            Text(session.snapshot.weekLabel)
                .font(.caption2)
                .foregroundStyle(WatchPalette.inkSecondary(scheme))
            if let current = pair.current {
                Text("正在上课")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WatchPalette.accent(scheme))
                Text(current.title)
                    .font(.headline)
                    .foregroundStyle(WatchPalette.ink(scheme))
                Text(WatchDailyEngine.timeRange(current.startMinute, current.endMinute, clock24h: session.snapshot.clock24h))
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else if let next = pair.next {
                Text("下一节")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(WatchPalette.accent(scheme))
                Text(next.title)
                    .font(.headline)
                    .foregroundStyle(WatchPalette.ink(scheme))
                Text(WatchDailyEngine.timeRange(next.startMinute, next.endMinute, clock24h: session.snapshot.clock24h))
                    .font(.caption2)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else if !session.hasData {
                Text("在 iPhone 上打开 Lumen 以同步日程")
                    .font(.caption)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                Text("今天没有更多安排")
                    .font(.caption)
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            }
        }
        .padding(.vertical, 4)
        .listRowBackground(Color.clear)
    }

    private var todaySubtitle: String {
        let count = WatchDailyEngine.agenda(snapshot: session.snapshot, on: .now).count
        return count == 0 ? "今天没有安排" : "\(count) 项"
    }

    private var syncSubtitle: String {
        if session.isReachable { return "已连接 iPhone" }
        if session.hasData { return "使用上次同步" }
        return "等待 iPhone"
    }

    private func moduleLink<Destination: View>(
        _ title: String,
        subtitle: String,
        symbol: String,
        tint: Color,
        @ViewBuilder destination: () -> Destination
    ) -> some View {
        NavigationLink {
            destination()
        } label: {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(tint)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.headline)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
    }
}
