import SwiftUI
import SwiftData
import Foundation

struct VacationResumptionSummary: Equatable {
    let examTitles: [String]
    let assignmentTitles: [String]

    init(vacation: Vacation, assignments: [Assignment], exams: [Exam]) {
        let cutoff = vacation.endDateTime
        examTitles = exams
            .filter { !$0.done && $0.showOnHome && $0.startDateTime >= cutoff }
            .sorted { $0.startDateTime < $1.startDateTime }
            .map { $0.title.isEmpty ? "未命名考试" : $0.title }
        assignmentTitles = assignments
            .filter { !$0.done && $0.showOnHome && $0.dueDateTime >= cutoff }
            .sorted { $0.dueDateTime < $1.dueDateTime }
            .map { $0.title.isEmpty ? "未命名作业" : $0.title }
    }

    var isEmpty: Bool { examTitles.isEmpty && assignmentTitles.isEmpty }

    var headline: String {
        if isEmpty { return "假期结束后主页暂无待显示的考试或作业" }
        var parts: [String] = []
        if !examTitles.isEmpty { parts.append("考试 \(examTitles.count) 场") }
        if !assignmentTitles.isEmpty { parts.append("作业 \(assignmentTitles.count) 项") }
        return parts.joined(separator: " · ")
    }

    var examPreview: String? {
        preview(examTitles)
    }

    var assignmentPreview: String? {
        preview(assignmentTitles)
    }

    private func preview(_ titles: [String]) -> String? {
        guard !titles.isEmpty else { return nil }
        let shown = titles.prefix(3).joined(separator: "、")
        return titles.count > 3 ? "\(shown) 等" : shown
    }
}

enum VacationPlanStore {
    static func defaultVacationID(for vacations: [Vacation], now: Date = Date()) -> String? {
        if let active = vacations.first(where: { $0.isActive(now: now) }) {
            return active.id
        }
        if let upcoming = vacations
            .filter({ $0.isEnabled && $0.startDateTime > now })
            .sorted(by: { $0.startDate < $1.startDate })
            .first {
            return upcoming.id
        }
        if let latestEnabled = vacations
            .filter(\.isEnabled)
            .sorted(by: { $0.startDate > $1.startDate })
            .first {
            return latestEnabled.id
        }
        return vacations.sorted(by: { $0.startDate > $1.startDate }).first?.id
    }

    static func scheduleDays(for vacation: Vacation, now: Date = Date()) -> [Date] {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let vacationStart = calendar.startOfDay(for: min(vacation.startDate, vacation.endDate))
        let vacationEnd = calendar.startOfDay(for: max(vacation.startDate, vacation.endDate))
        var cursor = max(today, vacationStart)
        var days: [Date] = []
        while cursor <= vacationEnd, days.count < 366 {
            days.append(cursor)
            guard let next = calendar.date(byAdding: .day, value: 1, to: cursor) else { break }
            cursor = next
        }
        return days
    }

