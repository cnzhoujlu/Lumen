import SwiftUI
import SwiftData
import UIKit

struct VocabQuizSetupView: View {
    let deck: VocabDeck
    @Environment(\.dismiss) private var dismiss
    @State private var option = "all"
    @State private var started = false
    @State private var count = 0

    private var allWords: [VocabWord] { deck.sortedWords }
    private var selectedWords: [VocabWord] {
        let requested: Int
        switch option {
        case "10": requested = 10
        case "20": requested = 20
        case "30%": requested = max(1, Int(Double(allWords.count) * 0.3))
        case "50%": requested = max(1, Int(Double(allWords.count) * 0.5))
        default: requested = allWords.count
        }
        return Array(allWords.shuffled().prefix(min(max(requested, 1), allWords.count)))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("本轮词数") {
                    Picker("背词范围", selection: $option) {
                        Text("全部 \(allWords.count) 词").tag("all")
                        Text("10 词").tag("10")
                        Text("20 词").tag("20")
                        Text("30%").tag("30%")
                        Text("50%").tag("50%")
                    }
                    .pickerStyle(.inline)
                }
                Section {
                    LabeledContent("题库", value: deck.name)
                    LabeledContent("本轮", value: "\(selectedWords.count) 词")
                    Text("默认随机打乱，全部单词完整出现一遍。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                Section {
                    Button {
                        started = true
                    } label: {
                        Label("开始背单词", systemImage: "play.fill")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(allWords.isEmpty)
                }
            }
            .navigationTitle("准备背单词")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } } }
            .fullScreenCover(isPresented: $started) {
                VocabQuizView(deck: deck, initialWords: selectedWords)
            }
        }
    }
}

private enum VocabFeedback: Equatable {
    case correct, wrong, forgot, unmastered
}

struct VocabQuizView: View {
    let deck: VocabDeck
    let initialWords: [VocabWord]

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lumen.vocab.promptLanguage") private var promptLanguage = "chinese"
    @AppStorage("lumen.vocab.showPOS") private var showPOS = true
    @AppStorage("lumen.vocab.showPhonetic") private var showPhonetic = true
    @AppStorage("lumen.vocab.showLetterHint") private var showLetterHint = true
    @AppStorage("lumen.vocab.autoAdvance") private var autoAdvance = true

    @State private var queue: [VocabWord] = []
    @State private var total = 0
    @State private var answer = ""
    @State private var phase: Phase = .asking
    @State private var feedback: VocabFeedback?
    @State private var showAnswerCard = false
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

    private enum Phase: Equatable {
        case asking, answered
    }

    private var current: VocabWord? { queue.first }
    private var done: Int { correct + wrong + forgot + unmastered }
    private var accuracy: Double { done > 0 ? Double(correct) / Double(done) : 0 }
    private var elapsed: Double { clock.timeIntervalSince(startedAt) }

    var body: some View {
        ZStack {
            LumenBackground().ignoresSafeArea()
            if showSummary {
                summaryView
            } else if let current {
                quizContent(current)
            } else {
                ProgressView()
            }
        }
        .onAppear { startRound(initialWords) }
        .task {
            while !Task.isCancelled {
                clock = Date()
                try? await Task.sleep(nanoseconds: 1_000_000_000)
            }
        }
        .onDisappear { advanceTask?.cancel() }
        .statusBarHidden()
        .sheet(isPresented: $showSettings) { VocabSettingsView() }
    }

