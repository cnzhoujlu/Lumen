import SwiftUI
import SwiftData
import Combine
import CoreLocation
import Foundation

enum TripDetailTab: String, CaseIterable, Identifiable {
    case planning
    case summary
    case timeline

    var id: String { rawValue }

    var title: String {
        switch self {
        case .planning: return "规划"
        case .summary: return "汇总"
        case .timeline: return "时间线"
        }
    }

    var symbol: String {
        switch self {
        case .planning: return "calendar.day.timeline.left"
        case .summary: return "square.grid.2x2"
        case .timeline: return "rectangle.split.3x1"
        }
    }
}

struct TripDetailView: View {
    let tripID: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Trip.startDate) private var trips: [Trip]
    @Query(sort: \TripEvent.startDate) private var allEvents: [TripEvent]

    @State private var selectedTab: TripDetailTab = .planning
    @State private var now = Date()
    @State private var showAddEvent = false
    @State private var selectedEvent: TripEvent?
    @State private var selectedChecklist: TripEvent?
    @State private var showEditTrip = false
    @State private var showDeleteTrip = false

    private var trip: Trip? {
        trips.first { $0.id == tripID }
    }

    private var events: [TripEvent] {
        allEvents.filter { $0.trip?.id == tripID }
    }

    var body: some View {
        TripPremiumGate {
            detailBody
        }
    }

    private var detailBody: some View {
        Group {
            if let trip {
                content(trip)
            } else {
                LumenEmptyState(
                    title: "旅程已删除",
                    message: "这段旅程和它的日程已经不在本机了。",
                    systemImage: "airplane.departure"
                )
                .lumenCard()
                .padding(LumenSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(LumenBackground())
            }
        }
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle("")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                HStack(spacing: 10) {
                    if selectedTab == .planning, trip != nil {
                        Button {
                            showAddEvent = true
                        } label: {
                            Image(systemName: "plus")
                        }
                        .accessibilityLabel("添加旅程事件")
                    }
                    Menu {
                        if let trip {
                            Button {
                                showEditTrip = true
                            } label: {
                                Label("编辑旅程", systemImage: "pencil")
                            }
                            Button(role: .destructive) {
                                showDeleteTrip = true
                            } label: {
                                Label("删除旅程", systemImage: "trash")
                            }
                        }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                    }
                    .accessibilityLabel("旅程操作")
                }
            }
        }
        .sheet(isPresented: $showAddEvent) {
            if let trip {
                TripEventAddFlow(trip: trip)
            }
        }
        .sheet(isPresented: $showEditTrip) {
            if let trip {
                NavigationStack {
                    TripEditorView(trip: trip)
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { selectedEvent != nil },
            set: { if !$0 { selectedEvent = nil } }
        )) {
            if let event = selectedEvent {
                NavigationStack {
                    TripEventDetailSheet(event: event)
                }
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
            }
        }
        .sheet(isPresented: Binding(
            get: { selectedChecklist != nil },
            set: { if !$0 { selectedChecklist = nil } }
        )) {
            if let event = selectedChecklist {
                NavigationStack {
                    TripChecklistView(event: event)
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
        }
        .alert("删除这段旅程？", isPresented: $showDeleteTrip) {
            Button("删除", role: .destructive) {
                if let trip { deleteTrip(trip) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("旅程下的所有事件、清单和本机照片都会一起删除，且无法恢复。")
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    @ViewBuilder
    private func content(_ trip: Trip) -> some View {
        Group {
            switch selectedTab {
            case .planning:
                TripPlanningTab(
                    trip: trip,
                    events: events,
                    now: now,
                    onOpen: open(_:)
                )
            case .summary:
                TripSummaryTab(
                    trip: trip,
                    events: events,
                    now: now,
                    onOpen: open(_:)
                )
            case .timeline:
                TripTimelineTab(
                    trip: trip,
                    events: events,
                    now: now,
                    onOpen: open(_:)
                )
            }
        }
        .background(LumenBackground())
        .toolbar {
            ToolbarItemGroup(placement: .bottomBar) {
                ForEach(TripDetailTab.allCases) { tab in
                    Button {
                        selectedTab = tab
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: tab.symbol)
                                .font(.system(size: 17, weight: .semibold))
                            Text(tab.title)
                                .font(.caption2.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .tint(selectedTab == tab ? Color.lumenAccent : Color.lumenInkSecondary)
                    .accessibilityLabel(tab.title)
                    .accessibilityAddTraits(selectedTab == tab ? .isSelected : [])
                }
            }
        }
        .toolbarBackground(.automatic, for: .bottomBar)
    }

    private func open(_ event: TripEvent) {
        if event.isList {
            selectedChecklist = event
        } else {
            selectedEvent = event
        }
    }

    private func deleteTrip(_ trip: Trip) {
        for event in trip.events {
            for name in event.photoFileNames {
                LumenFiles.deleteTripPhoto(named: name)
            }
            if !event.badgeFileName.isEmpty {
                LumenFiles.deleteTripPhoto(named: event.badgeFileName)
            }
            for name in event.attachmentNames {
                LumenFiles.deleteResource(named: name)
            }
        }
        if !trip.coverFileName.isEmpty {
            LumenFiles.deleteTripCoverImage(named: trip.coverFileName)
        }
        context.delete(trip)
        try? context.save()
        toast.show("旅程已删除")
        dismiss()
    }
}

// MARK: - Planning

private struct TripPlanningTab: View {
    let trip: Trip
    let events: [TripEvent]
    let now: Date
    var onOpen: (TripEvent) -> Void

    @Query private var preferences: [AppPreferences]

    private var showTravelGaps: Bool {
        preferences.first?.tripShowTravelGaps ?? true
    }

    private var days: [Date] {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: trip.startDate)
        let end = calendar.startOfDay(for: trip.endDate)
        var result: [Date] = []
        var cursor = start
        while cursor <= end, result.count < 366 {
            result.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return result
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                TripDetailHeader(trip: trip, events: events, now: now)
                if events.isEmpty {
                    LumenEmptyState(
                        title: "还没有安排",
                        message: "点击右上角 + 添加交通、住宿、餐厅、活动或清单。所有事件都会进入应用时间线和主页今日安排。",
                        systemImage: "plus.circle"
                    )
                    .lumenCard()
                } else {
                    ForEach(days.indices, id: \.self) { index in
                        daySection(days[index], index: index)
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func daySection(_ day: Date, index: Int) -> some View {
        let dayEvents = events.filter { $0.segment(on: day) != nil }
        if !dayEvents.isEmpty {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                HStack(alignment: .firstTextBaseline, spacing: LumenSpacing.sm) {
                    Text("第 \(index + 1) 天")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text(LumenText.dateLabel(day))
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Spacer()
                    Text("\(dayEvents.count) 项")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                let ordered = dayEvents.sorted { lhs, rhs in
                    let left = lhs.segment(on: day)?.start ?? lhs.startMinute
                    let right = rhs.segment(on: day)?.start ?? rhs.startMinute
                    if left == right { return lhs.endDateTime < rhs.endDateTime }
                    return left < right
                }
                dayEventList(ordered, day: day)
            }
        }
    }

    @ViewBuilder
    private func dayEventList(_ ordered: [TripEvent], day: Date) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            ForEach(Array(ordered.enumerated()), id: \.element.id) { index, event in
                let part = dayPart(for: event, day: day)
                if index == 0 || dayPart(for: ordered[index - 1], day: day) != part {
                    dayPartHeader(part)
                }
                TripEventRow(event: event, now: now) {
                    onOpen(event)
                }
                if showTravelGaps, index < ordered.count - 1 {
                    TripTravelGapView(from: event, to: ordered[index + 1])
                }
            }
        }
    }

    private func dayPart(for event: TripEvent, day: Date) -> TripDayPart {
        if event.isAllDay { return .allDay }
        let start = event.segment(on: day)?.start ?? event.startMinute
        if TripDayPart.morning.range.contains(start) { return .morning }
        if TripDayPart.afternoon.range.contains(start) { return .afternoon }
        return .evening
    }

    private func dayPartHeader(_ part: TripDayPart) -> some View {
        HStack(spacing: 6) {
            Image(systemName: part.symbol)
                .font(.caption)
            Text(part.title)
                .font(.caption.weight(.bold))
        }
        .foregroundStyle(Color.lumenInkSecondary)
        .padding(.leading, 2)
        .padding(.top, 4)
    }
}

private enum TripDayPart: String, CaseIterable, Identifiable {
    case allDay
    case morning
    case afternoon
    case evening

    var id: String { rawValue }

    var title: String {
        switch self {
        case .allDay: return "全天"
        case .morning: return "上午"
        case .afternoon: return "下午"
        case .evening: return "晚上"
        }
    }

    var symbol: String {
        switch self {
        case .allDay: return "sun.max"
        case .morning: return "sunrise"
        case .afternoon: return "sun.max"
        case .evening: return "moon.stars"
        }
    }

    var range: Range<Int> {
        switch self {
        case .allDay: return 0..<24 * 60
        case .morning: return 0..<12 * 60
        case .afternoon: return 12 * 60..<18 * 60
        case .evening: return 18 * 60..<24 * 60
        }
    }
}

// MARK: - Summary

private struct TripSummaryTab: View {
    let trip: Trip
    let events: [TripEvent]
    let now: Date
    var onOpen: (TripEvent) -> Void

    private var categories: [(TripCategory, [TripEvent])] {
        TripCategory.allCases.compactMap { category in
            let items = events.filter { $0.category == category }
            return items.isEmpty ? nil : (category, items)
        }
    }

    private var costSummary: [(String, Double)] {
        var totals: [String: Double] = [:]
        for event in events where event.totalPrice > 0 {
            totals[event.currencyCode, default: 0] += event.totalPrice
        }
        return totals.sorted { $0.key < $1.key }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.xl) {
                heading
                statCard
                if events.isEmpty {
                    LumenEmptyState(
                        title: "还没有可以汇总的内容",
                        message: "添加事件后，这里会按类别汇总，并显示全部清单和费用。",
                        systemImage: "square.grid.2x2"
                    )
                    .lumenCard()
                } else {
                    ForEach(categories.indices, id: \.self) { index in
                        categorySection(categories[index].0, items: categories[index].1)
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("汇总")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.lumenInk)
            Text("\(trip.title) · \(trip.dateRangeLabel)")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private var statCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.lg) {
                statItem(value: "\(events.count)", title: "安排")
                statItem(value: "\(events.filter(\.isList).count)", title: "清单")
                statItem(value: "\(trip.dayCount)", title: "天数")
            }
            if !costSummary.isEmpty {
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("费用合计")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                    ForEach(costSummary.indices, id: \.self) { index in
                        HStack {
                            Text(costSummary[index].0)
                                .font(.subheadline.weight(.semibold))
                            Spacer()
                            Text(String(format: "%.2f", costSummary[index].1))
                                .font(.subheadline.weight(.semibold))
                                .monospacedDigit()
                        }
                    }
                }
            }
        }
        .lumenCard()
    }

    private func statItem(value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.lumenInk)
                .monospacedDigit()
            Text(title)
                .font(.caption)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func categorySection(_ category: TripCategory, items: [TripEvent]) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: 8) {
                Image(systemName: category.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccentDeep(category.accentKey))
                Text(category.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Spacer()
                Text("\(items.count)")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            VStack(spacing: LumenSpacing.sm) {
                ForEach(items) { event in
                    TripEventRow(event: event, now: now) {
                        onOpen(event)
                    }
                }
            }
        }
    }
}

// MARK: - Header / event row

private struct TripDetailHeader: View {
    let trip: Trip
    let events: [TripEvent]
    let now: Date

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            HStack(alignment: .top, spacing: LumenSpacing.lg) {
                TripCoverThumbnail(trip: trip, size: 132, cornerRadius: 22)
                VStack(alignment: .leading, spacing: 6) {
                    Text(trip.title.isEmpty ? "未命名旅程" : trip.title)
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    if !trip.destinationName.isEmpty {
                        Label(trip.destinationName, systemImage: "mappin.and.ellipse")
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                    }
                    Text("\(trip.dateRangeLabel) · \(trip.dayCount) 天")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .monospacedDigit()
                    Text(trip.countdownText(now: now))
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(trip.status(now: now) == .active ? Color.lumenMint : Color.lumenAccent)
                        .monospacedDigit()
                }
                Spacer(minLength: 0)
            }
            if !trip.summary.isEmpty {
                Text(trip.summary)
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if trip.status(now: now) == .active,
               Calendar.current.isDate(trip.endDate, inSameDayAs: now) {
                Label("返程日 · 建议预留恢复缓冲", systemImage: "airplane.arrival")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAmber)
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.lumenAmber.opacity(0.12))
                    )
            }
            HStack(spacing: LumenSpacing.sm) {
                chip("\(events.count) 项安排", symbol: "list.bullet")
                chip("\(events.filter(\.isList).count) 个清单", symbol: "checklist")
                Spacer(minLength: 0)
            }
        }
        .padding(.top, LumenSpacing.sm)
    }

    private func chip(_ text: String, symbol: String) -> some View {
        Label(text, systemImage: symbol)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.lumenInkSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color.lumenSurface))
            .overlay(Capsule().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }
}

