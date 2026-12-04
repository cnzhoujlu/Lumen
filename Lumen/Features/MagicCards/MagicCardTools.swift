import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

// MARK: - Imported file

enum MagicFileKind: Equatable {
    case json, markdown, image, document
}

struct MagicImportedFile: Identifiable {
    let id = UUID()
    let name: String
    let data: Data
    let kind: MagicFileKind
}

// MARK: - AI prompt import

enum MagicCardAIParser {
    static func prompt(courses: [String]) -> String {
        let courseList = courses.isEmpty ? "（暂无课程，可留空）" : courses.map { "- \($0)" }.joined(separator: "\n")
        return """
        你是知识卡片设计师。请把用户提供的课件、笔记、图片或知识点整理成便于记忆的 MagicCards 卡片。

        输出要求：
        1. 只输出 JSON，不要解释；
        2. 优先输出一个 ```json 代码块；如果支持文件，也可返回 .json 文件；
        3. 自动匹配用户已有课程，无法匹配时 courseName 留空；
        4. 抓住重点，不遗漏关键定义、公式、对比、易错点；
        5. 输出前二次检查事实和题目答案；
        6. 为每张卡片设计 1–3 道自测题，题型可用 boolean/fill/single/multiple；
        7. 颜色、图标等主观项不要填，由用户在 App 中决定。

        JSON 结构：
        ```json
        {
          "cards": [
            {
              "title": "卡片标题",
              "summary": "一句话描述",
              "content": "Markdown 内容，支持公式符号",
              "courseName": "从已有课程匹配，无法匹配留空",
              "tags": ["标签"],
              "importance": 1,
              "questions": [
                {
                  "kind": "boolean",
                  "prompt": "题干",
                  "options": [],
                  "answer": "true",
                  "answers": [],
                  "explanation": "解析"
                }
              ]
            }
          ]
        }
        ```

        用户已有课程：
        \(courseList)
        """
    }

    static func parse(_ raw: String) throws -> [MagicCard] {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let newline = text.firstIndex(of: "\n") { text = String(text[text.index(after: newline)...]) }
            if let fence = text.range(of: "```", options: .backwards) { text = String(text[..<fence.lowerBound]) }
        }
        guard let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]"),
              let arrayData = String(text[start...end]).data(using: .utf8) else {
            throw MagicImportError.message("没有找到 JSON 数组。")
        }
        var objects: [[String: Any]] = []
        if let raw = try? JSONSerialization.jsonObject(with: arrayData),
           let array = raw as? [[String: Any]] {
            objects = array
        } else if let rootStart = text.firstIndex(of: "{"), let rootEnd = text.lastIndex(of: "}"),
                  let rootData = String(text[rootStart...rootEnd]).data(using: .utf8),
                  let raw = try? JSONSerialization.jsonObject(with: rootData),
                  let root = raw as? [String: Any] {
            objects = (root["cards"] as? [[String: Any]]) ?? (root["items"] as? [[String: Any]]) ?? []
        }
        guard !objects.isEmpty else { throw MagicImportError.message("JSON 里没有 cards 数组。") }

        return objects.compactMap { object in
            let title = object["title"] as? String ?? ""
            guard !title.isEmpty else { return nil }
            let questions = (object["questions"] as? [[String: Any]] ?? []).compactMap { item -> MagicQuizQuestion? in
                let prompt = item["prompt"] as? String ?? ""
                guard !prompt.isEmpty else { return nil }
                let options = item["options"] as? [String] ?? []
                let answers = item["answers"] as? [String] ?? []
                return MagicQuizQuestion(
                    id: UUID().uuidString,
                    kind: item["kind"] as? String ?? "boolean",
                    prompt: prompt,
                    options: options,
                    answer: item["answer"] as? String ?? "",
                    answers: answers,
                    explanation: item["explanation"] as? String ?? ""
                )
            }
            return MagicCard(
                title: title,
                summary: object["summary"] as? String ?? "",
                content: object["content"] as? String ?? "",
                courseName: object["courseName"] as? String ?? "",
                tags: object["tags"] as? [String] ?? [],
                importance: min(max(object["importance"] as? Int ?? 5, 1), 10),
                questionsJSON: {
                    guard let data = try? JSONEncoder().encode(questions), let value = String(data: data, encoding: .utf8) else { return "" }
                    return value
                }()
            )
        }
    }
}

