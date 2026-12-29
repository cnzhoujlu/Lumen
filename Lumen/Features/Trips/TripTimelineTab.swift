import SwiftUI
import Foundation

enum TripTimelineMode: String, CaseIterable, Identifiable {
    case day
    case threeDay
    case sevenDay

    var id: String { rawValue }

    var title: String {
        switch self {
        case .day: return "1 天"
        case .threeDay: return "3 天"
        case .sevenDay: return "7 天"
        }
    }

    var dayCount: Int {
        switch self {
        case .day: return 1
        case .threeDay: return 3
        case .sevenDay: return 7
        }
    }

    var columnWidth: CGFloat {
        switch self {
        case .day: return 300
        case .threeDay: return 176
        case .sevenDay: return 126
        }
    }
}

struct TripTimelineTab: View {
    let trip: Trip
    let events: [TripEvent]
    let now: Date
    var onOpen: (TripEvent) -> Void

    @State private var mode: TripTimelineMode = .threeDay
    @State private var pageIndex = 0

    private let hourHeight: CGFloat = 42
    private let headerHeight: CGFloat = 46
    private let gutterWidth: CGFloat = 38

    private var maxPage: Int {
        max((trip.dayCount - 1) / mode.dayCount, 0)
    }

    private var pageStart: Date {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: trip.startDate)
        return calendar.date(byAdding: .day, value: pageIndex * mode.dayCount, to: start) ?? start
    }

    private var visibleDays: [Date] {
        let calendar = Calendar.current
        return (0..<mode.dayCount).compactMap {
            calendar.date(byAdding: .day, value: $0, to: pageStart)
        }
    }

    private var dateRangeLabel: String {
        guard let first = visibleDays.first, let last = visibleDays.last else { return "" }
        return "\(LumenText.shortDate(first)) – \(LumenText.shortDate(last))"
    }

    private var allDayEvents: [TripEvent] {
        var seen = Set<String>()
        var result: [TripEvent] = []
        for event in events where event.isAllDay {
            if visibleDays.contains(where: { event.segment(on: $0) != nil }), seen.insert(event.id).inserted {
                result.append(event)
            }
        }
        return result
    }

    private var currentPageLabel: String {
        let start = (pageIndex * mode.dayCount) + 1
        let end = min(start + mode.dayCount - 1, trip.dayCount)
        return "第 \(start)–\(end) 天"
    }

    var body: some View {
        VStack(spacing: 0) {
            controls
            if !allDayEvents.isEmpty {
                allDayStrip
            }
            ScrollView([.vertical, .horizontal], showsIndicators: false) {
                HStack(alignment: .top, spacing: 0) {
                    hourGutter
                    ForEach(visibleDays, id: \.self) { day in
                        TripTimelineDayColumn(
                            day: day,
                            events: events,
                            now: now,
                            hourHeight: hourHeight,
                            headerHeight: headerHeight,
                            columnWidth: mode.columnWidth,
                            onOpen: onOpen
                        )
                        .frame(width: mode.columnWidth)
                    }
                }
            }
        }
        .background(LumenBackground())
        .onChange(of: mode) { _, _ in
            pageIndex = min(pageIndex, maxPage)
        }
    }

    private var controls: some View {
        VStack(spacing: LumenSpacing.sm) {
            HStack(spacing: LumenSpacing.sm) {
                Picker("视图", selection: $mode) {
                    ForEach(TripTimelineMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .pickerStyle(.segmented)
                .frame(width: 190)
                Spacer(minLength: 0)
                Text(currentPageLabel)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            HStack(spacing: LumenSpacing.sm) {
                Button {
                    pageIndex = max(pageIndex - 1, 0)
                } label: {
                    Image(systemName: "chevron.left")
                        .font(.footnote.weight(.bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.lumenSurface))
                }
                .buttonStyle(LumenPressStyle())
                .disabled(pageIndex == 0)
                .accessibilityLabel("上一页")

                Text(dateRangeLabel)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .monospacedDigit()
                    .frame(maxWidth: .infinity)

                Button("今天") {
                    jumpToToday()
                }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(Capsule().fill(Color.lumenAccentSoft))
                .buttonStyle(LumenPressStyle())

                Button {
                    pageIndex = min(pageIndex + 1, maxPage)
                } label: {
                    Image(systemName: "chevron.right")
                        .font(.footnote.weight(.bold))
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.lumenSurface))
                }
                .buttonStyle(LumenPressStyle())
                .disabled(pageIndex >= maxPage)
                .accessibilityLabel("下一页")
            }
        }
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.vertical, LumenSpacing.sm)
    }

    private var allDayStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenSpacing.sm) {
                ForEach(allDayEvents) { event in
                    Button {
                        onOpen(event)
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: event.kindInfo.symbol)
                                .font(.caption2)
                            Text(event.title.isEmpty ? event.kindInfo.title : event.title)
                                .font(.caption.weight(.semibold))
                                .lineLimit(1)
                            Text(LumenText.shortDate(event.startDate))
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .foregroundStyle(Color.lumenInk)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Capsule().fill(Color.lumenSurface))
                        .overlay(Capsule().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.bottom, LumenSpacing.xs)
        }
    }

    private var hourGutter: some View {
        VStack(spacing: 0) {
            Color.clear.frame(height: headerHeight)
            ForEach(0..<24, id: \.self) { hour in
                Text("\(hour):00")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(Color.lumenInkTertiary)
                    .frame(width: gutterWidth, height: hourHeight, alignment: .topTrailing)
                    .padding(.trailing, 6)
            }
        }
        .frame(width: gutterWidth)
    }

    private func jumpToToday() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let start = calendar.startOfDay(for: trip.startDate)
        let offset = max(calendar.dateComponents([.day], from: start, to: today).day ?? 0, 0)
        pageIndex = min(max(offset / mode.dayCount, 0), maxPage)
    }
}

