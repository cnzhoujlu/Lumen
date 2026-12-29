import Foundation
import SwiftUI
import SwiftData
import Combine
import UIKit

/// A time-grid timeline in the shape iOS users expect from Calendar: fixed
/// hour gutter, columns per day, scrolling to the current hour, and a hairline
/// for "now". Two densities are offered — one day and three days.
struct TimelineScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var semesters: [Semester]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var schedules: [ScheduleItem]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query(sort: \TripEvent.startDate) private var tripEvents: [TripEvent]
    @Query private var preferences: [AppPreferences]

    @State private var mode: TimelineMode = .threeDay
    @State private var pageIndex: Int = 0
    @State private var dragOffset: CGFloat = 0
    @State private var now = Date()
    @State private var selectedBlock: TimelineBlock?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let hourHeight: CGFloat = 60
    private let startHour = 6
    private let endHour = 24
    private let gutterWidth: CGFloat = 44

    private var snapshot: LumenSnapshot {
        LumenSnapshot(
            semester: semesters.active,
            periods: periods,
            courses: courses,
            schedules: schedules,
            assignments: assignments,
            exams: exams,
            notices: notices,
            tripEvents: (preferences.first?.tripShowOnTimeline ?? true) ? tripEvents : [],
            preferences: preferences.first
        )
    }

    private var daysPerPage: Int { mode == .day ? 1 : 3 }

    /// Page 0 is anchored on yesterday so the three-day window always shows
    /// today plus the two days after it.
    private var baseDate: Date {
        let start = Calendar.current.startOfDay(for: now)
        return mode == .day
            ? start
            : Calendar.current.date(byAdding: .day, value: -1, to: start) ?? start
    }

    private var pageStart: Date {
        Calendar.current.date(byAdding: .day, value: pageIndex * daysPerPage, to: baseDate) ?? baseDate
    }

    private var visibleDays: [Date] {
        (0..<daysPerPage).compactMap {
            Calendar.current.date(byAdding: .day, value: $0, to: pageStart)
        }
    }

    private var totalHeight: CGFloat {
        CGFloat(endHour - startHour) * hourHeight
    }

    var body: some View {
        VStack(spacing: 0) {
            headerRow
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : LumenSpacing.lg)
                .padding(.top, LumenSpacing.xs)
            controlsRow
                .padding(.horizontal, horizontalSizeClass == .regular ? 28 : LumenSpacing.lg)
                .padding(.top, LumenSpacing.sm)
                .padding(.bottom, LumenSpacing.sm)
            navigator
            dayHeader
            grid
        }
        .background(LumenBackground())
        // Previously a large navigation title left ~90 pt of dead space above
        // the week navigator; the custom header keeps the same type scale with a
        // tight, predictable top gap.
        .toolbar(.hidden, for: .navigationBar)
        .sheet(item: $selectedBlock) { block in
            TimelineBlockDetailSheet(block: block, clock24h: preferences.first?.clock24h ?? true)
                .presentationDetents([.height(320), .medium])
                .presentationDragIndicator(.visible)
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
        .task {
            applyPreferredMode()
        }
        .onChange(of: preferences.first?.defaultTimelineModeRaw) { _, _ in
            applyPreferredMode()
        }
        .lumenAnimate(mode)
    }

    private func applyPreferredMode() {
        let preferred = preferences.first?.defaultTimelineMode ?? .threeDay
        guard preferred == .day || preferred == .threeDay else { return }
        if preferred != mode {
            setMode(preferred)
        }
    }

    // MARK: Header

    private var headerRow: some View {
        HStack(alignment: .center) {
            Text("时间线")
                .lumenScreenTitle(prominent: horizontalSizeClass == .regular)
            Spacer()
            HStack(spacing: 4) {
                GlobalSearchButton()
                NavigationLink(value: Route.agendaList) {
                    LumenIconButtonLabel(systemName: "list.bullet.rectangle")
                }
                .buttonStyle(LumenPressStyle())
                .accessibilityLabel("日程与课程列表")
                NavigationLink(value: Route.courseSettings) {
                    LumenIconButtonLabel(systemName: "calendar")
                }
                .buttonStyle(LumenPressStyle())
                .accessibilityLabel("课程设置")
            }
        }
    }

    // MARK: Controls
    //
    // These used to live in the navigation bar, where the segmented control
    // crowded the status bar next to a large title. In the content they sit
    // below the title and above the week navigator, with predictable spacing.

    private var controlsRow: some View {
        HStack(spacing: LumenSpacing.sm) {
            Picker(
                "视图",
                selection: Binding(
                    get: { mode },
                    set: { setMode($0) }
                )
            ) {
                Text("三日").tag(TimelineMode.threeDay)
                Text("单日").tag(TimelineMode.day)
            }
            .pickerStyle(.segmented)
            .frame(width: 132)

            Spacer(minLength: 0)
        }
    }

    // MARK: Navigator

    private var navigator: some View {
        HStack(spacing: LumenSpacing.sm) {
            Button {
                goToPage(pageIndex - 1)
            } label: {
                Image(systemName: "chevron.left")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.lumenSurface))
                    .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
            }
            .buttonStyle(LumenPressStyle())
            .accessibilityLabel("上一页")

            VStack(spacing: 1) {
                Text(weekLabel)
                    .font(.headline)
                    .foregroundStyle(semesters.isEmpty ? Color.lumenCoral : Color.lumenInk)
                Text(dateRangeLabel)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .monospacedDigit()
                if semesters.isEmpty {
                    NavigationLink(value: Route.courseSettings) {
                        Text("点此设置学期")
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(Color.lumenAccent)
                    }
                }
            }
            .frame(maxWidth: .infinity)

            Button("今天") { goToPage(0) }
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .padding(.horizontal, 14)
                .frame(minHeight: 36)
                .background(Capsule().fill(Color.lumenAccentSoft))
                .buttonStyle(LumenPressStyle())

            Button {
                goToPage(pageIndex + 1)
            } label: {
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .frame(width: 36, height: 36)
                    .background(Circle().fill(Color.lumenSurface))
                    .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
            }
            .buttonStyle(LumenPressStyle())
            .accessibilityLabel("下一页")
        }
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.vertical, LumenSpacing.sm)
    }

    private var weekLabel: String {
        ScheduleEngine.weekRangeLabel(snapshot, dates: visibleDays)
    }

    private var dateRangeLabel: String {
        guard let first = visibleDays.first, let last = visibleDays.last else { return "" }
        return "\(LumenText.shortDate(first)) – \(LumenText.shortDate(last))"
    }

    private func goToPage(_ index: Int) {
        let clamped = min(max(index, -500), 500)
        guard clamped != pageIndex else { return }
        LumenHaptic.selection()
        withAnimation(reduceMotion ? nil : .snappy(duration: 0.28)) {
            pageIndex = clamped
        }
    }

    private func offset(for day: Date, mode: TimelineMode) -> Int {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let base = mode == .day
            ? today
            : calendar.date(byAdding: .day, value: -1, to: today) ?? today
        let delta = calendar.dateComponents([.day], from: base, to: calendar.startOfDay(for: day)).day ?? 0
        return mode == .day ? delta : Int(floor(Double(delta) / 3.0))
    }

    private func setMode(_ newMode: TimelineMode) {
        guard newMode != mode else { return }
        let anchor = visibleDays.first(where: { isToday($0) }) ?? pageStart
        let target = offset(for: anchor, mode: newMode)
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.22)) {
            mode = newMode
            pageIndex = target
        }
    }

    // MARK: Day header

    private var dayHeader: some View {
        HStack(spacing: 0) {
            // A bare `Color.clear` would expand vertically and push the dates to
            // the middle of the screen; pin it to the header's real height.
            Color.clear.frame(width: gutterWidth, height: 44)
            ForEach(visibleDays, id: \.self) { day in
                Button {
                    openDay(day)
                } label: {
                    VStack(spacing: 2) {
                        Text(LumenText.weekdaySymbol(for: day))
                            .font(.caption2.weight(.medium))
                            .foregroundStyle(isToday(day) ? Color.lumenAccentDeep : Color.lumenInkSecondary)
                        Text("\(Calendar.current.component(.day, from: day))")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(isToday(day) ? Color.lumenAccentDeep : Color.lumenInk)
                        Text(weekTag(day))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(isToday(day) ? Color.lumenAccentSoft : Color.clear)
                    )
                    .contentShape(Rectangle())
                }
                .buttonStyle(LumenPressStyle())
                .accessibilityLabel("\(LumenText.dateLabel(day))，\(weekTag(day))")
            }
        }
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.bottom, 2)
    }

    private func isToday(_ day: Date) -> Bool {
        Calendar.current.isDate(day, inSameDayAs: now)
    }

    private func weekTag(_ day: Date) -> String {
        guard let week = ScheduleEngine.weekNumber(snapshot, date: day) else { return "—" }
        return "W\(week)"
    }

    private func openDay(_ day: Date) {
        guard mode == .threeDay else { return }
        LumenHaptic.selection()
        let target = offset(for: day, mode: .day)
        mode = .day
        pageIndex = target
    }

    // MARK: Grid

    private var grid: some View {
        GeometryReader { proxy in
            let columnWidth = (proxy.size.width - gutterWidth) / CGFloat(daysPerPage)

            ScrollViewReader { reader in
                ScrollView(.vertical) {
                    VStack(spacing: 0) {
                        HStack(alignment: .top, spacing: 0) {
                            hourGutter
                            ForEach(visibleDays, id: \.self) { day in
                                TimelineDayColumn(
                                    agenda: ScheduleEngine.agenda(snapshot, on: day),
                                    day: day,
                                    isToday: isToday(day),
                                    now: now,
                                    width: columnWidth,
                                    hourHeight: hourHeight,
                                    startHour: startHour,
                                    endHour: endHour,
                                    clock24h: preferences.first?.clock24h ?? true,
                                    onSelect: { block in
                                        if block.kind == .trip, !TripAccess.require() {
                                            return
                                        }
                                        selectedBlock = block
                                    }
                                )
                                .frame(width: columnWidth)
                            }
                        }
                        .frame(height: totalHeight)
                        .id("grid")

                        // Room for the floating tab bar / quick-add button so the
                        // last hour of the grid is never trapped behind them.
                        Color.clear.frame(height: 140)
                    }
                }
                .scrollIndicators(.hidden)
                .onAppear {
                    reader.scrollTo(currentHourAnchor, anchor: .top)
                }
                .onChange(of: daysPerPage) { _, _ in
                    reader.scrollTo(currentHourAnchor, anchor: .top)
                }
                .onChange(of: pageIndex) { _, _ in
                    reader.scrollTo(currentHourAnchor, anchor: .top)
                }
            }
        }
        .padding(.horizontal, LumenSpacing.lg)
        .offset(x: dragOffset)
        .simultaneousGesture(
            DragGesture(minimumDistance: 16)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > abs(dy) * 1.2 else { return }
                    dragOffset = dx * 0.85
                }
                .onEnded { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    guard abs(dx) > 54, abs(dx) > abs(dy) * 1.5 else {
                        withAnimation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.86)) {
                            dragOffset = 0
                        }
                        return
                    }
                    let direction: CGFloat = dx < 0 ? -1 : 1
                    if reduceMotion {
                        pageIndex = min(max(pageIndex + (dx < 0 ? 1 : -1), -500), 500)
                        dragOffset = 0
                        return
                    }
                    withAnimation(.easeOut(duration: 0.16)) {
                        dragOffset = direction * 320
                    }
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
                        pageIndex = min(max(pageIndex + (dx < 0 ? 1 : -1), -500), 500)
                        dragOffset = -direction * 240
                        withAnimation(.easeOut(duration: 0.2)) {
                            dragOffset = 0
                        }
                    }
                }
        )
        .background(timelineBackground)
    }

    /// Optional user photo behind the grid, dimmed by the configured opacity.
    @ViewBuilder
    private var timelineBackground: some View {
        if let name = preferences.first?.timelineBackgroundImage, !name.isEmpty,
           let image = UIImage(contentsOfFile: LumenFiles.backgroundURL(name).path) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .opacity(preferences.first?.timelineBackgroundOpacity ?? 0.28)
                .clipped()
                .allowsHitTesting(false)
        } else {
            Color.clear
        }
    }

    private var currentHourAnchor: String {
        let hour = Calendar.current.component(.hour, from: now)
        let target = min(max(hour - 2, startHour), endHour - 3)
        return "hour-\(target)"
    }

    private var hourGutter: some View {
        VStack(spacing: 0) {
            ForEach(startHour..<endHour, id: \.self) { hour in
                Text(LumenText.timeLabel(hour * 60, clock24h: preferences.first?.clock24h ?? true))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(Color.lumenInkTertiary)
                    .frame(width: gutterWidth, height: hourHeight, alignment: .topTrailing)
                    .padding(.trailing, 6)
                    .id("hour-\(hour)")
            }
        }
        .frame(width: gutterWidth)
    }
}

