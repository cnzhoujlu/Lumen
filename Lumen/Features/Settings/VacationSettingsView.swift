import SwiftUI
import SwiftData
import Combine
import Foundation

// MARK: - Home countdown card

struct VacationCountdownCard: View {
    let vacation: Vacation
    var onClose: (() -> Void)? = nil
    var resumption: VacationResumptionSummary? = nil

    @State private var now = Date()

    private var remainingSeconds: Int {
        max(Int(vacation.endDateTime.timeIntervalSince(now)), 0)
    }

    private var countdownText: String {
        let days = remainingSeconds / 86_400
        let hours = (remainingSeconds % 86_400) / 3_600
        let minutes = (remainingSeconds % 3_600) / 60
        let seconds = remainingSeconds % 60
        if days > 0 {
            return "\(days) 天 \(LumenText.two(hours)) 时 \(LumenText.two(minutes)) 分"
        }
        return "\(LumenText.two(hours)) 时 \(LumenText.two(minutes)) 分 \(LumenText.two(seconds)) 秒"
    }

    private var progress: Double {
        let total = max(vacation.endDateTime.timeIntervalSince(vacation.startDateTime), 1)
        let elapsed = min(max(now.timeIntervalSince(vacation.startDateTime), 0), total)
        return elapsed / total
    }

    private var statusLabel: String {
        if now < vacation.startDateTime { return "即将开始" }
        if now > vacation.endDateTime { return "已结束" }
        return "假期模式"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.sm) {
                Image(systemName: "sun.max.fill")
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(Color.lumenAmber)
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.lumenAmber.opacity(0.16)))
                VStack(alignment: .leading, spacing: 2) {
                    Text(statusLabel)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenAmber)
                    Text(vacation.name.isEmpty ? "假期" : vacation.name)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                }
                Spacer(minLength: 0)
                if let onClose {
                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(Color.lumenInkSecondary)
                            .frame(width: 32, height: 32)
                            .background(Circle().fill(Color.lumenSurface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭假期倒计时")
                }
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("距离假期结束")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                Text(countdownText)
                    .font(.system(size: 27, weight: .bold, design: .rounded))
                    .foregroundStyle(Color.lumenInk)
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }

            if let resumption, remainingSeconds > 0, remainingSeconds <= 86_400 {
                resumptionPreview(resumption)
            }

            VStack(alignment: .leading, spacing: 6) {
                GeometryReader { proxy in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.lumenHairline)
                        Capsule()
                            .fill(
                                LinearGradient(
                                    colors: [Color.lumenAmber, Color.lumenCoral],
                                    startPoint: .leading,
                                    endPoint: .trailing
                                )
                            )
                            .frame(width: max(proxy.size.width * progress, 6))
                    }
                }
                .frame(height: 6)
                HStack {
                    Text(vacation.dateRangeLabel)
                    Spacer()
                    Text("共 \(vacation.dayCount) 天")
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .monospacedDigit()
            }
        }
        .padding(LumenSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenAmber.opacity(0.28), lineWidth: 0.8)
        )
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    private func resumptionPreview(_ summary: VacationResumptionSummary) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Label("假期结束后主页将恢复", systemImage: "rectangle.2.swap")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
            Text(summary.headline)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            if let exams = summary.examPreview {
                Text("考试：\(exams)")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let assignments = summary.assignmentPreview {
                Text("作业：\(assignments)")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.lumenSurfaceAlt)
        )
    }
}

// MARK: - Vacation settings

