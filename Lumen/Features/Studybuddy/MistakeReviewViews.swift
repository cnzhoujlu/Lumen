import SwiftUI
import SwiftData

struct MistakeReviewSetupView: View {
    let lockedCourseName: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \Mistake.createdAt, order: .reverse) private var mistakes: [Mistake]

    @State private var includeMastered = false
    @State private var sortMode = "recentWrong"
    @State private var countText = ""
    @State private var limitTime = false
    @State private var timeLimitMinutes = 30
    @State private var shuffleOptions = true
    @State private var showSession = false
    @State private var sessionRecordID: String?
    @State private var errorMessage: String?

    init(lockedCourseName: String? = nil) {
        self.lockedCourseName = lockedCourseName
    }

    private var pool: [Mistake] {
        mistakes.filter { mistake in
            let courseMatches: Bool
            if let lockedCourseName {
                courseMatches = mistake.effectiveCourseName.trimmingCharacters(in: .whitespacesAndNewlines) == lockedCourseName
            } else {
                courseMatches = true
            }
            return courseMatches && (includeMastered || mistake.masteredAt == nil)
        }
    }

    private var orderedPool: [Mistake] {
        switch sortMode {
        case "recentWrong":
            return pool.sorted { ($0.lastWrongAt ?? $0.lastReviewedAt) > ($1.lastWrongAt ?? $1.lastReviewedAt) }
        case "wrongCount":
            return pool.sorted {
                let left = max($0.wrongCount, $0.reviewCount - $0.correctCount)
                let right = max($1.wrongCount, $1.reviewCount - $1.correctCount)
                if left != right { return left > right }
                return $0.createdAt > $1.createdAt
            }
        case "createdAt":
            return pool.sorted { $0.createdAt > $1.createdAt }
        default:
            return pool.sorted { $0.id < $1.id }
        }
    }

    private var countValue: Int? {
        let trimmed = countText.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { return nil }
        return Int(trimmed)
    }

    private var validationError: String? {
        if pool.isEmpty { return "当前范围内没有可选择复习的错题" }
        if let value = countValue, value < 1 || value > 300 {
            return "题数必须是 1–300 的正整数，留空表示全部"
        }
        if !countText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, countValue == nil {
            return "题数必须是正整数"
        }
        if timeLimitMinutes < 1 || timeLimitMinutes > 1440 {
            return "限时必须在 1–1440 分钟之间"
        }
        return nil
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if let lockedCourseName {
                        LabeledContent("课程范围", value: lockedCourseName.isEmpty ? "未归属课程" : lockedCourseName)
                    }
                    Picker("复习范围", selection: $includeMastered) {
                        Text("仅待复习").tag(false)
                        Text("全部（含已掌握）").tag(true)
                    }
                    .pickerStyle(.segmented)
                    Text("当前可用错题：\(pool.count)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenAccent)
                } header: {
                    Text("范围")
                }

                Section {
                    Picker("排序", selection: $sortMode) {
                        Text("最近答错").tag("recentWrong")
                        Text("错误次数").tag("wrongCount")
                        Text("加入时间").tag("createdAt")
                        Text("随机").tag("random")
                    }
                    HStack(spacing: 8) {
                        TextField("全部", text: $countText)
                            .keyboardType(.numberPad)
                        Text("题")
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    HStack(spacing: 6) {
                        ForEach([10, 20, 30, 50, 100], id: \.self) { value in
                            Button("\(value)") { countText = "\(value)" }
                                .buttonStyle(.bordered)
                                .controlSize(.small)
                        }
                        Button("全部") { countText = "" }
                            .buttonStyle(.bordered)
                            .controlSize(.small)
                    }
                    Toggle("选项乱序", isOn: $shuffleOptions)
                } header: {
                    Text("题量与顺序")
                }

                Section {
                    Toggle("限制总时长", isOn: $limitTime)
                    if limitTime {
                        Stepper("限时 \(timeLimitMinutes) 分钟", value: $timeLimitMinutes, in: 1...1440)
                    }
                } header: {
                    Text("限时")
                }

                Section {
                    HStack {
                        Text("默认标题")
                        Spacer()
                        Text(StudyQuizTitle.mistakeReviewTitle)
                            .foregroundStyle(Color.lumenAccent)
                    }
                    Text("记录类型标签：错题本重练")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                } header: {
                    Text("标题与标签")
                }

                if let message = validationError ?? errorMessage {
                    Section {
                        Label(message, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }

                Section {
                    Button {
                        startReview()
                    } label: {
                        Label("开始复习", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(validationError != nil)
                }
            }
            .navigationTitle("开始错题复习")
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

    private func startReview() {
        guard validationError == nil else { return }
        var selected = orderedPool
        if sortMode == "random" { selected.shuffle() }
        if let count = countValue {
            selected = Array(selected.prefix(min(count, selected.count)))
        }
        guard !selected.isEmpty else {
            errorMessage = "没有可复习的错题"
            return
        }
        let snapshots = StudyQuizSessionFactory.snapshots(for: selected)
        var orderedIDs: [String] = []
        var seen = Set<String>()
        for mistake in selected {
            let id = mistake.questionID ?? "mistake:\(mistake.id)"
            if seen.insert(id).inserted { orderedIDs.append(id) }
        }
        var config = StudyQuizConfig()
        config.questionCount = orderedIDs.count
        config.gradingMode = "immediate"
        config.autoAddMistakes = false
        config.shuffleOptions = shuffleOptions
        config.timeLimitMinutes = limitTime ? timeLimitMinutes : nil
        let record = StudyQuizSessionFactory.createRecord(
            context: context,
            kind: "mistake-review",
            config: config,
            questionIDs: orderedIDs,
            snapshots: snapshots,
            defaultTitle: StudyQuizTitle.mistakeReviewTitle
        )
        sessionRecordID = record.id
        showSession = true
    }
}

struct MistakeAddFromBankView: View {
    let lockedCourseName: String?

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query private var mistakes: [Mistake]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]

    @State private var query = ""
    @State private var selected = Set<String>()

    init(lockedCourseName: String? = nil) {
        self.lockedCourseName = lockedCourseName
    }

    private var stats: [String: StudyQuestionStats] {
        StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
    }

    private var existingQuestionIDs: Set<String> {
        Set(mistakes.compactMap(\.questionID))
    }

    private var existingKeys: Set<String> {
        Set(mistakes.map {
            "\($0.courseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\($0.stem.trimmingCharacters(in: .whitespacesAndNewlines))"
        })
    }

    private func alreadyAdded(_ question: StudyQuestion) -> Bool {
        existingQuestionIDs.contains(question.id)
            || existingKeys.contains(
                "\(question.courseName.trimmingCharacters(in: .whitespacesAndNewlines).lowercased())|\(question.stem.trimmingCharacters(in: .whitespacesAndNewlines))"
            )
    }

    private var available: [StudyQuestion] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines)
        return questions
            .filter { !alreadyAdded($0) }
            .filter { question in
                guard let lockedCourseName else { return true }
                return question.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == lockedCourseName
            }
            .filter { question in
                guard !keyword.isEmpty else { return true }
                return question.displayTitle.localizedCaseInsensitiveContains(keyword)
                    || question.stem.localizedCaseInsensitiveContains(keyword)
                    || question.courseName.localizedCaseInsensitiveContains(keyword)
                    || question.tags.contains { $0.localizedCaseInsensitiveContains(keyword) }
            }
    }

    private var allVisibleSelected: Bool {
        !available.isEmpty && available.allSatisfy { selected.contains($0.id) }
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass")
                        .foregroundStyle(Color.lumenInkTertiary)
                    TextField("搜索题干、课程或标签", text: $query)
                        .textInputAutocapitalization(.never)
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                )
                .padding([.horizontal, .top], LumenSpacing.lg)
                HStack {
                    Text("只列出尚未加入错题本的题目；手动加入不会增加错误次数。")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Spacer(minLength: 8)
                    Button(allVisibleSelected ? "取消全选" : "全选当前结果") {
                        if allVisibleSelected {
                            for question in available { selected.remove(question.id) }
                        } else {
                            for question in available { selected.insert(question.id) }
                        }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.lumenAccent)
                    .disabled(available.isEmpty)
                }
                .padding(.horizontal, LumenSpacing.lg)

                if available.isEmpty {
                    LumenEmptyState(
                        title: "没有可添加的题目",
                        message: questions.isEmpty ? "题库还没有题目。" : "当前题目都已经加入错题本，或没有搜索匹配。",
                        systemImage: "checklist"
                    )
                    .lumenCard()
                    .padding(LumenSpacing.lg)
                    Spacer(minLength: 0)
                } else {
                    ScrollView {
                        LazyVStack(spacing: LumenSpacing.sm) {
                            ForEach(available) { question in
                                Button {
                                    if selected.contains(question.id) {
                                        selected.remove(question.id)
                                    } else {
                                        selected.insert(question.id)
                                    }
                                } label: {
                                    HStack(alignment: .top, spacing: 10) {
                                        Image(systemName: selected.contains(question.id) ? "checkmark.circle.fill" : "circle")
                                            .foregroundStyle(selected.contains(question.id) ? Color.lumenAccent : Color.lumenInkTertiary)
                                            .padding(.top, 2)
                                        StudyQuestionRow(question: question, stats: stats[question.id])
                                    }
                                }
                                .buttonStyle(LumenPressStyle())
                            }
                        }
                        .padding(LumenSpacing.lg)
                    }
                }
            }
            .background(LumenBackground())
            .navigationTitle("从题库添加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? "添加" : "添加 \(selected.count)") {
                        addSelected()
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }

    private func addSelected() {
        let chosen = available.filter { selected.contains($0.id) }
        for question in chosen {
            let mistake = Mistake(
                courseName: question.courseName,
                questionType: question.type.mistakeType,
                stem: question.stem,
                options: question.options,
                answer: question.correctAnswerText,
                blankGroups: question.type == .blank ? question.effectiveBlankGroups : [],
                explanation: question.analysis,
                imageFileNames: question.imageFileNames,
                createdAt: .now,
                reviewCount: 0,
                correctCount: 0,
                lastReviewedAt: .distantPast,
                questionID: question.id,
                wrongCount: 0,
                addedByRaw: "manual"
            )
            context.insert(mistake)
        }
        try? context.save()
        dismiss()
    }
}