// MARK: - Day column

private struct TimelineDayColumn: View {
    let agenda: DayAgenda
    let day: Date
    let isToday: Bool
    let now: Date
    let width: CGFloat
    let hourHeight: CGFloat
    let startHour: Int
    let endHour: Int
    let clock24h: Bool
    var onSelect: (TimelineBlock) -> Void

    private var lanes: [String: (lane: Int, count: Int)] {
        LaneLayout.lanes(for: agenda.blocks)
    }

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Hour grid
            Canvas { context, size in
                var y: CGFloat = 0
                while y <= size.height {
                    var path = Path()
                    path.move(to: CGPoint(x: 0, y: y))
                    path.addLine(to: CGPoint(x: size.width, y: y))
                    context.stroke(
                        path,
                        with: .color(Color.lumenDivider.opacity(0.9)),
                        lineWidth: 0.5
                    )
                    y += hourHeight
                }
            }

            ForEach(agenda.blocks) { block in
                let info = lanes[block.id] ?? (lane: 0, count: 1)
                let laneCount = info.count
                let gap: CGFloat = laneCount > 1 ? 3 : 0
                let inset: CGFloat = 2
                let available = width - inset * 2 - CGFloat(max(laneCount - 1, 0)) * gap
                let laneWidth = max(available / CGFloat(laneCount), 30)
                let allDay = block.startMinute <= 0 && block.endMinute >= 24 * 60
                let cardHeight = allDay
                    ? 34
                    : max(CGFloat(block.endMinute - block.startMinute) * hourHeight / 60, 30)

                TimelineBlockCard(
                    block: block,
                    compact: width < 150,
                    clock24h: clock24h,
                    laneCount: laneCount,
                    height: cardHeight
                )
                .frame(
                    width: laneWidth,
                    height: cardHeight,
                    alignment: .top
                )
                .offset(
                    x: inset + CGFloat(info.lane) * (laneWidth + gap),
                    y: allDay ? 0 : y(for: block.startMinute)
                )
                .onTapGesture { onSelect(block) }
                .accessibilityAddTraits(.isButton)
                .accessibilityIdentifier("timeline.block")
            }

