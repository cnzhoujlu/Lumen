import SwiftUI
import SwiftData

struct VocabHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \VocabDeck.createdAt) private var decks: [VocabDeck]
    @Query(sort: \VocabWord.term) private var words: [VocabWord]
    @StateObject private var dictionary = ECDictionary.shared

    @State private var searchText = ""
    @State private var dictionaryHits: [ECDictionaryEntry] = []
    @State private var selectedWord: VocabWord?
    @State private var selectedDictionaryEntry: ECDictionaryEntry?
    @State private var showSettings = false
    @State private var quickStartDeck: VocabDeck?

    private var wordbook: VocabDeck? { decks.first(where: { $0.kind == .wordbook }) }
    private var customDecks: [VocabDeck] { decks.filter { $0.kind == .custom } }
    private var examDecks: [VocabDeck] { decks.filter { $0.kind == .exam } }
    private var scenarioDecks: [VocabDeck] { decks.filter { $0.kind == .scenario } }

    private var searchDecks: [VocabDeck] {
        guard !searchText.isEmpty else { return [] }
        return decks.filter {
            $0.name.localizedCaseInsensitiveContains(searchText)
                || $0.summary.localizedCaseInsensitiveContains(searchText)
                || $0.author.localizedCaseInsensitiveContains(searchText)
        }
    }

    private var searchWords: [VocabWord] {
        guard !searchText.isEmpty else { return [] }
        var seen = Set<String>()
        return words
            .filter {
                ($0.term.localizedCaseInsensitiveContains(searchText) || $0.meaning.localizedCaseInsensitiveContains(searchText))
                    && seen.insert($0.term.lowercased()).inserted
            }
            .prefix(12)
            .map { $0 }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                header
                searchField

                if !searchText.isEmpty {
                    searchResults
                }

                if searchText.isEmpty {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckLibraryView(kind: .wordbook) } } label: {
                            featureCard(
                                title: "我的生词本",
                                detail: "\(wordbook?.words.count ?? 0) 个生词",
                                symbol: "bookmark.fill",
                                colors: [Color.lumenCoral, Color.lumenAmber]
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckLibraryView(kind: .custom) } } label: {
                            featureCard(
                                title: "我的题库",
                                detail: "\(customDecks.count) 个自建题库",
                                symbol: "square.stack.3d.up.fill",
                                colors: [Color.lumenViolet, Color.lumenAccent]
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckLibraryView(kind: .exam) } } label: {
                            featureCard(
                                title: "考试题库",
                                detail: "\(examDecks.count) 个内置题库",
                                symbol: "graduationcap.fill",
                                colors: [Color.lumenMint, Color.lumenAccent]
                            )
                        }
                        .buttonStyle(.plain)

                        NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckLibraryView(kind: .scenario) } } label: {
                            featureCard(
                                title: "情景题库",
                                detail: "\(scenarioDecks.count) 个情景题库",
                                symbol: "airplane",
                                colors: [Color.lumenAmber, Color.lumenCoral]
                            )
                        }
                        .buttonStyle(.plain)
                    }
                    quickStartCard
                }

                SectionHeader(title: "词典")
                HStack(spacing: 10) {
                    Image(systemName: "character.book.closed")
                        .foregroundStyle(Color.lumenAccent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("ECDICT 内置 CSV 词库")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        Text(dictionary.statusText)
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                            .lineLimit(2)
                    }
                    Spacer()
                    if dictionary.isBusy {
                        ProgressView().controlSize(.small)
                    }
                    Button("下载完整版") {
                        Task { await dictionary.downloadFullDictionary() }
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                    .disabled(dictionary.isBusy)
                }
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))

                SectionHeader(title: "学习记录")
                if let wordbook, !wordbook.words.isEmpty {
                    HStack(spacing: 12) {
                        statPill(value: "\(wordbook.words.count)", label: "生词")
                        statPill(value: "\(wordbook.studyRounds)", label: "背词轮次")
                        statPill(value: String(format: "%.0f%%", wordbook.averageAccuracy * 100), label: "正确率")
                    }
                } else {
                    Text("还没有学习记录。选择一个题库，开始第一轮背单词。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(LumenBackground())
        .navigationTitle("LumenVocab")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button { showSettings = true } label: { Image(systemName: "slider.horizontal.3") }
                    .accessibilityLabel("背单词设置")
            }
        }
        .task {
            VocabSeeder.seedIfNeeded(context)
            await dictionary.prepare()
        }
        .onChange(of: searchText) { _, value in
            dictionaryHits = value.isEmpty ? [] : dictionary.search(value, limit: 8)
        }
        .onChange(of: dictionary.state) { _, _ in
            refreshDictionaryHits()
        }
        .sheet(item: $selectedWord) { word in
            VocabWordDetailView(word: word)
        }
        .sheet(item: $selectedDictionaryEntry) { entry in
            ECDictionaryEntryView(entry: entry)
        }
        .sheet(isPresented: $showSettings) {
            VocabSettingsView()
        }
        .sheet(item: $quickStartDeck) { deck in
            VocabQuizSetupView(deck: deck)
                .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("LumenVocab")
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Color.lumenInk)
            Text("单元制 · 模块制 · 让每个单词都被真正记住")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private var searchField: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkTertiary)
            TextField("搜索单词、单元或题库", text: $searchText)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !searchText.isEmpty {
                Button { searchText = "" } label: {
                    Image(systemName: "xmark.circle.fill").foregroundStyle(Color.lumenInkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private var searchResults: some View {
        VStack(alignment: .leading, spacing: 10) {
            if searchDecks.isEmpty && searchWords.isEmpty && dictionaryHits.isEmpty {
                if let hint = dictionarySearchHint {
                    HStack(spacing: 9) {
                        if dictionary.isBusy {
                            ProgressView().controlSize(.small)
                        } else {
                            Image(systemName: "character.book.closed").foregroundStyle(Color.lumenAccent)
                        }
                        Text(hint)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
                } else {
                    ContentUnavailableView("没有找到", systemImage: "text.magnifyingglass", description: Text("试试其他单词或题库名称"))
                }
            }
            if !searchDecks.isEmpty {
                Text("题库").font(.caption.weight(.bold)).foregroundStyle(Color.lumenInkTertiary)
                ForEach(searchDecks.prefix(6)) { deck in
                    NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckDetailView(deck: deck) } } label: {
                        deckRow(deck)
                    }
                    .buttonStyle(.plain)
                }
            }
            if !searchWords.isEmpty {
                Text("单词").font(.caption.weight(.bold)).foregroundStyle(Color.lumenInkTertiary)
                ForEach(searchWords) { word in
                    Button { selectedWord = word } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(word.term).font(.title3.weight(.semibold)).foregroundStyle(Color.lumenInk)
                                Text(word.meaning).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.lumenInkTertiary)
                        }
                        .padding(11)
                        .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
                    }
                    .buttonStyle(.plain)
                }
            }
            if !dictionaryHits.isEmpty {
                Text("词典 · ECDICT").font(.caption.weight(.bold)).foregroundStyle(Color.lumenInkTertiary)
                ForEach(dictionaryHits) { entry in
                    Button { selectedDictionaryEntry = entry } label: {
                        dictionaryRow(entry)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var dictionarySearchHint: String? {
        switch dictionary.state {
        case .preparing(let progress):
            return "正在建立词典索引 \(Int(progress * 100))%，完成后可搜索全部词条"
        case .downloading:
            return "正在下载完整词库…"
        case .idle:
            return "词典索引尚未加载"
        case .unavailable:
            return "内置词典不可用"
        case .failed(let message):
            return message
        case .ready:
            return nil
        }
    }

    private func refreshDictionaryHits() {
        dictionaryHits = searchText.isEmpty ? [] : dictionary.search(searchText, limit: 8)
    }

    private func dictionaryRow(_ entry: ECDictionaryEntry) -> some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(entry.word).font(.subheadline.weight(.semibold)).foregroundStyle(Color.lumenInk)
                    if !entry.displayPOS.isEmpty {
                        Text(entry.displayPOS).font(.caption2).foregroundStyle(Color.lumenAccent)
                    }
                }
                Text(entry.displayMeaning.isEmpty ? "暂无释义" : entry.displayMeaning)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
            }
            Spacer()
            Image(systemName: "character.book.closed").font(.caption).foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
    }

    private var quickStartCard: some View {
        Button {
            let candidates = examDecks + scenarioDecks + customDecks
            if let deck = candidates.filter({ !$0.words.isEmpty }).randomElement() {
                quickStartDeck = deck
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "bolt.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(RoundedRectangle(cornerRadius: 15).fill(Color.lumenInk))
                VStack(alignment: .leading, spacing: 3) {
                    Text("快速开始").font(.headline).foregroundStyle(Color.lumenInk)
                    Text("随机选择一个题库，立刻开始一轮").font(.caption).foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                Image(systemName: "arrow.right").foregroundStyle(Color.lumenInkTertiary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 18).fill(Color.lumenSurface))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        }
        .buttonStyle(.plain)
    }

    private func featureCard(title: String, detail: String, symbol: String, colors: [Color]) -> some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 42, height: 42)
                .background(RoundedRectangle(cornerRadius: 12).fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
            Text(title).font(.headline.weight(.bold)).foregroundStyle(Color.lumenInk)
            Text(detail).font(.caption2).foregroundStyle(Color.lumenInkTertiary).lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(13)
        .background(RoundedRectangle(cornerRadius: 16).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 16))
    }

    private func deckRow(_ deck: VocabDeck) -> some View {
        HStack(spacing: 12) {
            VocabDeckCover(deck: deck, size: 44, cornerRadius: 11)
            VStack(alignment: .leading, spacing: 2) {
                Text(deck.name).font(.title3.weight(.semibold)).foregroundStyle(Color.lumenInk)
                Text("\(deck.words.count) 词 · \(deck.difficulty)").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer()
            Image(systemName: "chevron.right").font(.caption).foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(11)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
    }

    private func statPill(value: String, label: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline.monospacedDigit()).foregroundStyle(Color.lumenInk)
            Text(label).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.lumenSurface))
    }
}

