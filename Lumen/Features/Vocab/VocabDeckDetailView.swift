import SwiftUI
import SwiftData

struct VocabDeckDetailView: View {
    let deck: VocabDeck
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @State private var showSetup = false
    @State private var showAddWords = false
    @State private var selectedWord: VocabWord?
    @State private var didBrowse = false

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(alignment: .top, spacing: 14) {
                        VocabDeckCover(deck: deck, size: 78, cornerRadius: 20)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(deck.name)
                                .font(.system(size: 26, weight: .bold))
                                .foregroundStyle(Color.lumenInk)
                            Text(deck.summary)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    HStack(spacing: 8) {
                        tag(deck.difficulty)
                        tag("\(deck.words.count) 词")
                        tag(deck.author)
                    }
                    HStack(spacing: 6) {
                        metricCard("\(deck.studyRounds)", "轮次", tint: .lumenAccent)
                        metricCard("\(deck.browseCount)", "浏览", tint: .lumenViolet)
                        metricCard(String(format: "%.0f%%", deck.averageAccuracy * 100), "正确率", tint: .lumenMint)
                    }
                    Button {
                        showSetup = true
                    } label: {
                        Label("开始背单词", systemImage: "play.fill")
                            .font(.headline)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(deck.words.isEmpty)
                }
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.clear)

            Section("单词 · \(deck.words.count)") {
                ForEach(deck.sortedWords) { word in
                    Button { selectedWord = word } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(word.term).font(.title3.weight(.semibold)).foregroundStyle(Color.lumenInk)
                                if !word.partOfSpeech.isEmpty {
                                    Text(word.partOfSpeech).font(.caption2).foregroundStyle(Color.lumenAccent)
                                }
                                Spacer()
                                Text("\(Int(word.accuracy * 100))%")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(word.seenCount == 0 ? Color.lumenInkTertiary : (word.accuracy >= 0.7 ? Color.lumenMint : Color.lumenCoral))
                            }
                            Text(word.meaning).font(.subheadline).foregroundStyle(Color.lumenInkSecondary)
                            if !word.tags.isEmpty {
                                Text(word.tags.joined(separator: " · ")).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                            }
                        }
                        .padding(.vertical, 3)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(deck.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            if deck.kind == .custom {
                ToolbarItem(placement: .topBarTrailing) {
                    Button { showAddWords = true } label: { Image(systemName: "plus") }
                }
            }
        }
        .onAppear {
            guard !didBrowse else { return }
            didBrowse = true
            deck.browseCount += 1
            deck.updatedAt = .now
            try? context.save()
        }
        .sheet(item: $selectedWord) { word in
            VocabWordDetailView(word: word)
        }
        .sheet(isPresented: $showSetup) {
            VocabQuizSetupView(deck: deck)
                .presentationDragIndicator(.visible)
        }
        .sheet(isPresented: $showAddWords) {
            VocabAddWordsView(deck: deck)
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenAccentSoft))
            .foregroundStyle(Color.lumenAccent)
    }

    private func metricCard(_ value: String, _ label: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            Text(label).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 54)
        .background(RoundedRectangle(cornerRadius: 13).fill(tint.opacity(0.09)))
    }
}

struct VocabWordDetailView: View {
    let word: VocabWord
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @State private var added = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(word.term).font(.system(size: 44, weight: .bold)).foregroundStyle(Color.lumenInk)
                        HStack(spacing: 8) {
                            if !word.phonetic.isEmpty { Text(word.phonetic).foregroundStyle(Color.lumenInkSecondary) }
                            if !word.partOfSpeech.isEmpty { Text(word.partOfSpeech).foregroundStyle(Color.lumenAccent) }
                        }
                        .font(.subheadline)
                    }
                    Text(word.meaning).font(.title3).foregroundStyle(Color.lumenInk)
                    if !word.tags.isEmpty {
                        Text(word.tags.joined(separator: " · ")).font(.caption).foregroundStyle(Color.lumenInkTertiary)
                    }
                    if !word.example.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("例句").font(.caption.weight(.bold)).foregroundStyle(Color.lumenInkTertiary)
                            Text(word.example).font(.body).foregroundStyle(Color.lumenInk)
                            if !word.exampleTranslation.isEmpty {
                                Text(word.exampleTranslation).font(.subheadline).foregroundStyle(Color.lumenInkSecondary)
                            }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))
                    }
                    HStack(spacing: 6) {
                        dataCard("\(word.seenCount)", "出现", tint: .lumenAccent)
                        dataCard("\(word.correctCount)", "正确", tint: .lumenMint)
                        dataCard("\(word.wrongCount)", "错误", tint: .lumenCoral)
                        dataCard("\(word.forgotCount)", "忘记", tint: .lumenAmber)
                        dataCard("\(word.unmasteredCount)", "未掌握", tint: .lumenViolet)
                        dataCard(String(format: "%.0f%%", word.accuracy * 100), "正确率", tint: .lumenInk)
                    }
                    Button {
                        VocabSeeder.addToWordbook(word, context: context)
                        added = true
                        toast.show("已加入生词本")
                    } label: {
                        Label(added ? "已在生词本" : "加入生词本", systemImage: added ? "checkmark" : "bookmark")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.lumenAccent)
                    .disabled(added)
                }
                .padding(20)
            }
            .background(LumenBackground())
            .navigationTitle("单词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .onAppear {
                added = word.deck?.kind == .wordbook
            }
        }
    }

    private func dataCard(_ value: String, _ label: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, minHeight: 50)
        .background(RoundedRectangle(cornerRadius: 11).fill(tint.opacity(0.08)))
    }
}

struct VocabSettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lumen.vocab.showPOS") private var showPOS = true
    @AppStorage("lumen.vocab.showPhonetic") private var showPhonetic = true
    @AppStorage("lumen.vocab.showLetterHint") private var showLetterHint = true
    @AppStorage("lumen.vocab.autoAdvance") private var autoAdvance = true

    var body: some View {
        NavigationStack {
            Form {
                Section("提示") {
                    Toggle("显示词性", isOn: $showPOS)
                    Toggle("显示音标", isOn: $showPhonetic)
                    Toggle("显示字母数横线", isOn: $showLetterHint)
                    Toggle("答完自动进入下一题", isOn: $autoAdvance)
                }
            }
            .navigationTitle("背单词设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}
