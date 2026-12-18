import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Card editor

struct MagicCardEditor: View {
    let card: MagicCard?
    let courses: [Course]
    let allCards: [MagicCard]
    let onSave: (MagicCard) -> Void

    init(card: MagicCard?, courses: [Course], allCards: [MagicCard] = [], onSave: @escaping (MagicCard) -> Void) {
        self.card = card
        self.courses = courses
        self.allCards = allCards
        self.onSave = onSave
    }

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var summary = ""
    @State private var content = ""
    @State private var courseName = ""
    @State private var customCourse = ""
    @State private var tagsText = ""
    @State private var icon = "sparkles"
    @State private var importance = 5.0
    @State private var reviewIndex = 5.0
    @State private var mastery = 0.0
    @State private var backgroundKind = "gradient"
    @State private var backgroundValue = "blue"
    @State private var backgroundImageName = ""
    @State private var backgroundImage: UIImage?
    @State private var backgroundSVG = ""
    @State private var backgroundColor1 = ""
    @State private var backgroundColor2 = ""
    @State private var backgroundAngle = 135.0
    @State private var attachmentNames: [String] = []
    @State private var questions: [MagicQuizQuestion] = []
    @State private var sourceTitle = ""
    @State private var chapter = ""
    @State private var page = ""
    @State private var sourceURL = ""
    @State private var hasReviewDate = false
    @State private var reviewDate = Date()
    @State private var isFavorite = false
    @State private var isPinned = false
    @State private var relatedCardIDs: Set<String> = []
    @State private var secondaryTitle = ""
    @State private var secondaryContent = ""
    @State private var formulaMode = "text"
    @State private var showSource = false
    @State private var quizTarget = 5.0
    @State private var showFormulaInput = false

    @State private var showFileImporter = false
    @State private var showBackgroundPicker = false
    @State private var backgroundItem: PhotosPickerItem?
    @State private var showQuestionEditor = false
    @State private var editingQuestion: MagicQuizQuestion?
    @State private var showPreview = false

    private let icons = ["sparkles", "lightbulb", "book.closed", "function", "atom", "brain.head.profile", "globe.asia.australia", "pencil.and.scribble"]
    private let colors = ["blue", "mint", "violet", "amber", "coral"]

