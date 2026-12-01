import WidgetKit
import SwiftUI

// MARK: - Timeline

struct CountdownEntry: TimelineEntry {
    let date: Date
    let snapshot: CountdownSnapshot?
}

struct CountdownProvider: TimelineProvider {
    private var sample: CountdownSnapshot {
        CountdownSnapshot(
            title: "高等数学 · 期中考试",
            subtitle: "教三 201 · 09:00",
            target: Date().addingTimeInterval(3 * 3_600),
            accent: "blue"
        )
    }

    func placeholder(in context: Context) -> CountdownEntry {
        CountdownEntry(date: .now, snapshot: sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (CountdownEntry) -> Void) {
        completion(CountdownEntry(date: .now, snapshot: WidgetSnapshotStore.read() ?? sample))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<CountdownEntry>) -> Void) {
        let entry = CountdownEntry(date: .now, snapshot: WidgetSnapshotStore.read())
        let refresh = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }
}

// MARK: - Widget

struct CountdownWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LumenCountdown", provider: CountdownProvider()) { entry in
            CountdownWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Lumen 倒计时")
        .description("下一项作业、考试或通知的倒计时，主屏幕和锁屏都能看。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct CountdownWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountdownEntry

    private var title: String { entry.snapshot?.title ?? "还没有待办" }
    private var subtitle: String {
        entry.snapshot?.subtitle ?? "在 Lumen 中添加作业或考试"
    }
    private var target: Date? { entry.snapshot?.target }
    private var accent: Color { widgetAccent(entry.snapshot?.accent ?? "blue") }

    var body: some View {
        switch family {
        case .accessoryCircular: circular
        case .accessoryRectangular: rectangular
        case .accessoryInline: inline
        case .systemMedium: medium
        case .systemLarge: large
        default: small
        }
    }

    private var countdown: some View {
        Group {
            if let target, target > .now {
                Text(timerInterval: Date.now...target, countsDown: true)
            } else {
                Text(target == nil ? "—" : "已截止")
            }
        }
        .monospacedDigit()
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("LUMEN")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(accent)
                .widgetAccentable()
            Text(title)
                .font(.system(size: 13, weight: .semibold))
                .lineLimit(2)
            Spacer(minLength: 0)
            Text("剩余")
                .font(.system(size: 9))
                .foregroundStyle(.secondary)
            countdown
                .font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .widgetAccentable()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text("下一项")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(title)
                    .font(.headline)
                    .lineLimit(2)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text("剩余")
                    .font(.system(size: 9))
                    .foregroundStyle(.secondary)
                countdown
                    .font(.system(size: 24, weight: .bold, design: .rounded))
                    .foregroundStyle(accent)
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
                    .widgetAccentable()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var circular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "hourglass")
                    .font(.system(size: 10, weight: .semibold))
                countdown
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
            }
        }
    }

    private var rectangular: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.headline)
                .lineLimit(1)
            HStack(spacing: 4) {
                Image(systemName: "clock")
                    .font(.caption2)
                countdown
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            .foregroundStyle(accent)
            Text(subtitle)
                .font(.caption2)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LUMEN · 下一项")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(accent)
                    .widgetAccentable()
                Spacer()
                Image(systemName: "hourglass")
                    .foregroundStyle(accent)
            }
            Text(title)
                .font(.title2.weight(.bold))
                .lineLimit(2)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            Text("剩余")
                .font(.caption2)
                .foregroundStyle(.secondary)
            countdown
                .font(.system(size: 44, weight: .bold, design: .rounded))
                .foregroundStyle(accent)
                .minimumScaleFactor(0.5)
                .lineLimit(1)
                .widgetAccentable()
            Text("在 Lumen 中查看完整日程")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var inline: some View {
        countdown
    }
}

// MARK: - Agenda widget (second shape, including Lock Screen)

struct LumenAgendaWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LumenAgenda", provider: CountdownProvider()) { entry in
            LumenAgendaWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Lumen 日程卡")
        .description("另一种下一项卡片样式，支持主屏幕与锁屏矩形。")
        .supportedFamilies([.systemSmall, .systemMedium, .accessoryRectangular])
    }
}

struct LumenAgendaWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: CountdownEntry

    private var accent: Color { widgetAccent(entry.snapshot?.accent ?? "blue") }
    private var title: String { entry.snapshot?.title ?? "暂无待办" }
    private var subtitle: String { entry.snapshot?.subtitle ?? "在 Lumen 中添加作业或考试" }
    private var target: Date? { entry.snapshot?.target }

    var body: some View {
        if family == .accessoryRectangular {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).lineLimit(1)
                if let target, target > .now {
                    Text(timerInterval: Date.now...target, countsDown: true)
                        .font(.system(size: 16, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(accent)
                } else {
                    Text("已截止").font(.caption).foregroundStyle(accent)
                }
                Text(subtitle).font(.caption2).lineLimit(1)
            }
        } else {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 4)
                    .fill(accent)
                    .frame(width: 4)
                VStack(alignment: .leading, spacing: 3) {
                    Text("NEXT")
                        .font(.system(size: 9, weight: .bold))
                        .foregroundStyle(accent)
                    Text(title)
                        .font(.headline)
                        .lineLimit(family == .systemMedium ? 2 : 3)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    if let target, target > .now {
                        Text(timerInterval: Date.now...target, countsDown: true)
                            .font(.system(size: 18, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(accent)
                            .minimumScaleFactor(0.6)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }
}

private func widgetAccent(_ key: String) -> Color {
    switch key {
    case "mint": return .mint
    case "violet": return .purple
    case "amber": return .orange
    case "coral": return .red
    default: return .blue
    }
}
