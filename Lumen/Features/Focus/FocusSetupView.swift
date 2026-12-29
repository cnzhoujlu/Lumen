import SwiftUI
import SwiftData

// MARK: - Focus setup

struct FocusSetupView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \Course.name) private var courses: [Course]
    @Query(sort: \ScheduleItem.date) private var schedules: [ScheduleItem]
    @Query private var preferences: [AppPreferences]

    @State private var source: Source = .free
    @State private var selectedCourseID: String?
    @State private var selectedScheduleID: String?
    @State private var plannedMinutes = 45
    @State private var showSession = false
    @State private var launch = FocusLaunch(title: "自由专注", kind: "free", linkedID: "")
    @State private var summaryID: String?
    @State private var showSummary = false

    private enum Source: String, CaseIterable, Identifiable {
        case free = "自由专注"
        case course = "课程"
        case study = "学习日程"
        var id: String { rawValue }
    }

    private var studySchedules: [ScheduleItem] {
        schedules.filter { $0.category == .study && $0.date >= Calendar.current.startOfDay(for: .now) }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                intro
                sourcePicker

                if source == .course { coursePicker }
                if source == .study {
                    if studySchedules.isEmpty {
                        Text("暂无标注为“学习”的日程。可以在日程表单里把类别设为学习。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lumenCard()
                    } else {
                        studyPicker
                    }
                }

                durationCard
                startButton

                NavigationLink(value: Route.focusSettings) {
                    Label("专注模式设置", systemImage: "slider.horizontal.3")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("专注模式")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if let prefs = preferences.first {
                plannedMinutes = prefs.focusPlanMinutes
            }
        }
        .fullScreenCover(isPresented: $showSession) {
            FocusRunView(launch: launch, plannedMinutes: plannedMinutes) { id in
                showSession = false
                summaryID = id
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                    showSummary = true
                }
            }
        }
        .navigationDestination(isPresented: $showSummary) {
            if let summaryID {
                FocusSummaryView(sessionID: summaryID)
            }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Image(systemName: "moon.stars.fill")
                    .foregroundStyle(Color.lumenViolet)
                Text("横屏待机式专注")
                    .font(.headline)
            }
            Text("把 iPhone 横过来，左侧看最近作业，中间是时间和当前事项，右侧是最近考试。三个位置都可以在设置里换成你需要的组件。")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .lumenCard()
    }

    private var sourcePicker: some View {
        Picker("专注对象", selection: $source) {
            ForEach(Source.allCases) { Text($0.rawValue).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    private var coursePicker: some View {
        VStack(alignment: .leading, spacing: 0) {
            if courses.isEmpty {
                Text("还没有课程。先在课程设置里添加课程。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .padding()
            } else {
                ForEach(courses) { course in
                    Button {
                        selectedCourseID = course.id
                    } label: {
                        HStack {
                            Text(course.name)
                                .foregroundStyle(Color.lumenInk)
                            Spacer()
                            if selectedCourseID == course.id {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if course.id != courses.last?.id { LumenHairline() }
                }
            }
        }
        .lumenCard(padding: LumenSpacing.md)
    }

    private var studyPicker: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(studySchedules) { item in
                Button {
                    selectedScheduleID = item.id
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title).foregroundStyle(Color.lumenInk)
                            Text(item.date.formatted(date: .abbreviated, time: .omitted) + " · " + timeLabel(item))
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer()
                        if selectedScheduleID == item.id {
                            Image(systemName: "checkmark.circle.fill")
                                .foregroundStyle(Color.lumenAccent)
                        }
                    }
                    .padding(.vertical, 10)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                if item.id != studySchedules.last?.id { LumenHairline() }
            }
        }
        .lumenCard(padding: LumenSpacing.md)
    }

    private var durationCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Stepper(value: $plannedMinutes, in: 10...180, step: 5) {
                LabeledContent("计划时长", value: "\(plannedMinutes) 分钟")
            }
            Text("达成线为计划的 70%；结束后会记录专注、失焦和失焦次数。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .lumenCard()
    }

    private var startButton: some View {
        Button {
            start()
        } label: {
            Label("开始专注", systemImage: "play.fill")
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 52)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.lumenAccent)
        .disabled(!canStart)
    }

    private var canStart: Bool {
        switch source {
        case .free: return true
        case .course: return selectedCourseID != nil
        case .study: return selectedScheduleID != nil
        }
    }

    private func timeLabel(_ item: ScheduleItem) -> String {
        String(format: "%02d:%02d–%02d:%02d", item.startMinute / 60, item.startMinute % 60, item.endMinute / 60, item.endMinute % 60)
    }

    private func start() {
        switch source {
        case .free:
            launch = FocusLaunch(title: "自由专注", kind: "free", linkedID: "")
        case .course:
            guard let course = courses.first(where: { $0.id == selectedCourseID }) else { return }
            launch = FocusLaunch(title: course.name, kind: "course", linkedID: course.id)
        case .study:
            guard let item = schedules.first(where: { $0.id == selectedScheduleID }) else { return }
            launch = FocusLaunch(title: item.title, kind: "study", linkedID: item.id)
        }
        showSession = true
    }
}

// MARK: - Focus settings

struct FocusSettingsView: View {
    @Query private var preferences: [AppPreferences]

    var body: some View {
        Group {
            if let prefs = preferences.first {
                FocusSettingsForm(prefs: prefs)
            } else {
                ProgressView()
            }
        }
        .navigationTitle("专注模式设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}

private struct FocusSettingsForm: View {
    @Environment(\.modelContext) private var context
    @Bindable var prefs: AppPreferences
    @State private var newReason = ""

    var body: some View {
        Form {
            Section {
                Stepper(value: $prefs.focusPlanMinutes, in: 10...180, step: 5) {
                    LabeledContent("默认计划时长", value: "\(prefs.focusPlanMinutes) 分钟")
                }
                Stepper(value: $prefs.focusGlobalGraceSeconds, in: 0...120, step: 5) {
                    LabeledContent("回焦宽限", value: "\(prefs.focusGlobalGraceSeconds) 秒")
                }
                Stepper(value: $prefs.focusBreakSeconds, in: 10...600, step: 10) {
                    LabeledContent("记一次失焦", value: "\(prefs.focusBreakSeconds) 秒")
                }
                Toggle("回焦时询问这次算不算", isOn: $prefs.focusAutoForgive)
            } header: {
                Text("时长与判定")
            } footer: {
                Text("离开不超过回焦宽限不计入失焦；超过“记一次失焦”阈值才累计一次。")
            }

            Section {
                Picker("左侧组件", selection: $prefs.focusLeftWidget) {
                    ForEach(FocusWidgetKind.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("中间组件", selection: $prefs.focusCenterWidget) {
                    ForEach(FocusWidgetKind.allCases) { Text($0.title).tag($0.rawValue) }
                }
                Picker("右侧组件", selection: $prefs.focusRightWidget) {
                    ForEach(FocusWidgetKind.allCases) { Text($0.title).tag($0.rawValue) }
                }
            } header: {
                Text("待机界面组件")
            } footer: {
                Text("默认：左侧最近作业、中间时钟、右侧最近考试。")
            }

            Section {
                Toggle("24 小时制", isOn: $prefs.focusClock24h)
                Toggle("时钟显示秒", isOn: $prefs.focusShowSeconds)
                Picker("强调色", selection: $prefs.focusAccentKey) {
                    Text("蓝色").tag("blue")
                    Text("薄荷").tag("mint")
                    Text("紫色").tag("violet")
                    Text("琥珀").tag("amber")
                }
                Picker("背景", selection: $prefs.focusBackgroundKey) {
                    Text("午夜").tag("midnight")
                    Text("海洋").tag("ocean")
                    Text("森林").tag("forest")
                }
            } header: {
                Text("待机外观")
            }

            Section {
                ForEach(prefs.focusReasons.indices, id: \.self) { index in
                    TextField(
                        "失焦理由",
                        text: Binding(
                            get: { prefs.focusReasons[index] },
                            set: { prefs.focusReasons[index] = $0 }
                        )
                    )
                }
                .onDelete { offsets in
                    prefs.focusReasons.remove(atOffsets: offsets)
                }
                HStack {
                    TextField("新增预制理由", text: $newReason)
                    Button("添加") {
                        let value = newReason.trimmingCharacters(in: .whitespaces)
                        guard !value.isEmpty else { return }
                        prefs.focusReasons.append(value)
                        newReason = ""
                    }
                }
            } header: {
                Text("失焦理由选项")
            } footer: {
                Text("回焦时可以一键选择，也可以自己输入。这些理由只保存在本机。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .onChange(of: prefs.focusPlanMinutes) { _, _ in persistFocus() }
        .onChange(of: prefs.focusGlobalGraceSeconds) { _, _ in persistFocus() }
        .onChange(of: prefs.focusBreakSeconds) { _, _ in persistFocus() }
        .onChange(of: prefs.focusAutoForgive) { _, _ in persistFocus() }
        .onChange(of: prefs.focusLeftWidget) { _, _ in persistFocus() }
        .onChange(of: prefs.focusCenterWidget) { _, _ in persistFocus() }
        .onChange(of: prefs.focusRightWidget) { _, _ in persistFocus() }
        .onChange(of: prefs.focusClock24h) { _, _ in persistFocus() }
        .onChange(of: prefs.focusShowSeconds) { _, _ in persistFocus() }
        .onChange(of: prefs.focusAccentKey) { _, _ in persistFocus() }
        .onChange(of: prefs.focusBackgroundKey) { _, _ in persistFocus() }
        .onDisappear {
            persistFocus()
        }
    }

    private func persistFocus() {
        prefs.updatedAt = .now
        try? context.save()
    }
}

// MARK: - Summary

struct FocusSummaryView: View {
    let sessionID: String
    @Environment(\.dismiss) private var dismiss
    @Query private var sessions: [FocusSessionRecord]

    private var session: FocusSessionRecord? {
        sessions.first { $0.id == sessionID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if let session {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(session.completed ? "这次专注达成" : "这次专注已结束")
                            .font(.title3.weight(.bold))
                        Text(session.title)
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenInkSecondary)
                        Text(session.startedAt.formatted(date: .abbreviated, time: .shortened))
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .lumenCard()

                    HStack(spacing: LumenSpacing.md) {
                        metric("专注", focusClock(Double(session.focusedSeconds)), Color.lumenMint)
                        metric("失焦", focusClock(Double(session.awaySeconds)), Color.lumenCoral)
                        metric("失焦次数", "\(session.breaks)", Color.lumenViolet)
                    }

                    if !session.reasons.isEmpty {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("失焦理由").font(.headline)
                            Text(session.reasons)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        .lumenCard()
                    }

                    Button {
                        dismiss()
                    } label: {
                        Text("完成")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 50)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                } else {
                    ProgressView()
                }
            }
            .padding(LumenSpacing.lg)
        }
        .background(LumenBackground())
        .navigationTitle("专注统计")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func metric(_ title: String, _ value: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(Color.lumenInkSecondary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(color)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }
}