    var body: some View {
        NavigationStack {
            Form {
                Section("关联课程") {
                    Picker("课程", selection: $courseName) {
                        Text("不关联").tag("")
                        ForEach(courses) { Text($0.name).tag($0.name) }
                    }
                    TextField("或新建一门仅用于卡片的课程", text: $customCourse)
                }

                Section("卡片信息") {
                    TextField("卡片标题", text: $title)
                    TextField("一句话描述", text: $summary)
                    TextField("标签（逗号分隔）", text: $tagsText)
                }

                Section {
                    Button {
                        withAnimation(.snappy) { showSource.toggle() }
                    } label: {
                        HStack {
                            Image(systemName: showSource ? "checkmark.square.fill" : "square")
                                .foregroundStyle(showSource ? Color.lumenAccent : Color.lumenInkSecondary)
                            Text("添加来源")
                                .foregroundStyle(Color.lumenInk)
                            Spacer()
                        }
                    }
                    .buttonStyle(.plain)
                    if showSource {
                        TextField("来源 / 教材", text: $sourceTitle)
                        TextField("章节", text: $chapter)
                        TextField("页码", text: $page)
                        TextField("来源链接（可选）", text: $sourceURL)
                            .textInputAutocapitalization(.never)
                            .keyboardType(.URL)
                    }
                } header: {
                    Text("来源")
                }

                Section("公式") {
                    Picker("公式显示", selection: $formulaMode) {
                        Text("纯文本").tag("text")
                        Text("LaTeX").tag("latex")
                    }
                    Button {
                        showFormulaInput = true
                    } label: {
                        Label("打开公式输入框", systemImage: "function")
                    }
                }

                Section("卡片内容") {
                    if showPreview {
                        ScrollView {
                            MarkdownText(markdown: content)
                        }
                        .frame(minHeight: 160)
                    } else {
                        TextEditor(text: $content)
                            .frame(minHeight: 160)
                    }
                    Toggle("预览 Markdown", isOn: $showPreview)
                    HStack {
                        Button { showFileImporter = true } label: { Label("导入 MD / PDF / 图片", systemImage: "doc.badge.plus") }
                            .font(.caption)
                        Spacer()
                    }
                    if !attachmentNames.isEmpty {
                        ForEach(attachmentNames, id: \.self) { name in
                            HStack {
                                Image(systemName: "paperclip")
                                Text(name).lineLimit(1)
                                Spacer()
                                Button(role: .destructive) {
                                    LumenFiles.deleteMagicFile(named: name)
                                    attachmentNames.removeAll { $0 == name }
                                } label: { Image(systemName: "trash") }
                            }
                            .font(.caption)
                        }
                    }
                }

                Section("外观") {
                    Picker("背景", selection: $backgroundKind) {
                        Text("渐变").tag("gradient")
                        Text("纯色").tag("color")
                        Text("图片").tag("image")
                        Text("学科预设").tag("preset")
                        Text("SVG 封面").tag("svg")
                    }
                    .pickerStyle(.menu)

                    if backgroundKind == "svg" {
                        Text(backgroundSVG.isEmpty ? "这张卡片还没有 SVG 封面" : "SVG 封面已保存，可继续同步或重新导入")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                        if !backgroundSVG.isEmpty {
                            Button("移除 SVG 封面", role: .destructive) {
                                backgroundSVG = ""
                                backgroundKind = "gradient"
                            }
                        }
                    } else if backgroundKind == "preset" {
                        HStack(spacing: 8) {
                            ForEach(["math", "science", "humanities", "language", "cs", "biology"], id: \.self) { key in
                                Button {
                                    backgroundValue = key
                                } label: {
                                    Text(backgroundPresetLabel(key))
                                        .font(.caption2.weight(.semibold))
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 5)
                                        .background(
                                            Capsule().fill(
                                                backgroundValue == key
                                                    ? Color.lumenAccent
                                                    : Color.lumenSurfaceAlt
                                            )
                                        )
                                        .foregroundStyle(backgroundValue == key ? Color.white : Color.lumenInkSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else if backgroundKind != "image" {
                        HStack(spacing: 8) {
                            ForEach(colors, id: \.self) { key in
                                Button {
                                    backgroundValue = key
                                    backgroundColor1 = ""
                                    backgroundColor2 = ""
                                } label: {
                                    Circle()
                                        .fill(Color.lumenAccent(key))
                                        .frame(width: 28, height: 28)
                                        .overlay(Circle().strokeBorder(backgroundValue == key ? Color.lumenInk : .clear, lineWidth: 2))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    } else {
                        PhotosPicker(selection: $backgroundItem, matching: .images) {
                            Label(backgroundImage == nil ? "选择背景图片" : "更换背景图片", systemImage: "photo")
                        }
                        if backgroundImage != nil {
                            Button("移除背景图片", role: .destructive) {
                                backgroundImage = nil
                                if !backgroundImageName.isEmpty {
                                    LumenFiles.deleteMagicFile(named: backgroundImageName)
                                    backgroundImageName = ""
                                }
                            }
                        }
                    }

                    if !backgroundColor1.isEmpty
                        && (backgroundKind == "gradient" || backgroundKind == "color") {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(MagicBackgroundPalette.color(hex: backgroundColor1) ?? Color.lumenAccent)
                                .frame(width: 24, height: 24)
                            if !backgroundColor2.isEmpty {
                                Circle()
                                    .fill(MagicBackgroundPalette.color(hex: backgroundColor2) ?? Color.lumenAccent)
                                    .frame(width: 24, height: 24)
                            }
                            Text("电脑端自定义背景色")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                            Spacer(minLength: 0)
                            Button("使用应用预设") {
                                backgroundColor1 = ""
                                backgroundColor2 = ""
                                if backgroundValue == "custom" { backgroundValue = "blue" }
                            }
                            .font(.caption2)
                        }
                    }

                    Slider(value: $importance, in: 1...10, step: 1) {
                        Text("重要度")
                    } minimumValueLabel: {
                        Text("1")
                    } maximumValueLabel: {
                        Text("10")
                    }
                    Text("重要度 \(Int(importance))")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)

                    Slider(value: $reviewIndex, in: 1...20, step: 1) {
                        Text("回顾指数")
                    } minimumValueLabel: {
                        Text("1")
                    } maximumValueLabel: {
                        Text("20")
                    }
                    Text("回顾指数 \(Int(reviewIndex))")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)

                    HStack {
                        Text("自测次数")
                        Spacer()
                        Button {
                            quizTarget = max(1, quizTarget - 1)
                        } label: { Image(systemName: "minus.circle") }
                            .buttonStyle(.plain)
                        TextField("次数", value: $quizTarget, format: .number)
                            .keyboardType(.numberPad)
                            .multilineTextAlignment(.center)
                            .frame(width: 52)
                        Button {
                            quizTarget = min(99, quizTarget + 1)
                        } label: { Image(systemName: "plus.circle") }
                            .buttonStyle(.plain)
                    }

                    if quizTarget > 10 {
                        HStack {
                            Text("掌握度")
                            TextField("掌握度", value: $mastery, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.center)
                                .frame(width: 52)
                            Text("/ \(Int(quizTarget))")
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                    } else {
                        Slider(value: $mastery, in: 0...max(quizTarget, 1), step: 1) {
                            Text("初始掌握度")
                        } minimumValueLabel: { Text("0") } maximumValueLabel: { Text("\(Int(quizTarget))") }
                        Text("掌握度 \(Int(mastery))/\(Int(quizTarget))")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }

                    Toggle("收藏", isOn: $isFavorite)
                    Toggle("置顶", isOn: $isPinned)
                    Toggle("设置复习提醒", isOn: $hasReviewDate)
                    if hasReviewDate {
                        DatePicker("复习日期", selection: $reviewDate, displayedComponents: [.date, .hourAndMinute])
                    }

                    Picker("图标", selection: $icon) {
                        ForEach(icons, id: \.self) { name in
                            Label(name, systemImage: name).tag(name)
                        }
                    }
                }

                Section {
                    if allCards.isEmpty {
                        Text("保存后可以在卡片之间建立关联。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        ForEach(allCards.prefix(40)) { other in
                            Button {
                                if relatedCardIDs.contains(other.id) { relatedCardIDs.remove(other.id) } else { relatedCardIDs.insert(other.id) }
                            } label: {
                                HStack {
                                    Text(other.title).foregroundStyle(Color.lumenInk).lineLimit(1)
                                    Spacer()
                                    Image(systemName: relatedCardIDs.contains(other.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(relatedCardIDs.contains(other.id) ? Color.lumenAccent : Color.lumenInkTertiary)
                                }
                            }
                        }
                    }
                } header: {
                    Text("关联卡片")
                }

                Section {
                    ForEach(questions) { question in
                        Button {
                            editingQuestion = question
                            showQuestionEditor = true
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(question.prompt.isEmpty ? "未命名题目" : question.prompt)
                                    .foregroundStyle(Color.lumenInk)
                                    .lineLimit(1)
                                Text(questionKindLabel(question.kind))
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkTertiary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        questions.remove(atOffsets: offsets)
                    }
                    Button {
                        editingQuestion = nil
                        showQuestionEditor = true
                    } label: {
                        Label("添加自测题", systemImage: "plus.circle")
                    }
                } header: {
                    Text("自测题目")
                } footer: {
                    Text("不设置题目时，自测默认使用“记得 / 不记得”。")
                }
            }
            .navigationTitle(card == nil ? "添加卡片" : "编辑卡片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .onChange(of: backgroundItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) {
                        backgroundImage = image
                        backgroundKind = "image"
                    }
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.plainText, .pdf, .image, .data], allowsMultipleSelection: false) { result in
                guard case .success(let urls) = result, let url = urls.first else { return }
                importFile(url)
            }
            .sheet(isPresented: $showQuestionEditor) {
                MagicQuestionEditor(question: editingQuestion) { question in
                    if let editingQuestion, let index = questions.firstIndex(where: { $0.id == editingQuestion.id }) {
                        questions[index] = question
                    } else {
                        questions.append(question)
                    }
                    showQuestionEditor = false
                    editingQuestion = nil
                }
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showFormulaInput) {
                FormulaInputSheet { formula in
                    content += content.isEmpty ? formula : "\n\n\(formula)"
                }
                .presentationDetents([.medium, .large])
            }
            .onChange(of: quizTarget) { _, newValue in
                mastery = min(mastery, max(newValue, 1))
            }
        }
    }

    private func load() {
        guard let card else { return }
        title = card.title
        summary = card.summary
        content = card.content
        courseName = card.courseName
        tagsText = card.tags.joined(separator: ", ")
        icon = card.icon
        importance = Double(card.importance)
        reviewIndex = Double(card.reviewIndex)
        backgroundKind = card.backgroundKind
        backgroundValue = card.backgroundValue
        backgroundImageName = card.backgroundImageName
        backgroundSVG = card.backgroundSVG
        backgroundColor1 = card.backgroundColor1
        backgroundColor2 = card.backgroundColor2
        backgroundAngle = Double(card.backgroundAngle)
        if !backgroundImageName.isEmpty {
            backgroundImage = UIImage(contentsOfFile: LumenFiles.magicURL(backgroundImageName).path)
        }
        attachmentNames = card.attachmentNames
        questions = card.questions
        sourceTitle = card.sourceTitle
        chapter = card.chapter
        page = card.page
        sourceURL = card.sourceURL
        hasReviewDate = card.reviewDate != nil
        reviewDate = card.reviewDate ?? Date()
        isFavorite = card.isFavorite
        isPinned = card.isPinned
        quizTarget = Double(card.quizTargetCount)
        mastery = Double(card.mastery)
        relatedCardIDs = Set(card.relatedCardIDs)
        secondaryTitle = card.secondaryTitle
        secondaryContent = card.secondaryContent
        formulaMode = card.formulaMode
        showSource = !(card.sourceTitle.isEmpty && card.chapter.isEmpty && card.page.isEmpty && card.sourceURL.isEmpty)
    }

    private func importFile(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else { return }
        let ext = url.pathExtension.lowercased()
        if ext == "md" || ext == "markdown" || ext == "txt" {
            if let text = String(data: data, encoding: .utf8) {
                content += content.isEmpty ? text : "\n\n\(text)"
            }
        } else {
            let name = LumenFiles.saveMagicFile(data: data, name: url.lastPathComponent)
            if let name { attachmentNames.append(name) }
        }
    }

    private func save() {
        let finalCourse = customCourse.trimmingCharacters(in: .whitespaces).isEmpty
            ? courseName
            : customCourse.trimmingCharacters(in: .whitespaces)
        var fileName = backgroundImageName
        if backgroundKind == "image", let backgroundImage {
            if !fileName.isEmpty { LumenFiles.deleteMagicFile(named: fileName) }
            fileName = LumenFiles.saveMagicFile(data: backgroundImage.jpegData(compressionQuality: 0.84) ?? Data(), name: "background.jpg") ?? ""
        } else if backgroundKind != "image" {
            if !fileName.isEmpty { LumenFiles.deleteMagicFile(named: fileName) }
            fileName = ""
        }

        let value = MagicCard(
            id: card?.id ?? UUID().uuidString,
            title: title.trimmingCharacters(in: .whitespaces),
            summary: summary.trimmingCharacters(in: .whitespaces),
            content: content,
            courseName: finalCourse,
            tags: tagsText.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "、" }).map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
            icon: icon,
            importance: Int(importance),
            reviewIndex: Int(reviewIndex),
            mastery: Int(mastery),
            viewCount: card?.viewCount ?? 0,
            quizCount: card?.quizCount ?? 0,
            quizTargetCount: max(Int(quizTarget), 1),
            backgroundKind: backgroundKind,
            backgroundValue: backgroundValue,
            backgroundImageName: fileName,
            backgroundSVG: backgroundKind == "svg" ? backgroundSVG : "",
            backgroundColor1: backgroundColor1,
            backgroundColor2: backgroundColor2,
            backgroundAngle: Int(backgroundAngle),
            attachmentNames: attachmentNames,
            questionsJSON: card?.questionsJSON ?? "",
            sourceTitle: showSource ? sourceTitle : "",
            chapter: showSource ? chapter : "",
            page: showSource ? page : "",
            sourceURL: showSource ? sourceURL : "",
            reviewDate: hasReviewDate ? reviewDate : nil,
            isFavorite: isFavorite,
            isPinned: isPinned,
            relatedCardIDs: Array(relatedCardIDs),
            secondaryTitle: "",
            secondaryContent: "",
            formulaMode: formulaMode,
            createdAt: card?.createdAt ?? .now,
            updatedAt: .now,
            lastReviewedAt: card?.lastReviewedAt
        )
        value.questions = questions
        onSave(value)
        dismiss()
    }

    private func questionKindLabel(_ kind: String) -> String {
        switch kind {
        case "boolean": return "判断题"
        case "fill": return "填空题"
        case "multiple": return "多选题"
        default: return "单选题"
        }
    }

    private func backgroundPresetLabel(_ key: String) -> String {
        switch key {
        case "math": return "数学"
        case "science": return "理科"
        case "humanities": return "文科"
        case "language": return "语言"
        case "cs": return "计算机"
        case "biology": return "生物"
        default: return key
        }
    }
}

// MARK: - Question editor

private struct MagicQuestionEditor: View {
    let question: MagicQuizQuestion?
    let onSave: (MagicQuizQuestion) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var kind = "boolean"
    @State private var prompt = ""
    @State private var optionsText = ""
    @State private var answer = ""
    @State private var explanation = ""

    var body: some View {
        NavigationStack {
            Form {
                Picker("题型", selection: $kind) {
                    Text("判断题").tag("boolean")
                    Text("填空题").tag("fill")
                    Text("单选题").tag("single")
                    Text("多选题").tag("multiple")
                }
                .pickerStyle(.segmented)
                TextField("题干", text: $prompt, axis: .vertical)
                    .lineLimit(2...5)
                if kind == "single" || kind == "multiple" {
                    TextField("选项，用逗号或换行分隔", text: $optionsText, axis: .vertical)
                    TextField("正确答案", text: $answer)
                } else if kind == "fill" {
                    TextField("正确答案", text: $answer)
                } else {
                    Picker("正确答案", selection: $answer) {
                        Text("正确").tag("true")
                        Text("错误").tag("false")
                    }
                }
                TextField("解析（可选）", text: $explanation, axis: .vertical)
            }
            .navigationTitle(question == nil ? "添加自测题" : "编辑自测题")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        let options = optionsText
                            .components(separatedBy: CharacterSet(charactersIn: ",\n，、"))
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        let answers = answer
                            .components(separatedBy: CharacterSet(charactersIn: ",，、"))
                            .map { $0.trimmingCharacters(in: .whitespaces) }
                            .filter { !$0.isEmpty }
                        onSave(
                            MagicQuizQuestion(
                                id: question?.id ?? UUID().uuidString,
                                kind: kind,
                                prompt: prompt,
                                options: options,
                                answer: answers.first ?? answer,
                                answers: answers,
                                explanation: explanation
                            )
                        )
                        dismiss()
                    }
                    .disabled(prompt.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                guard let question else { return }
                kind = question.kind
                prompt = question.prompt
                optionsText = question.options.joined(separator: ", ")
                answer = question.answers.isEmpty ? question.answer : question.answers.joined(separator: ", ")
                explanation = question.explanation
            }
        }
    }
}

// MARK: - In-app formula keyboard

struct FormulaInputSheet: View {
    let onInsert: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var formula = ""
    @State private var copied = false

    private let rows: [[String]] = [
        ["x", "y", "z", "+", "−", "×", "÷", "=", "≠"],
        ["≈", "≤", "≥", "±", "√", "∫", "∑", "∏", "∞"],
        ["π", "θ", "α", "β", "γ", "Δ", "∂", "→", "⇌"],
        ["(", ")", "[", "]", "{", "}", "^", "_", "°"],
        ["sin", "cos", "tan", "log", "ln", "lim", "dy/dx", "a²", "x²"]
    ]

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("应用内公式输入")
                    .font(.headline)
                TextField("输入或点击下方符号", text: $formula, axis: .vertical)
                    .lineLimit(3...6)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(.body, design: .monospaced))

                ScrollView {
                    VStack(spacing: 6) {
                        ForEach(rows.indices, id: \.self) { index in
                            HStack(spacing: 5) {
                                ForEach(rows[index], id: \.self) { key in
                                    Button {
                                        formula += key
                                    } label: {
                                        Text(key)
                                            .font(.system(size: 13, weight: .medium, design: .monospaced))
                                            .frame(maxWidth: .infinity, minHeight: 32)
                                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.lumenSurface))
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)

                HStack(spacing: LumenSpacing.sm) {
                    Button {
                        UIPasteboard.general.string = formula
                        copied = true
                    } label: {
                        Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    Button {
                        onInsert(formula)
                        dismiss()
                    } label: {
                        Label("插入卡片", systemImage: "arrow.down.to.line")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(formula.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .padding(LumenSpacing.lg)
            .background(LumenBackground())
            .navigationTitle("公式输入")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}
