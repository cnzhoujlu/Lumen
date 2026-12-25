import SwiftUI
import SwiftData
import UIKit

struct QuestionDetailView: View {
    let questionID: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query private var questions: [StudyQuestion]
    @Query private var records: [StudyQuizRecord]
    @Query private var mistakes: [Mistake]
    @Query(sort: \StudyQuestionFolder.name) private var folders: [StudyQuestionFolder]
    @Query(sort: \MagicCard.title) private var magicCards: [MagicCard]

    @State private var showEditor = false
    @State private var showMove = false
    @State private var showDeleteConfirm = false
    @State private var selectedFlashcard: MagicCard?
    @State private var previewMediaURL: URL?

    private var question: StudyQuestion? {
        questions.first { $0.id == questionID }
    }

    private var stats: StudyQuestionStats {
        StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)[questionID]
            ?? StudyQuestionStats()
    }

    private var relatedMistakes: [Mistake] {
        guard let question else { return [] }
        return mistakes.filter {
            $0.questionID == question.id
                || ($0.stem == question.stem
                    && $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                        == question.courseName.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        .sorted { $0.lastReviewedAt > $1.lastReviewedAt }
    }

    private var relatedRecords: [StudyQuizRecord] {
        guard let question else { return [] }
        return records.filter { record in
            record.sessionState?.items.contains { $0.questionID == question.id } ?? false
        }
        .sorted { $0.finishedAt > $1.finishedAt }
        .prefix(5)
        .map { $0 }
    }

    private var folderText: String {
        guard let question else { return "" }
        let path = StudyQuestionFolderService.path(
            to: question.folderID,
            courseName: question.courseName.trimmingCharacters(in: .whitespacesAndNewlines),
            source: question.source,
            folders: folders
        )
        if path.isEmpty { return "来源根目录" }
        return path.map(\.name).joined(separator: " / ")
    }

    var body: some View {
        let questionStats = stats
        ScrollView {
            if let question {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    questionHeader(question)
                    mediaSection(question)
                    answerCard(question)
                    metadataCard(question)
                    statisticsCard(question, stats: questionStats)
                    actionsCard(question)
                    linkedSection(question)
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 110)
            } else {
                LumenEmptyState(
                    title: "题目不存在",
                    message: "它可能已经被删除。",
                    systemImage: "questionmark.square.dashed"
                )
                .lumenCard()
                .padding(LumenSpacing.lg)
            }
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("题目详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if question != nil {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showEditor = true
                    } label: {
                        Label("编辑题目", systemImage: "pencil")
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            if let question {
                QuestionEditorView(question: question)
            }
        }
        .sheet(isPresented: $showMove) {
            if let question {
                QuestionMoveSheet(question: question)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(item: $selectedFlashcard) { card in
            MagicCardDetailView(card: card) {
                context.delete(card)
                try? context.save()
                selectedFlashcard = nil
            }
            .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: Binding(
            get: { previewMediaURL != nil },
            set: { if !$0 { previewMediaURL = nil } }
        )) {
            if let previewMediaURL {
                QuickLookView(url: previewMediaURL)
            }
        }
        .alert("删除题目？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) { deleteQuestion() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("题目会从题库移除，已有自测记录和错题本不会删除。")
        }
    }

    private func questionHeader(_ question: StudyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Label(question.type.label, systemImage: question.type.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                if question.favorite {
                    Label("收藏", systemImage: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAmber)
                }
                if question.pinned {
                    Label("置顶", systemImage: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenViolet)
                }
                if question.needsReview {
                    Text("待复习")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenCoral)
                }
                Spacer(minLength: 0)
            }
            Text(question.displayTitle)
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.lumenInk)
                .fixedSize(horizontal: false, vertical: true)
            StudyMarkdownText(markdown: question.stem)
                .textSelection(.enabled)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    @ViewBuilder
    private func mediaSection(_ question: StudyQuestion) -> some View {
        if !question.imageFileNames.isEmpty || !question.attachmentNames.isEmpty {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if !question.imageFileNames.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("题目图片")
                            .font(.headline)
                        ScrollView(.horizontal) {
                            HStack(alignment: .top, spacing: 10) {
                                ForEach(question.imageFileNames, id: \.self) { name in
                                    if let image = UIImage(contentsOfFile: LumenFiles.studyImageURL(name).path) {
                                        Button {
                                            previewMediaURL = LumenFiles.studyImageURL(name)
                                        } label: {
                                            Image(uiImage: image)
                                                .resizable()
                                                .scaledToFit()
                                                .frame(maxWidth: 280, maxHeight: 220)
                                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                                        }
                                        .buttonStyle(.plain)
                                    } else {
                                        Label(name, systemImage: "photo")
                                            .font(.caption)
                                            .foregroundStyle(Color.lumenInkSecondary)
                                    }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard()
                }
                if !question.attachmentNames.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("附件")
                            .font(.headline)
                        ForEach(question.attachmentNames, id: \.self) { name in
                            HStack(spacing: 8) {
                                Button {
                                    previewMediaURL = LumenFiles.magicURL(name)
                                } label: {
                                    HStack(spacing: 8) {
                                        Image(systemName: "paperclip")
                                            .foregroundStyle(Color.lumenAccent)
                                        Text(name)
                                            .font(.subheadline)
                                            .foregroundStyle(Color.lumenInk)
                                            .lineLimit(1)
                                        Spacer(minLength: 0)
                                    }
                                }
                                .buttonStyle(.plain)
                                ShareLink(item: LumenFiles.magicURL(name)) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.caption)
                                        .foregroundStyle(Color.lumenInkSecondary)
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard()
                }
            }
        }
    }

    private func answerCard(_ question: StudyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("答案")
                .font(.headline)
            if question.type.isChoice, !question.options.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(question.options.enumerated()), id: \.offset) { index, option in
                        let letter = StudyQuizEvaluator.optionLetter(index)
                        let isCorrect = question.answer.uppercased().contains(Character(letter))
                        HStack(alignment: .top, spacing: 8) {
                            Text(letter)
                                .font(.caption.weight(.bold))
                                .foregroundStyle(isCorrect ? Color.white : Color.lumenAccent)
                                .frame(width: 24, height: 24)
                                .background(Circle().fill(isCorrect ? Color.lumenMint : Color.lumenAccentSoft))
                            StudyMarkdownText(markdown: option)
                        }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("正确答案")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenMint)
                StudyMarkdownText(markdown: question.correctAnswerText)
            }
            if !question.analysis.isEmpty {
                Text("解析")
                    .font(.subheadline.weight(.semibold))
                StudyMarkdownText(markdown: question.analysis)
            }
            if !question.hint.isEmpty {
                Text("提示：\(question.hint)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private func metadataCard(_ question: StudyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("元数据")
                .font(.headline)
            LabeledContent("课程", value: question.courseName.isEmpty ? "未归属课程" : question.courseName)
            LabeledContent("来源", value: question.source.isEmpty ? "未设置" : question.source)
            LabeledContent("文件夹", value: folderText)
            LabeledContent("经典度", value: question.classicLevel.label)
            LabeledContent("难度", value: question.difficulty.map { String($0) } ?? "未设置")
            LabeledContent("复习指数", value: question.reviewIndexText)
            LabeledContent("分值", value: question.score.map { String(format: "%.1f", $0) } ?? "未设置")
            if !question.tags.isEmpty {
                LabeledContent("标签", value: question.tags.joined(separator: "、"))
            }
            if !question.flashcardIDs.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("关联闪卡")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    ForEach(question.flashcardIDs, id: \.self) { cardID in
                        if let card = magicCards.first(where: { $0.id == cardID }) {
                            Button {
                                selectedFlashcard = card
                            } label: {
                                HStack {
                                    Image(systemName: "rectangle.stack")
                                        .foregroundStyle(Color.lumenViolet)
                                    Text(card.title.isEmpty ? "未命名闪卡" : card.title)
                                        .foregroundStyle(Color.lumenInk)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    Image(systemName: "chevron.right")
                                        .font(.caption2)
                                        .foregroundStyle(Color.lumenInkTertiary)
                                }
                            }
                            .buttonStyle(.plain)
                        } else {
                            Text("闪卡已删除")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                }
            }
            if question.answerSourceRaw != "manual"
                || question.answerConfidenceRaw != "high"
                || !question.reviewNote.isEmpty {
                Divider()
                LabeledContent("答案来源", value: answerSourceLabel(question.answerSourceRaw))
                LabeledContent("置信度", value: confidenceLabel(question.answerConfidenceRaw))
                if !question.reviewNote.isEmpty {
                    Text("复核备注：\(question.reviewNote)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
        }
        .font(.subheadline)
        .lumenCard()
    }

    private func statisticsCard(_ question: StudyQuestion, stats: StudyQuestionStats) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("作答统计")
                .font(.headline)
            HStack(spacing: LumenSpacing.sm) {
                StudyStatTile(title: "作答次数", value: "\(stats.attempts)", tint: Color.lumenAccent)
                StudyStatTile(title: "正确", value: "\(stats.correct)", tint: Color.lumenMint)
                StudyStatTile(title: "错误", value: "\(stats.wrong)", tint: Color.lumenCoral)
            }
            if let accuracy = stats.accuracy {
                LabeledContent("正确率", value: "\(Int((accuracy * 100).rounded()))%")
                    .font(.subheadline)
            } else {
                Text("还没有作答记录。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            if let last = stats.lastAttempt {
                Text("最近作答：\(StudyQuizFormat.date(last))")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private func actionsCard(_ question: StudyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("操作")
                .font(.headline)
            HStack(spacing: 8) {
                Button {
                    question.favorite.toggle()
                    question.updatedAt = .now
                    try? context.save()
                } label: {
                    Label(question.favorite ? "取消收藏" : "收藏", systemImage: question.favorite ? "star.slash" : "star")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button {
                    question.pinned.toggle()
                    question.updatedAt = .now
                    try? context.save()
                } label: {
                    Label(question.pinned ? "取消置顶" : "置顶", systemImage: question.pinned ? "pin.slash" : "pin")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button {
                    question.needsReview.toggle()
                    question.updatedAt = .now
                    try? context.save()
                } label: {
                    Label(question.needsReview ? "取消待复习" : "待复习", systemImage: "flag")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
            HStack(spacing: 8) {
                Button {
                    showMove = true
                } label: {
                    Label("移动到文件夹", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("删除题目", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    @ViewBuilder
    private func linkedSection(_ question: StudyQuestion) -> some View {
        if !relatedMistakes.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("错题本")
                    .font(.headline)
                ForEach(relatedMistakes, id: \.id) { mistake in
                    NavigationLink(value: Route.mistakeDetail(mistake.id)) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(mistake.errorAnalysis.isEmpty ? mistake.stem : mistake.errorAnalysis)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                    .lineLimit(2)
                                Text("答错 \(max(mistake.wrongCount, mistake.reviewCount - mistake.correctCount)) 次 · 复习 \(mistake.reviewCount) 次")
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .lumenCard(padding: 12)
                    }
                    .buttonStyle(LumenPressStyle())
                }
            }
        }
        if !relatedRecords.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("关联自测")
                    .font(.headline)
                ForEach(relatedRecords, id: \.id) { record in
                    NavigationLink(value: Route.quizRecord(record.id)) {
                        QuizRecordSummary(record: record)
                            .lumenCard(padding: 12)
                    }
                    .buttonStyle(LumenPressStyle())
                }
            }
        }
    }

    private func deleteQuestion() {
        guard let question else { return }
        context.delete(question)
        try? context.save()
        dismiss()
    }

    private func answerSourceLabel(_ raw: String) -> String {
        switch raw {
        case "original": return "原题答案"
        case "ai-solved": return "AI 解答"
        case "searched": return "检索核对"
        case "manual": return "手动录入"
        case "unknown": return "来源未知"
        default: return raw
        }
    }

    private func confidenceLabel(_ raw: String) -> String {
        switch raw {
        case "low": return "低"
        case "medium": return "中"
        case "high": return "高"
        default: return raw
        }
    }
}

struct QuestionBatchEditView: View {
    let lockedCourseName: String?
    let lockedSourceName: String?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]

    @State private var scopeCourse: String?
    @State private var changeCourse = false
    @State private var newCourse = ""
    @State private var changeClassic = false
    @State private var newClassic: StudyClassicLevel = .normal
    @State private var changeDifficulty = false
    @State private var clearDifficulty = false
    @State private var newDifficulty = 3
    @State private var changeSource = false
    @State private var newSource = ""
    @State private var changeTags = false
    @State private var tagMode = "append"
    @State private var tagsText = ""
    @State private var errorMessage: String?

    init(lockedCourseName: String? = nil, lockedSourceName: String? = nil) {
        self.lockedCourseName = lockedCourseName
        self.lockedSourceName = lockedSourceName
        _scopeCourse = State(initialValue: lockedCourseName)
    }

    private var courseNames: [String] {
        StudyQuizTitle.uniqueNames(
            questions.map { $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) }
        )
    }

    private var scopedQuestions: [StudyQuestion] {
        questions.filter { question in
            let courseMatches: Bool
            if let lockedCourseName {
                courseMatches = question.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == lockedCourseName
            } else if let scopeCourse {
                courseMatches = question.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == scopeCourse
            } else {
                courseMatches = true
            }
            let sourceMatches: Bool
            if let lockedSourceName {
                sourceMatches = question.source == lockedSourceName
            } else {
                sourceMatches = true
            }
            return courseMatches && sourceMatches
        }
    }

    private var hasAnyChange: Bool {
        changeCourse || changeClassic || changeDifficulty || changeSource || changeTags
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("修改范围") {
                    if let lockedCourseName {
                        LabeledContent("课程", value: lockedCourseName.isEmpty ? "未归属课程" : lockedCourseName)
                    } else {
                        Picker("课程范围", selection: $scopeCourse) {
                            Text("全部题目").tag(Optional<String>.none)
                            ForEach(courseNames, id: \.self) { name in
                                Text(name.isEmpty ? "未归属课程" : name).tag(Optional(name))
                            }
                        }
                    }
                    if let lockedSourceName {
                        LabeledContent("来源", value: lockedSourceName.isEmpty ? "未设置" : lockedSourceName)
                    }
                    Text("将修改 \(scopedQuestions.count) 道题目")
                        .font(.caption)
                        .foregroundStyle(Color.lumenAccent)
                }

                Section("要修改的字段") {
                    Toggle("课程", isOn: $changeCourse)
                    if changeCourse {
                        TextField("新课程（留空表示未归属课程）", text: $newCourse)
                    }
                    Toggle("经典度", isOn: $changeClassic)
                    if changeClassic {
                        Picker("新经典度", selection: $newClassic) {
                            ForEach(StudyClassicLevel.allCases) { level in
                                Text(level.label).tag(level)
                            }
                        }
                    }
                    Toggle("难度", isOn: $changeDifficulty)
                    if changeDifficulty {
                        Toggle("清空难度", isOn: $clearDifficulty)
                        if !clearDifficulty {
                            Picker("新难度", selection: $newDifficulty) {
                                ForEach(1...5, id: \.self) { value in
                                    Text("\(value)").tag(value)
                                }
                            }
                        }
                    }
                    Toggle("来源", isOn: $changeSource)
                    if changeSource {
                        TextField("新来源（留空表示没有来源）", text: $newSource)
                    }
                    Toggle("标签", isOn: $changeTags)
                    if changeTags {
                        Picker("标签方式", selection: $tagMode) {
                            Text("追加").tag("append")
                            Text("替换").tag("replace")
                            Text("移除").tag("remove")
                        }
                        TextField("标签，逗号分隔", text: $tagsText)
                    }
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle.fill")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }

                Section {
                    Button {
                        applyChanges()
                    } label: {
                        Label("应用批量修改", systemImage: "checkmark.circle.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(scopedQuestions.isEmpty)
                }
            }
            .navigationTitle("批量修改")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
        }
    }

    private func applyChanges() {
        guard hasAnyChange else {
            errorMessage = "请先选择至少一个要修改的字段"
            return
        }
        let parsedTags = tagsText
            .split(whereSeparator: { $0 == "," || $0 == "，" })
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        let cleanedCourse = newCourse.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanedSource = newSource.trimmingCharacters(in: .whitespacesAndNewlines)
        for question in scopedQuestions {
            if changeCourse { question.courseName = cleanedCourse }
            if changeClassic { question.classicLevel = newClassic }
            if changeDifficulty { question.difficulty = clearDifficulty ? nil : newDifficulty }
            if changeSource { question.source = cleanedSource }
            if changeCourse || changeSource { question.folderID = nil }
            if changeTags {
                switch tagMode {
                case "replace":
                    question.tags = parsedTags
                case "remove":
                    question.tags = question.tags.filter { !parsedTags.contains($0) }
                default:
                    var merged = question.tags
                    for tag in parsedTags where !merged.contains(tag) { merged.append(tag) }
                    question.tags = merged
                }
            }
            question.updatedAt = .now
        }
        try? context.save()
        dismiss()
    }
}