private struct TripTimelineDayColumn: View {
    let day: Date
    let events: [TripEvent]
    let now: Date
    let hourHeight: CGFloat
    let headerHeight: CGFloat
    let columnWidth: CGFloat
    var onOpen: (TripEvent) -> Void

    private var isToday: Bool {
        Calendar.current.isDate(day, inSameDayAs: now)
    }

    private var dayEvents: [TripEvent] {
        events.filter { !$0.isAllDay && $0.segment(on: day) != nil }
    }

    private var blocks: [TimelineBlock] {
        dayEvents.compactMap { event in
            guard let segment = event.segment(on: day) else { return nil }
            return TimelineBlock(
                id: event.id,
                title: event.title,
                subtitle: "",
                startMinute: segment.start,
                endMinute: segment.end,
                kind: .trip,
                accentKey: event.kindInfo.accentKey,
                sourceLabel: "旅程"
            )
        }
    }

    private var lanes: [String: (lane: Int, count: Int)] {
        LaneLayout.lanes(for: blocks)
    }

    var body: some View {
        VStack(spacing: 0) {
            dayHeader
            ZStack(alignment: .topLeading) {
                Canvas { context, size in
                    var y: CGFloat = 0
                    while y <= size.height {
                        var path = Path()
                        path.move(to: CGPoint(x: 0, y: y))
                        path.addLine(to: CGPoint(x: size.width, y: y))
                        context.stroke(path, with: .color(Color.lumenDivider.opacity(0.9)), lineWidth: 0.5)
                        y += hourHeight
                    }
                }

                ForEach(blocks) { block in
                    if let event = dayEvents.first(where: { $0.id == block.id }) {
                        let info = lanes[block.id] ?? (lane: 0, count: 1)
                        let laneCount = info.count
                        let gap: CGFloat = laneCount > 1 ? 3 : 0
                        let inset: CGFloat = 3
                        let width = max((columnWidth - inset * 2 - CGFloat(max(laneCount - 1, 0)) * gap) / CGFloat(laneCount), 30)
                        TripTimelineBlockCard(event: event, compact: laneCount > 1)
                            .frame(
                                width: width,
                                height: max(CGFloat(block.endMinute - block.startMinute) * hourHeight / 60, 24),
                                alignment: .top
                            )
                            .offset(
                                x: inset + CGFloat(info.lane) * (width + gap),
                                y: CGFloat(block.startMinute) * hourHeight / 60
                            )
                            .onTapGesture { onOpen(event) }
                    }
                }

                if isToday {
                    let minute = Calendar.current.component(.hour, from: now) * 60
                        + Calendar.current.component(.minute, from: now)
                    Rectangle()
                        .fill(Color.lumenCoral)
                        .frame(height: 1)
                        .offset(y: CGFloat(minute) * hourHeight / 60)
                }
            }
            .frame(height: 24 * hourHeight)
        }
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.lumenDivider)
                .frame(width: 0.5)
        }
    }

    private var dayHeader: some View {
        VStack(spacing: 2) {
            Text(LumenText.weekdaySymbol(for: day))
                .font(.caption2.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
            Text(LumenText.shortDate(day))
                .font(.caption.weight(.bold))
                .foregroundStyle(isToday ? Color.lumenAccent : Color.lumenInk)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .frame(height: headerHeight)
        .background(isToday ? Color.lumenAccent.opacity(0.06) : Color.clear)
    }

}

private struct TripTimelineBlockCard: View {
    let event: TripEvent
    let compact: Bool

    private var accent: Color {
        Color.lumenAccentDeep(event.kindInfo.accentKey)
    }

    private var soft: Color {
        Color.lumenAccentSoft(event.kindInfo.accentKey)
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 2.5)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 3) {
                    Image(systemName: event.kindInfo.symbol)
                        .font(.system(size: compact ? 7 : 8.5, weight: .bold))
                    Text(event.kindInfo.title)
                        .font(.system(size: compact ? 7 : 8.5, weight: .bold))
                }
                .foregroundStyle(accent.opacity(0.85))
                .lineLimit(1)
                Text(event.title.isEmpty ? event.kindInfo.title : event.title)
                    .font(.system(size: compact ? 10 : 11.5, weight: .bold))
                    .foregroundStyle(accent)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                if !compact {
                    Text(event.timeText)
                        .font(.system(size: 8, weight: .medium))
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 5)
            .padding(.vertical, 4)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 8, style: .continuous).fill(soft))
        .overlay(
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(accent.opacity(0.28), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}