    @discardableResult
    static func generate(
        vacation: Vacation,
        template: VacationPlanTemplate,
        title: String,
        totalAmount: Int,
        focusName: String,
        startMinute: Int,
        context: ModelContext,
        now: Date = Date()
    ) -> VacationPlan? {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanFocus = focusName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty, totalAmount > 0 else { return nil }
        let days = scheduleDays(for: vacation, now: now)
        guard let firstDay = days.first, let lastDay = days.last else { return nil }

        let quota = template.quota(totalAmount: totalAmount, dayCount: days.count)
        let effectiveStart = min(max(startMinute, 0), max(0, 24 * 60 - quota.durationMinutes))
        let effectiveEnd = min(effectiveStart + quota.durationMinutes, 24 * 60)

        let plan = VacationPlan(
            vacationID: vacation.id,
            template: template,
            title: cleanTitle,
            totalAmount: totalAmount,
            dailyAmount: quota.dailyAmount,
            unit: template.unit,
            focusName: cleanFocus,
            startDate: firstDay,
            endDate: lastDay,
            startMinute: effectiveStart,
            durationMinutes: quota.durationMinutes
        )
        context.insert(plan)

        var tags = ["假期计划"]
        let vacationName = vacation.name.trimmingCharacters(in: .whitespacesAndNewlines)
        if !vacationName.isEmpty {
            tags.append(vacationName)
        }
        tags.append(template.title)
        if !cleanFocus.isEmpty {
            tags.append(cleanFocus)
        }

        for (index, day) in days.enumerated() {
            let titleText: String
            switch template {
            case .reading:
                titleText = "\(cleanTitle) · \(quota.dailyAmount)页"
            case .vocabulary:
                titleText = "\(cleanTitle) · \(quota.dailyAmount)词"
            case .review, .project:
                titleText = "\(cleanTitle) · \(quota.dailyAmount)分钟"
            }

            var noteParts = [
                "假期计划 · 第 \(index + 1)/\(days.count) 天",
                "每日配额 \(quota.dailyAmount) \(template.unit)",
                "总目标 \(totalAmount) \(template.unit)"
            ]
            if !cleanFocus.isEmpty {
                noteParts.append("\(template.supportsDeck ? "词书" : "课程")：\(cleanFocus)")
            }
            noteParts.append("每日时长 \(quota.durationMinutes) 分钟")

            let item = ScheduleItem(
                title: titleText,
                date: day,
                startMinute: effectiveStart,
                endMinute: effectiveEnd,
                notes: noteParts.joined(separator: " · "),
                category: .study,
                source: .manual,
                tags: tags,
                colorHex: template.colorHex,
                vacationPlanID: plan.id
            )
            context.insert(item)
        }

        try? context.save()
        return plan
    }

    @discardableResult
    static func delete(_ plan: VacationPlan, context: ModelContext) -> Int {
        let items = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
        var count = 0
        for item in items where item.vacationPlanID == plan.id {
            context.delete(item)
            count += 1
        }
        context.delete(plan)
        try? context.save()
        return count
    }

    static func deleteAll(for vacation: Vacation, context: ModelContext) -> (plans: Int, schedules: Int) {
        let allPlans = (try? context.fetch(FetchDescriptor<VacationPlan>())) ?? []
        let plans = allPlans.filter { $0.vacationID == vacation.id }
        let planIDs = Set(plans.map(\.id))
        let items = (try? context.fetch(FetchDescriptor<ScheduleItem>())) ?? []
        var scheduleCount = 0
        for item in items {
            guard let planID = item.vacationPlanID, planIDs.contains(planID) else { continue }
            context.delete(item)
            scheduleCount += 1
        }
        for plan in plans {
            context.delete(plan)
        }
        return (plans.count, scheduleCount)
    }
}

// MARK: - Shared holiday picker

private struct VacationToolPicker: View {
    let vacations: [Vacation]
    @Binding var selectedVacationID: String

    private var selectedVacation: Vacation? {
        vacations.first { $0.id == selectedVacationID }
    }

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: "sun.max.fill")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.lumenAmber)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.lumenAmber.opacity(0.16)))

            VStack(alignment: .leading, spacing: 2) {
                Text("当前假期")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
                Picker("选择假期", selection: $selectedVacationID) {
                    ForEach(vacations) { vacation in
                        Text(vacation.name.isEmpty ? "未命名假期" : vacation.name)
                            .tag(vacation.id)
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .tint(Color.lumenInk)
            }

            Spacer(minLength: 0)
            if let selectedVacation {
                Text(selectedVacation.dateRangeLabel)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .multilineTextAlignment(.trailing)
            }
        }
        .lumenCard()
    }
}

// MARK: - Holiday assignment center