            ForEach(agenda.deadlines) { deadline in
                DeadlineMarkView(deadline: deadline, compact: width < 130, clock24h: clock24h)
                    .offset(y: y(for: deadline.minute) - 10)
            }

            if isToday {
                nowIndicator
            }
        }
        .frame(width: width, height: CGFloat(endHour - startHour) * hourHeight)
        .background(isToday ? Color.lumenAccent.opacity(0.02) : Color.clear)
        .overlay(alignment: .trailing) {
            Rectangle()
                .fill(Color.lumenDivider)
                .frame(width: 0.5)
        }
    }

    private func y(for minute: Int) -> CGFloat {
        CGFloat(minute - startHour * 60) * hourHeight / 60
    }

    private var nowIndicator: some View {
        let minute = Calendar.current.component(.hour, from: now) * 60
            + Calendar.current.component(.minute, from: now)
        let offset = y(for: minute)
        return Group {
            if offset >= 0 && offset <= CGFloat(endHour - startHour) * hourHeight {
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(Color.lumenCoral)
                        .frame(height: 2)
                    Circle()
                        .fill(Color.lumenCoral)
                        .frame(width: 8, height: 8)
                        .offset(x: -3)
                }
                .offset(y: offset)
                .accessibilityHidden(true)
            }
        }
    }
}