struct VacationSettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]
    @Query private var preferences: [AppPreferences]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]

    @State private var now = Date()
    @State private var showNewVacation = false
    @State private var editingVacation: Vacation?
    @State private var pendingDelete: Vacation?

    private var activeVacation: Vacation? {
        vacations.first { $0.isActive(now: now) }
    }

    private var activeResumption: VacationResumptionSummary? {
        guard let active = activeVacation else { return nil }
        return VacationResumptionSummary(vacation: active, assignments: assignments, exams: exams)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if let active = activeVacation {
                    VacationCountdownCard(vacation: active, resumption: activeResumption)
                } else {
                    noActiveVacationCard
                }

                preferencesCard
                listSection
                if !vacations.isEmpty {
                    toolsSection
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 140)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("假期模式设置")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showNewVacation = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建假期")
            }
        }
        .sheet(isPresented: $showNewVacation) {
            NavigationStack {
                VacationEditorSheet(vacation: nil)
            }
        }
        .sheet(isPresented: Binding(
            get: { editingVacation != nil },
            set: { if !$0 { editingVacation = nil } }
        )) {
            if let vacation = editingVacation {
                NavigationStack {
                    VacationEditorSheet(vacation: vacation)
                }
            }
        }
        .confirmationDialog(
            "删除这个假期？",
            isPresented: Binding(
                get: { pendingDelete != nil },
                set: { if !$0 { pendingDelete = nil } }
            ),
            titleVisibility: .visible
        ) {
            if let vacation = pendingDelete {
                Button("删除“\(vacation.name)”", role: .destructive) {
                    delete(vacation)
                    pendingDelete = nil
                }
            }
            Button("取消", role: .cancel) { pendingDelete = nil }
        } message: {
            Text("已关联的作业会保留当前截止时间并解除关联；该假期的自动学习计划和计划生成的日程也会一起删除。")
        }
        .onReceive(Timer.publish(every: 30, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    private var noActiveVacationCard: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: "calendar.badge.exclamationmark")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 42, height: 42)
                .background(Circle().fill(Color.lumenAccentSoft))
            VStack(alignment: .leading, spacing: 4) {
                Text("当前没有进行中的假期")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Text("新建假期并设置起止时间后，到达时间会自动进入假期模式，不需要每天手动切换。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .lumenCard()
    }

    private var preferencesCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("假期模式行为").font(.headline)
            if let prefs = preferences.first {
                Toggle(
                    "假期期间隐藏考试卡片",
                    isOn: Binding(
                        get: { prefs.vacationHideExamCard },
                        set: {
                            prefs.vacationHideExamCard = $0
                            try? context.save()
                        }
                    )
                )
                Toggle(
                    "主页显示假期卡片",
                    isOn: Binding(
                        get: { prefs.vacationShowOnHome },
                        set: {
                            prefs.vacationShowOnHome = $0
                            try? context.save()
                        }
                    )
                )
                Toggle(
                    "主页显示假期结束倒计时",
                    isOn: Binding(
                        get: { prefs.vacationShowCountdown },
                        set: {
                            prefs.vacationShowCountdown = $0
                            try? context.save()
                        }
                    )
                )
                Text("即使隐藏考试卡片，假期中仍然可以添加考试；一旦假期内出现考试，主页会自动恢复考试卡片。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("正在读取设置…")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .lumenCard()
    }

    private var toolsSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "假期工具", subtitle: "集中处理假期作业与每日计划")
            VStack(spacing: 0) {
                NavigationLink(value: Route.vacationAssignments) {
                    toolRow(
                        title: "假期作业集中管理",
                        subtitle: "顺延到假期结束、一键恢复原截止时间",
                        symbol: "checklist"
                    )
                }
                .buttonStyle(.plain)
                LumenHairline(leading: 0)
                NavigationLink(value: Route.vacationPlans) {
                    toolRow(
                        title: "假期计划模板",
                        subtitle: "阅读、复习、单词、项目自动生成每日配额",
                        symbol: "square.grid.2x2"
                    )
                }
                .buttonStyle(.plain)
            }
            .lumenCard(padding: 0)
        }
    }

    private func toolRow(title: String, subtitle: String, symbol: String) -> some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 36, height: 36)
                .background(Circle().fill(Color.lumenAccentSoft))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(LumenSpacing.md)
        .contentShape(Rectangle())
    }

    private var listSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "我的假期", trailing: "\(vacations.count) 个")
            if vacations.isEmpty {
                LumenEmptyState(
                    title: "还没有假期",
                    message: "在学期之间加入寒假、暑假或小长假，Lumen 会按时间自动切换假期模式。",
                    systemImage: "sun.max",
                    actionTitle: "新建假期",
                    action: { showNewVacation = true }
                )
                .lumenCard()
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(vacations.enumerated()), id: \.element.id) { index, vacation in
                        vacationRow(vacation)
                        if index < vacations.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .lumenCard(padding: 0)
            }
        }
    }

    private func vacationRow(_ vacation: Vacation) -> some View {
        let linkedCount = assignments.filter { $0.vacationID == vacation.id }.count
        return HStack(alignment: .center, spacing: LumenSpacing.md) {
            Button {
                editingVacation = vacation
            } label: {
                HStack(alignment: .top, spacing: LumenSpacing.md) {
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(vacation.isEnabled ? Color.lumenAmber : Color.lumenInkTertiary)
                        .frame(width: 4, height: 42)
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(vacation.name.isEmpty ? "未命名假期" : vacation.name)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            if vacation.isActive(now: now) {
                                Text("进行中")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.lumenAmber.opacity(0.16)))
                                    .foregroundStyle(Color.lumenAmber)
                            }
                        }
                        Text("\(vacation.dateRangeLabel) · 共 \(vacation.dayCount) 天")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .monospacedDigit()
                        if linkedCount > 0 {
                            Text("\(linkedCount) 个作业关联到假期结束")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenAmber)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
            .buttonStyle(.plain)

            Toggle("", isOn: Binding(
                get: { vacation.isEnabled },
                set: {
                    vacation.isEnabled = $0
                    vacation.updatedAt = .now
                    try? context.save()
                    Task {
                        await LumenNotificationService.shared.refresh(context: context)
                    }
                }
            ))
            .labelsHidden()
            .tint(Color.lumenAmber)

            Button {
                pendingDelete = vacation
            } label: {
                Image(systemName: "trash")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenCoral)
                    .frame(width: 32, height: 32)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("删除假期")
        }
        .padding(LumenSpacing.md)
    }

    private func delete(_ vacation: Vacation) {
        if let assignments = try? context.fetch(FetchDescriptor<Assignment>()) {
            for assignment in assignments where assignment.vacationID == vacation.id {
                assignment.unlinkVacationKeepingDeadline()
            }
        }
        _ = VacationPlanStore.deleteAll(for: vacation, context: context)
        context.delete(vacation)
        try? context.save()
        toast.show("假期已删除")
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
    }
}