struct VacationAssignmentsView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]
    @Query(sort: \Assignment.dueDate) private var assignments: [Assignment]

    @State private var selectedVacationID = ""

    private var selectedVacation: Vacation? {
        vacations.first { $0.id == selectedVacationID }
    }

    private var incompleteAssignments: [Assignment] {
        assignments.filter { !$0.done }
    }

    private var linkedAssignments: [Assignment] {
        guard let vacation = selectedVacation else { return [] }
        return incompleteAssignments
            .filter { $0.vacationID == vacation.id }
            .sorted { $0.dueDateTime < $1.dueDateTime }
    }

    private var holidayDueAssignments: [Assignment] {
        guard let vacation = selectedVacation else { return [] }
        return incompleteAssignments
            .filter { $0.vacationID != vacation.id && vacation.containsDay($0.dueDate) }
            .sorted { $0.dueDateTime < $1.dueDateTime }
    }

    private var restorableCount: Int {
        linkedAssignments.filter(\.hasRestorableVacationDeadline).count
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if vacations.isEmpty {
                    LumenEmptyState(
                        title: "还没有假期",
                        message: "先在假期模式设置里添加一个假期，再把假期期间截止的作业集中处理。",
                        systemImage: "sun.max"
                    )
                    .lumenCard()
                } else {
                    VacationToolPicker(vacations: vacations, selectedVacationID: $selectedVacationID)

                    if let vacation = selectedVacation {
                        summaryCard(vacation)
                        linkedSection(vacation)
                        dueSection(vacation)
                        footerNote
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 140)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("假期作业")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if selectedVacationID.isEmpty {
                selectedVacationID = VacationPlanStore.defaultVacationID(for: vacations) ?? vacations.first?.id ?? ""
            }
        }
        .onChange(of: vacations.map(\.id)) { _, ids in
            if !ids.contains(selectedVacationID) {
                selectedVacationID = VacationPlanStore.defaultVacationID(for: vacations) ?? vacations.first?.id ?? ""
            }
        }
    }

    private func summaryCard(_ vacation: Vacation) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            SectionHeader(
                title: vacation.name.isEmpty ? "假期" : vacation.name,
                subtitle: "\(vacation.dateRangeLabel) · 仅显示未完成作业"
            )
            Text("已关联 \(linkedAssignments.count) 项 · 假期期间截止 \(holidayDueAssignments.count) 项")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)

            VStack(spacing: LumenSpacing.sm) {
                Button {
                    deferAllHolidayAssignments()
                } label: {
                    Label("全部顺延到假期结束（\(holidayDueAssignments.count)）", systemImage: "calendar.badge.clock")
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(holidayDueAssignments.isEmpty)

                Button {
                    restoreAllAssignments()
                } label: {
                    Label("全部恢复原截止时间（\(restorableCount)）", systemImage: "arrow.uturn.backward")
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAmber)
                .disabled(restorableCount == 0)
            }

            Text("顺延会把未完成作业的截止时间改到假期结束，并记录原截止时间；恢复需要之前记录过原截止时间。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .lumenCard()
    }

    private func linkedSection(_ vacation: Vacation) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(
                title: "已关联假期结束 · \(linkedAssignments.count)",
                subtitle: "截止时间跟随假期结束"
            )
            if linkedAssignments.isEmpty {
                Text("还没有作业关联到假期结束。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(LumenSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(linkedAssignments.enumerated()), id: \.element.id) { index, assignment in
                        assignmentRow(
                            assignment,
                            actionTitle: assignment.hasRestorableVacationDeadline ? "恢复原截止" : "解除关联",
                            actionTint: assignment.hasRestorableVacationDeadline ? Color.lumenMint : Color.lumenCoral,
                            action: {
                                if assignment.hasRestorableVacationDeadline {
                                    restoreAssignment(assignment)
                                } else {
                                    unlinkAssignment(assignment)
                                }
                            }
                        )
                        if index < linkedAssignments.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .lumenCard(padding: LumenSpacing.md)
            }
        }
    }

    private func dueSection(_ vacation: Vacation) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(
                title: "假期期间截止 · \(holidayDueAssignments.count)",
                subtitle: "尚未关联假期结束"
            )
            if holidayDueAssignments.isEmpty {
                Text("没有其他在假期期间截止的未完成作业。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(LumenSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(holidayDueAssignments.enumerated()), id: \.element.id) { index, assignment in
                        assignmentRow(
                            assignment,
                            actionTitle: "顺延",
                            actionTint: Color.lumenAccent,
                            action: { deferAssignment(assignment, to: vacation) }
                        )
                        if index < holidayDueAssignments.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .lumenCard(padding: LumenSpacing.md)
            }
        }
    }

    private var footerNote: some View {
        Text("提示：这里的操作会同步更新作业截止时间；已完成的作业不会显示。")
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
            .padding(.horizontal, 2)
    }

    private func assignmentRow(
        _ assignment: Assignment,
        actionTitle: String,
        actionTint: Color,
        action: @escaping () -> Void
    ) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 3) {
                Text(assignment.title.isEmpty ? "未命名作业" : assignment.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                if !assignment.effectiveCourseName.isEmpty {
                    Text(assignment.effectiveCourseName)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                }
                Text("当前截止：\(LumenText.shortDate(assignment.dueDate)) \(LumenText.timeLabel(assignment.dueMinute))")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                if let originalDate = assignment.vacationOriginalDueDate {
                    Text("原截止：\(LumenText.shortDate(originalDate)) \(LumenText.timeLabel(assignment.vacationOriginalDueMinute ?? 23 * 60))")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAmber)
                }
            }
            Spacer(minLength: 0)
            Button(actionTitle, action: action)
                .font(.caption.weight(.semibold))
                .buttonStyle(.bordered)
                .controlSize(.small)
                .tint(actionTint)
        }
        .padding(.vertical, LumenSpacing.sm)
    }

    private func deferAllHolidayAssignments() {
        guard let vacation = selectedVacation else { return }
        let targets = holidayDueAssignments
        guard !targets.isEmpty else { return }
        for assignment in targets {
            assignment.deferToVacationEnd(vacation)
        }
        try? context.save()
        toast.show("已将 \(targets.count) 项作业顺延到假期结束")
        refreshNotifications()
    }

    private func restoreAllAssignments() {
        let targets = linkedAssignments.filter(\.hasRestorableVacationDeadline)
        guard !targets.isEmpty else { return }
        for assignment in targets {
            assignment.restoreVacationDeadline()
        }
        try? context.save()
        toast.show("已恢复 \(targets.count) 项作业的原截止时间")
        refreshNotifications()
    }

    private func deferAssignment(_ assignment: Assignment, to vacation: Vacation) {
        assignment.deferToVacationEnd(vacation)
        try? context.save()
        toast.show("已顺延到假期结束")
        refreshNotifications()
    }

    private func restoreAssignment(_ assignment: Assignment) {
        assignment.restoreVacationDeadline()
        try? context.save()
        toast.show("已恢复原截止时间")
        refreshNotifications()
    }

    private func unlinkAssignment(_ assignment: Assignment) {
        assignment.unlinkVacationKeepingDeadline()
        try? context.save()
        toast.show("已解除假期关联")
        refreshNotifications()
    }

    private func refreshNotifications() {
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
    }
}

