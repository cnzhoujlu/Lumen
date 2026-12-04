import SwiftUI
import UIKit

// MARK: - Remote skill model

struct SkillCatalog: Decodable {
    let version: Int?
    let updatedAt: String?
    let skills: [SkillItem]
}

struct SkillItem: Decodable, Identifiable, Hashable {
    let id: String
    let title: String
    let summary: String
    let author: String
    let tags: [String]
    let path: String
    let updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case id, title, summary, author, tags, path, updatedAt
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = (try? c.decode(String.self, forKey: .id)) ?? UUID().uuidString
        title = (try? c.decode(String.self, forKey: .title)) ?? "未命名 Skill"
        summary = (try? c.decode(String.self, forKey: .summary)) ?? ""
        author = (try? c.decode(String.self, forKey: .author)) ?? ""
        tags = (try? c.decode([String].self, forKey: .tags)) ?? []
        path = (try? c.decode(String.self, forKey: .path)) ?? ""
        updatedAt = try? c.decode(String.self, forKey: .updatedAt)
    }
}

struct SkillJumpTarget: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var url: String

    static let defaults: [SkillJumpTarget] = [
        SkillJumpTarget(id: "deepseek", name: "DeepSeek", url: "deepseek://"),
        SkillJumpTarget(id: "workbuddy", name: "WorkBuddy", url: "workbuddy://"),
        SkillJumpTarget(id: "doubao", name: "豆包", url: "doubao://")
    ]
}

// MARK: - Skill assistant

struct SkillAssistantView: View {
    private static let baseURL = URL(string: "https://kronoszhou.com/lumen/")!
    private static let metadataURL = URL(string: "https://kronoszhou.com/lumen/metadata.json")!

    @State private var catalog: SkillCatalog?
    @State private var query = ""
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var showTargets = false
    @AppStorage("lumen.skill.targets") private var targetsRaw = ""

    private var targets: [SkillJumpTarget] {
        guard let data = targetsRaw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([SkillJumpTarget].self, from: data),
              !decoded.isEmpty else { return SkillJumpTarget.defaults }
        return decoded
    }

    private var filtered: [SkillItem] {
        let all = catalog?.skills ?? []
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return all }
        return all.filter { skill in
            ([skill.title, skill.summary, skill.author] + skill.tags)
                .joined(separator: " ")
                .lowercased()
                .contains(value)
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                searchField
                if let errorMessage {
                    errorCard(errorMessage)
                }
                if let catalog {
                    Text("\(catalog.skills.count) 个 Skill · 更新于 \(catalog.updatedAt ?? "—")")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                LazyVStack(spacing: LumenSpacing.sm) {
                    ForEach(filtered) { skill in
                        NavigationLink(value: Route.skillDetail(skill)) {
                            skillCard(skill)
                        }
                        .buttonStyle(.plain)
                    }
                }
                if !loading && filtered.isEmpty && errorMessage == nil {
                    LumenEmptyState(
                        title: "没有匹配的 Skill",
                        message: "换一个关键词，或下拉刷新远端目录。",
                        systemImage: "sparkle.magnifyingglass"
                    )
                    .lumenCard()
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("Skill 助手")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showTargets = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                }
                .accessibilityLabel("跳转设置")
            }
        }
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $showTargets) {
            SkillTargetsEditor(targets: targets) { updated in
                if let data = try? JSONEncoder().encode(updated),
                   let text = String(data: data, encoding: .utf8) {
                    targetsRaw = text
                }
            }
            .presentationDetents([.medium, .large])
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索 Skill、作者或 tag", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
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
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private func skillCard(_ skill: SkillItem) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(skill.title)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            if !skill.summary.isEmpty {
                Text(skill.summary)
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
            }
            HStack(spacing: 6) {
                Text(skill.author.isEmpty ? "未知作者" : skill.author)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                ForEach(skill.tags.prefix(4), id: \.self) { tag in
                    Text("#\(tag)")
                        .font(.caption2)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }

    private func errorCard(_ message: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("目录加载失败", systemImage: "wifi.exclamationmark")
                .font(.headline)
                .foregroundStyle(Color.lumenCoral)
            Text(message)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            Button("重试") { Task { await load() } }
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
        }
        .lumenCard()
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: Self.metadataURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            catalog = try JSONDecoder().decode(SkillCatalog.self, from: data)
            errorMessage = nil
        } catch {
            errorMessage = "无法读取 \(Self.metadataURL.absoluteString)：\(error.localizedDescription)"
        }
    }
}