// MARK: - Block

private struct TimelineBlockCard: View {
    let block: TimelineBlock
    let compact: Bool
    let clock24h: Bool
    let laneCount: Int
    let height: CGFloat

    private var custom: Color? { block.colorHex.isEmpty ? nil : Color(hex: block.colorHex) }
    private var accent: Color { custom ?? Color.lumenAccent(block.accentKey) }
    private var deep: Color { custom ?? Color.lumenAccentDeep(block.accentKey) }
    private var soft: Color { custom?.opacity(0.18) ?? Color.lumenAccentSoft(block.accentKey) }
    private var typeText: String {
        block.typeLabel.isEmpty ? block.kind.label : block.typeLabel
    }

    var body: some View {
        HStack(spacing: 0) {
            Rectangle()
                .fill(accent)
                .frame(width: 3)
            VStack(alignment: .leading, spacing: compact ? 2 : 3) {
                Text(typeText)
                    .font(.system(size: compact ? 7.5 : 8.5, weight: .bold))
                    .foregroundStyle(deep.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                Text(block.title)
                    .font(.system(size: compact ? (laneCount > 1 ? 11 : 11.5) : 12, weight: .bold))
                    .foregroundStyle(deep)
                    .lineLimit(height > 72 ? 3 : 2)
                    .minimumScaleFactor(0.8)
                    .multilineTextAlignment(.leading)

                if !block.location.isEmpty, height > 56 {
                    HStack(spacing: 2) {
                        Image(systemName: "mappin.and.ellipse")
                            .font(.system(size: 7.5))
                        Text(block.location)
                            .font(.system(size: 8.5))
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color.lumenInkSecondary)
                }

                if !block.detail.isEmpty, height > 92 {
                    Text(block.detail)
                        .font(.system(size: 8.5))
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                if !compact, height > 112 {
                    Text(LumenText.timeRange(block.startMinute, block.endMinute, clock24h: clock24h))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(deep.opacity(0.8))
                        .monospacedDigit()
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, compact ? 5 : 6)
            .padding(.vertical, compact ? 4 : 5)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(soft)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(accent.opacity(0.28), lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(block.title)，\(LumenText.timeRange(block.startMinute, block.endMinute, clock24h: clock24h))")
    }
}

private struct DeadlineMarkView: View {
    let deadline: TimelineDeadline
    let compact: Bool
    var clock24h: Bool = true

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "flag.fill")
                .font(.system(size: 7))
            Text(compact ? "\(LumenText.timeLabel(deadline.minute, clock24h: clock24h)) 截止" : "\(deadline.kind) · \(deadline.title)")
                .font(.system(size: 9, weight: .semibold))
                .lineLimit(1)
        }
        .foregroundStyle(.white)
        .padding(.horizontal, 4)
        .padding(.vertical, 2)
        .background(Capsule().fill(Color.lumenCoral))
        .padding(.leading, 2)
        .accessibilityLabel("\(deadline.kind) \(deadline.title) \(LumenText.timeLabel(deadline.minute, clock24h: clock24h))")
    }
}

// MARK: - Lane layout

/// Splits overlapping blocks into columns so two classes at the same hour stay
/// readable. Mirrors the intent of the Android stack, which simply overlaid
/// them.
enum LaneLayout {
    static func lanes(for blocks: [TimelineBlock]) -> [String: (lane: Int, count: Int)] {
        guard !blocks.isEmpty else { return [:] }
        var result: [String: (lane: Int, count: Int)] = [:]
        var cluster: [TimelineBlock] = []
        var clusterEnd = -1

        func flush() {
            guard !cluster.isEmpty else { return }
            var laneEnds: [Int] = []
            var assignment: [String: Int] = [:]
            for block in cluster.sorted(by: { $0.startMinute < $1.startMinute }) {
                if let index = laneEnds.firstIndex(where: { $0 <= block.startMinute }) {
                    laneEnds[index] = block.endMinute
                    assignment[block.id] = index
                } else {
                    laneEnds.append(block.endMinute)
                    assignment[block.id] = laneEnds.count - 1
                }
            }
            let count = laneEnds.count
            for (id, lane) in assignment {
                result[id] = (lane, count)
            }
            cluster = []
        }

        for block in blocks.sorted(by: { $0.startMinute < $1.startMinute }) {
            if block.startMinute >= clusterEnd {
                flush()
                clusterEnd = block.endMinute
            } else {
                clusterEnd = max(clusterEnd, block.endMinute)
            }
            cluster.append(block)
        }
        flush()
        return result
    }
}

// MARK: - Block detail

struct TimelineBlockDetailSheet: View {
    let block: TimelineBlock
    let clock24h: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            HStack(spacing: LumenSpacing.md) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(block.colorHex.isEmpty ? Color.lumenAccent(block.accentKey) : Color(hex: block.colorHex))
                    .frame(width: 4, height: 40)
                VStack(alignment: .leading, spacing: 3) {
                    Text(block.kind.label)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenAccentDeep(block.accentKey))
                    Text(block.title)
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                }
                Spacer()
                Button("完成") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("sheet.done")
            }

            VStack(spacing: LumenSpacing.md) {
                DetailRow(label: "时间", value: LumenText.timeRange(block.startMinute, block.endMinute, clock24h: clock24h), systemImage: "clock")
                if !block.subtitle.isEmpty {
                    DetailRow(label: "详情", value: block.subtitle, systemImage: "text.alignleft")
                }
                DetailRow(label: "来源", value: block.sourceLabel, systemImage: "tray.full")
            }
            .lumenCard()

            Spacer(minLength: 0)
        }
        .padding(LumenSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