// MARK: - Holiday plan templates

struct VacationPlansView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]
    @Query(sort: \VacationPlan.createdAt, order: .reverse) private var plans: [VacationPlan]
    @Query(sort: \ScheduleItem.date) private var schedules: [ScheduleItem]

    @State private var selectedVacationID = ""
    @State private var showEditor = false
    @State private var pendingDelete: VacationPlan?

    private var selectedVacation: Vacation? {
        vacations.first { $0.id == selectedVacationID }
    }

    private var selectedPlans: [VacationPlan] {
        guard let vacation = selectedVacation else { return [] }
        return plans.filter { $0.vacationID == vacation.id }
    }

    private var remainingDays: [Date] {
        guard let vacation = selectedVacation else { return [] }
        return VacationPlanStore.scheduleDays(for: vacation)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if vacations.isEmpty {
                    LumenEmptyState(
                        title: "还没有假期",
                        message: "先在假期模式设置里添加一个假期，再用阅读、复习、单词和项目模板自动生成每日配额。",
                        systemImage: "square.grid.2x2"
                    )
                    .lumenCard()
                } else {
                    VacationToolPicker(vacations: vacations, selectedVacationID: $selectedVacationID)

                    if let vacation = selectedVacation {
                        headerCard(vacation)
                        planList(vacation)
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 140)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("假期计划")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showEditor) {
            if let vacation = selectedVacation {
                NavigationStack {
                    VacationPlanEditorSheet(vacation: vacation)
                }
            }
        }
        .alert("删除这个计划？", isPresented: Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )) {
            Button("删除", role: .destructive) {
                if let plan = pendingDelete {
                    delete(plan)
                }
                pendingDelete = nil
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("计划生成的日程也会一起删除，且无法恢复。")
        }
        .onAppear {
            if selectedVacationID.isEmpty {
                selectedVacationID = VacationPlanStore.defaultVacationID(for: vacations) ?? vacations.first?.id ?? ""
            }
        }
        .onChange(of: vacations.map(\.id)) { _, ids in
            if !ids.contains(selectedVacationID) {
                selectedVacationID = VacationPlanStore.defaultVacationID(for: vacations) ?? vacations.first?.id ?? ""
            }
        }
    }

    private func headerCard(_ vacation: Vacation) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                Image(systemName: "square.grid.2x2")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.lumenAccentSoft))
                VStack(alignment: .leading, spacing: 3) {
                    Text("假期计划模板")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text("选择阅读、复习、单词或项目，自动把总目标拆成每日配额并生成日程。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            HStack(spacing: LumenSpacing.md) {
                Label("可生成 \(remainingDays.count) 天", systemImage: "calendar")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer(minLength: 0)
                Button {
                    showEditor = true
                } label: {
                    Label("新建计划", systemImage: "plus")
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(remainingDays.isEmpty)
            }
            if remainingDays.isEmpty {
                Text("这个假期已经结束，不能再生成新的每日计划；已有计划仍可查看和删除。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            } else {
                Text("计划从今天或假期首日开始，每天生成一条日程；已过去的日期不会补写。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }

    private func planList(_ vacation: Vacation) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "已生成计划 · \(selectedPlans.count)")
            if selectedPlans.isEmpty {
                Text("还没有计划。点击“新建计划”开始安排这个假期。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(LumenSpacing.md)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
            } else {
                ForEach(selectedPlans) { plan in
                    planCard(plan)
                }
            }
        }
    }

    private func planCard(_ plan: VacationPlan) -> some View {
        let count = schedules.filter { $0.vacationPlanID == plan.id }.count
        let template = plan.template
        return VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                Image(systemName: template.symbol)
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(template.accentKey))
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(Color.lumenAccentSoft(template.accentKey))
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(plan.title.isEmpty ? template.defaultTitle : plan.title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    Text("\(template.title)计划 · \(plan.dateRangeLabel)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    if !plan.focusName.isEmpty {
                        Text("\(template.supportsDeck ? "词书" : "课程")：\(plan.focusName)")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                Spacer(minLength: 0)
                Button(role: .destructive) {
                    pendingDelete = plan
                } label: {
                    Image(systemName: "trash")
                        .font(.caption)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("删除计划")
            }
            HStack(spacing: LumenSpacing.md) {
                Label(plan.quotaText, systemImage: "gauge.with.dots.needle.50percent")
                Label(LumenText.timeRange(plan.startMinute, min(plan.startMinute + plan.durationMinutes, 24 * 60)), systemImage: "clock")
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.lumenInkSecondary)
            Text(count > 0 ? "已生成 \(count) 个日程" : "生成的日程已全部被删除")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .lumenCard()
    }

    private func delete(_ plan: VacationPlan) {
        let count = VacationPlanStore.delete(plan, context: context)
        toast.show("计划已删除，同时删除 \(count) 个日程")
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
    }
}

// MARK: - Plan editor

private struct VacationPlanEditorSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]
    @Query(sort: \VocabDeck.name) private var decks: [VocabDeck]

    let vacation: Vacation

    @State private var template: VacationPlanTemplate = .reading
    @State private var title: String
    @State private var totalAmount: Int
    @State private var startMinute: Int
    @State private var focusID: String?

    init(vacation: Vacation) {
        self.vacation = vacation
        _title = State(initialValue: VacationPlanTemplate.reading.defaultTitle)
        _totalAmount = State(initialValue: VacationPlanTemplate.reading.defaultTotalAmount)
        _startMinute = State(initialValue: VacationPlanTemplate.reading.defaultStartMinute)
        _focusID = State(initialValue: nil)
    }

    private var days: [Date] {
        VacationPlanStore.scheduleDays(for: vacation)
    }

    private var dayCount: Int { days.count }

    private var quota: (dailyAmount: Int, durationMinutes: Int) {
        template.quota(totalAmount: totalAmount, dayCount: max(dayCount, 1))
    }

    private var effectiveStartMinute: Int {
        min(max(startMinute, 0), max(0, 24 * 60 - quota.durationMinutes))
    }

    private var selectedFocusName: String {
        if template.supportsCourse,
           let course = courses.first(where: { $0.id == focusID }) {
            return course.name
        }
        if template.supportsDeck,
           let deck = decks.first(where: { $0.id == focusID }) {
            return deck.name
        }
        return ""
    }

    private var canGenerate: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && totalAmount > 0
            && !days.isEmpty
    }

    private var isCappedByDailyLimit: Bool {
        guard template == .review || template == .project, !days.isEmpty else { return false }
        let raw = Int(ceil(Double(max(totalAmount, 1)) / Double(days.count)))
        return raw > 480
    }

    var body: some View {
        Form {
            Section("模板") {
                Picker("计划类型", selection: $template) {
                    ForEach(VacationPlanTemplate.allCases) { item in
                        Label(item.title, systemImage: item.symbol)
                            .tag(item)
                    }
                }
                .pickerStyle(.segmented)
            }

            Section("计划内容") {
                TextField("计划名称", text: $title, prompt: Text(template.defaultTitle))
                HStack(spacing: LumenSpacing.sm) {
                    TextField("总目标", value: $totalAmount, format: .number)
                        .keyboardType(.numberPad)
                    Text(template.unit)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                }

                if template.supportsCourse {
                    if courses.isEmpty {
                        Text("还没有课程，会生成通用复习计划。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        Picker("课程", selection: $focusID) {
                            Text("不指定").tag(String?.none)
                            ForEach(courses) { course in
                                Text(course.name).tag(String?.some(course.id))
                            }
                        }
                        .pickerStyle(.navigationLink)
                    }
                }

                if template.supportsDeck {
                    if decks.isEmpty {
                        Text("还没有词书，会生成通用单词计划。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        Picker("词书", selection: $focusID) {
                            Text("不指定").tag(String?.none)
                            ForEach(decks) { deck in
                                Text(deck.name).tag(String?.some(deck.id))
                            }
                        }
                        .pickerStyle(.navigationLink)
                    }
                }

                DatePicker(
                    "每日开始时间",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: startMinute) },
                        set: { startMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
            }

            Section {
                if days.isEmpty {
                    Text("这个假期已经结束，无法生成新的每日计划。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                } else {
                    LabeledContent("生成范围", value: "\(LumenText.shortDate(days[0])) – \(LumenText.shortDate(days[dayCount - 1]))")
                    LabeledContent("生成天数", value: "\(dayCount) 天")
                    LabeledContent("每日配额", value: "\(quota.dailyAmount) \(template.unit)")
                    LabeledContent("每日时长", value: "\(quota.durationMinutes) 分钟")
                    LabeledContent(
                        "每日时段",
                        value: "\(LumenText.timeLabel(effectiveStartMinute)) – \(LumenText.timeLabel(min(effectiveStartMinute + quota.durationMinutes, 24 * 60)))"
                    )
                    if !selectedFocusName.isEmpty {
                        LabeledContent("关联内容", value: selectedFocusName)
                    }
                    Text("将生成 \(dayCount) 个日程，每天一条。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    if totalAmount <= 0 {
                        Label("总目标需要大于 0", systemImage: "exclamationmark.triangle")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                    if isCappedByDailyLimit {
                        Label("单日时长最多 8 小时；超出部分不会生成额外日程。", systemImage: "info.circle")
                            .font(.caption)
                            .foregroundStyle(Color.lumenAmber)
                    }
                }
            } header: {
                Text("每日配额")
            } footer: {
                Text("计划生成的日程会出现在主页、时间线和全部日程；删除计划时会一起删除这些日程。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("新建假期计划")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("生成") { generate() }
                    .disabled(!canGenerate)
            }
        }
        .onChange(of: template) { _, newValue in
            title = newValue.defaultTitle
            totalAmount = newValue.defaultTotalAmount
            startMinute = newValue.defaultStartMinute
            focusID = nil
        }
        .onChange(of: focusID) { _, _ in
            let focus = selectedFocusName
            guard !focus.isEmpty,
                  title == template.defaultTitle || title.isEmpty else { return }
            switch template {
            case .review:
                title = "\(focus)复习"
            case .vocabulary:
                title = "\(focus)背单词"
            default:
                break
            }
        }
    }

    private func generate() {
        guard canGenerate else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard VacationPlanStore.generate(
            vacation: vacation,
            template: template,
            title: cleanTitle,
            totalAmount: totalAmount,
            focusName: selectedFocusName,
            startMinute: startMinute,
            context: context
        ) != nil else {
            toast.show("无法生成计划，请检查填写内容")
            return
        }
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
        toast.show("已生成 \(dayCount) 个每日日程")
        dismiss()
    }
}
