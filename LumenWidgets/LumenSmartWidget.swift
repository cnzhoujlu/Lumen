import WidgetKit
import SwiftUI
import AppIntents

// MARK: - Configurable smart widget

enum SmartWidgetKind: String, AppEnum {
    case auto
    case assignment
    case exam
    case notice
    case mixed

    static var typeDisplayRepresentation = TypeDisplayRepresentation(name: "显示内容")
    static var caseDisplayRepresentations: [SmartWidgetKind: DisplayRepresentation] = [
        .auto: DisplayRepresentation(title: "自动（最近一项）"),
        .assignment: DisplayRepresentation(title: "作业"),
        .exam: DisplayRepresentation(title: "考试"),
        .notice: DisplayRepresentation(title: "通知"),
        .mixed: DisplayRepresentation(title: "混合展示")
    ]
}

struct SmartWidgetIntent: WidgetConfigurationIntent {
    static var title: LocalizedStringResource = "Lumen 智能小组件"
    static var description = IntentDescription("选择显示作业、考试、通知或混合内容。")

    @Parameter(title: "显示内容")
    var kind: SmartWidgetKind?
}

struct SmartWidgetEntry: TimelineEntry {
    let date: Date
    let feed: WidgetFeed
    let kind: SmartWidgetKind
}

struct SmartWidgetProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> SmartWidgetEntry {
        SmartWidgetEntry(
            date: .now,
            feed: WidgetFeed(
                items: [
                    WidgetFeedItem(id: "sample", kind: "assignment", title: "高等数学作业", subtitle: "作业 · 大学数学", target: Date().addingTimeInterval(3600), accent: "blue")
                ]
            ),
            kind: .auto
        )
    }

    func snapshot(for configuration: SmartWidgetIntent, in context: Context) async -> SmartWidgetEntry {
        SmartWidgetEntry(date: .now, feed: WidgetFeedStore.read(), kind: configuration.kind ?? .auto)
    }

    func timeline(for configuration: SmartWidgetIntent, in context: Context) async -> Timeline<SmartWidgetEntry> {
        let entry = SmartWidgetEntry(date: .now, feed: WidgetFeedStore.read(), kind: configuration.kind ?? .auto)
        let next = Calendar.current.date(byAdding: .minute, value: 15, to: .now) ?? .now.addingTimeInterval(900)
        return Timeline(entries: [entry], policy: .after(next))
    }
}

struct LumenSmartWidget: Widget {
    var body: some WidgetConfiguration {
        AppIntentConfiguration(kind: "LumenSmart", intent: SmartWidgetIntent.self, provider: SmartWidgetProvider()) { entry in
            LumenSmartWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Lumen 智能卡")
        .description("作业、考试、通知或混合内容，可在添加时选择。")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct LumenSmartWidgetView: View {
    @Environment(\.widgetFamily) private var family
    let entry: SmartWidgetEntry

    private var items: [WidgetFeedItem] {
        switch entry.kind {
        case .assignment: return entry.feed.items.filter { $0.kind == "assignment" }
        case .exam: return entry.feed.items.filter { $0.kind == "exam" }
        case .notice: return entry.feed.items.filter { $0.kind == "notice" }
        default: return entry.feed.items
        }
    }

    var body: some View {
        switch family {
        case .accessoryCircular:
            accessoryCircular
        case .accessoryRectangular:
            accessoryRectangular
        case .accessoryInline:
            Text(items.first?.title ?? "Lumen")
        case .systemMedium:
            medium
        case .systemLarge:
            large
        default:
            small
        }
    }

    private var small: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("LUMEN")
                .font(.system(size: 9, weight: .bold))
                .foregroundStyle(.secondary)
            if let item = items.first {
                Text(item.title)
                    .font(.system(size: 14, weight: .semibold))
                    .lineLimit(2)
                Text(item.subtitle)
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
                countdown(item.target)
                    .font(.system(size: 21, weight: .bold, design: .rounded))
                    .foregroundStyle(accent(item.accent))
                    .minimumScaleFactor(0.55)
                    .lineLimit(1)
            } else {
                Text("暂无内容").font(.caption).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var medium: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack {
                Text("LUMEN").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
                Spacer()
                Text(kindLabel).font(.system(size: 9)).foregroundStyle(.secondary)
            }
            ForEach(items.prefix(2)) { item in
                HStack(spacing: 6) {
                    Circle().fill(accent(item.accent)).frame(width: 5, height: 5)
                    Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                    Spacer(minLength: 0)
                    countdown(item.target)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent(item.accent))
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var large: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("LUMEN").font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary)
                Spacer()
                Text(kindLabel).font(.system(size: 9)).foregroundStyle(.secondary)
            }
            ForEach(items.prefix(entry.kind == .mixed ? 4 : 5)) { item in
                HStack(alignment: .top, spacing: 7) {
                    RoundedRectangle(cornerRadius: 2).fill(accent(item.accent)).frame(width: 3, height: 28)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(item.title).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                        Text(item.subtitle).font(.system(size: 9)).foregroundStyle(.secondary).lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    countdown(item.target)
                        .font(.system(size: 11, weight: .semibold, design: .rounded))
                        .foregroundStyle(accent(item.accent))
                }
            }
            Spacer(minLength: 0)
        }
    }

    private var accessoryCircular: some View {
        ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
                Image(systemName: "clock")
                    .font(.system(size: 10, weight: .semibold))
                Text("\(items.count)")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
            }
        }
    }

    private var accessoryRectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            if let item = items.first {
                Text(item.title).font(.headline).lineLimit(1)
                HStack(spacing: 4) {
                    Image(systemName: "clock").font(.caption2)
                    countdown(item.target)
                        .font(.system(size: 14, weight: .semibold, design: .rounded))
                }
                Text(item.subtitle).font(.caption2).lineLimit(1)
            } else {
                Text("Lumen").font(.headline)
                Text("暂无内容").font(.caption2)
            }
        }
    }

    @ViewBuilder
    private func countdown(_ target: Date?) -> some View {
        if let target, target > .now {
            Text(timerInterval: Date.now...target, countsDown: true)
        } else {
            Text("已截止")
        }
    }

    private func accent(_ key: String) -> Color {
        switch key {
        case "mint": return .mint
        case "violet": return .purple
        case "amber": return .orange
        case "coral": return .red
        default: return .blue
        }
    }

    private var kindLabel: String {
        switch entry.kind {
        case .assignment: return "作业"
        case .exam: return "考试"
        case .notice: return "通知"
        case .mixed: return "混合"
        case .auto: return "自动"
        }
    }
}