    private func quizContent(_ word: VocabWord) -> some View {
        VStack(spacing: 0) {
            topBar
            ScrollView {
                VStack(spacing: 18) {
                    progressHeader
                    promptCard(word)
                    inputArea(word)
                    if showAnswerCard {
                        answerCard(word)
                    } else {
                        controlArea
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 30)
            }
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
        VStack(spacing: 7) {
            HStack {
                Text("\(done)/\(total)").font(.caption.monospacedDigit().weight(.bold)).foregroundStyle(Color.lumenInk)
                Spacer()
                Text("正确率 \(Int(accuracy * 100))%").font(.caption.monospacedDigit()).foregroundStyle(Color.lumenInkSecondary)
                Spacer()
                Text(timeLabel(elapsed)).font(.caption.monospacedDigit()).foregroundStyle(Color.lumenInkTertiary)
            }
            ProgressView(value: Double(done), total: Double(max(total, 1)))
                .tint(Color.lumenAccent)
            HStack(spacing: 5) {
                statChip("对 \(correct)", Color.lumenMint)
                statChip("错 \(wrong)", Color.lumenCoral)
                statChip("忘 \(forgot)", Color.lumenAmber)
                statChip("未 \(unmastered)", Color.lumenViolet)
                statChip("跳过 \(skipped)", Color.lumenInkSecondary)
            }
        }
    }

    private func promptCard(_ word: VocabWord) -> some View {
        VStack(spacing: 10) {
            if promptLanguage == "chinese" {
                Text(word.meaning)
                    .font(.system(size: 30, weight: .bold))
                    .foregroundStyle(Color.lumenInk)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    if showPOS, !word.partOfSpeech.isEmpty { promptTag(word.partOfSpeech) }
                    promptTag("输入英文")
                }
            } else {
                Text(word.term)
                    .font(.system(size: 38, weight: .bold))
                    .foregroundStyle(Color.lumenInk)
                    .multilineTextAlignment(.center)
                HStack(spacing: 8) {
                    if showPOS, !word.partOfSpeech.isEmpty { promptTag(word.partOfSpeech) }
                    if showPhonetic, !word.phonetic.isEmpty { promptTag(word.phonetic) }
                    promptTag("输入中文")
                }
            }
            if !word.tags.isEmpty {
                Text(word.tags.joined(separator: " · "))
                    .font(.system(size: 9))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 38)
        .padding(.horizontal, 16)
        .background(RoundedRectangle(cornerRadius: 24).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private func inputArea(_ word: VocabWord) -> some View {
        VStack(spacing: 12) {
            ZStack(alignment: .bottom) {
                if showLetterHint, promptLanguage == "chinese" {
                    letterLines(expected: word.term)
                        .padding(.bottom, 6)
                } else {
                    Rectangle().fill(Color.lumenHairline).frame(height: 1).padding(.bottom, 6)
                }
                TextField("", text: $answer)
                    .font(.system(size: 22, weight: .semibold, design: .rounded))
                    .multilineTextAlignment(.center)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .textFieldStyle(.plain)
                    .padding(.horizontal, 12)
                    .submitLabel(.done)
                    .onSubmit(submit)
                    .disabled(phase == .answered)
                    .opacity(phase == .answered ? 0 : 1)
            }
            .frame(minHeight: 58)

            HStack(spacing: 10) {
                Button("确认") { submit() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(phase == .answered)
                Button {
                    skip(word)
                } label: {
                    Image(systemName: "forward.end.fill")
                }
                .buttonStyle(.bordered)
                .disabled(phase == .answered)
            }
        }
    }

    private var controlArea: some View {
        HStack(spacing: 8) {
            controlButton("未掌握", tint: Color.lumenViolet) { mark(.unmastered) }
            controlButton("忘记", tint: Color.lumenAmber) { mark(.forgot) }
            controlButton("跳过", tint: Color.lumenInkSecondary) {
                if let current { skip(current) }
            }
        }
    }

    private func answerCard(_ word: VocabWord) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: feedback == .correct ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(feedback == .correct ? Color.lumenMint : Color.lumenCoral)
                Text(feedback == .correct ? "回答正确" : (feedback == .forgot ? "已标记忘记" : (feedback == .unmastered ? "已标记未掌握" : "回答错误")))
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
            }
            Text(word.term).font(.title2.weight(.bold)).foregroundStyle(Color.lumenInk)
            if !word.phonetic.isEmpty { Text(word.phonetic).foregroundStyle(Color.lumenInkSecondary) }
            Text(word.meaning).font(.body).foregroundStyle(Color.lumenInk)
            if !word.example.isEmpty {
                Text(word.example).font(.caption).foregroundStyle(Color.lumenInkSecondary)
            }
            HStack(spacing: 8) {
                Button {
                    VocabSeeder.addToWordbook(word, context: context)
                } label: {
                    Label("加入生词本", systemImage: "bookmark")
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
                Button("下一题") { advance() }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenInk)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 18).fill(feedback == .correct ? Color.lumenMint.opacity(0.08) : Color.lumenCoral.opacity(0.07)))
        .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(feedback == .correct ? Color.lumenMint.opacity(0.5) : Color.lumenCoral.opacity(0.4), lineWidth: 1))
    }

    private var summaryView: some View {
        VStack(spacing: 18) {
            Spacer(minLength: 10)
            Text("本轮完成").font(.system(size: 34, weight: .bold)).foregroundStyle(Color.lumenInk)
            Text(deck.name).font(.subheadline).foregroundStyle(Color.lumenInkSecondary)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                summaryMetric("\(done)", "已背")
                summaryMetric("\(correct)", "正确")
                summaryMetric("\(wrong)", "错误")
                summaryMetric("\(forgot)", "忘记")
                summaryMetric("\(unmastered)", "未掌握")
                summaryMetric(String(format: "%.0f%%", accuracy * 100), "正确率")
            }
            Text("用时 \(timeLabel(elapsed))").font(.caption.monospacedDigit()).foregroundStyle(Color.lumenInkSecondary)
            VStack(spacing: 8) {
                reviewButton("复习错词", words: wrongWords)
                reviewButton("复习忘记", words: forgotWords)
                reviewButton("复习未掌握", words: unmasteredWords)
                reviewButton("合并复习三种", words: uniqueWords(wrongWords + forgotWords + unmasteredWords))
                Button("完成") { dismiss() }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.bordered)
            }
            .padding(.horizontal, 24)
            Spacer()
        }
        .padding(20)
    }

    private func summaryMetric(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Color.lumenInk)
            Text(label).font(.caption).foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 72)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))
    }

    private func reviewButton(_ title: String, words: [VocabWord]) -> some View {
        Button {
            startRound(Array(Set(words)))
        } label: {
            Text(title)
                .frame(maxWidth: .infinity, minHeight: 42)
        }
        .buttonStyle(.borderedProminent)
        .tint(Color.lumenAccent)
        .disabled(words.isEmpty)
    }

    private func submit() {
        guard phase == .asking, let word = current else { return }
        let isCorrect = matches(answer, word)
        if isCorrect {
            correct += 1
            word.correctCount += 1
            feedback = .correct
            correctHaptic()
        } else {
            wrong += 1
            word.wrongCount += 1
            wrongWords.append(word)
            appendTag(word, "错误")
            feedback = .wrong
            wrongHaptic()
        }
        word.seenCount += 1
        word.updatedAt = .now
        finishQuestion()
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
        if kind == .forgot || kind == .unmastered { wrongHaptic() }
        finishQuestion()
    }

    private func finishQuestion() {
        phase = .answered
        showAnswerCard = true
        try? context.save()
        guard autoAdvance else { return }
        advanceTask?.cancel()
        advanceTask = Task {
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            guard !Task.isCancelled else { return }
            await MainActor.run { advance() }
        }
    }

    private func skip(_ word: VocabWord) {
        guard phase == .asking else { return }
        skipped += 1
        queue.removeFirst()
        queue.append(word)
        answer = ""
        feedback = nil
    }

    private func advance() {
        advanceTask?.cancel()
        guard !queue.isEmpty else { finishRound(); return }
        queue.removeFirst()
        if queue.isEmpty {
            finishRound()
        } else {
            answer = ""
            phase = .asking
            showAnswerCard = false
            feedback = nil
        }
    }

    private func finishRound() {
        phase = .answered
        showAnswerCard = false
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
        showSummary = true
    }

    private func startRound(_ words: [VocabWord]) {
        advanceTask?.cancel()
        queue = uniqueWords(words).shuffled()
        total = queue.count
        answer = ""
        phase = .asking
        showAnswerCard = false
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
        showSummary = false
    }

    private func uniqueWords(_ words: [VocabWord]) -> [VocabWord] {
        var seen = Set<String>()
        return words.filter { seen.insert($0.id).inserted }
    }

    private func matches(_ input: String, _ word: VocabWord) -> Bool {
        let expected = promptLanguage == "chinese" ? word.term : word.meaning
        let normalizedInput = normalize(input)
        guard !normalizedInput.isEmpty else { return false }
        if promptLanguage == "chinese" {
            return normalizedInput == normalize(expected)
        }
        let parts = expected.split(whereSeparator: { "；;、,/".contains($0) }).map { normalize(String($0)) }
        return parts.contains(normalizedInput) || normalizedInput == normalize(expected)
    }

    private func normalize(_ text: String) -> String {
        text
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .lowercased()
    }

    private func appendTag(_ word: VocabWord, _ tag: String) {
        if !word.tags.contains(tag) { word.tags.append(tag) }
    }

    private func letterLines(expected: String) -> some View {
        HStack(spacing: 5) {
            ForEach(Array(expected.enumerated()), id: \.offset) { pair in
                let character = pair.element
                Rectangle()
                    .fill(Color.lumenInk.opacity(character == " " ? 0 : 0.2))
                    .frame(width: character == " " ? 12 : 14, height: 1)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func promptTag(_ text: String) -> some View {
        Text(text)
            .font(.caption2.weight(.medium))
            .padding(.horizontal, 7).padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenSurfaceAlt))
            .foregroundStyle(Color.lumenInkSecondary)
    }

    private func statChip(_ text: String, _ color: Color) -> some View {
        Text(text)
            .font(.system(size: 8, weight: .semibold, design: .monospaced))
            .padding(.horizontal, 5).padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
            .foregroundStyle(color)
    }

    private func controlButton(_ title: String, tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.bordered)
        .tint(tint)
    }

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
