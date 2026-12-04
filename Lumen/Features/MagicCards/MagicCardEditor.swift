import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import UIKit

// MARK: - Card editor

struct MagicCardEditor: View {
    let card: MagicCard?
    let courses: [Course]
    let onSave: (MagicCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var summary = ""
    @State private var content = ""
    @State private var courseName = ""
    @State private var customCourse = ""
    @State private var tagsText = ""
    @State private var icon = "sparkles"
    @State private var importance = 5.0
    @State private var backgroundKind = "gradient"
    @State private var backgroundValue = "blue"
    @State private var backgroundImageName = ""
    @State private var backgroundImage: UIImage?
    @State private var attachmentNames: [String] = []
    @State private var questions: [MagicQuizQuestion] = []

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
                    }
                    .pickerStyle(.segmented)

                    if backgroundKind != "image" {
                        HStack(spacing: 8) {
                            ForEach(colors, id: \.self) { key in
                                Button {
                                    backgroundValue = key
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

                    Picker("图标", selection: $icon) {
                        ForEach(icons, id: \.self) { name in
                            Label(name, systemImage: name).tag(name)
                        }
                    }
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
        backgroundKind = card.backgroundKind
        backgroundValue = card.backgroundValue
        backgroundImageName = card.backgroundImageName
        if !backgroundImageName.isEmpty {
            backgroundImage = UIImage(contentsOfFile: LumenFiles.magicURL(backgroundImageName).path)
        }
        attachmentNames = card.attachmentNames
        questions = card.questions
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
        if let backgroundImage {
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
            mastery: card?.mastery ?? 0,
            viewCount: card?.viewCount ?? 0,
            quizCount: card?.quizCount ?? 0,
            backgroundKind: backgroundKind,
            backgroundValue: backgroundValue,
            backgroundImageName: fileName,
            attachmentNames: attachmentNames,
            questionsJSON: card?.questionsJSON ?? "",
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