enum MagicImportError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}

struct MagicAIImportView: View {
    let courses: [Course]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @State private var input = ""
    @State private var parsed: [MagicCard] = []
    @State private var selected: Set<String> = []
    @State private var errorMessage: String?
    @State private var editingCard: MagicCard?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    promptCard
                    TextEditor(text: $input)
                        .frame(minHeight: 150)
                        .padding(8)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurfaceAlt))
                        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                    Button {
                        parse()
                    } label: {
                        Label("解析卡片", systemImage: "square.and.arrow.down")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)

                    if let errorMessage {
                        Text(errorMessage).font(.caption).foregroundStyle(Color.lumenCoral)
                    }
                    if !parsed.isEmpty {
                        HStack {
                            Text("待导入 \(parsed.count) 张").font(.headline)
                            Spacer()
                            Button("全选") { selected = Set(parsed.map(\.id)) }
                                .font(.caption)
                        }
                        ForEach(parsed) { card in
                            HStack(spacing: LumenSpacing.md) {
                                Button {
                                    if selected.contains(card.id) { selected.remove(card.id) } else { selected.insert(card.id) }
                                } label: {
                                    Image(systemName: selected.contains(card.id) ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected.contains(card.id) ? Color.lumenAccent : Color.lumenInkTertiary)
                                }
                                .buttonStyle(.plain)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.title).font(.subheadline.weight(.semibold))
                                    Text(card.summary).font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(2)
                                }
                                Spacer()
                                Button("编辑") { editingCard = card }
                                    .font(.caption)
                            }
                            .lumenCard()
                        }
                        Button {
                            importSelected()
                        } label: {
                            Label("导入选中卡片", systemImage: "square.and.arrow.down.on.square")
                                .frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenMint)
                        .disabled(selected.isEmpty)
                    }
                }
                .padding(LumenSpacing.lg)
            }
            .background(LumenBackground())
            .navigationTitle("AI 辅助导入卡片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
            .sheet(item: $editingCard) { card in
                MagicCardEditor(card: card, courses: courses) { saved in
                    if let index = parsed.firstIndex(where: { $0.id == card.id }) {
                        parsed[index] = saved
                    }
                    editingCard = nil
                }
                .presentationDetents([.large])
            }
        }
    }

    private var promptCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("推荐使用 Workbuddy 等 Agent 式 AI").font(.headline)
            Text("把课件、笔记或图片发给 AI，让它按提示词拆成多张知识卡片。App 不调用任何模型。")
                .font(.caption).foregroundStyle(Color.lumenInkSecondary)
            HStack(spacing: 8) {
                Button { copyPrompt() } label: {
                    Label("复制 Prompt", systemImage: "doc.on.doc").frame(maxWidth: .infinity, minHeight: 38)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenViolet)
            }
            HStack(spacing: 8) {
                ForEach(AIApp.allCases, id: \.self) { app in
                    Button {
                        UIPasteboard.general.string = MagicCardAIParser.prompt(courses: courses.map(\.name))
                        AIAppLauncher.open(app)
                    } label: {
                        Text("复制并打开 \(app.name)")
                            .font(.caption2.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .lumenCard()
    }

    private func copyPrompt() {
        UIPasteboard.general.string = MagicCardAIParser.prompt(courses: courses.map(\.name))
        toast.show("Prompt 已复制")
    }

    private func parse() {
        do {
            parsed = try MagicCardAIParser.parse(input)
            selected = Set(parsed.map(\.id))
            errorMessage = nil
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? "JSON 解析失败"
        }
    }

    private func importSelected() {
        for card in parsed where selected.contains(card.id) {
            context.insert(card)
        }
        try? context.save()
        toast.show("已导入 \(selected.count) 张卡片")
        dismiss()
    }
}

// MARK: - Management

struct MagicCardManagementView: View {
    let cards: [MagicCard]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @State private var selected: Set<String> = []
    @State private var query = ""
    @State private var course = "all"

    private var filtered: [MagicCard] {
        cards.filter { card in
            (course == "all" || card.courseName == course) &&
            (query.isEmpty || [card.title, card.summary, card.content, card.courseName].joined(separator: " ").localizedCaseInsensitiveContains(query))
        }
    }

    private var courses: [String] {
        Array(Set(cards.map(\.courseName).filter { !$0.isEmpty })).sorted()
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("课程", selection: $course) {
                        Text("全部课程").tag("all")
                        ForEach(courses, id: \.self) { Text($0).tag($0) }
                    }
                    ForEach(filtered) { card in
                        Button {
                            if selected.contains(card.id) { selected.remove(card.id) } else { selected.insert(card.id) }
                        } label: {
                            HStack {
                                Image(systemName: selected.contains(card.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(card.id) ? Color.lumenAccent : Color.lumenInkTertiary)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(card.title).foregroundStyle(Color.lumenInk)
                                    Text(card.courseName.isEmpty ? "未分类" : card.courseName)
                                        .font(.caption).foregroundStyle(Color.lumenInkSecondary)
                                }
                                Spacer()
                                Text("\(card.importance)").font(.caption).foregroundStyle(Color.lumenAmber)
                            }
                        }
                    }
                }
            }
            .searchable(text: $query, prompt: "搜索卡片")
            .navigationTitle("卡片管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        selected = selected.count == filtered.count ? [] : Set(filtered.map(\.id))
                    } label: {
                        Text(selected.count == filtered.count ? "取消全选" : "全选")
                    }
                    .font(.caption)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(role: .destructive) {
                        for card in cards where selected.contains(card.id) {
                            MagicCardBackground.deleteFiles(of: card)
                            context.delete(card)
                        }
                        try? context.save()
                        selected = []
                        toast.show("已删除选中卡片")
                    } label: {
                        Label("删除", systemImage: "trash")
                    }
                    .disabled(selected.isEmpty)
                }
            }
        }
    }
}

