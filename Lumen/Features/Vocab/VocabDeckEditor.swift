import SwiftUI
import SwiftData

struct VocabDraft: Identifiable, Equatable {
    var id = UUID().uuidString
    var term: String
    var meaning: String
    var phonetic: String = ""
    var partOfSpeech: String = ""
    var tags: [String] = []
    var example: String = ""
    var exampleTranslation: String = ""
}

struct VocabDeckEditor: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \VocabWord.term) private var dictionary: [VocabWord]
    @StateObject private var ecDictionary = ECDictionary.shared

    @State private var name = ""
    @State private var summary = ""
    @State private var difficulty = "自定义"
    @State private var author = "我"
    @State private var searchText = ""
    @State private var dictionaryHits: [ECDictionaryEntry] = []
    @State private var drafts: [VocabDraft] = []
    @State private var showManual = false

    private var results: [VocabWord] {
        guard !searchText.isEmpty else { return [] }
        var seen = Set<String>()
        let chosen = Set(drafts.map { $0.term.lowercased() })
        return dictionary.filter {
            !chosen.contains($0.term.lowercased())
                && seen.insert($0.term.lowercased()).inserted
                && ($0.term.localizedCaseInsensitiveContains(searchText) || $0.meaning.localizedCaseInsensitiveContains(searchText))
        }
        .prefix(10)
        .map { $0 }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("题库信息") {
                    TextField("题库名称", text: $name)
                    TextField("简介", text: $summary, axis: .vertical)
                    TextField("难度", text: $difficulty)
                    TextField("作者", text: $author)
                }

                Section("搜词加词") {
                    HStack {
                        Image(systemName: "magnifyingglass").foregroundStyle(Color.lumenInkTertiary)
                        TextField("搜索已有词典", text: $searchText)
                    }
                    ForEach(results) { word in
                        Button {
                            drafts.append(VocabDraft(term: word.term, meaning: word.meaning, phonetic: word.phonetic, partOfSpeech: word.partOfSpeech, tags: word.tags, example: word.example, exampleTranslation: word.exampleTranslation))
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(word.term).foregroundStyle(Color.lumenInk)
                                    Text(word.meaning).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(dictionaryHits) { entry in
                        Button {
                            drafts.append(VocabDraft(term: entry.word, meaning: entry.displayMeaning, phonetic: entry.phonetic, partOfSpeech: entry.displayPOS, tags: entry.tags))
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    HStack(spacing: 5) {
                                        Text(entry.word).foregroundStyle(Color.lumenInk)
                                        if !entry.displayPOS.isEmpty { Text(entry.displayPOS).font(.caption2).foregroundStyle(Color.lumenAccent) }
                                    }
                                    Text(entry.displayMeaning).font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        showManual = true
                    } label: {
                        Label("词典里没有？手动添加单词", systemImage: "square.and.pencil")
                    }
                    .font(.caption)
                }

                Section("已添加 · \(drafts.count)") {
                    if drafts.isEmpty {
                        Text("还没有单词").foregroundStyle(Color.lumenInkTertiary)
                    }
                    ForEach(drafts) { draft in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(draft.term).font(.subheadline.weight(.semibold))
                            Text(draft.meaning).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                        }
                    }
                    .onDelete { drafts.remove(atOffsets: $0) }
                }
            }
            .navigationTitle("创建题库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建词库") { createDeck() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || drafts.isEmpty)
                }
            }
            .sheet(isPresented: $showManual) {
                VocabManualWordView { draft in
                    drafts.append(draft)
                }
            }
            .onChange(of: searchText) { _, value in
                dictionaryHits = value.isEmpty ? [] : ecDictionary.search(value, limit: 8)
            }
            .onChange(of: ecDictionary.state) { _, _ in
                dictionaryHits = searchText.isEmpty ? [] : ecDictionary.search(searchText, limit: 8)
            }
            .task { await ecDictionary.prepare() }
        }
    }

    private func createDeck() {
        let deck = VocabDeck(
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            difficulty: difficulty.isEmpty ? "自定义" : difficulty,
            author: author.isEmpty ? "我" : author,
            kind: .custom
        )
        context.insert(deck)
        for draft in drafts {
            let word = VocabWord(term: draft.term, meaning: draft.meaning, phonetic: draft.phonetic, partOfSpeech: draft.partOfSpeech, tags: draft.tags, example: draft.example, exampleTranslation: draft.exampleTranslation)
            word.deck = deck
            context.insert(word)
        }
        try? context.save()
        toast.show("题库已创建")
        dismiss()
    }
}