// MARK: - Detail

struct SkillDetailView: View {
    let skill: SkillItem

    @State private var markdown = ""
    @State private var loading = false
    @State private var errorMessage: String?
    @State private var copied = false
    @AppStorage("lumen.skill.targets") private var targetsRaw = ""

    private var targets: [SkillJumpTarget] {
        guard let data = targetsRaw.data(using: .utf8),
              let decoded = try? JSONDecoder().decode([SkillJumpTarget].self, from: data),
              !decoded.isEmpty else { return SkillJumpTarget.defaults }
        return decoded
    }

    private var skillURL: URL {
        URL(string: skill.path, relativeTo: URL(string: "https://kronoszhou.com/lumen/")!)?.absoluteURL
            ?? URL(string: "https://kronoszhou.com/lumen/\(skill.path)")!
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                if loading {
                    ProgressView().frame(maxWidth: .infinity).padding(.top, 30)
                } else if let errorMessage {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("内容加载失败").font(.headline)
                        Text(errorMessage).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                        Button("重试") { Task { await load() } }
                            .font(.caption.weight(.semibold))
                    }
                    .lumenCard()
                } else {
                    SkillMarkdownView(markdown: markdown)
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 100)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(skill.title)
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .safeAreaInset(edge: .bottom) {
            actionBar
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(skill.title)
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.lumenInk)
            if !skill.summary.isEmpty {
                Text(skill.summary)
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            HStack(spacing: 6) {
                Text(skill.author.isEmpty ? "未知作者" : skill.author)
                ForEach(skill.tags, id: \.self) { tag in
                    Text("#\(tag)")
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                }
                Spacer()
                if let updatedAt = skill.updatedAt {
                    Text(updatedAt)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
        }
        .lumenCard()
    }

    private var actionBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Button {
                    UIPasteboard.general.string = markdown
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) { copied = false }
                } label: {
                    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
            }
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(targets) { target in
                        Button {
                            UIPasteboard.general.string = markdown
                            if let app = AIApp(rawValue: target.id) {
                                AIAppLauncher.open(app)
                            } else {
                                AIAppLauncher.openURLString(target.url)
                            }
                        } label: {
                            Text("复制并跳转 \(target.name)")
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .frame(minHeight: 38)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenAccent)
                    }
                }
                .padding(.horizontal, LumenSpacing.lg)
            }
            .scrollIndicators(.hidden)
        }
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    private func load() async {
        loading = true
        defer { loading = false }
        do {
            let (data, response) = try await URLSession.shared.data(from: skillURL)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                throw URLError(.badServerResponse)
            }
            markdown = String(data: data, encoding: .utf8) ?? ""
            errorMessage = nil
        } catch {
            errorMessage = "无法读取 \(skillURL.absoluteString)：\(error.localizedDescription)"
        }
    }
}

// MARK: - Markdown

private struct SkillMarkdownView: View {
    let markdown: String

    private enum Block: Identifiable {
        case heading(Int, String)
        case text(String)
        case quote(String)
        case bullet(String)
        case code(String, String)

        var id: String {
            switch self {
            case .heading(let level, let text): return "h\(level)-\(text)"
            case .text(let text): return "p-\(text)"
            case .quote(let text): return "q-\(text)"
            case .bullet(let text): return "b-\(text)"
            case .code(let language, let code): return "c-\(language)-\(code.prefix(24))"
            }
        }
    }