// MARK: - Self test

struct MagicSelfTestView: View {
    let cards: [MagicCard]
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var index = 0
    @State private var revealed = false
    @State private var correct = 0

    private var active: [MagicCard] { cards.filter { !$0.title.isEmpty }.shuffled() }

    var body: some View {
        NavigationStack {
            VStack(spacing: LumenSpacing.lg) {
                if active.isEmpty {
                    LumenEmptyState(title: "还没有可自测的卡片", message: "先添加或导入一些卡片。", systemImage: "checkmark.circle")
                } else if index >= active.count {
                    VStack(spacing: 10) {
                        Image(systemName: "trophy.fill").font(.system(size: 44)).foregroundStyle(Color.lumenAmber)
                        Text("本轮完成").font(.title2.weight(.bold))
                        Text("\(correct)/\(active.count) 张卡片已复习").foregroundStyle(Color.lumenInkSecondary)
                        Button("再来一轮") { index = 0; correct = 0; revealed = false }
                            .buttonStyle(.borderedProminent)
                    }
                } else {
                    let card = active[index]
                    Text("\(index + 1)/\(active.count)").font(.caption).foregroundStyle(Color.lumenInkTertiary)
                    Button { revealed.toggle() } label: {
                        ZStack(alignment: .bottomLeading) {
                            MagicCardBackground(card: card)
                            LinearGradient(colors: [.clear, .black.opacity(0.6)], startPoint: .center, endPoint: .bottom)
                            VStack(alignment: .leading, spacing: 6) {
                                Text(card.title).font(.title2.weight(.bold))
                                Text(revealed ? card.content : (card.summary.isEmpty ? "点击翻转查看内容" : card.summary))
                                    .font(.subheadline)
                                    .lineLimit(revealed ? 12 : 3)
                            }
                            .foregroundStyle(.white)
                            .padding(LumenSpacing.lg)
                        }
                        .frame(height: 300)
                        .clipShape(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .animation(.snappy, value: revealed)

                    if let question = card.questions.first {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(question.prompt).font(.subheadline.weight(.semibold))
                            if !question.options.isEmpty {
                                Text(question.options.joined(separator: " · "))
                                    .font(.caption)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard()
                    }

                    HStack(spacing: LumenSpacing.md) {
                        Button {
                            answer(card, known: false)
                        } label: {
                            Label("不记得", systemImage: "xmark").frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .buttonStyle(.bordered)
                        .tint(Color.lumenCoral)
                        Button {
                            answer(card, known: true)
                        } label: {
                            Label("记得", systemImage: "checkmark").frame(maxWidth: .infinity, minHeight: 46)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenMint)
                    }
                }
                Spacer()
            }
            .padding(LumenSpacing.lg)
            .background(LumenBackground())
            .navigationTitle("自测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
        }
    }

    private func answer(_ card: MagicCard, known: Bool) {
        card.quizCount += 1
        card.mastery = known ? min(card.mastery + 1, 5) : max(card.mastery - 1, 0)
        card.lastReviewedAt = .now
        try? context.save()
        if known { correct += 1 }
        index += 1
        revealed = false
    }
}

// MARK: - Plaza

struct MagicCardPlazaView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: LumenSpacing.lg) {
                Image(systemName: "square.grid.3x3.fill")
                    .font(.system(size: 46))
                    .foregroundStyle(Color.lumenViolet)
                Text("卡片广场").font(.title2.weight(.bold))
                Text("正在准备中。未来可以浏览、分享和导入其他学习者制作的卡片。")
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .multilineTextAlignment(.center)
                Button("知道了") { dismiss() }
                    .buttonStyle(.borderedProminent)
            }
            .padding(LumenSpacing.xl)
            .navigationTitle("卡片广场")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
        }
    }
}

// MARK: - File review

struct MagicFileImportReview: View {
    let file: MagicImportedFile
    let courses: [Course]
    let onDone: () -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @State private var cards: [MagicCard] = []
    @State private var error: String?

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    HStack {
                        Image(systemName: icon).font(.title2).foregroundStyle(Color.lumenAccent)
                        Text(file.name).font(.headline).lineLimit(1)
                    }
                    if file.kind == .image, let image = UIImage(data: file.data) {
                        Image(uiImage: image).resizable().scaledToFit().frame(maxHeight: 220).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    if file.kind == .markdown, let text = String(data: file.data, encoding: .utf8) {
                        Text(text).font(.caption).lineLimit(12).foregroundStyle(Color.lumenInkSecondary)
                    }
                    if let error { Text(error).font(.caption).foregroundStyle(Color.lumenCoral) }
                    if !cards.isEmpty {
                        Text("将导入 \(cards.count) 张卡片").font(.headline)
                        ForEach(cards) { card in
                            VStack(alignment: .leading, spacing: 2) {
                                Text(card.title).font(.subheadline.weight(.semibold))
                                Text(card.summary).font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(2)
                            }
                            .lumenCard()
                        }
                        Button("导入这些卡片") {
                            for card in cards { context.insert(card) }
                            try? context.save()
                            toast.show("已导入 \(cards.count) 张卡片")
                            onDone()
                            dismiss()
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenMint)
                    } else {
                        Button("作为新卡片导入") {
                            makeSingleCard()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding(LumenSpacing.lg)
            }
            .background(LumenBackground())
            .navigationTitle("导入文件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
            .onAppear(perform: load)
        }
    }

    private var icon: String {
        switch file.kind {
        case .json: return "curlybraces"
        case .markdown: return "doc.text"
        case .image: return "photo"
        case .document: return "doc"
        }
    }

    private func load() {
        guard file.kind == .json else { return }
        guard let text = String(data: file.data, encoding: .utf8) else { return }
        do {
            cards = try MagicCardAIParser.parse(text)
        } catch {
            self.error = (error as? LocalizedError)?.errorDescription ?? "JSON 解析失败"
        }
    }

    private func makeSingleCard() {
        let name = file.name
        let content = file.kind == .markdown ? (String(data: file.data, encoding: .utf8) ?? "") : ""
        var attachment: [String] = []
        if file.kind != .markdown, let saved = LumenFiles.saveMagicFile(data: file.data, name: name) {
            attachment = [saved]
        }
        let card = MagicCard(
            title: (name as NSString).deletingPathExtension,
            summary: "从文件导入",
            content: content,
            attachmentNames: attachment
        )
        context.insert(card)
        try? context.save()
        toast.show("已导入卡片")
        onDone()
        dismiss()
    }
}