enum VocabLibraryKind: String, Identifiable {
    case wordbook, custom, exam, scenario
    var id: String { rawValue }
    var title: String {
        switch self {
        case .wordbook: return "我的生词本"
        case .custom: return "我的题库"
        case .exam: return "考试题库"
        case .scenario: return "情景题库"
        }
    }
    var kind: VocabDeckKind {
        switch self {
        case .wordbook: return .wordbook
        case .custom: return .custom
        case .exam: return .exam
        case .scenario: return .scenario
        }
    }
}

enum VocabDeckLayout: String, CaseIterable {
    case cards, list
}

struct VocabDeckLibraryView: View {
    let kind: VocabLibraryKind
    @Query(sort: \VocabDeck.createdAt) private var decks: [VocabDeck]
    @State private var layout: VocabDeckLayout = .cards
    @State private var showEditor = false

    private var filtered: [VocabDeck] {
        decks.filter { $0.kind == kind.kind }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Picker("展示方式", selection: $layout) {
                    Text("卡片").tag(VocabDeckLayout.cards)
                    Text("列表").tag(VocabDeckLayout.list)
                }
                .pickerStyle(.segmented)

                if filtered.isEmpty {
                    LumenEmptyState(
                        title: "还没有题库",
                        message: kind == .custom ? "创建一个自己的题库，把想背的单词收进来。" : "内置题库正在准备中。",
                        systemImage: "square.stack.3d.up"
                    )
                    .padding(.top, 30)
                } else if layout == .cards {
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(filtered) { deck in
                            NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckDetailView(deck: deck) } } label: {
                                deckCard(deck)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(filtered) { deck in
                            NavigationLink { StudybuddyLoadGate(kind: .vocabLibrary) { VocabDeckDetailView(deck: deck) } } label: {
                                deckListRow(deck)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 40)
        }
        .background(LumenBackground())
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if kind == .custom {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showEditor = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .sheet(isPresented: $showEditor) { VocabDeckEditor() }
    }

    private func deckCard(_ deck: VocabDeck) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            VocabDeckCover(deck: deck, size: 64, cornerRadius: 16)
            VStack(alignment: .leading, spacing: 3) {
                Text(deck.name)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                Text(deck.summary)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            HStack(spacing: 6) {
                Text("\(deck.words.count) 词")
                Text("·")
                Text(deck.difficulty)
                Spacer(minLength: 0)
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 18))
    }

    private func deckListRow(_ deck: VocabDeck) -> some View {
        HStack(spacing: 12) {
            VocabDeckCover(deck: deck, size: 48, cornerRadius: 13)
            VStack(alignment: .leading, spacing: 2) {
                Text(deck.name)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                Text(deck.summary)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(1)
                Text("\(deck.words.count) 词 · \(deck.difficulty) · 已背 \(deck.studyRounds) 轮")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer(minLength: 4)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 15).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 15).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .contentShape(RoundedRectangle(cornerRadius: 15))
    }
}

struct VocabDeckCover: View {
    let deck: VocabDeck
    var size: CGFloat = 56
    var cornerRadius: CGFloat = 14

