import SwiftUI
import SwiftData

struct StudyMultiSelectOption: Identifiable, Hashable {
    let id: String
    let label: String
}

struct StudyMultiSelectMenu: View {
    let title: String
    let options: [StudyMultiSelectOption]
    @Binding var selection: Set<String>
    var emptySummary = "不限制"

    private var summary: String {
        if selection.isEmpty { return emptySummary }
        let labels = options.filter { selection.contains($0.id) }.map(\.label)
        if labels.isEmpty { return "\(selection.count) 项" }
        if labels.count <= 2 { return labels.joined(separator: "、") }
        return "\(labels.count) 项"
    }

    var body: some View {
        Menu {
            if options.isEmpty {
                Text("暂无可选项")
            } else {
                ForEach(options) { option in
                    Button {
                        if selection.contains(option.id) {
                            selection.remove(option.id)
                        } else {
                            selection.insert(option.id)
                        }
                    } label: {
                        Label(
                            option.label,
                            systemImage: selection.contains(option.id) ? "checkmark.circle.fill" : "circle"
                        )
                    }
                }
                if !selection.isEmpty {
                    Divider()
                    Button("清除选择") { selection.removeAll() }
                }
            }
        } label: {
            HStack(spacing: 8) {
                Text(title)
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 8)
                Text(summary)
                    .foregroundStyle(selection.isEmpty ? Color.lumenInkTertiary : Color.lumenAccent)
                    .lineLimit(1)
                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }
}

struct QuizSetupView: View {
    let lockedCourseName: String?
    let lockedSource: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query private var questions: [StudyQuestion]
    @Query private var records: [StudyQuizRecord]
    @Query private var mistakes: [Mistake]

    @State private var config: StudyQuizConfig
    @State private var questionCountText = ""
    @State private var sessionRecordID: String?
    @State private var showSession = false
    @State private var validationMessage: String?

    init(lockedCourseName: String? = nil, lockedSource: String? = nil) {
        self.lockedCourseName = lockedCourseName
        self.lockedSource = lockedSource
        var initial = StudyQuizConfig()
        if let lockedCourseName {
            initial.courseNames = [lockedCourseName]
        }
        if let lockedSource, !lockedSource.isEmpty {
            initial.sources = [lockedSource]
        }
        _config = State(initialValue: initial)
    }

    private var stats: [String: StudyQuestionStats] {
        StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
    }

    private var eligibleQuestions: [StudyQuestion] {
        StudyQuizSessionFactory.filteredQuestionsForConfig(questions, config: config, stats: stats, mistakes: mistakes)
    }

    private var courseOptions: [StudyMultiSelectOption] {
        StudyQuizTitle.uniqueNames(
            questions.map { $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) }
        ).map { StudyMultiSelectOption(id: $0, label: $0) }
    }