// MARK: - Vacation editor

private struct VacationEditorSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query private var assignments: [Assignment]

    let vacation: Vacation?

    @State private var name = ""
    @State private var startDate = Date()
    @State private var endDate = Date()
    @State private var startMinute = 0
    @State private var endMinute = 23 * 60 + 59
    @State private var isEnabled = true

    init(vacation: Vacation?) {
        self.vacation = vacation
        let calendar = Calendar.current
        _name = State(initialValue: vacation?.name ?? "假期")
        _startDate = State(initialValue: vacation?.startDate ?? calendar.startOfDay(for: Date()))
        _endDate = State(initialValue: vacation?.endDate ?? calendar.date(byAdding: .day, value: 7, to: calendar.startOfDay(for: Date())) ?? Date())
        _startMinute = State(initialValue: vacation?.startMinute ?? 0)
        _endMinute = State(initialValue: vacation?.endMinute ?? 23 * 60 + 59)
        _isEnabled = State(initialValue: vacation?.isEnabled ?? true)
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && computedEnd > computedStart
    }

    private var computedStart: Date {
        Calendar.current.date(byAdding: .minute, value: startMinute, to: Calendar.current.startOfDay(for: startDate)) ?? startDate
    }

    private var computedEnd: Date {
        Calendar.current.date(byAdding: .minute, value: endMinute, to: Calendar.current.startOfDay(for: endDate)) ?? endDate
    }

    var body: some View {
        Form {
            Section("假期信息") {
                TextField("假期名称", text: $name, prompt: Text("例如：2027 寒假"))
            }

            Section {
                DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                DatePicker(
                    "开始时间",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: startMinute) },
                        set: { startMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
                DatePicker(
                    "结束时间",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: endMinute) },
                        set: { endMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                if computedEnd <= computedStart {
                    Label("结束时间需要晚于开始时间", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                }
            } header: {
                Text("起止时间")
            } footer: {
                Text("假期模式会在这段时间内自动生效。开始前和结束后，考试卡片会按正常学期显示。")
            }

            Section {
                Toggle("启用假期模式", isOn: $isEnabled)
            } footer: {
                Text("关闭后这段假期会保留在列表里，但不会触发主页的假期模式规则。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(vacation == nil ? "新建假期" : "编辑假期")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
                    .disabled(!canSave)
            }
        }
    }

    private func save() {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canSave else { return }
        let target: Vacation
        if let vacation {
            target = vacation
        } else {
            target = Vacation()
            context.insert(target)
        }
        target.name = trimmed
        target.startDate = Calendar.current.startOfDay(for: startDate)
        target.endDate = Calendar.current.startOfDay(for: endDate)
        target.startMinute = startMinute
        target.endMinute = endMinute
        target.isEnabled = isEnabled
        target.updatedAt = .now

        // A linked assignment follows the vacation end automatically. This is
        // what makes "假期结束时提交" survive later edits to the holiday window.
        for assignment in assignments where assignment.vacationID == target.id {
            assignment.dueDate = Calendar.current.startOfDay(for: target.endDate)
            assignment.dueMinute = target.endMinute
            assignment.updatedAt = .now
        }

        try? context.save()
        toast.show(vacation == nil ? "假期已创建" : "假期已更新")
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
        dismiss()
    }
}
