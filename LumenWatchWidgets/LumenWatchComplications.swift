import SwiftUI
import WidgetKit

struct LumenWatchEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchDailySnapshot
}

struct LumenWatchProvider: TimelineProvider {
    func placeholder(in context: Context) -> LumenWatchEntry {
        LumenWatchEntry(date: .now, snapshot: WatchPreviewSeed.snapshot())
    }

    func getSnapshot(in context: Context, completion: @escaping (LumenWatchEntry) -> Void) {
        completion(LumenWatchEntry(date: .now, snapshot: currentSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<LumenWatchEntry>) -> Void) {
        let now = Date()
        let entry = LumenWatchEntry(date: now, snapshot: currentSnapshot())
        let refresh = Calendar.current.date(byAdding: .minute, value: 15, to: now) ?? now.addingTimeInterval(900)
        completion(Timeline(entries: [entry], policy: .after(refresh)))
    }

    private func currentSnapshot() -> WatchDailySnapshot {
        WatchSnapshotStore.read() ?? .empty
    }
}

private enum LumenWatchComplicationText {
    static func nextItem(snapshot: WatchDailySnapshot, now: Date) -> (title: String, time: String, detail: String)? {
        let calendar = Calendar.current
        let minute = calendar.component(.hour, from: now) * 60 + calendar.component(.minute, from: now)
        let today = WatchDailyEngine.agenda(snapshot: snapshot, on: now)
        if let current = today.first(where: { minute >= $0.startMinute && minute < $0.endMinute }) {
            return (
                current.title,
                WatchDailyEngine.timeLabel(current.endMinute, clock24h: snapshot.clock24h),
                "进行中"
            )
        }
        if let next = today.first(where: { $0.startMinute > minute }) {
            return (
                next.title,
                WatchDailyEngine.timeLabel(next.startMinute, clock24h: snapshot.clock24h),
                next.kind
            )
        }
        for offset in 1...7 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: now) else { continue }
            guard let item = WatchDailyEngine.agenda(snapshot: snapshot, on: day).first else { continue }
            let dayLabel = offset == 1 ? "明天" : WatchDailyEngine.weekdayLabel(day)
            return (
                item.title,
                WatchDailyEngine.timeLabel(item.startMinute, clock24h: snapshot.clock24h),
                dayLabel
            )
        }
        return nil
    }

    static func nextAssignment(snapshot: WatchDailySnapshot) -> WatchAssignment? {
        snapshot.pendingAssignments.first
    }

    static func nextExam(snapshot: WatchDailySnapshot, now: Date) -> WatchExam? {
        snapshot.pendingExams.first { $0.startDateTime >= now }
    }
}

struct LumenNextClassComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LumenWatchNextClass", provider: LumenWatchProvider()) { entry in
            LumenNextClassView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("下节课")
        .description("显示正在上的课，或接下来的课程、日程。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct LumenHomeworkComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LumenWatchHomework", provider: LumenWatchProvider()) { entry in
            LumenHomeworkView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("作业")
        .description("显示待完成作业数量和最近一项。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

struct LumenExamComplication: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "LumenWatchExam", provider: LumenWatchProvider()) { entry in
            LumenExamView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("考试")
        .description("显示最近一场未完成考试。")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}

private struct LumenNextClassView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LumenWatchEntry

    var body: some View {
        let item = LumenWatchComplicationText.nextItem(snapshot: entry.snapshot, now: entry.date)
        switch family {
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: "calendar")
                    .font(.caption2)
                Text(item?.time ?? "--")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .minimumScaleFactor(0.6)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text(item?.detail ?? "日程")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(item?.title ?? "近期没有课")
                    .font(.headline)
                    .lineLimit(1)
                Text(item?.time ?? entry.snapshot.weekLabel)
                    .font(.caption2.monospacedDigit())
            }
        case .accessoryInline:
            Text(item.map { "\($0.time) \($0.title)" } ?? "近期没有课")
        case .accessoryCorner:
            Text(item?.time ?? "--")
                .font(.caption.weight(.semibold).monospacedDigit())
                .widgetLabel(item?.title ?? "下节课")
        default:
            Text(item?.title ?? "Lumen")
        }
    }
}

private struct LumenHomeworkView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LumenWatchEntry

    var body: some View {
        let pending = entry.snapshot.pendingAssignments
        let next = LumenWatchComplicationText.nextAssignment(snapshot: entry.snapshot)
        switch family {
        case .accessoryCircular:
            VStack(spacing: 1) {
                Text("\(pending.count)")
                    .font(.title3.weight(.bold).monospacedDigit())
                Text("作业")
                    .font(.caption2)
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("作业 · \(pending.count) 项")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(next?.title ?? "没有待完成作业")
                    .font(.headline)
                    .lineLimit(1)
                if let next {
                    Text(WatchDailyEngine.deadlineLabel(next.dueDateTime, clock24h: entry.snapshot.clock24h))
                        .font(.caption2.monospacedDigit())
                }
            }
        case .accessoryInline:
            Text(next.map { "作业 \($0.title)" } ?? "没有待完成作业")
        case .accessoryCorner:
            Text("\(pending.count)")
                .font(.title3.weight(.bold).monospacedDigit())
                .widgetLabel(next?.title ?? "作业")
        default:
            Text("作业 \(pending.count)")
        }
    }
}

private struct LumenExamView: View {
    @Environment(\.widgetFamily) private var family
    let entry: LumenWatchEntry

    var body: some View {
        let exam = LumenWatchComplicationText.nextExam(snapshot: entry.snapshot, now: entry.date)
        switch family {
        case .accessoryCircular:
            VStack(spacing: 1) {
                Image(systemName: "graduationcap")
                    .font(.caption2)
                Text(exam.map { WatchDailyEngine.shortDate($0.date) } ?? "--")
                    .font(.caption2.weight(.semibold).monospacedDigit())
            }
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 2) {
                Text("考试")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Text(exam?.title ?? "没有待完成考试")
                    .font(.headline)
                    .lineLimit(1)
                if let exam {
                    Text("\(WatchDailyEngine.shortDate(exam.date)) \(WatchDailyEngine.timeLabel(exam.startMinute, clock24h: entry.snapshot.clock24h))")
                        .font(.caption2.monospacedDigit())
                }
            }
        case .accessoryInline:
            Text(exam.map { "考试 \($0.title)" } ?? "没有待完成考试")
        case .accessoryCorner:
            Text(exam.map { WatchDailyEngine.shortDate($0.date) } ?? "--")
                .font(.caption.weight(.semibold))
                .widgetLabel(exam?.title ?? "考试")
        default:
            Text(exam?.title ?? "考试")
        }
    }
}