private struct TripEventRow: View {
    let event: TripEvent
    let now: Date
    var onTap: () -> Void

    private var accent: Color {
        Color.lumenAccentDeep(event.kindInfo.accentKey)
    }

    var body: some View {
        Button(action: onTap) {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                TripEventIconBadge(event: event, accent: accent)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(event.displayTime)
                            .font(.caption.weight(.bold))
                            .foregroundStyle(accent)
                            .monospacedDigit()
                        if event.isList {
                            Text(event.listStatusTitle)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                        Text(event.countdownText(now: now))
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenAmber)
                            .monospacedDigit()
                            .lineLimit(1)
                    }
                    Text(event.title.isEmpty ? event.kindInfo.title : event.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .multilineTextAlignment(.leading)
                    if !event.place.isEmpty {
                        Label(event.place.name, systemImage: "mappin.and.ellipse")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                    }
                    if event.isList {
                        progressBar
                    } else if event.totalPrice > 0 {
                        Text("\(event.currencyCode) \(String(format: "%.2f", event.totalPrice))")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenMint)
                            .monospacedDigit()
                    }
                    if !event.notes.isEmpty {
                        Text(event.notes)
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
            }
            .padding(LumenSpacing.md)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .fill(Color.lumenSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(LumenPressStyle())
    }

    private var progressBar: some View {
        VStack(alignment: .leading, spacing: 4) {
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.lumenHairline)
                    Capsule()
                        .fill(Color.lumenMint)
                        .frame(width: max(proxy.size.width * event.listProgress.fraction, 4))
                }
            }
            .frame(height: 4)
            Text("\(event.listProgress.done)/\(event.listProgress.total) 已勾选")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .monospacedDigit()
        }
    }
}