    private var blocks: [Block] {
        var result: [Block] = []
        var codeLines: [String] = []
        var codeLanguage = ""
        var inCode = false
        var paragraph: [String] = []

        func flushParagraph() {
            guard !paragraph.isEmpty else { return }
            result.append(.text(paragraph.joined(separator: " ")))
            paragraph = []
        }

        for raw in markdown.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n") {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.hasPrefix("```") {
                if inCode {
                    result.append(.code(codeLanguage, codeLines.joined(separator: "\n")))
                    codeLines = []
                    codeLanguage = ""
                    inCode = false
                } else {
                    flushParagraph()
                    inCode = true
                    codeLanguage = String(line.dropFirst(3))
                }
                continue
            }
            if inCode {
                codeLines.append(raw)
                continue
            }
            if line.isEmpty {
                flushParagraph()
                continue
            }
            if line.hasPrefix("#") {
                flushParagraph()
                let level = min(line.prefix(while: { $0 == "#" }).count, 3)
                let text = line.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces)
                result.append(.heading(level, text))
                continue
            }
            if line.hasPrefix("> ") {
                flushParagraph()
                result.append(.quote(String(line.dropFirst(2))))
                continue
            }
            if line.hasPrefix("- ") || line.hasPrefix("* ") {
                flushParagraph()
                result.append(.bullet(String(line.dropFirst(2))))
                continue
            }
            paragraph.append(line)
        }
        flushParagraph()
        if inCode, !codeLines.isEmpty {
            result.append(.code(codeLanguage, codeLines.joined(separator: "\n")))
        }
        return result
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            ForEach(blocks) { block in
                switch block {
                case .heading(let level, let text):
                    Text(text)
                        .font(level == 1 ? .title2.weight(.bold) : level == 2 ? .title3.weight(.bold) : .headline)
                        .foregroundStyle(Color.lumenInk)
                        .padding(.top, 4)
                case .text(let text):
                    Text(inline(text))
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInk)
                        .fixedSize(horizontal: false, vertical: true)
                case .quote(let text):
                    HStack(alignment: .top, spacing: 8) {
                        Rectangle().fill(Color.lumenAccent).frame(width: 2)
                        Text(inline(text))
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    .padding(.vertical, 2)
                case .bullet(let text):
                    HStack(alignment: .top, spacing: 8) {
                        Circle().fill(Color.lumenAccent).frame(width: 4, height: 4).padding(.top, 7)
                        Text(inline(text))
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenInk)
                    }
                case .code(let language, let code):
                    VStack(alignment: .leading, spacing: 4) {
                        if !language.isEmpty {
                            Text(language)
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        ScrollView(.horizontal) {
                            Text(code)
                                .font(.system(.caption, design: .monospaced))
                                .foregroundStyle(Color.lumenInk)
                                .textSelection(.enabled)
                                .padding(10)
                        }
                    }
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.lumenSurfaceAlt))
                }
            }
        }
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(
            markdown: text,
            options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace)
        )) ?? AttributedString(text)
    }
}

// MARK: - Jump targets

private struct SkillTargetsEditor: View {
    @State var targets: [SkillJumpTarget]
    let onSave: ([SkillJumpTarget]) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""
    @State private var newURL = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ForEach($targets) { $target in
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("名称", text: $target.name)
                            TextField("URL", text: $target.url)
                                .textInputAutocapitalization(.never)
                                .autocorrectionDisabled()
                        }
                    }
                    .onDelete { offsets in targets.remove(atOffsets: offsets) }
                } header: {
                    Text("详情页跳转按钮")
                } footer: {
                    Text("复制 Skill 后会打开这里的 URL；可以改成任意 AI 工具。")
                }

                Section("新增") {
                    TextField("名称", text: $newName)
                    TextField("https://…", text: $newURL)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Button("添加") {
                        let name = newName.trimmingCharacters(in: .whitespaces)
                        let url = newURL.trimmingCharacters(in: .whitespaces)
                        guard !name.isEmpty, !url.isEmpty else { return }
                        targets.append(SkillJumpTarget(id: UUID().uuidString, name: name, url: url))
                        newName = ""
                        newURL = ""
                    }
                }

                Section {
                    Button("恢复默认按钮") {
                        targets = SkillJumpTarget.defaults
                    }
                }
            }
            .navigationTitle("跳转设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        onSave(targets.filter { !$0.name.isEmpty && !$0.url.isEmpty })
                        dismiss()
                    }
                }
            }
        }
    }
}