    private var cover: String { deck.cover ?? "" }

    private var isRemote: Bool { cover.hasPrefix("http") }

    private var symbol: String {
        if !cover.isEmpty, !isRemote { return cover }
        switch deck.id {
        case "builtin.cet4": return "graduationcap.fill"
        case "builtin.cet6": return "books.vertical.fill"
        case "builtin.travel": return "airplane"
        case "builtin.dining": return "fork.knife"
        default:
            switch deck.kind {
            case .wordbook: return "bookmark.fill"
            case .exam: return "graduationcap.fill"
            case .scenario: return "airplane"
            case .custom: return "square.stack.3d.up.fill"
            }
        }
    }

    private var palette: [Color] {
        let palettes: [[Color]] = [
            [.lumenMint, .lumenAccent],
            [.lumenViolet, .lumenAccent],
            [.lumenAmber, .lumenCoral],
            [.lumenCoral, .lumenViolet],
            [.lumenAccent, .lumenMint],
            [.lumenViolet, .lumenCoral]
        ]
        let seed = deck.id.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0x7FFF_FFFF }
        return palettes[seed % palettes.count]
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: palette, startPoint: .topLeading, endPoint: .bottomTrailing)
            if isRemote, let url = URL(string: cover) {
                AsyncImage(url: url) { phase in
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        ProgressView().tint(.white)
                    }
                }
            } else {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.38, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .strokeBorder(Color.white.opacity(0.28), lineWidth: 0.5)
        )
        .shadow(color: palette[0].opacity(0.22), radius: 8, y: 4)
    }
}

