import SwiftUI
import SwiftData

/// Schedules and courses in one list. Schedules can be grouped by tag, using the
/// pill switcher from the design reference; courses stay in their own section.
struct AgendaListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Course.name) private var courses: [Course]
    @Query(sort: \ScheduleItem.date) private var schedules: [ScheduleItem]
    @Query(sort: \TripEvent.startDate) private var tripEvents: [TripEvent]
    @Query private var preferences: [AppPreferences]
    @Environment(\.lumenClock24h) private var clock24h

    private var visibleTripEvents: [TripEvent] {
        (preferences.first?.tripShowOnTimeline ?? true) ? tripEvents : []
    }

    @State private var tagFilter: String?

    private var allTags: [String] {
        Array(Set(schedules.flatMap(\.tags))).sorted()
    }

    private var filteredSchedules: [ScheduleItem] {
        let items = tagFilter == nil ? schedules : schedules.filter { $0.tags.contains(tagFilter ?? "") }
        return items.sorted { lhs, rhs in
            if lhs.date != rhs.date { return lhs.date < rhs.date }
            return lhs.startMinute < rhs.startMinute
        }
    }

    private struct TagSection: Identifiable {
        let id: String
        let items: [ScheduleItem]
    }

    private var tagSections: [TagSection] {
        let grouped = Dictionary(grouping: filteredSchedules) { item -> String in
            item.tags.first ?? "未分类"
        }
        return grouped
            .map { TagSection(id: $0.key, items: $0.value) }
            .sorted { lhs, rhs in
                if lhs.id == "未分类" { return false }
                if rhs.id == "未分类" { return true }
                return lhs.id < rhs.id
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if !allTags.isEmpty {
                    TagPillBar(tags: allTags, selection: $tagFilter)
                }

                EntryInsightsCard(mode: .schedule, assignments: [], exams: [], schedules: schedules, tripEvents: visibleTripEvents)

                if tagFilter == nil {
                    coursesSection
                }

                schedulesSection

                if preferences.first?.tripShowOnTimeline ?? true {
                    tripEventsSection
                }

                if filteredSchedules.isEmpty && courses.isEmpty && visibleTripEvents.isEmpty {
                    LumenEmptyState(
                        title: "还没有课程、日程或旅程",
                        message: "添加课程、日程或旅程后，会在这里汇总。",
                        systemImage: "list.bullet.rectangle"
                    )
                    .lumenCard()
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 160)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("日程与课程")
        .navigationBarTitleDisplayMode(.inline)
        .lumenAnimate(tagFilter)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.scheduleForm) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加日程")
            }
        }
    }

    private var coursesSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "课程 · \(courses.count)")
            ForEach(courses) { course in
                HStack(alignment: .top, spacing: LumenSpacing.md) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(course.colorHex.isEmpty ? Color.lumenAccent(course.colorKey) : Color(hex: course.colorHex))
                        .frame(width: 4, height: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(course.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        Text(slotSummary(course))
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(2)
                    }
                    Spacer(minLength: 0)
                    NavigationLink {
                        CourseFormView(courseID: course.id)
                    } label: {
                        Image(systemName: "chevron.right")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(LumenSpacing.md)
                .background(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).fill(Color.lumenSurface))
                .overlay(
                    RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                )
            }
        }
    }

    private var schedulesSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            if tagFilter == nil {
                SectionHeader(title: "日程 · \(filteredSchedules.count)", subtitle: "按标签分组")
            }

            ForEach(tagSections) { section in
                VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                    HStack(spacing: 6) {
                        Image(systemName: TagStyle.symbol(for: section.id))
                            .font(.caption)
                            .foregroundStyle(Color.lumenAccent)
                        Text(section.id)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        Text("\(section.items.count)")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }

                    ForEach(section.items) { item in
                        scheduleRow(item)
                    }
                }
            }
        }
    }

    private var tripEventsSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "旅程日程 · \(visibleTripEvents.count)", subtitle: "与课程、日程共用时间线")
            TripGatedLink(destination: Route.tripList) {
                Label("管理全部旅程", systemImage: "airplane.departure")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.plain)
            if visibleTripEvents.isEmpty {
                Text("旅程中的交通、住宿、活动和清单会出现在这里。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .padding(LumenSpacing.md)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).fill(Color.lumenSurface))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(visibleTripEvents.enumerated()), id: \.element.id) { index, event in
                        tripEventRow(event)
                        if index < visibleTripEvents.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .lumenCard(padding: LumenSpacing.md)
            }
        }
    }

    private func tripEventRow(_ event: TripEvent) -> some View {
        TripGatedLink(destination: event.trip.map { Route.tripDetail($0.id) } ?? Route.tripList) {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                Image(systemName: event.kindInfo.symbol)
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(event.kindInfo.accentKey))
                    .frame(width: 36, height: 36)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.lumenAccentSoft(event.kindInfo.accentKey))
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(event.title.isEmpty ? event.kindInfo.title : event.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                    Text([
                        event.trip?.title ?? "旅程",
                        event.kindInfo.title,
                        event.place.name
                    ].filter { !$0.isEmpty }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                    HStack(spacing: LumenSpacing.md) {
                        MetaLabel(systemImage: "calendar", text: LumenText.shortDate(event.startDate))
                        MetaLabel(systemImage: "clock", text: event.timeText)
                        Text(event.countdownText())
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenAmber)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .padding(.vertical, 6)
        }
        .buttonStyle(.plain)
    }

    private func scheduleRow(_ item: ScheduleItem) -> some View {
        NavigationLink {
            ScheduleFormView(editing: item)
        } label: {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                RoundedRectangle(cornerRadius: 3, style: .continuous)
                    .fill(item.colorHex.isEmpty ? Color.lumenAccent(item.category.accentKey) : Color(hex: item.colorHex))
                    .frame(width: 4, height: 44)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                    HStack(spacing: LumenSpacing.md) {
                        MetaLabel(systemImage: "calendar", text: LumenText.shortDate(item.date))
                        MetaLabel(systemImage: "clock", text: LumenText.timeRange(item.startMinute, item.endMinute, clock24h: clock24h))
                    }
                    if !item.location.isEmpty || !item.notes.isEmpty {
                        Text([item.location, item.notes].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                    }
                    if !item.tags.isEmpty {
                        Text(item.tags.map { "#\($0)" }.joined(separator: "  "))
                            .font(.caption2)
                            .foregroundStyle(Color.lumenAccent)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .padding(LumenSpacing.md)
            .background(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).fill(Color.lumenSurface))
            .overlay(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .contextMenu {
            Button(role: .destructive) {
                delete(item)
            } label: {
                Label("删除日程", systemImage: "trash")
            }
        }
    }

    private func delete(_ item: ScheduleItem) {
        SyncTombstones.record("schedules", id: item.id)
        context.delete(item)
        try? context.save()
        toast.show("日程已删除")
    }

    private func slotSummary(_ course: Course) -> String {
        let slots = course.orderedSlots
        guard !slots.isEmpty else { return "还没有排课" }
        return slots.prefix(3).map { slot in
            let days = slot.weekdays.sorted().map { ScheduleEngine.weekdaySymbol($0) }.joined(separator: "、")
            return "\(days) · 第 \(slot.startPeriod)-\(slot.endPeriod) 节"
        }.joined(separator: "；")
    }
}
