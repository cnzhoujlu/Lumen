import SwiftUI
import SwiftData
import Foundation
import UniformTypeIdentifiers
import UIKit

/// Unified AI import workspace for the three desktop Studybuddy Skills.
///
/// The app never calls a model. It builds a customizable prompt, exposes the
/// matching bundled Skill, and imports the `.studybuddyf` / `.studybuddyq`
/// archive returned by the user's external AI.
struct StudyAIImportView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Course.name) private var courses: [Course]
    @Query(sort: \MagicCard.updatedAt, order: .reverse) private var magicCards: [MagicCard]

    @State private var target: StudyAITarget
    @State private var cardSettings = StudyFlashcardPromptSettings.load()
    @State private var quizSettings = StudyQuizPromptSettings.load()
    @State private var manualPrompts: [StudyAITarget: String] = [:]
    @State private var showFileImporter = false
    @State private var showSkill = false
    @State private var showPasteImport = false
    @State private var pastedText = ""
    @State private var flashcardDrafts: [StudyFlashcardDraft] = []
    @State private var quizDrafts: [StudyQuizQuestionDraft] = []
    @State private var selectedCards: Set<String> = []
    @State private var selectedQuestions: Set<String> = []
    @State private var parseWarnings: [String] = []
    @State private var parseError: String?
    @State private var isExportingReference = false
    @State private var referenceDocument: StudyFlashcardReferenceDocument?

    init(target: StudyAITarget) {
        _target = State(initialValue: target)
    }

    private var generatedPrompt: String {
        StudyAIPromptBuilder.prompt(
            for: target,
            cardSettings: cardSettings,
            quizSettings: quizSettings,
            courses: courses.map(\.name)
        )
    }

    private var promptText: String {
        manualPrompts[target] ?? generatedPrompt
    }

    private var promptBinding: Binding<String> {
        Binding(
            get: { promptText },
            set: { manualPrompts[target] = $0 }
        )
    }

    private var skill: StudySkill? {
        StudySkillLibrary.skill(for: target)
    }

    var body: some View {
        NavigationStack {
            Form {
                targetSection
                if target == .flashcards {
                    flashcardSettingsSection
                } else {
                    quizSettingsSection
                    referenceSection
                }
                promptSection
                skillSection
                importSection
                if !flashcardDrafts.isEmpty || !quizDrafts.isEmpty {
                    previewSection
                }
            }
            .scrollContentBackground(.hidden)
            .background(LumenBackground())
            .navigationTitle("AI 导入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .onChange(of: target) { _, _ in resetImport() }
            .onChange(of: cardSettings) { _, value in value.save() }
            .onChange(of: quizSettings) { _, value in value.save() }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.data],
                allowsMultipleSelection: false
            ) { result in
                handleFileImporter(result)
            }
            .fileExporter(
                isPresented: $isExportingReference,
                document: referenceDocument,
                contentType: .json,
                defaultFilename: "lumen-flashcards-ref"
            ) { _ in
                referenceDocument = nil
            }
            .sheet(isPresented: $showSkill) {
                if let skill {
                    StudySkillView(skill: skill)
                }
            }
            .sheet(isPresented: $showPasteImport) {
                pasteImportView
            }
        }
    }

    // MARK: Target

    private var targetSection: some View {
        Section {
            Picker("导入目标", selection: $target) {
                ForEach(StudyAITarget.allCases) { item in
                    Label(item.label, systemImage: item.symbol).tag(item)
                }
            }
            .pickerStyle(.segmented)
            Text(target.importDescription)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        } header: {
            Text("三套 Skill + Prompt")
        } footer: {
            Text("手机端不调用模型。把 Prompt 和 Skill 交给外部 AI，运行后把产出的 .\(target.fileExtension) 文件导回来。")
        }
    }

    // MARK: Prompt settings

    private var flashcardSettingsSection: some View {
        Section {
            TextField("重点提取（可留空）", text: $cardSettings.focus, axis: .vertical)
                .lineLimit(1...3)
            TextField("减少或不提取的内容（可留空）", text: $cardSettings.exclude, axis: .vertical)
                .lineLimit(1...3)
            Picker("提取精细度", selection: $cardSettings.granularity) {
                ForEach(StudyAIOptions.granularity) { option in
                    Text(option.label).tag(Int(option.value) ?? 3)
                }
            }
            Picker("输出语言", selection: $cardSettings.language) {
                ForEach(StudyAIOptions.language) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Picker("图片策略", selection: $cardSettings.imagePolicy) {
                ForEach(StudyAIOptions.flashcardImagePolicy) { option in
                    Text(option.label).tag(option.value)
                }
            }
            coursePicker(selection: $cardSettings.defaultCourse)
            TextField("最多生成卡片数（留空不设上限）", text: $cardSettings.maxCards)
                .keyboardType(.numberPad)
            Picker("闪卡封面", selection: $cardSettings.coverMode) {
                ForEach(StudyAIOptions.coverMode) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Toggle("AI 定义重要程度（1–10）", isOn: $cardSettings.defineImportance)
            Toggle("AI 定义回顾指数（1–20）", isOn: $cardSettings.defineReviewIndex)
            TextField("补充要求（可留空）", text: $cardSettings.extra, axis: .vertical)
                .lineLimit(1...3)
        } header: {
            Text("闪卡 Prompt 设置")
        } footer: {
            Text("这些设置会实时写入标准 Prompt；你仍然可以在下方手动编辑 Prompt，手动编辑后点「重新生成」恢复标准内容。")
        }
    }

    private var quizSettingsSection: some View {
        Section {
            TextField("重点提取的知识点 / 章节（可留空）", text: $quizSettings.focus, axis: .vertical)
                .lineLimit(1...3)
            TextField("减少或不提取的内容（可留空）", text: $quizSettings.exclude, axis: .vertical)
                .lineLimit(1...3)
            Picker("题型筛选", selection: $quizSettings.typeFilterMode) {
                ForEach(StudyAIOptions.typeFilterMode) { option in
                    Text(option.label).tag(option.value)
                }
            }
            if quizSettings.typeFilterMode != "all" {
                ForEach(StudyQuestionType.allCases) { type in
                    Button {
                        if quizSettings.types.contains(type.rawValue) {
                            quizSettings.types.removeAll { $0 == type.rawValue }
                        } else {
                            quizSettings.types.append(type.rawValue)
                        }
                    } label: {
                        HStack {
                            Text(type.label).foregroundStyle(Color.lumenInk)
                            Spacer()
                            Image(systemName: quizSettings.types.contains(type.rawValue) ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(
                                    quizSettings.types.contains(type.rawValue)
                                        ? Color.lumenAccent : Color.lumenInkTertiary
                                )
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            Picker("答案自查深度", selection: $quizSettings.answerDepth) {
                ForEach(StudyAIOptions.answerDepth) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Picker("输出语言", selection: $quizSettings.language) {
                ForEach(StudyAIOptions.language) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Picker("图片策略", selection: $quizSettings.imagePolicy) {
                ForEach(StudyAIOptions.quizImagePolicy) { option in
                    Text(option.label).tag(option.value)
                }
            }
            coursePicker(selection: $quizSettings.defaultCourse)
            TextField("最多提取题数（留空不设上限）", text: $quizSettings.maxQuestions)
                .keyboardType(.numberPad)
            Picker("去重强度", selection: $quizSettings.dedupe) {
                ForEach(StudyAIOptions.dedupe) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Picker("资料中没有答案时", selection: $quizSettings.solveMissing) {
                ForEach(StudyAIOptions.solveMissing) { option in
                    Text(option.label).tag(option.value)
                }
            }
            Toggle("关联已有闪卡", isOn: $quizSettings.matchFlashcards)
            Picker("来源缺失时", selection: $quizSettings.sourceFallback) {
                ForEach(StudyAIOptions.sourceFallback) { option in
                    Text(option.label).tag(option.value)
                }
            }
            TextField("本轮强制来源（留空不强制）", text: $quizSettings.sourceOverride)
            Picker("分值缺失时", selection: $quizSettings.scoreMissing) {
                ForEach(StudyAIOptions.scoreMissing) { option in
                    Text(option.label).tag(option.value)
                }
            }
            if target == .mistakes {
                Picker("错题判定", selection: $quizSettings.mistakeRule) {
                    ForEach(StudyAIOptions.mistakeRule) { option in
                        Text(option.label).tag(option.value)
                    }
                }
                Toggle("记录我的错答", isOn: $quizSettings.recordWrongAnswer)
                Picker("错因分析", selection: $quizSettings.errorAnalysis) {
                    ForEach(StudyAIOptions.errorAnalysis) { option in
                        Text(option.label).tag(option.value)
                    }
                }
            }
            TextField("补充要求（可留空）", text: $quizSettings.extra, axis: .vertical)
                .lineLimit(1...3)
        } header: {
            Text(target == .mistakes ? "错题 Prompt 设置" : "题库 Prompt 设置")
        } footer: {
            Text("这些设置会实时写入标准 Prompt；手动编辑后不会自动覆盖。")
        }
    }

    private func coursePicker(selection: Binding<String>) -> some View {
        Picker("默认关联课程", selection: selection) {
            Text("由 AI 根据资料判断").tag("")
            ForEach(courses) { course in
                Text(course.name).tag(course.name)
            }
        }
    }

    // MARK: Reference file

    private var referenceSection: some View {
        Section {
            Button {
                referenceDocument = StudyFlashcardReferenceDocument(text: flashcardReferenceJSON)
                isExportingReference = true
            } label: {
                Label("导出闪卡参考 JSON", systemImage: "square.and.arrow.up")
            }
            Text("将导出当前 \(magicCards.count) 张闪卡的 id、标题、课程和摘要，供外部 AI 在题目或错题中匹配已有闪卡。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        } header: {
            Text("闪卡匹配参考")
        } footer: {
            Text("把导出的 lumen-flashcards-ref.json 和资料一起交给 AI；Prompt 已说明只允许引用其中真实存在的闪卡 id / 标题。")
        }
    }

    private var flashcardReferenceJSON: String {
        let courseObjects: [[String: Any]] = courses.map { course in
            [
                "id": course.id,
                "name": course.name,
                "teacher": course.teacher,
                "colorKey": course.colorKey,
            ]
        }
        let cardObjects: [[String: Any]] = magicCards.map { card in
            [
                "id": card.id,
                "courseName": card.courseName,
                "title": card.title,
                "summary": card.summary,
                "contentText": String(card.content.prefix(2000)),
                "updatedAt": StudySyncDates.iso8601(card.updatedAt),
            ]
        }
        let payload: [String: Any] = [
            "format": "lumen-flashcards-ref",
            "formatVersion": 1,
            "exportedAt": StudySyncDates.iso8601(Date()),
            "courses": courseObjects,
            "cards": cardObjects,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]),
              let text = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return text
    }

    // MARK: Prompt

    private var promptSection: some View {
        Section {
            TextEditor(text: promptBinding)
                .frame(minHeight: 220)
                .font(.caption)
            HStack {
                Button {
                    UIPasteboard.general.string = promptText
                    toast.show("Prompt 已复制")
                } label: {
                    Label("复制 Prompt", systemImage: "doc.on.doc")
                }
                Spacer()
                Menu {
                    ForEach(AIApp.allCases, id: \.self) { app in
                        Button(app.name) {
                            UIPasteboard.general.string = promptText
                            AIAppLauncher.open(app)
                        }
                    }
                } label: {
                    Label("复制并打开 AI", systemImage: "arrow.up.right.square")
                }
            }
            if manualPrompts[target] != nil {
                Button("重新生成标准 Prompt") {
                    manualPrompts[target] = nil
                }
                .font(.caption)
            }
        } header: {
            Text("Prompt")
        } footer: {
            Text("Prompt 可自由编辑；外部 AI 的最终输出必须按 Skill 的 JSON/ZIP 格式返回。")
        }
    }

    // MARK: Skill

    private var skillSection: some View {
        Section {
            if let skill, !skill.content.isEmpty {
                HStack {
                    Image(systemName: "sparkles")
                        .foregroundStyle(Color.lumenAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(skill.title).font(.subheadline.weight(.semibold))
                        Text("\(skill.id) · v\(skill.version)").font(.caption2).foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                HStack(spacing: 12) {
                    Button {
                        UIPasteboard.general.string = skill.content
                        toast.show("Skill 已复制")
                    } label: {
                        Label("复制 Skill", systemImage: "doc.on.doc")
                    }
                    if let url = skill.fileURL {
                        ShareLink(item: url) {
                            Label("导出 Skill", systemImage: "square.and.arrow.up")
                        }
                    }
                    Spacer(minLength: 0)
                }
                Button {
                    showSkill = true
                } label: {
                    Label("查看 Skill 内容", systemImage: "doc.text.magnifyingglass")
                }
            } else {
                Label("当前版本没有打包该 Skill 资源", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color.lumenCoral)
            }
        } header: {
            Text("Skill")
        } footer: {
            Text("把 Skill 完整提供给外部 AI（复制或导出文件）。如果没有加载 Skill，Prompt 会要求 AI 停止并索要 Skill。")
        }
    }

    // MARK: Import

    private var importSection: some View {
        Section {
            Button {
                showFileImporter = true
            } label: {
                Label("选择 .\(target.fileExtension) 文件", systemImage: "folder.badge.plus")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            Button {
                pastedText = UIPasteboard.general.string ?? ""
                parseError = nil
                showPasteImport = true
            } label: {
                Label("粘贴 AI 返回的 JSON", systemImage: "doc.on.clipboard")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            if let parseError {
                Text(parseError).font(.caption).foregroundStyle(Color.lumenCoral)
            }
            if !parseWarnings.isEmpty {
                DisclosureGroup("导入提示（\(parseWarnings.count)）") {
                    ForEach(parseWarnings, id: \.self) { warning in
                        Text(warning).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                .font(.caption)
            }
        } header: {
            Text("导入 AI 输出")
        } footer: {
            Text("文件选择后只会预览，不会立即写入闪卡/题库；确认后才会导入。")
        }
    }

    private var pasteImportView: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("如果 AI 直接在对话里返回了 manifest JSON 或旧版 cards JSON，可以粘贴到这里。ZIP 压缩包请使用“选择文件”。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                TextEditor(text: $pastedText)
                    .font(.system(.caption, design: .monospaced))
                    .padding(8)
                    .frame(minHeight: 300)
                    .background(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                    )
                if let parseError {
                    Text(parseError)
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                }
                Button {
                    parseImportData(Data(pastedText.utf8))
                    if parseError == nil {
                        showPasteImport = false
                    }
                } label: {
                    Label("解析并预览", systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(pastedText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                Spacer(minLength: 0)
            }
            .padding(LumenSpacing.lg)
            .background(LumenBackground())
            .navigationTitle("粘贴 AI 输出")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { showPasteImport = false }
                }
            }
        }
    }

    // MARK: Preview

    private var previewSection: some View {
        Section {
            if target == .flashcards {
                previewHeader(
                    total: flashcardDrafts.count,
                    selected: selectedCards.count,
                    toggleAll: {
                        if selectedCards.count == flashcardDrafts.count {
                            selectedCards.removeAll()
                        } else {
                            selectedCards = Set(flashcardDrafts.map(\.id))
                        }
                    }
                )
                ForEach(flashcardDrafts) { draft in
                    flashcardPreview(draft)
                }
            } else {
                previewHeader(
                    total: quizDrafts.count,
                    selected: selectedQuestions.count,
                    toggleAll: {
                        if selectedQuestions.count == quizDrafts.count {
                            selectedQuestions.removeAll()
                        } else {
                            selectedQuestions = Set(quizDrafts.map(\.id))
                        }
                    }
                )
                ForEach(quizDrafts) { draft in
                    questionPreview(draft)
                }
            }
            Button {
                importSelected()
            } label: {
                Label("导入选中内容", systemImage: "square.and.arrow.down.on.square")
                    .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenMint)
            .disabled(currentSelectionCount == 0)
        } header: {
            Text("待导入预览")
        }
    }

    private var currentSelectionCount: Int {
        target == .flashcards ? selectedCards.count : selectedQuestions.count
    }

    private func previewHeader(
        total: Int,
        selected: Int,
        toggleAll: @escaping () -> Void
    ) -> some View {
        HStack {
            Text("共 \(total) 项，已选 \(selected)")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            Spacer()
            Button(action: toggleAll) {
                Text(selected == total ? "取消全选" : "全选")
                    .font(.caption)
            }
        }
    }

    private func flashcardPreview(_ draft: StudyFlashcardDraft) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if selectedCards.contains(draft.id) {
                    selectedCards.remove(draft.id)
                } else {
                    selectedCards.insert(draft.id)
                }
            } label: {
                Image(systemName: selectedCards.contains(draft.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selectedCards.contains(draft.id) ? Color.lumenAccent : Color.lumenInkTertiary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 3) {
                Text(draft.card.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Text([draft.card.courseName, draft.card.summary].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if !draft.card.tags.isEmpty {
                        Text(draft.card.tags.prefix(3).map { "#\($0)" }.joined(separator: " "))
                    }
                    Text("重要度 \(draft.card.importance) · 回顾 \(draft.card.reviewIndex)")
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                ForEach(draft.warnings, id: \.self) { warning in
                    Text(warning).font(.caption2).foregroundStyle(Color.lumenAmber)
                }
            }
            Spacer(minLength: 0)
        }
    }

    private func questionPreview(_ draft: StudyQuizQuestionDraft) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Button {
                if selectedQuestions.contains(draft.id) {
                    selectedQuestions.remove(draft.id)
                } else {
                    selectedQuestions.insert(draft.id)
                }
            } label: {
                Image(systemName: selectedQuestions.contains(draft.id) ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(selectedQuestions.contains(draft.id) ? Color.lumenAccent : Color.lumenInkTertiary)
            }
            .buttonStyle(.plain)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(draft.question.type.label)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                    if !draft.question.courseName.isEmpty {
                        Text(draft.question.courseName)
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    if target == .mistakes, draft.mistake != nil {
                        Text("错题")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenCoral)
                    }
                }
                Text(draft.question.stem.replacingOccurrences(of: "\n", with: " "))
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(3)
                if let mistake = draft.mistake, !mistake.userAnswer.isEmpty {
                    Text("我的错答：\(mistake.userAnswer)")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
                ForEach(draft.warnings, id: \.self) { warning in
                    Text(warning).font(.caption2).foregroundStyle(Color.lumenAmber)
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: Actions

    private func resetImport() {
        flashcardDrafts = []
        quizDrafts = []
        selectedCards = []
        selectedQuestions = []
        parseWarnings = []
        parseError = nil
    }

    private func handleFileImporter(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            resetImport()
            parseError = "无法读取所选文件"
            return
        }
        parseImportData(data)
    }

    private func parseImportData(_ data: Data) {
        do {
            resetImport()
            if target == .flashcards {
                let result = try StudyAIImportParser.parseFlashcards(data: data)
                flashcardDrafts = result.drafts
                selectedCards = Set(result.drafts.map(\.id))
                parseWarnings = result.warnings
            } else {
                let result = try StudyAIImportParser.parseQuiz(data: data, target: target)
                quizDrafts = result.drafts
                selectedQuestions = Set(result.drafts.map(\.id))
                parseWarnings = result.warnings
            }
        } catch {
            resetImport()
            parseError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func importSelected() {
        if target == .flashcards {
            let count = StudyAIImportParser.importCards(
                flashcardDrafts,
                selected: selectedCards,
                context: context
            )
            toast.show("已导入 \(count) 张闪卡")
            dismiss()
            return
        }
        let imported = StudyAIImportParser.importQuestions(
            quizDrafts,
            selected: selectedQuestions,
            target: target,
            context: context
        )
        if imported.questions == 0 && imported.mistakes == 0 {
            toast.show("没有新增内容（可能已存在于题库）")
            return
        }
        if target == .mistakes {
            toast.show("已导入 \(imported.questions) 道题，更新 \(imported.mistakes) 道错题")
        } else {
            toast.show("已导入 \(imported.questions) 道题目")
        }
        dismiss()
    }
}

private struct StudySkillView: View {
    let skill: StudySkill
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                MarkdownText(markdown: skill.content)
                    .padding(LumenSpacing.lg)
            }
            .background(LumenBackground())
            .navigationTitle(skill.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}

private struct StudyFlashcardReferenceDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    static var writableContentTypes: [UTType] { [.json] }

    var text: String

    init(text: String) {
        self.text = text
    }

    init(configuration: ReadConfiguration) throws {
        let data = configuration.file.regularFileContents ?? Data()
        text = String(data: data, encoding: .utf8) ?? "{}"
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: Data(text.utf8))
    }
}