private struct TripEventIconBadge: View {
    let event: TripEvent
    let accent: Color

    var body: some View {
        ZStack(alignment: .bottomTrailing) {
            Image(systemName: event.kindInfo.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(accent)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                        .fill(Color.lumenAccentSoft(event.kindInfo.accentKey))
                )
            if !event.badgeFileName.isEmpty {
                TripEventPhotoView(fileName: event.badgeFileName)
                    .frame(width: 22, height: 22)
                    .clipShape(Circle())
                    .overlay(Circle().strokeBorder(Color.lumenSurface, lineWidth: 1.5))
                    .offset(x: 8, y: 8)
            }
        }
        .frame(width: event.badgeFileName.isEmpty ? 36 : 44, height: event.badgeFileName.isEmpty ? 36 : 44, alignment: .topLeading)
    }
}

private struct TripTravelGapView: View {
    let from: TripEvent
    let to: TripEvent

    @State private var estimate: TripTravelEstimate?
    @State private var isLoading = false

    var body: some View {
        Group {
            if let start = from.place.coordinate, let end = to.place.coordinate {
                HStack(spacing: 8) {
                    Image(systemName: "arrow.down")
                        .font(.caption2.weight(.bold))
                    if let estimate {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(estimate.distanceLabel)
                                .font(.caption.weight(.semibold))
                            if let duration = estimate.durationLabel {
                                Text(duration)
                                    .font(.caption2)
                            }
                        }
                    } else if isLoading {
                        Text("正在计算路程…")
                            .font(.caption)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(Color.lumenInkSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .task(id: "\(from.id)-\(to.id)-\(start.latitude)-\(end.latitude)") {
                    isLoading = true
                    estimate = await TripTravelService.estimate(from: start, to: end)
                    isLoading = false
                }
            }
        }
    }
}

private extension TripEvent {
    var displayTime: String {
        if isList { return "截止 \(LumenText.timeLabel(startMinute))" }
        if isAllDay { return "全天" }
        return LumenText.timeRange(startMinute, min(endMinute, 24 * 60))
    }
}