    private var sourceOptions: [StudyMultiSelectOption] {
        let pool = config.courseNames.isEmpty
            ? questions
            : questions.filter {
                config.courseNames.contains($0.courseName.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        return StudyQuizTitle.uniqueNames(pool.map(\.source)).map { StudyMultiSelectOption(id: $0, label: $0) }
    }

    private var tagOptions: [StudyMultiSelectOption] {
        let pool = config.courseNames.isEmpty
            ? questions
            : questions.filter {
                config.courseNames.contains($0.courseName.trimmingCharacters(in: .whitespacesAndNewlines))
            }
        let names = StudyQuizTitle.uniqueNames(pool.flatMap(\.tags))
        return names.map { StudyMultiSelectOption(id: $0, label: $0) }
    }

    private var typeOptions: [StudyMultiSelectOption] {
        StudyQuestionType.allCases.map { StudyMultiSelectOption(id: $0.rawValue, label: $0.label) }
    }

    private var classicOptions: [StudyMultiSelectOption] {
        StudyClassicLevel.allCases.map { StudyMultiSelectOption(id: $0.rawValue, label: $0.label) }
    }

    private var questionCountValue: Int? {
        let trimmed = questionCountText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return Int(trimmed)
    }

    private var orderedEligible: [StudyQuestion] {
        switch config.order {
        case "random":
            return eligibleQuestions.sorted { $0.id < $1.id }
        case "createdAt":
            return StudyQuizSessionFactory.sortQuestions(eligibleQuestions, key: .createdAt, descending: false, stats: stats)
        case "classic":
            return StudyQuizSessionFactory.sortQuestions(eligibleQuestions, key: .classic, descending: true, stats: stats)
        case "difficulty":
            return StudyQuizSessionFactory.sortQuestions(eligibleQuestions, key: .difficulty, descending: false, stats: stats)
        default:
            return eligibleQuestions
        }
    }

    private var previewQuestions: [StudyQuestion] {
        if let count = questionCountValue, count > 0 {
            return Array(orderedEligible.prefix(min(count, 300)))
        }
        return orderedEligible
    }

    private var defaultTitlePreview: String {
        StudyQuizTitle.selfTestDefault(
            sources: previewQuestions.map(\.source),
            courses: previewQuestions.map(\.courseName)
        )
    }

    private var validationError: String? {
        if eligibleQuestions.isEmpty { return "当前条件下没有可用题目" }
        if let value = questionCountValue, value < 1 || value > 300 {
            return "题数必须是 1–300 的正整数，留空表示全部"
        }
        if !questionCountText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, questionCountValue == nil {
            return "题数必须是正整数"
        }
        if let min = config.minDifficulty, let max = config.maxDifficulty, min > max {
            return "难度下限不能大于上限"
        }
        if !config.minReviewIndex.isFinite
            || config.minReviewIndex < 1
            || config.minReviewIndex > 1_000_000_000 {
            return "复习指数必须在 1 到 1000000000 之间"
        }
        if let minutes = config.timeLimitMinutes, minutes < 1 || minutes > 1440 {
            return "限时必须在 1–1440 分钟之间"
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let lockedCourseName {
                        LabeledContent("课程", value: lockedCourseName.isEmpty ? "未归属课程" : lockedCourseName)
                    } else {
                        StudyMultiSelectMenu(
                            title: "课程",
                            options: courseOptions,
                            selection: Binding(
                                get: { Set(config.courseNames) },
                                set: { config.courseNames = Array($0).sorted() }
                            ),
                            emptySummary: "全部课程"
                        )
                    }
                    if let lockedSource, !lockedSource.isEmpty {
                        LabeledContent("来源", value: lockedSource)
                    } else {
                        StudyMultiSelectMenu(
                            title: "来源",
                            options: sourceOptions,
                            selection: Binding(
                                get: { Set(config.sources) },
                                set: { config.sources = Array($0).sorted() }
                            ),
                            emptySummary: "全部来源"
                        )
                    }
                    if lockedCourseName != nil || lockedSource != nil {
                        Text("本轮已锁定当前课程/来源范围。")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                } header: {
                    Text("自测范围")
                }

                Section {
                    StudyMultiSelectMenu(
                        title: "题型",
                        options: typeOptions,
                        selection: Binding(
                            get: { Set(config.types) },
                            set: { config.types = Array($0).sorted() }
                        ),
                        emptySummary: "全部题型"
                    )
                    StudyMultiSelectMenu(
                        title: "经典度",
                        options: classicOptions,
                        selection: Binding(
                            get: { Set(config.classicLevels) },
                            set: { config.classicLevels = Array($0).sorted() }
                        ),
                        emptySummary: "全部经典度"
                    )
                    Picker("最低难度", selection: $config.minDifficulty) {
                        Text("不限").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value)").tag(Optional(value))
                        }
                    }
                    Picker("最高难度", selection: $config.maxDifficulty) {
                        Text("不限").tag(Optional<Int>.none)
                        ForEach(1...5, id: \.self) { value in
                            Text("\(value)").tag(Optional(value))
                        }
                    }
                    TextField("复习指数至少", value: $config.minReviewIndex, format: .number)
                        .keyboardType(.decimalPad)
                    Picker("作答状态", selection: $config.answerStatus) {
                        Text("全部").tag("all")
                        Text("未练过").tag("unattempted")
                        Text("答错过").tag("wrong")
                        Text("收藏").tag("favorite")
                    }
                    StudyMultiSelectMenu(
                        title: "标签/知识点",
                        options: tagOptions,
                        selection: Binding(
                            get: { Set(config.tags) },
                            set: { config.tags = Array($0).sorted() }
                        ),
                        emptySummary: "全部标签"
                    )
                } header: {
                    Text("筛选")
                } footer: {
                    Text("当前符合条件的题目：\(eligibleQuestions.count) 道")
                        .foregroundStyle(Color.lumenAccent)
                }

                Section {
                    HStack(spacing: 8) {
                        TextField("全部", text: $questionCountText)
                            .keyboardType(.numberPad)
                        Text("题")
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    HStack(spacing: 8) {
                        ForEach([10, 20, 50], id: \.self) { value in
                            Button("\(value)") { questionCountText = "\(value)" }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        Button("全部") { questionCountText = "" }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    Picker("题目顺序", selection: $config.order) {
                        Text("随机").tag("random")
                        Text("添加时间").tag("createdAt")
                        Text("经典度").tag("classic")
                        Text("难度").tag("difficulty")
                    }
                    Toggle("选项乱序", isOn: $config.shuffleOptions)
                } header: {
                    Text("题量与顺序")
                }

                Section {
                    Toggle(
                        "限制总时长",
                        isOn: Binding(
                            get: { config.timeLimitMinutes != nil },
                            set: { enabled in
                                config.timeLimitMinutes = enabled ? 30 : nil
                            }
                        )
                    )
                    if let minutes = config.timeLimitMinutes {
                        Stepper("限时 \(minutes) 分钟", value: Binding(
                            get: { config.timeLimitMinutes ?? 30 },
                            set: { config.timeLimitMinutes = $0 }
                        ), in: 1...1440)
                    }
                    Picker("判题方式", selection: $config.gradingMode) {
                        Text("立即判断").tag("immediate")
                        Text("结束后统一判断").tag("after")
                    }
                    .pickerStyle(.segmented)
                    Toggle("自动把答错/未答题加入错题本", isOn: $config.autoAddMistakes)
                } header: {
                    Text("限时与判题")
                }

                Section {
                    HStack {
                        Text("默认标题预览")
                        Spacer()
                        Text(defaultTitlePreview)
                            .foregroundStyle(Color.lumenAccent)
                            .lineLimit(1)
                    }
                    Text("如果只有 1 个来源，标题使用来源；否则使用课程名；没有课程时使用“自测”。")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                } header: {
                    Text("标题")
                }

                if let message = validationError ?? validationMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }

                Section {
                    Button {
                        startSelfTest()
                    } label: {
                        Label("开始自测", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(validationError != nil)
                }
            }
            .navigationTitle("自测设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .fullScreenCover(isPresented: $showSession) {
                if let sessionRecordID {
                    QuizSessionView(recordID: sessionRecordID, onReturnHome: {
                        showSession = false
                        dismiss()
                    })
                }
            }
        }
    }

    private func startSelfTest() {
        guard validationError == nil else { return }
        var selected = orderedEligible
        if config.order == "random" { selected.shuffle() }
        if let count = questionCountValue {
            selected = Array(selected.prefix(min(count, selected.count)))
        }
        guard !selected.isEmpty else {
            validationMessage = "当前条件下没有可用题目"
            return
        }
        var finalConfig = config
        finalConfig.questionCount = selected.count
        let snapshots = StudyQuizSessionFactory.snapshots(for: selected)
        let defaultTitle = StudyQuizTitle.selfTestDefault(
            sources: selected.map(\.source),
            courses: selected.map(\.courseName)
        )
        let record = StudyQuizSessionFactory.createRecord(
            context: context,
            kind: "self-test",
            config: finalConfig,
            questionIDs: selected.map(\.id),
            snapshots: snapshots,
            defaultTitle: defaultTitle
        )
        sessionRecordID = record.id
        showSession = true
    }
}