struct ECDictionaryEntryView: View {
    let entry: ECDictionaryEntry
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \VocabDeck.createdAt) private var decks: [VocabDeck]
    @State private var added = false

    private var wordbook: VocabDeck? { decks.first(where: { $0.kind == .wordbook }) }

    private var containingDecks: [VocabDeck] {
        decks.filter { deck in
            deck.kind != .wordbook && deck.words.contains {
                $0.term.caseInsensitiveCompare(entry.word) == .orderedSame
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    header
                    meanings
                    if !entry.definition.isEmpty { definition }
                    meta
                    if !exchangeItems.isEmpty { exchange }
                    if !containingDecks.isEmpty { deckChips }
                    addButton
                }
                .padding(20)
            }
            .background(LumenBackground())
            .navigationTitle("词典")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .onAppear {
                added = wordbook?.words.contains {
                    $0.term.caseInsensitiveCompare(entry.word) == .orderedSame
                } ?? false
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(entry.word)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(Color.lumenInk)
                .textSelection(.enabled)
            HStack(spacing: 10) {
                if !entry.phonetic.isEmpty {
                    Text(entry.phonetic).foregroundStyle(Color.lumenInkSecondary)
                }
                if !entry.displayPOS.isEmpty {
                    Text(entry.displayPOS).foregroundStyle(Color.lumenAccent)
                }
            }
            .font(.subheadline)
        }
    }

    @ViewBuilder
    private var meanings: some View {
        if entry.meanings.isEmpty {
            Text("ECDICT 暂无中文释义")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkTertiary)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                ForEach(Array(entry.meanings.prefix(8).indices), id: \.self) { index in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text("\(index + 1)")
                            .font(.caption.monospacedDigit().weight(.semibold))
                            .foregroundStyle(Color.lumenAccent)
                        Text(entry.meanings[index])
                            .font(.body)
                            .foregroundStyle(Color.lumenInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
    }

    private var definition: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("英文释义")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
            Text(entry.definition)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))
    }

    @ViewBuilder
    private var meta: some View {
        let chips = metaChips
        if !chips.isEmpty {
            Text(chips.joined(separator: " · "))
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var metaChips: [String] {
        var chips: [String] = entry.tags.map(tagLabel)
        if entry.collins > 0 { chips.append("柯林斯 \(entry.collins) 星") }
        if entry.oxford > 0 { chips.append("牛津核心") }
        return chips
    }

    private var exchange: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("词形变化")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
            Text(exchangeItems.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))
    }

    private var exchangeItems: [String] {
        let labels = [
            "p": "过去式", "d": "过去分词", "i": "现在分词",
            "3": "三单", "r": "比较级", "t": "最高级",
            "s": "复数", "0": "原型", "1": "原型变化"
        ]
        return entry.exchange.split(separator: "/").compactMap { segment in
            let parts = segment.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2 else { return nil }
            let label = labels[parts[0]] ?? parts[0]
            return "\(label) \(parts[1])"
        }
    }

    private var deckChips: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("已收录于")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
            Text(containingDecks.map(\.name).joined(separator: " · "))
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private var addButton: some View {
        Button {
            VocabSeeder.addToWordbook(entry.asVocabWord(), context: context)
            added = true
            toast.show("已加入生词本")
        } label: {
            Label(added ? "已在生词本" : "加入生词本", systemImage: added ? "checkmark" : "bookmark")
                .frame(maxWidth: .infinity, minHeight: 44)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.lumenAccent)
        .disabled(added)
    }

    private func tagLabel(_ raw: String) -> String {
        let map = [
            "zk": "中考", "gk": "高考", "cet4": "CET-4", "cet6": "CET-6",
            "ky": "考研", "toefl": "TOEFL", "ielts": "IELTS", "gre": "GRE"
        ]
        return map[raw.lowercased()] ?? raw.uppercased()
    }
}