struct VocabAddWordsView: View {
    let deck: VocabDeck
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \VocabWord.term) private var dictionary: [VocabWord]
    @StateObject private var ecDictionary = ECDictionary.shared
    @State private var searchText = ""
    @State private var showManual = false
    @State private var dictionaryHits: [ECDictionaryEntry] = []

    private var results: [VocabWord] {
        guard !searchText.isEmpty else { return [] }
        let existing = Set(deck.words.map { $0.term.lowercased() })
        var seen = Set<String>()
        return dictionary.filter {
            !existing.contains($0.term.lowercased())
                && seen.insert($0.term.lowercased()).inserted
                && ($0.term.localizedCaseInsensitiveContains(searchText) || $0.meaning.localizedCaseInsensitiveContains(searchText))
        }
        .prefix(12)
        .map { $0 }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("搜索词典") {
                    TextField("输入单词或释义", text: $searchText)
                    ForEach(results) { word in
                        Button {
                            add(word.term, word.meaning, word.phonetic, word.partOfSpeech, word.tags, word.example, word.exampleTranslation)
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(word.term).foregroundStyle(Color.lumenInk)
                                    Text(word.meaning).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    ForEach(dictionaryHits) { entry in
                        Button {
                            add(entry.word, entry.displayMeaning, entry.phonetic, entry.displayPOS, entry.tags, "", "")
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(entry.word).foregroundStyle(Color.lumenInk)
                                    Text(entry.displayMeaning).font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(1)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button { showManual = true } label: {
                        Label("手动添加单词", systemImage: "square.and.pencil")
                    }
                }
            }
            .navigationTitle("添加单词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
            .sheet(isPresented: $showManual) {
                VocabManualWordView { draft in
                    add(draft.term, draft.meaning, draft.phonetic, draft.partOfSpeech, draft.tags, draft.example, draft.exampleTranslation)
                }
            }
            .onChange(of: searchText) { _, value in
                dictionaryHits = value.isEmpty ? [] : ecDictionary.search(value, limit: 8)
            }
            .onChange(of: ecDictionary.state) { _, _ in
                dictionaryHits = searchText.isEmpty ? [] : ecDictionary.search(searchText, limit: 8)
            }
            .task { await ecDictionary.prepare() }
        }
    }

    private func add(_ term: String, _ meaning: String, _ phonetic: String, _ pos: String, _ tags: [String], _ example: String, _ translation: String) {
        let word = VocabWord(term: term, meaning: meaning, phonetic: phonetic, partOfSpeech: pos, tags: tags, example: example, exampleTranslation: translation)
        word.deck = deck
        context.insert(word)
        try? context.save()
        toast.show("已添加 \(term)")
    }
}

struct VocabManualWordView: View {
    let onAdd: (VocabDraft) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var term = ""
    @State private var meaning = ""
    @State private var phonetic = ""
    @State private var partOfSpeech = ""
    @State private var tags = ""
    @State private var example = ""
    @State private var translation = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("单词") {
                    TextField("英文单词或短语", text: $term)
                    TextField("中文释义", text: $meaning)
                    TextField("音标", text: $phonetic)
                    TextField("词性", text: $partOfSpeech)
                    TextField("标签，用逗号分隔", text: $tags)
                }
                Section("例句") {
                    TextField("英文例句", text: $example, axis: .vertical)
                    TextField("中文翻译", text: $translation, axis: .vertical)
                }
            }
            .navigationTitle("手动添加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("添加") {
                        let draft = VocabDraft(
                            term: term.trimmingCharacters(in: .whitespacesAndNewlines),
                            meaning: meaning.trimmingCharacters(in: .whitespacesAndNewlines),
                            phonetic: phonetic.trimmingCharacters(in: .whitespacesAndNewlines),
                            partOfSpeech: partOfSpeech.trimmingCharacters(in: .whitespacesAndNewlines),
                            tags: tags.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty },
                            example: example.trimmingCharacters(in: .whitespacesAndNewlines),
                            exampleTranslation: translation.trimmingCharacters(in: .whitespacesAndNewlines)
                        )
                        onAdd(draft)
                        dismiss()
                    }
                    .disabled(term.trimmingCharacters(in: .whitespaces).isEmpty || meaning.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}
