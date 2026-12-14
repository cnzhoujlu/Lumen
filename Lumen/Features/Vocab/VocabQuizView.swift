import SwiftUI
import SwiftData
import UIKit

struct VocabQuizSetupView: View {
    let deck: VocabDeck
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lumen.vocab.promptLanguage") private var savedPromptLanguage = "chinese"
    @AppStorage("lumen.vocab.randomize") private var savedRandomize = true

    @State private var promptLanguage = "chinese"
    @State private var scope: Scope = .all
    @State private var countOption: CountOption = .all
    @State private var customCount = 20
    @State private var randomize = true
    @State private var started = false
    @State private var didLoadDefaults = false

    enum Scope: String, CaseIterable, Identifiable {
        case all, unmastered, wrong, forgot
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部单词"
            case .unmastered: return "未掌握"
            case .wrong: return "答错过的"
            case .forgot: return "忘记过的"
            }
        }
    }

    enum CountOption: String, CaseIterable, Identifiable {
        case all, ten, twenty, thirtyPercent, fiftyPercent, custom
        var id: String { rawValue }
        var title: String {
            switch self {
            case .all: return "全部"
            case .ten: return "10 词"
            case .twenty: return "20 词"
            case .thirtyPercent: return "30%"
            case .fiftyPercent: return "50%"
            case .custom: return "自定义"
            }
        }
    }

    private var allWords: [VocabWord] { deck.sortedWords }

    private var pool: [VocabWord] {
        switch scope {
        case .all: return allWords
        case .unmastered: return allWords.filter { $0.unmasteredCount > 0 }
        case .wrong: return allWords.filter { $0.wrongCount > 0 }
        case .forgot: return allWords.filter { $0.forgotCount > 0 }
        }
    }

    private var requestedCount: Int {
        switch countOption {
        case .all: return pool.count
        case .ten: return 10
        case .twenty: return 20
        case .thirtyPercent: return max(1, Int(Double(pool.count) * 0.3))
        case .fiftyPercent: return max(1, Int(Double(pool.count) * 0.5))
        case .custom: return customCount
        }
    }

    private var selectedWords: [VocabWord] {
        guard !pool.isEmpty else { return [] }
        let ordered = randomize ? pool.shuffled() : pool
        let count = min(max(requestedCount, 1), pool.count)
        return Array(ordered.prefix(count))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("题目") {
                    Picker("作答方向", selection: $promptLanguage) {
                        Text("看中文 · 写英文").tag("chinese")
                        Text("看英文 · 写中文").tag("english")
                    }
                    .pickerStyle(.inline)
                }

                Section("选词") {
                    Picker("背词范围", selection: $scope) {
                        ForEach(Scope.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    Picker("本轮词数", selection: $countOption) {
                        ForEach(CountOption.allCases) { item in
                            Text(item.title).tag(item)
                        }
                    }
                    if countOption == .custom {
                        HStack {
                            Text("自定义词数")
                            Spacer()
                            TextField("20", value: $customCount, format: .number)
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                                .frame(width: 80)
                            Text("词")
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                    Toggle("随机打乱顺序", isOn: $randomize)
                }

                Section {
                    LabeledContent("题库", value: deck.name)
                    LabeledContent("可选范围", value: "\(pool.count) 词")
                    LabeledContent("本轮", value: "\(selectedWords.count) 词")
                    if pool.isEmpty {
                        Text("该范围暂时没有单词，换一个范围再开始。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    } else {
                        Text("答对、答错都可以在题目框里看到完整词条；键盘上的完成键可以直接进入下一题。")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }

                Section {
                    Button {
                        started = true
                    } label: {
                        Label("开始背单词", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 46)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(selectedWords.isEmpty)
                }
            }
            .navigationTitle("准备背单词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .fullScreenCover(isPresented: $started, onDismiss: { dismiss() }) {
                VocabQuizView(deck: deck, initialWords: selectedWords, promptLanguage: promptLanguage)
            }
            .onAppear {
                guard !didLoadDefaults else { return }
                didLoadDefaults = true
                promptLanguage = savedPromptLanguage
                randomize = savedRandomize
            }
            .onChange(of: promptLanguage) { _, value in
                savedPromptLanguage = value
            }
            .onChange(of: randomize) { _, value in
                savedRandomize = value
            }
        }
    }
}

private enum VocabFeedback: Equatable {
    case correct, wrong, forgot, unmastered, skipped

    var title: String {
        switch self {
        case .correct: return "回答正确"
        case .wrong: return "回答错误"
        case .forgot: return "已标记忘记"
        case .unmastered: return "已标记未掌握"
        case .skipped: return "已跳过"
        }
    }

    var symbol: String {
        switch self {
        case .correct: return "checkmark.circle.fill"
        case .wrong: return "xmark.circle.fill"
        case .forgot: return "questionmark.circle.fill"
        case .unmastered: return "exclamationmark.circle.fill"
        case .skipped: return "forward.end.circle.fill"
        }
    }
}

/// Classic damped shake used on a wrong answer. Driven by an animatable
/// counter so the card oscillates and settles without a keyframe API.
private struct ShakeEffect: GeometryEffect {
    var amount: CGFloat = 10
    var shakesPerUnit: CGFloat = 3
    var animatableData: CGFloat

    func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(
            CGAffineTransform(
                translationX: amount * sin(animatableData * .pi * shakesPerUnit),
                y: 0
            )
        )
    }
}

struct VocabQuizView: View {
    let deck: VocabDeck
    let initialWords: [VocabWord]
    let promptLanguage: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lumen.vocab.showPOS") private var showPOS = true
    @AppStorage("lumen.vocab.showPhonetic") private var showPhonetic = true
    @AppStorage("lumen.vocab.showLetterHint") private var showLetterHint = true
    @AppStorage("lumen.vocab.autoAdvance") private var autoAdvance = true

    @FocusState private var inputFocused: Bool

    @State private var queue: [VocabWord] = []
    @State private var total = 0
    @State private var answer = ""
    @State private var phase: Phase = .asking
    @State private var feedback: VocabFeedback?
    @State private var correct = 0
    @State private var wrong = 0
    @State private var forgot = 0
    @State private var unmastered = 0
    @State private var skipped = 0
    @State private var wrongWords: [VocabWord] = []
    @State private var forgotWords: [VocabWord] = []
    @State private var unmasteredWords: [VocabWord] = []
    @State private var startedAt = Date()
    @State private var clock = Date()
    @State private var showSummary = false
    @State private var advanceTask: Task<Void, Never>?
    @State private var showSettings = false
    @State private var shake: CGFloat = 0
    @State private var pulse = false
    @State private var didStart = false

    private enum Phase: Equatable {
        case asking, answered
    }

    private var current: VocabWord? { queue.first }
    private var done: Int { correct + wrong + forgot + unmastered }
    private var accuracy: Double { done > 0 ? Double(correct) / Double(done) : 0 }
    private var elapsed: Double { clock.timeIntervalSince(startedAt) }
    private var isEnglishPrompt: Bool { promptLanguage == "chinese" }

    var body: some View {
        ZStack {
            LumenBackground().ignoresSafeArea()
            if showSummary {
                summaryView
                    .transition(.opacity.combined(with: .scale(scale: 0.97)))
            } else if let current {
                quizContent(current)
                    .transition(.opacity)
            } else {
                ProgressView()
            }
        }
        .animation(.spring(response: 0.42, dampingFraction: 0.88), value: current?.id)
        .animation(.spring(response: 0.46, dampingFraction: 0.86), value: showSummary)
        .onAppear {
            guard !didStart else { return }
            didStart = true
            startRound(initialWords)
            focusInput(delay: 800_000_000)
        }
        .task {
            while !Task.isCancelled {
                clock = Date()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onDisappear {
            advanceTask?.cancel()
            inputFocused = false
        }
        .statusBarHidden()
        .sheet(isPresented: $showSettings, onDismiss: { focusInput(delay: 150_000_000) }) {
            VocabSettingsView()
        }
    }

    private func quizContent(_ word: VocabWord) -> some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 16) {
                    progressHeader
                    promptCard(word)
                    .id(word.id)
                    .transition(
                        .asymmetric(
                            insertion: .move(edge: .trailing).combined(with: .opacity),
                            removal: .move(edge: .leading).combined(with: .opacity)
                        )
                    )
                    inputArea(word)
                    if phase == .asking {
                        controlArea
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 36)
            }
            .scrollDismissesKeyboard(.never)
        }
    }

    private var topBar: some View {
        HStack {
            Button { dismiss() } label: {
                Image(systemName: "xmark")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.lumenSurface))
            }
            .buttonStyle(.plain)
            Text(deck.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.lumenInk).lineLimit(1)
            Spacer()
            Button { showSettings = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.lumenSurface))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 8)
    }

    private var progressHeader: some View {
        VStack(spacing: 8) {
            HStack {
                Text("\(done)/\(total)")
                    .font(.caption.monospacedDigit().weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Spacer()
                Text("正确率 \(Int(accuracy * 100))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
                Text(timeLabel(elapsed))
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(Color.lumenAccent)
            HStack(spacing: 6) {
                statCard("对", "\(correct)", tint: .lumenMint)
                statCard("错", "\(wrong)", tint: .lumenCoral)
                statCard("忘", "\(forgot)", tint: .lumenAmber)
                statCard("未", "\(unmastered)", tint: .lumenViolet)
                statCard("跳", "\(skipped)", tint: .lumenInkSecondary)
                statCard("率", "\(Int(accuracy * 100))%", tint: .lumenAccent)
            }
        }
    }

    private func statCard(_ label: String, _ value: String, tint: Color) -> some View {
        VStack(spacing: 1) {
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 36)
        .background(RoundedRectangle(cornerRadius: 10).fill(tint.opacity(0.09)))
    }

    // MARK: Question card

    private func promptCard(_ word: VocabWord) -> some View {
        VStack(spacing: 14) {
            if phase == .answered {
                feedbackHeader
                answeredContent(word)
            } else {
                askingContent(word)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, phase == .answered ? 22 : 34)
        .padding(.horizontal, 18)
        .background(RoundedRectangle(cornerRadius: 26).fill(Color.lumenSurface))
        .overlay(
            RoundedRectangle(cornerRadius: 26)
                .strokeBorder(cardBorder, lineWidth: phase == .answered ? 1.2 : 0.6)
        )
        .shadow(color: cardGlow, radius: phase == .answered ? 22 : 10, y: 8)
        .modifier(ShakeEffect(animatableData: shake))
        .scaleEffect(pulse ? 1.025 : 1)
    }

    private var cardBorder: Color {
        guard let feedback else { return Color.lumenHairline }
        switch feedback {
        case .correct: return Color.lumenMint.opacity(0.55)
        case .wrong: return Color.lumenCoral.opacity(0.55)
        case .forgot, .unmastered: return Color.lumenAmber.opacity(0.5)
        case .skipped: return Color.lumenHairline
        }
    }

    private var cardGlow: Color {
        guard let feedback else { return Color.black.opacity(0.06) }
        switch feedback {
        case .correct: return Color.lumenMint.opacity(0.20)
        case .wrong: return Color.lumenCoral.opacity(0.18)
        case .forgot, .unmastered: return Color.lumenAmber.opacity(0.14)
        case .skipped: return Color.black.opacity(0.06)
        }
    }

    private func askingContent(_ word: VocabWord) -> some View {
        VStack(spacing: 12) {
            if isEnglishPrompt {
                Text(word.meaning)
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Color.lumenInk)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.6)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if showPOS, !word.partOfSpeech.isEmpty { promptTag(word.partOfSpeech) }
                    promptTag("写英文")
                }
            } else {
                Text(word.term)
                    .font(.system(size: 52, weight: .bold))
                    .foregroundStyle(Color.lumenInk)
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.45)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    if showPOS, !word.partOfSpeech.isEmpty { promptTag(word.partOfSpeech) }
                    if showPhonetic, !word.phonetic.isEmpty { promptTag(word.phonetic) }
                    promptTag("写中文")
                }
            }
            if !word.tags.isEmpty {
                Text(word.tags.joined(separator: " · "))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }

    private var feedbackHeader: some View {
        HStack(spacing: 8) {
            Image(systemName: feedback?.symbol ?? "checkmark.circle.fill")
                .font(.title3.weight(.semibold))
                .foregroundStyle(feedbackColor)
                .transition(.scale.combined(with: .opacity))
            Text(feedback?.title ?? "")
                .font(.headline)
                .foregroundStyle(feedbackColor)
        }
        .frame(maxWidth: .infinity)
    }

    private var feedbackColor: Color {
        guard let feedback else { return .lumenInk }
        switch feedback {
        case .correct: return .lumenMint
        case .wrong: return .lumenCoral
        case .forgot, .unmastered: return .lumenAmber
        case .skipped: return .lumenInkSecondary
        }
    }

    private func answeredContent(_ word: VocabWord) -> some View {
        VStack(spacing: 10) {
            Text(word.term)
                .font(.system(size: 46, weight: .bold))
                .foregroundStyle(Color.lumenInk)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.45)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                if showPhonetic, !word.phonetic.isEmpty {
                    Text(word.phonetic).foregroundStyle(Color.lumenInkSecondary)
                }
                if showPOS, !word.partOfSpeech.isEmpty {
                    Text(word.partOfSpeech).foregroundStyle(Color.lumenAccent)
                }
            }
            .font(.subheadline)

            Text(word.meaning)
                .font(.title3.weight(.medium))
                .foregroundStyle(Color.lumenInk)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            if !word.example.isEmpty {
                VStack(spacing: 3) {
                    Text(word.example)
                        .foregroundStyle(Color.lumenInkSecondary)
                    if !word.exampleTranslation.isEmpty {
                        Text(word.exampleTranslation)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }
                .font(.caption)
                .multilineTextAlignment(.center)
                .padding(.top, 2)
            }

            if !word.tags.isEmpty {
                Text(word.tags.joined(separator: " · "))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.lumenInkTertiary)
            }

            HStack(spacing: 10) {
                Button {
                    VocabSeeder.addToWordbook(word, context: context)
                } label: {
                    Label("加入生词本", systemImage: "bookmark")
                }
                .buttonStyle(LiquidGlassButtonStyle(level: .quiet, tint: .lumenAccent, height: 46))

                Button {
                    advance()
                } label: {
                    Label("下一题", systemImage: "arrow.right")
                }
                .buttonStyle(LiquidGlassButtonStyle(level: .primary, tint: .lumenAccent, height: 46))
            }
            .padding(.top, 4)

            Text("键盘上的完成键可以直接进入下一题")
                .font(.system(size: 9))
                .foregroundStyle(Color.lumenInkTertiary)
        }
    }

    // MARK: Input

    private func inputArea(_ word: VocabWord) -> some View {
        VStack(spacing: 14) {
            if isEnglishPrompt, showLetterHint {
                slotField(expected: word.term)
            } else {
                plainTextField
            }

            if phase == .asking {
                Button {
                    submit()
                } label: {
                    Text("确认")
                }
                .buttonStyle(LiquidGlassButtonStyle(level: .primary, tint: .lumenAccent, height: 52))
                .disabled(answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private var plainTextField: some View {
        VStack(spacing: 6) {
            TextField("", text: $answer)
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .multilineTextAlignment(.center)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .textFieldStyle(.plain)
                .focused($inputFocused)
                .submitLabel(.done)
                .onSubmit(handleSubmit)
                .padding(.horizontal, 12)
            Rectangle()
                .fill(inputFocused ? Color.lumenAccent : Color.lumenHairline)
                .frame(height: 1.5)
                .animation(.easeOut(duration: 0.2), value: inputFocused)
        }
        .contentShape(Rectangle())
        .onTapGesture { inputFocused = true }
    }

    private func slotField(expected: String) -> some View {
        let expectedChars = Array(expected)
        let typed = Array(answer)
        return ZStack {
            GeometryReader { geo in
                slotRow(width: geo.size.width, expected: expectedChars, typed: typed)
            }
            .frame(height: 52)

            TextField("", text: $answer)
                .keyboardType(.asciiCapable)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($inputFocused)
                .submitLabel(.done)
                .onSubmit(handleSubmit)
                .opacity(0.01)
                .frame(height: 1)
                .accessibilityLabel("答案输入框")
        }
        .contentShape(Rectangle())
        .onTapGesture { inputFocused = true }
    }

    private func slotRow(width: CGFloat, expected: [Character], typed: [Character]) -> some View {
        let count = max(max(expected.count, typed.count), 1)
        let spacing: CGFloat = 4
        let available = max(width, 1)
        let slotWidth = max(9, min(22, (available - spacing * CGFloat(count - 1)) / CGFloat(count)))
        let fontSize = min(24, slotWidth * 1.2)
        return HStack(spacing: spacing) {
            ForEach(Array(0..<count), id: \.self) { index in
                let expectedChar = index < expected.count ? expected[index] : " "
                let typedChar = index < typed.count ? typed[index] : nil
                VStack(spacing: 3) {
                    Text(typedChar.map { String($0) } ?? " ")
                        .font(.system(size: fontSize, weight: .semibold, design: .rounded))
                        .foregroundStyle(slotTextColor(typedChar, expected: expectedChar))
                        .frame(width: slotWidth, height: fontSize * 1.35)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Capsule()
                        .fill(slotLineColor(index: index, typed: typedChar, expected: expectedChar))
                        .frame(width: slotWidth, height: 2)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func slotTextColor(_ typed: Character?, expected: Character) -> Color {
        guard let typed else { return .clear }
        guard phase == .answered else { return .lumenInk }
        let matches = String(typed).lowercased() == String(expected).lowercased()
        return matches ? Color.lumenMint : Color.lumenCoral
    }

    private func slotLineColor(index: Int, typed: Character?, expected: Character) -> Color {
        if phase == .answered {
            guard let typed else { return Color.lumenHairline }
            return String(typed).lowercased() == String(expected).lowercased()
                ? Color.lumenMint.opacity(0.7)
                : Color.lumenCoral.opacity(0.7)
        }
        if typed != nil { return Color.lumenAccent.opacity(0.55) }
        return expected == " " ? Color.clear : Color.lumenHairline
    }

    private var controlArea: some View {
        HStack(spacing: 9) {
            Button { mark(.unmastered) } label: { Text("未掌握") }
                .buttonStyle(LiquidGlassButtonStyle(level: .quiet, tint: .lumenViolet, height: 46))
            Button { mark(.forgot) } label: { Text("忘记") }
                .buttonStyle(LiquidGlassButtonStyle(level: .quiet, tint: .lumenAmber, height: 46))
            Button { skip() } label: { Text("跳过") }
                .buttonStyle(LiquidGlassButtonStyle(level: .secondary, height: 46))
        }
    }

    // MARK: Summary

    private var summaryView: some View {
        ScrollView {
            VStack(spacing: 18) {
                Text("本轮完成").font(.system(size: 36, weight: .bold)).foregroundStyle(Color.lumenInk)
                Text(deck.name).font(.subheadline).foregroundStyle(Color.lumenInkSecondary)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    summaryMetric("\(done)", "已背", tint: .lumenAccent)
                    summaryMetric("\(correct)", "正确", tint: .lumenMint)
                    summaryMetric("\(wrong)", "错误", tint: .lumenCoral)
                    summaryMetric("\(forgot)", "忘记", tint: .lumenAmber)
                    summaryMetric("\(unmastered)", "未掌握", tint: .lumenViolet)
                    summaryMetric(String(format: "%.0f%%", accuracy * 100), "正确率", tint: .lumenInk)
                }
                Text("用时 \(timeLabel(elapsed)) · 跳过 \(skipped) 次")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(Color.lumenInkSecondary)
                VStack(spacing: 9) {
                    reviewButton("复习错词", words: wrongWords)
                    reviewButton("复习忘记", words: forgotWords)
                    reviewButton("复习未掌握", words: unmasteredWords)
                    reviewButton("合并复习三种", words: uniqueWords(wrongWords + forgotWords + unmasteredWords))
                    Button("完成") { dismiss() }
                        .buttonStyle(LiquidGlassButtonStyle(level: .secondary, height: 48))
                }
                .padding(.horizontal, 24)
            }
            .padding(20)
        }
    }

    private func summaryMetric(_ value: String, _ label: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.system(size: 30, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 76)
        .background(RoundedRectangle(cornerRadius: 15).fill(tint.opacity(0.08)))
    }

    private func reviewButton(_ title: String, words: [VocabWord]) -> some View {
        Button {
            startRound(Array(Set(words)))
        } label: {
            Text(title)
        }
        .buttonStyle(LiquidGlassButtonStyle(level: .quiet, tint: .lumenAccent, height: 46))
        .disabled(words.isEmpty)
    }

    // MARK: Flow

    private func submit() {
        guard phase == .asking, let word = current else { return }
        guard !answer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        let isCorrect = matches(answer, word)
        word.seenCount += 1
        if isCorrect {
            correct += 1
            word.correctCount += 1
            feedback = .correct
            correctHaptic()
            bounce()
        } else {
            wrong += 1
            word.wrongCount += 1
            wrongWords.append(word)
            appendTag(word, "错误")
            feedback = .wrong
            wrongHaptic()
            shakeOnce()
        }
        word.updatedAt = .now
        reveal()
    }

    private func mark(_ kind: VocabFeedback) {
        guard phase == .asking, let word = current else { return }
        word.seenCount += 1
        switch kind {
        case .forgot:
            forgot += 1
            word.forgotCount += 1
            forgotWords.append(word)
            appendTag(word, "忘记")
        case .unmastered:
            unmastered += 1
            word.unmasteredCount += 1
            unmasteredWords.append(word)
            appendTag(word, "未掌握")
        default:
            break
        }
        word.updatedAt = .now
        feedback = kind
        wrongHaptic()
        shakeOnce()
        reveal()
    }

    private func skip() {
        guard phase == .asking, let word = current else { return }
        skipped += 1
        feedback = .skipped
        reveal()
    }

    private func reveal() {
        try? context.save()
        withAnimation(.spring(response: 0.36, dampingFraction: 0.84)) {
            phase = .answered
        }
        focusInput(delay: 80_000_000)
        guard autoAdvance else { return }
        advanceTask?.cancel()
        advanceTask = Task {
            try? await Task.sleep(nanoseconds: 3_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { advance() }
        }
    }

    private func advance() {
        advanceTask?.cancel()
        guard let word = current else { finishRound(); return }
        let wasSkipped = feedback == .skipped
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
            queue.removeFirst()
            if wasSkipped { queue.append(word) }
            answer = ""
            phase = .asking
            feedback = nil
        }
        if queue.isEmpty {
            finishRound()
        } else {
            focusInput(delay: 120_000_000)
        }
    }

    private func finishRound() {
        advanceTask?.cancel()
        inputFocused = false
        phase = .answered
        deck.studyRounds += 1
        deck.updatedAt = .now
        context.insert(VocabSessionRecord(
            deckID: deck.id,
            deckName: deck.name,
            startedAt: startedAt,
            endedAt: Date(),
            total: total,
            correct: correct,
            wrong: wrong,
            forgot: forgot,
            unmastered: unmastered,
            skipped: skipped,
            duration: elapsed
        ))
        try? context.save()
        withAnimation(.spring(response: 0.46, dampingFraction: 0.86)) {
            showSummary = true
        }
    }

    private func startRound(_ words: [VocabWord]) {
        advanceTask?.cancel()
        queue = uniqueWords(words)
        total = queue.count
        answer = ""
        phase = .asking
        feedback = nil
        correct = 0
        wrong = 0
        forgot = 0
        unmastered = 0
        skipped = 0
        wrongWords = []
        forgotWords = []
        unmasteredWords = []
        startedAt = Date()
        clock = Date()
        withAnimation(.spring(response: 0.42, dampingFraction: 0.88)) {
            showSummary = false
        }
        focusInput(delay: 500_000_000)
    }

    private func focusInput(delay: UInt64) {
        Task { @MainActor in
            try? await Task.sleep(nanoseconds: delay)
            guard !showSummary else { return }
            inputFocused = true
        }
    }

    private func bounce() {
        withAnimation(.spring(response: 0.26, dampingFraction: 0.5)) { pulse = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) {
            withAnimation(.spring(response: 0.4, dampingFraction: 0.72)) { pulse = false }
        }
    }

    private func shakeOnce() {
        withAnimation(.linear(duration: 0.45)) { shake += 1 }
    }

    private func handleSubmit() {
        if phase == .answered {
            advance()
        } else {
            submit()
        }
    }

    private func uniqueWords(_ words: [VocabWord]) -> [VocabWord] {
        var seen = Set<String>()
        return words.filter { seen.insert($0.id).inserted }
    }

    // MARK: Matching

    private func matches(_ input: String, _ word: VocabWord) -> Bool {
        if isEnglishPrompt {
            let normalized = normalizeEnglish(input)
            guard !normalized.isEmpty else { return false }
            return normalized == normalizeEnglish(word.term)
        }
        return matchesChinese(input, meaning: word.meaning)
    }

    private func matchesChinese(_ input: String, meaning: String) -> Bool {
        let normalized = normalizeChinese(input)
        guard !normalized.isEmpty else { return false }

        let senses = meaning
            .split(whereSeparator: { "；;、,/，\n".contains($0) })
            .map { normalizeChinese(String($0)) }
            .filter { !$0.isEmpty }

        for sense in senses {
            if normalized == sense { return true }
            if normalized.count >= 2, sense.contains(normalized), normalized.count * 2 >= sense.count {
                return true
            }
            if similarity(normalized, sense) >= 0.72 { return true }
        }
        let whole = normalizeChinese(meaning)
        if normalized == whole { return true }
        return similarity(normalized, whole) >= 0.72
    }

    private func normalizeEnglish(_ text: String) -> String {
        text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    private func normalizeChinese(_ text: String) -> String {
        text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .filter { $0.isLetter || $0.isNumber }
    }

    private func similarity(_ a: String, _ b: String) -> Double {
        let left = Array(a)
        let right = Array(b)
        guard !left.isEmpty, !right.isEmpty else { return 0 }
        if left == right { return 1 }
        var previous = Array(0...right.count)
        var current = [Int](repeating: 0, count: right.count + 1)
        for i in 1...left.count {
            current[0] = i
            for j in 1...right.count {
                let cost = left[i - 1] == right[j - 1] ? 0 : 1
                current[j] = min(min(previous[j] + 1, current[j - 1] + 1), previous[j - 1] + cost)
            }
            swap(&previous, &current)
        }
        return 1 - Double(previous[right.count]) / Double(max(left.count, right.count))
    }

    private func appendTag(_ word: VocabWord, _ tag: String) {
        if !word.tags.contains(tag) { word.tags.append(tag) }
    }

    private func promptTag(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenSurfaceAlt))
            .foregroundStyle(Color.lumenInkSecondary)
    }

    // MARK: Haptics

    private func correctHaptic() {
        let light = UIImpactFeedbackGenerator(style: .light)
        let medium = UIImpactFeedbackGenerator(style: .medium)
        light.prepare(); medium.prepare()
        light.impactOccurred(intensity: 0.75)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.09) { medium.impactOccurred(intensity: 0.65) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) { light.impactOccurred(intensity: 0.45) }
    }

    private func wrongHaptic() {
        let heavy = UIImpactFeedbackGenerator(style: .heavy)
        let rigid = UIImpactFeedbackGenerator(style: .rigid)
        heavy.prepare(); rigid.prepare()
        heavy.impactOccurred(intensity: 1.0)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12) { heavy.impactOccurred(intensity: 0.9) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { rigid.impactOccurred(intensity: 0.7) }
    }

    private func timeLabel(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d", total / 60, total % 60)
    }
}
