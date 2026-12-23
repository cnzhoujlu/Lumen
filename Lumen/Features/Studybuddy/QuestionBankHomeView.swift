import SwiftUI
import SwiftData
import UniformTypeIdentifiers
import PhotosUI
import UIKit

struct LegacyQuestionBankHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query(sort: \Mistake.lastReviewedAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]

    @State private var section = 0
    @State private var searchText = ""
    @State private var filterType: StudyQuestionType?
    @State private var showEditor = false
    @State private var editingQuestion: StudyQuestion?
    @State private var testRoute: StudyTestRoute?
    @State private var showAIImport = false
    @State private var aiTarget: StudyAITarget = .questions

    private var filteredQuestions: [StudyQuestion] {
        questions.filter { question in
            if let filterType, question.type != filterType { return false }
            let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines)
            if query.isEmpty { return true }
            return question.displayTitle.localizedCaseInsensitiveContains(query)
                || question.stem.localizedCaseInsensitiveContains(query)
                || question.courseName.localizedCaseInsensitiveContains(query)
                || question.tags.contains { $0.localizedCaseInsensitiveContains(query) }
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                workspacePicker
                if section == 0 {
                    selfTestContent
                } else if section == 1 {
                    mistakeContent
                } else {
                    recordContent
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 100)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("题库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    aiTarget = section == 1 ? .mistakes : .questions
                    showAIImport = true
                } label: {
                    Label("AI 导入", systemImage: "sparkles")
                }
            }
            if section == 1 {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.mistakePaper) {
                        Image(systemName: "doc.badge.arrow.up")
                    }
                    .accessibilityLabel("错题组卷")
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.mistakeEditor) {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("录入错题")
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editingQuestion = nil
                        showEditor = true
                    } label: {
                        Label("添加题目", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            QuestionEditorView(question: editingQuestion)
        }
        .fullScreenCover(item: $testRoute) { route in
            SelfTestSessionView(questions: route.questions)
        }
        .sheet(isPresented: $showAIImport) {
            StudyAIImportView(target: aiTarget)
                .presentationDetents([.large])
        }
    }

    private var workspacePicker: some View {
        Picker("题库工作区", selection: $section) {
            Text("自测").tag(0)
            Text("错题本 \(mistakes.count)").tag(1)
            Text("自测记录 \(records.count)").tag(2)
        }
        .pickerStyle(.segmented)
    }

    private var selfTestContent: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                statTile("题库", "\(questions.count)", tint: Color.lumenAccent)
                statTile("收藏", "\(questions.filter(\.favorite).count)", tint: Color.lumenAmber)
                statTile("待复习", "\(questions.filter(\.needsReview).count)", tint: Color.lumenCoral)
            }

            HStack(spacing: LumenSpacing.sm) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(Color.lumenInkTertiary)
                TextField("搜索题干、标题、课程或标签", text: $searchText)
                    .textInputAutocapitalization(.never)
                Menu {
                    Button("全部题型") { filterType = nil }
                    ForEach(StudyQuestionType.allCases) { type in
                        Button(type.label) { filterType = type }
                    }
                } label: {
                    Label(filterType?.label ?? "全部题型", systemImage: "line.3.horizontal.decrease.circle")
                        .font(.caption.weight(.semibold))
                }
                .foregroundStyle(Color.lumenAccent)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))

            Button {
                startTest()
            } label: {
                Label("开始自测", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(questions.isEmpty)

            if filteredQuestions.isEmpty {
                LumenEmptyState(
                    title: questions.isEmpty ? "题库还是空的" : "没有匹配的题目",
                    message: questions.isEmpty ? "点右上角加号添加第一道题；支持单选、多选、判断、填空、证明、解答、作图和自定义题型。" : "换个关键词或题型筛选试试。",
                    systemImage: "checklist"
                )
                .lumenCard()
            } else {
                LazyVStack(spacing: 10) {
                    ForEach(filteredQuestions) { question in
                        Button {
                            editingQuestion = question
                            showEditor = true
                        } label: {
                            questionRow(question)
                        }
                        .buttonStyle(.plain)
                        .contextMenu {
                            Button {
                                question.favorite.toggle()
                                question.updatedAt = .now
                                try? context.save()
                            } label: {
                                Label(question.favorite ? "取消收藏" : "收藏", systemImage: question.favorite ? "star.slash" : "star")
                            }
                            Button(role: .destructive) {
                                delete(question)
                            } label: {
                                Label("删除题目", systemImage: "trash")
                            }
                        }
                    }
                }
            }
        }
    }

    private var mistakeContent: some View {
        MistakeBookContent()
    }

    private var recordContent: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            if records.isEmpty {
                LumenEmptyState(
                    title: "还没有自测记录",
                    message: "完成一次自测后，正确率、用时和错题统计会保存在这里。",
                    systemImage: "clock.arrow.circlepath"
                )
                .lumenCard()
            } else {
                ForEach(records) { record in
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(record.resolvedTitle)
                                    .font(.headline)
                                Text(record.typeLabel)
                                    .font(.caption2.weight(.semibold))
                                    .foregroundStyle(Color.lumenAccent)
                            }
                            Spacer(minLength: 0)
                            Text("\(record.correct)/\(record.total)")
                                .font(.headline.weight(.bold).monospacedDigit())
                                .foregroundStyle(record.wrong == 0 ? Color.lumenMint : Color.lumenCoral)
                        }
                        HStack {
                            Label("错 \(record.wrong)", systemImage: "xmark.circle")
                            Spacer(minLength: 0)
                            Text(StudyQuizFormat.date(record.finishedAt))
                        }
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    }
                    .lumenCard(padding: 14)
                }
            }
        }
    }

    private func questionRow(_ question: StudyQuestion) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(question.type.label, systemImage: question.type.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                if question.favorite {
                    Image(systemName: "star.fill").font(.caption2).foregroundStyle(Color.lumenAmber)
                }
                if question.pinned {
                    Image(systemName: "pin.fill").font(.caption2).foregroundStyle(Color.lumenViolet)
                }
                Spacer(minLength: 0)
                if let difficulty = question.difficulty {
                    Text("难度 \(difficulty)")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            Text(question.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                if !question.courseName.isEmpty {
                    Text(question.courseName)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                if !question.tags.isEmpty {
                    Text(question.tags.prefix(3).joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 14)
    }

    private func statTile(_ title: String, _ value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.title3.weight(.bold).monospacedDigit()).foregroundStyle(tint)
            Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
    }

    private func startTest() {
        let pool = filteredQuestions.isEmpty ? questions : filteredQuestions
        guard !pool.isEmpty else { return }
        testRoute = StudyTestRoute(questions: pool.shuffled())
    }

    private func delete(_ question: StudyQuestion) {
        context.delete(question)
        try? context.save()
    }
}

private struct StudyTestRoute: Identifiable {
    let id = UUID()
    let questions: [StudyQuestion]
}

private func optionLetter(_ index: Int) -> String {
    let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
    guard index >= 0, index < letters.count else { return "?" }
    return String(letters[index])
}

// MARK: - Editor

private enum QuestionMarkdownField: Identifiable {
    case stem
    case answer
    case analysis
    case option(Int)

    var id: String {
        switch self {
        case .stem: return "stem"
        case .answer: return "answer"
        case .analysis: return "analysis"
        case .option(let index): return "option-\(index)"
        }
    }
}

struct QuestionEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \MagicCard.title) private var magicCards: [MagicCard]

    let question: StudyQuestion?

    @State private var title: String
    @State private var courseName: String
    @State private var type: StudyQuestionType
    @State private var stem: String
    @State private var options: [String]
    @State private var answer: String
    @State private var answerBoolean: Bool
    @State private var blankGroupsText: [String]
    @State private var analysis: String
    @State private var hint: String
    @State private var source: String
    @State private var classicLevel: StudyClassicLevel
    @State private var hasDifficulty: Bool
    @State private var difficulty: Int
    @State private var reviewIndex: Double
    @State private var scoreText: String
    @State private var tagsText: String
    @State private var favorite: Bool
    @State private var pinned: Bool
    @State private var needsReview: Bool
    @State private var folderID: String?
    @State private var flashcardIDs: [String]
    @State private var attachmentNames: [String]
    @State private var imageFileNames: [String]
    @State private var showAttachmentImporter = false
    @State private var photoSelection: PhotosPickerItem?
    @State private var markdownTarget: QuestionMarkdownField?
    @State private var markdownDraft = ""
    @State private var errorMessage: String?

    init(
        question: StudyQuestion?,
        presetCourseName: String? = nil,
        presetSource: String? = nil,
        presetFolderID: String? = nil
    ) {
        self.question = question
        _title = State(initialValue: question?.title ?? "")
        _courseName = State(initialValue: question?.courseName ?? presetCourseName ?? "")
        _folderID = State(initialValue: question?.folderID ?? presetFolderID)
        _type = State(initialValue: question?.type ?? .single)
        _stem = State(initialValue: question?.stem ?? "")
        _options = State(initialValue: {
            let values = question?.options ?? []
            return values.isEmpty ? ["", "", "", ""] : values
        }())
        _answer = State(initialValue: question?.answer ?? "")
        _answerBoolean = State(initialValue: question?.answerBoolean ?? true)
        let initialBlankGroups = question?.effectiveBlankGroups ?? []
        _blankGroupsText = State(
            initialValue: initialBlankGroups.isEmpty
                ? [""]
                : initialBlankGroups.map { $0.joined(separator: "|") }
        )
        _analysis = State(initialValue: question?.analysis ?? "")
        _hint = State(initialValue: question?.hint ?? "")
        _source = State(initialValue: question?.source ?? presetSource ?? "")
        _classicLevel = State(initialValue: question?.classicLevel ?? .normal)
        _hasDifficulty = State(initialValue: question?.difficulty != nil)
        _difficulty = State(initialValue: question?.difficulty ?? 3)
        _reviewIndex = State(initialValue: question?.effectiveReviewIndex ?? 1)
        _scoreText = State(initialValue: question?.score.map { String($0) } ?? "")
        _tagsText = State(initialValue: (question?.tags ?? []).joined(separator: ", "))
        _favorite = State(initialValue: question?.favorite ?? false)
        _pinned = State(initialValue: question?.pinned ?? false)
        _needsReview = State(initialValue: question?.needsReview ?? false)
        _flashcardIDs = State(initialValue: question?.flashcardIDs ?? [])
        _attachmentNames = State(initialValue: question?.attachmentNames ?? [])
        _imageFileNames = State(initialValue: question?.imageFileNames ?? [])
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("基础信息") {
                    TextField("标题（可选）", text: $title)
                    TextField("课程名称（可选）", text: $courseName)
                    Picker("题型", selection: $type) {
                        ForEach(StudyQuestionType.allCases) { item in
                            Text(item.label).tag(item)
                        }
                    }
                    TextField("来源（可选）", text: $source)
                    TextField("标签（用逗号分隔）", text: $tagsText)
                }

                Section("题干") {
                    TextEditor(text: $stem)
                        .frame(minHeight: 100)
                    markdownButton("Markdown 编辑题干", target: .stem)
                    TextField("提示（可选）", text: $hint)
                }

                if type.isChoice {
                    Section("选项") {
                        ForEach(options.indices, id: \.self) { index in
                            HStack(spacing: 8) {
                                Text(optionLetter(index))
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.lumenAccent)
                                TextField("选项 \(optionLetter(index))", text: Binding(
                                    get: { index < options.count ? options[index] : "" },
                                    set: { value in
                                        if index < options.count { options[index] = value }
                                    }
                                ))
                                Button {
                                    openMarkdown(.option(index))
                                } label: {
                                    Image(systemName: "textformat")
                                        .font(.caption)
                                }
                                .buttonStyle(.plain)
                                .foregroundStyle(Color.lumenAccent)
                                if options.count > 2 {
                                    Button(role: .destructive) {
                                        options.remove(at: index)
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Button {
                            options.append("")
                        } label: {
                            Label("添加选项", systemImage: "plus.circle")
                        }
                    }
                }

                Section("答案") {
                    switch type {
                    case .single:
                        TextField("正确选项，例如 A", text: $answer)
                    case .multiple:
                        TextField("正确选项，例如 A,C", text: $answer)
                    case .judge:
                        Toggle("答案为「正确」", isOn: $answerBoolean)
                    case .blank:
                        ForEach(blankGroupsText.indices, id: \.self) { index in
                            HStack(alignment: .top, spacing: 8) {
                                VStack(alignment: .leading, spacing: 4) {
                                    if blankGroupsText.count > 1 {
                                        Text("第 \(index + 1) 空")
                                            .font(.caption2)
                                            .foregroundStyle(Color.lumenInkSecondary)
                                    }
                                    TextField("可接受答案（用 | 分隔）", text: Binding(
                                        get: { index < blankGroupsText.count ? blankGroupsText[index] : "" },
                                        set: { value in
                                            if index < blankGroupsText.count {
                                                blankGroupsText[index] = value
                                            }
                                        }
                                    ))
                                }
                                if blankGroupsText.count > 1 {
                                    Button(role: .destructive) {
                                        blankGroupsText.remove(at: index)
                                    } label: {
                                        Image(systemName: "minus.circle")
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                        Button {
                            blankGroupsText.append("")
                        } label: {
                            Label("添加空", systemImage: "plus.circle")
                        }
                    case .proof, .solution, .drawing, .other:
                        TextEditor(text: $answer)
                            .frame(minHeight: 80)
                    }
                    if type == .proof || type == .solution || type == .drawing || type == .other {
                        markdownButton("Markdown 编辑答案", target: .answer)
                    }
                    TextEditor(text: $analysis)
                        .frame(minHeight: 70)
                    markdownButton("Markdown 编辑解析", target: .analysis)
                    Text("解析（可选）")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                Section("分类与状态") {
                    Picker("经典度", selection: $classicLevel) {
                        ForEach(StudyClassicLevel.allCases) { level in
                            Text(level.label).tag(level)
                        }
                    }
                    Toggle("设置难度", isOn: $hasDifficulty)
                    if hasDifficulty {
                        Stepper("难度：\(difficulty) / 5", value: $difficulty, in: 1...5)
                    }
                    TextField("复习指数（至少 1）", value: $reviewIndex, format: .number)
                        .keyboardType(.decimalPad)
                    TextField("分值（可选）", text: $scoreText)
                        .keyboardType(.decimalPad)
                    Toggle("收藏", isOn: $favorite)
                    Toggle("置顶", isOn: $pinned)
                    Toggle("标记待复习", isOn: $needsReview)
                }

                Section("图片与附件") {
                    PhotosPicker(selection: $photoSelection, matching: .images) {
                        Label("从相册添加图片", systemImage: "photo.on.rectangle")
                    }
                    Button {
                        showAttachmentImporter = true
                    } label: {
                        Label("添加图片或附件", systemImage: "paperclip")
                    }
                    if imageFileNames.isEmpty && attachmentNames.isEmpty {
                        Text("暂无图片或附件。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    ForEach(imageFileNames, id: \.self) { name in
                        mediaRow(title: "图片", name: name) {
                            imageFileNames.removeAll { $0 == name }
                        }
                    }
                    ForEach(attachmentNames, id: \.self) { name in
                        mediaRow(title: "附件", name: name) {
                            attachmentNames.removeAll { $0 == name }
                        }
                    }
                    Text("图片会显示在题目详情中；附件可在详情中打开或分享。")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                Section("关联闪卡") {
                    if magicCards.isEmpty {
                        Text("当前还没有闪卡。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        StudyMultiSelectMenu(
                            title: "关联闪卡",
                            options: magicCards.map {
                                StudyMultiSelectOption(
                                    id: $0.id,
                                    label: $0.title.isEmpty ? "未命名闪卡" : $0.title
                                )
                            },
                            selection: Binding(
                                get: { Set(flashcardIDs) },
                                set: { flashcardIDs = Array($0).sorted() }
                            ),
                            emptySummary: "未关联"
                        )
                    }
                }
            }
            .navigationTitle(question == nil ? "添加题目" : "编辑题目")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(stem.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .alert("无法保存", isPresented: Binding(
                get: { errorMessage != nil },
                set: { if !$0 { errorMessage = nil } }
            )) {
                Button("好", role: .cancel) { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
            .sheet(item: $markdownTarget) { target in
                MarkdownEditorView(text: $markdownDraft) {
                    applyMarkdown(target)
                }
            }
            .fileImporter(
                isPresented: $showAttachmentImporter,
                allowedContentTypes: [.image, .pdf, .plainText, .data],
                allowsMultipleSelection: true
            ) { result in
                guard case .success(let urls) = result else { return }
                let imageExtensions: Set<String> = [
                    "png", "jpg", "jpeg", "heic", "heif", "gif", "webp", "bmp", "tiff",
                ]
                for url in urls {
                    let scoped = url.startAccessingSecurityScopedResource()
                    defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                    guard let data = try? Data(contentsOf: url) else { continue }
                    let fileName = url.lastPathComponent.isEmpty ? "未命名文件" : url.lastPathComponent
                    guard let saved = LumenFiles.saveMagicFile(data: data, preferredName: fileName) else {
                        continue
                    }
                    if imageExtensions.contains(url.pathExtension.lowercased()) {
                        imageFileNames.append(saved)
                    } else {
                        attachmentNames.append(saved)
                    }
                }
            }
            .onChange(of: photoSelection) { _, item in
                guard let item else { return }
                Task { @MainActor in
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data),
                       let jpeg = image.jpegData(compressionQuality: 0.86),
                       let saved = LumenFiles.saveMagicFile(
                           data: jpeg,
                           preferredName: "question-image-\(UUID().uuidString.prefix(8)).jpg"
                       ) {
                        imageFileNames.append(saved)
                    }
                    photoSelection = nil
                }
            }
        }
    }

    private func mediaRow(title: String, name: String, onRemove: @escaping () -> Void) -> some View {
        HStack(spacing: 8) {
            Image(systemName: title == "图片" ? "photo" : "paperclip")
                .foregroundStyle(Color.lumenAccent)
            Text(name)
                .font(.caption)
                .lineLimit(1)
            Spacer(minLength: 0)
            Button(role: .destructive, action: onRemove) {
                Image(systemName: "minus.circle")
            }
            .buttonStyle(.plain)
        }
    }

    private func markdownButton(_ title: String, target: QuestionMarkdownField) -> some View {
        Button {
            openMarkdown(target)
        } label: {
            Label(title, systemImage: "textformat")
                .font(.caption)
        }
        .buttonStyle(.bordered)
        .controlSize(.small)
    }

    private func openMarkdown(_ target: QuestionMarkdownField) {
        switch target {
        case .stem: markdownDraft = stem
        case .answer: markdownDraft = answer
        case .analysis: markdownDraft = analysis
        case .option(let index):
            markdownDraft = options.indices.contains(index) ? options[index] : ""
        }
        markdownTarget = target
    }

    private func applyMarkdown(_ target: QuestionMarkdownField) {
        switch target {
        case .stem: stem = markdownDraft
        case .answer: answer = markdownDraft
        case .analysis: analysis = markdownDraft
        case .option(let index):
            if options.indices.contains(index) { options[index] = markdownDraft }
        }
    }

    private func save() {
        let trimmedStem = stem.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedStem.isEmpty else {
            errorMessage = "请填写题干"
            return
        }
        let trimmedAnswer = answer.trimmingCharacters(in: .whitespacesAndNewlines)
        let parsedBlankGroups = blankGroupsText
            .map { row in
                row
                    .split(separator: "|")
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
            .filter { !$0.isEmpty }
        let acceptedBlanks = parsedBlankGroups.flatMap { $0 }
        switch type {
        case .single, .multiple:
            let valid = Set(trimmedAnswer.uppercased().filter { $0.isLetter })
            if valid.isEmpty {
                errorMessage = "请填写正确选项字母"
                return
            }
            if type == .multiple, valid.count < 2 {
                errorMessage = "多选题至少需要两个正确选项"
                return
            }
        case .blank:
            if parsedBlankGroups.isEmpty {
                errorMessage = "填空题至少需要一个空，且每个空至少有一个可接受答案"
                return
            }
        case .judge:
            break
        case .proof, .solution, .drawing, .other:
            if trimmedAnswer.isEmpty {
                errorMessage = "请填写参考答案"
                return
            }
        }

        let cleanedOptions = options.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        if type.isChoice {
            if cleanedOptions.filter({ !$0.isEmpty }).count < 2 {
                errorMessage = "选择题至少需要两个选项"
                return
            }
            let letters = trimmedAnswer.uppercased().filter { $0.isLetter }
            let maxLetter = cleanedOptions.isEmpty ? 0 : cleanedOptions.count
            if letters.contains(where: { letter in
                guard let scalar = letter.unicodeScalars.first else { return true }
                let index = Int(scalar.value) - 65
                return index < 0 || index >= maxLetter || cleanedOptions[index].isEmpty
            }) {
                errorMessage = "答案必须指向已填写的选项"
                return
            }
        }

        let tags = tagsText.split(whereSeparator: { $0 == "," || $0 == "，" }).map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        let trimmedScore = scoreText.trimmingCharacters(in: .whitespacesAndNewlines)
        let scoreValue: Double?
        if trimmedScore.isEmpty {
            scoreValue = nil
        } else if let parsed = Double(trimmedScore), parsed >= 0, parsed <= 1_000_000 {
            scoreValue = parsed
        } else {
            errorMessage = "分值必须是 0 到 1000000 之间的数字"
            return
        }
        let originalCourse = question?.courseName
        let originalSource = question?.source
        let target: StudyQuestion
        if question != nil {
            target = question
        } else {
            target = StudyQuestion()
            context.insert(target)
        }
        target.title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        target.courseName = courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        target.type = type
        target.stem = trimmedStem
        target.options = type.isChoice ? cleanedOptions.filter { !$0.isEmpty } : []
        target.answer = trimmedAnswer
        target.answerBoolean = type == .judge ? answerBoolean : nil
        target.blanks = type == .blank ? acceptedBlanks : []
        target.blankGroups = type == .blank ? parsedBlankGroups : []
        if type == .blank, trimmedAnswer.isEmpty {
            target.answer = target.correctAnswerText
        }
        target.analysis = analysis.trimmingCharacters(in: .whitespacesAndNewlines)
        target.hint = hint.trimmingCharacters(in: .whitespacesAndNewlines)
        target.source = source.trimmingCharacters(in: .whitespacesAndNewlines)
        target.classicLevel = classicLevel
        target.difficulty = hasDifficulty ? difficulty : nil
        guard reviewIndex.isFinite, reviewIndex >= 1, reviewIndex <= 1_000_000_000 else {
            errorMessage = "复习指数必须在 1 到 1000000000 之间"
            return
        }
        target.reviewIndex = max(Int(reviewIndex.rounded()), 1)
        target.reviewIndexDecimal = reviewIndex
        target.score = scoreValue
        target.tags = tags
        target.flashcardIDs = flashcardIDs
        target.attachmentNames = attachmentNames
        target.imageFileNames = imageFileNames
        target.favorite = favorite
        target.pinned = pinned
        target.needsReview = needsReview
        if let question {
            if originalCourse != target.courseName || originalSource != target.source {
                target.folderID = nil
            } else {
                target.folderID = folderID
            }
        } else {
            target.folderID = folderID
        }
        target.updatedAt = .now
        if question == nil { target.createdAt = .now }

        do {
            try context.save()
            dismiss()
        } catch {
            errorMessage = "保存失败：\(error.localizedDescription)"
        }
    }
}

// MARK: - Self test

private struct SelfTestSessionView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    let questions: [StudyQuestion]

    @State private var index = 0
    @State private var selectedOption: Int?
    @State private var selectedOptions: Set<Int> = []
    @State private var judgeAnswer: Bool?
    @State private var blankAnswer = ""
    @State private var submitted = false
    @State private var isCorrect = false
    @State private var selfAnswerVisible = false
    @State private var results: [Bool] = []
    @State private var finished = false
    @State private var startedAt = Date()

    private var question: StudyQuestion { questions[min(index, max(questions.count - 1, 0))] }

    var body: some View {
        NavigationStack {
            Group {
                if finished {
                    resultView
                } else {
                    questionView
                }
            }
            .background(LumenBackground())
            .navigationTitle("自测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("结束") { dismiss() }
                }
            }
        }
    }

    private var questionView: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                HStack {
                    Text("第 \(index + 1) / \(questions.count) 题")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                    Spacer(minLength: 0)
                    Text(question.type.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Color.lumenAccent.opacity(0.10)))
                }
                ProgressView(value: Double(index + 1), total: Double(max(questions.count, 1)))
                    .tint(Color.lumenAccent)

                VStack(alignment: .leading, spacing: 12) {
                    if !question.title.isEmpty {
                        Text(question.title)
                            .font(.headline)
                            .foregroundStyle(Color.lumenInk)
                    }
                    Text(question.stem)
                        .font(.body)
                        .foregroundStyle(Color.lumenInk)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .lumenCard()

                answerArea

                if submitted {
                    VStack(alignment: .leading, spacing: 8) {
                        Label(isCorrect ? "答对了" : "答错了", systemImage: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.headline)
                            .foregroundStyle(isCorrect ? Color.lumenMint : Color.lumenCoral)
                        Text("正确答案：\(question.correctAnswerText)")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        if !question.analysis.isEmpty {
                            Text(question.analysis)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Button {
                            advance()
                        } label: {
                            Label(index + 1 >= questions.count ? "查看结果" : "下一题", systemImage: "arrow.right")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenAccent)
                    }
                    .lumenCard()
                } else {
                    Button {
                        submit()
                    } label: {
                        Label("提交答案", systemImage: "checkmark")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(!canSubmit)
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 40)
        }
    }

    @ViewBuilder
    private var answerArea: some View {
        switch question.type {
        case .single:
            VStack(spacing: 8) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { offset, option in
                    optionRow(offset: offset, option: option, selected: selectedOption == offset) {
                        selectedOption = offset
                    }
                }
            }
        case .multiple:
            VStack(spacing: 8) {
                ForEach(Array(question.options.enumerated()), id: \.offset) { offset, option in
                    optionRow(offset: offset, option: option, selected: selectedOptions.contains(offset)) {
                        if selectedOptions.contains(offset) {
                            selectedOptions.remove(offset)
                        } else {
                            selectedOptions.insert(offset)
                        }
                    }
                }
            }
        case .judge:
            VStack(spacing: 8) {
                optionRow(offset: 0, option: "正确", selected: judgeAnswer == true) { judgeAnswer = true }
                optionRow(offset: 1, option: "错误", selected: judgeAnswer == false) { judgeAnswer = false }
            }
        case .blank:
            TextField("填写答案", text: $blankAnswer)
                .textFieldStyle(.roundedBorder)
                .submitLabel(.done)
        case .proof, .solution, .drawing, .other:
            VStack(alignment: .leading, spacing: 10) {
                if selfAnswerVisible {
                    Text("参考答案")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text(question.answer)
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInk)
                        .fixedSize(horizontal: false, vertical: true)
                    if !submitted {
                        HStack(spacing: 10) {
                            Button {
                                submitted = true
                                isCorrect = true
                                results.append(true)
                            } label: {
                                Label("我答对了", systemImage: "checkmark")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.lumenMint)
                            Button {
                                submitted = true
                                isCorrect = false
                                results.append(false)
                            } label: {
                                Label("没答对", systemImage: "xmark")
                            }
                            .buttonStyle(.bordered)
                            .tint(Color.lumenCoral)
                        }
                    }
                } else {
                    Button {
                        selfAnswerVisible = true
                    } label: {
                        Label("查看参考答案", systemImage: "eye")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.lumenAccent)
                }
            }
        }
    }

    private func optionRow(offset: Int, option: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: selected ? "largecircle.fill.circle" : "circle")
                    .foregroundStyle(selected ? Color.lumenAccent : Color.lumenInkTertiary)
                Text("\(optionLetter(offset)). \(option)")
                    .multilineTextAlignment(.leading)
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: 0)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Color.lumenAccent.opacity(0.10) : Color.lumenSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.lumenAccent.opacity(0.5) : Color.lumenHairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .disabled(submitted)
    }

    private var canSubmit: Bool {
        switch question.type {
        case .single: return selectedOption != nil
        case .multiple: return !selectedOptions.isEmpty
        case .judge: return judgeAnswer != nil
        case .blank: return !blankAnswer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        case .proof, .solution, .drawing, .other: return false
        }
    }

    private func submit() {
        switch question.type {
        case .single:
            let answerSet = Set(question.answer.uppercased().filter { $0.isLetter })
            let letters = selectedOption.map(optionLetter) ?? ""
            isCorrect = answerSet == Set(letters)
        case .multiple:
            let answerSet = Set(question.answer.uppercased().filter { $0.isLetter })
            let selected = Set(selectedOptions.map(optionLetter))
            isCorrect = Set(answerSet.map(String.init)) == selected
        case .judge:
            isCorrect = judgeAnswer == (question.answerBoolean ?? true)
        case .blank:
            let normalized = normalize(blankAnswer)
            let accepted = question.blanks.isEmpty ? question.answer.split(separator: "|").map(String.init) : question.blanks
            isCorrect = accepted.map(normalize).contains(normalized)
        case .proof, .solution, .drawing, .other:
            return
        }
        submitted = true
        results.append(isCorrect)
    }

    private func normalize(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{3000}", with: "")
    }

    private func advance() {
        if index + 1 >= questions.count {
            finish()
            return
        }
        index += 1
        selectedOption = nil
        selectedOptions = []
        judgeAnswer = nil
        blankAnswer = ""
        submitted = false
        isCorrect = false
        selfAnswerVisible = false
    }

    private func finish() {
        let finishedAt = Date()
        let correct = results.filter { $0 }.count
        let wrong = max(results.count - correct, 0)
        let record = StudyQuizRecord(
            id: UUID().uuidString,
            kind: "self-test",
            startedAt: startedAt,
            finishedAt: finishedAt,
            total: results.count,
            correct: correct,
            wrong: wrong,
            questionIDs: questions.map(\.id),
            detailJSON: ""
        )
        context.insert(record)
        let allMistakes = (try? context.fetch(FetchDescriptor<Mistake>())) ?? []
        for (idx, question) in questions.enumerated() where idx < results.count {
            let answerCorrect = results[idx]
            let existing = allMistakes.first { $0.stem == question.stem && $0.courseName == question.courseName }
            if answerCorrect {
                if let existing {
                    existing.reviewCount += 1
                    existing.correctCount += 1
                    existing.lastReviewedAt = finishedAt
                }
            } else if let existing {
                existing.reviewCount += 1
                existing.lastReviewedAt = finishedAt
            } else {
                let mistake = Mistake(
                    courseName: question.courseName,
                    questionType: mistakeType(for: question.type),
                    stem: question.stem,
                    options: question.options,
                    answer: question.correctAnswerText,
                    blankGroups: question.type == .blank ? question.effectiveBlankGroups : [],
                    explanation: question.analysis,
                    imageFileNames: question.imageFileNames,
                    createdAt: finishedAt,
                    reviewCount: 1,
                    correctCount: 0,
                    lastReviewedAt: finishedAt,
                    questionID: question.id,
                    wrongCount: 1
                )
                context.insert(mistake)
            }
        }
        try? context.save()
        finished = true
    }

    private func mistakeType(for type: StudyQuestionType) -> MistakeQuestionType {
        switch type {
        case .single, .multiple: return .choice
        case .blank: return .fill
        case .judge: return .judge
        default: return .other
        }
    }

    private var resultView: some View {
        ScrollView {
            VStack(spacing: LumenSpacing.lg) {
                Image(systemName: results.allSatisfy { $0 } ? "checkmark.seal.fill" : "chart.bar.fill")
                    .font(.system(size: 54, weight: .semibold))
                    .foregroundStyle(results.allSatisfy { $0 } ? Color.lumenMint : Color.lumenAccent)
                Text("自测完成")
                    .font(.title2.weight(.bold))
                Text("答对 \(results.filter { $0 }.count) / \(results.count) 题")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInkSecondary)
                Text("错题已自动收录到错题本，可通过「题库 → 错题本」查看。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .multilineTextAlignment(.center)
                Button {
                    dismiss()
                } label: {
                    Text("完成")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
            }
            .padding(LumenSpacing.xl)
            .frame(maxWidth: 520)
            .frame(maxWidth: .infinity)
        }
    }
}
