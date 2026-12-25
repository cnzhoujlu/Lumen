import SwiftUI
import UIKit

enum QuizReviewResultFilter: String, CaseIterable, Identifiable {
    case all
    case wrong
    case correct

    var id: String { rawValue }

    var title: String {
        switch self {
        case .all: return "全部"
        case .wrong: return "只看错题"
        case .correct: return "只看正确题"
        }
    }

    func matches(_ item: StudyQuizItem) -> Bool {
        switch self {
        case .all: return true
        case .wrong: return item.result == "wrong"
        case .correct: return item.result == "correct"
        }
    }
}

enum QuizReviewDisplay {
    static func optionOrder(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> [Int] {
        if item.optionOrder.isEmpty {
            return Array(snapshot.options.indices)
        }
        let filtered = item.optionOrder.filter { snapshot.options.indices.contains($0) }
        return filtered.isEmpty ? Array(snapshot.options.indices) : filtered
    }

    static func selectedDisplayLetters(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> String {
        let order = optionOrder(item: item, snapshot: snapshot)
        let selected = Set(item.selectedOptions)
        let letters = order.enumerated().compactMap { displayIndex, originalIndex -> String? in
            selected.contains(originalIndex) ? StudyQuizEvaluator.optionLetter(displayIndex) : nil
        }
        return letters.joined()
    }

    static func correctDisplayLetters(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> String {
        let order = optionOrder(item: item, snapshot: snapshot)
        let correct = StudyQuizEvaluator.correctOptionIndices(for: snapshot)
        let letters = order.enumerated().compactMap { displayIndex, originalIndex -> String? in
            correct.contains(originalIndex) ? StudyQuizEvaluator.optionLetter(displayIndex) : nil
        }
        return letters.joined()
    }

    static func userAnswerSummary(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> String {
        if item.markedUnknown == true { return "不会" }
        switch snapshot.type {
        case .single, .multiple:
            let letters = selectedDisplayLetters(item: item, snapshot: snapshot)
            if !letters.isEmpty { return letters }
            return item.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        case .judge:
            if item.textAnswer == "true" { return "正确" }
            if item.textAnswer == "false" { return "错误" }
            return item.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            let stored = item.userAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
            if !stored.isEmpty { return stored }
            return StudyQuizEvaluator.userAnswerText(item: item, snapshot: snapshot)
        }
    }

    static func blankAnswers(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> [String] {
        let count = max(snapshot.effectiveBlankGroups.count, 1)
        if let answers = item.blankAnswers, !answers.isEmpty {
            if answers.count >= count { return Array(answers.prefix(count)) }
            return answers + Array(repeating: "", count: count - answers.count)
        }
        let fallback = item.textAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        if count == 1 { return [fallback] }
        return Array(repeating: "", count: count)
    }

    static func blankIsCorrect(answer: String, accepted: [String]) -> Bool {
        let normalized = StudyQuizEvaluator.normalizeBlank(answer)
        guard !normalized.isEmpty else { return false }
        return accepted.contains { StudyQuizEvaluator.normalizeBlank($0) == normalized }
    }
}

struct QuizReviewQuestionList: View {
    let state: StudyQuizSessionState
    var title: String = "题目明细"

    @State private var filter: QuizReviewResultFilter = .all
    @State private var expandedIDs: Set<String> = []
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var judgedCount: Int {
        state.items.filter { $0.result != nil }.count
    }

    private var visibleItems: [(index: Int, item: StudyQuizItem)] {
        Array(state.items.enumerated()).compactMap { index, item in
            filter.matches(item) ? (index, item) : nil
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            header
            filterBar
            if visibleItems.isEmpty {
                Text(emptyMessage)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard(padding: 14)
            } else {
                ForEach(visibleItems, id: \.item.id) { entry in
                    QuizReviewQuestionCard(
                        index: entry.index,
                        item: entry.item,
                        snapshot: state.questionSnapshots[entry.item.questionID],
                        isExpanded: expandedIDs.contains(entry.item.id),
                        onToggle: { toggle(entry.item.id) }
                    )
                }
            }
        }
        .animation(expandAnimation, value: expandedIDs)
        .animation(expandAnimation, value: filter)
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Spacer()
            Text(filter == .all ? "已判定 \(judgedCount)/\(state.items.count)" : "\(visibleItems.count) 题")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .monospacedDigit()
        }
    }

    private var filterBar: some View {
        HStack(spacing: 8) {
            ForEach(QuizReviewResultFilter.allCases) { option in
                Button {
                    LumenHaptic.selection()
                    filter = option
                } label: {
                    Text(option.title)
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(filter == option ? Color.white : Color.lumenInkSecondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(
                            Capsule().fill(filter == option ? Color.lumenAccent : Color.lumenSurface)
                        )
                        .overlay(
                            Capsule().strokeBorder(
                                filter == option ? Color.clear : Color.lumenHairline,
                                lineWidth: 0.5
                            )
                        )
                }
                .buttonStyle(LumenPressStyle())
                .accessibilityIdentifier("quiz.review.filter.\(option.rawValue)")
                .accessibilityAddTraits(filter == option ? .isSelected : [])
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("题目筛选")
    }

    private var emptyMessage: String {
        switch filter {
        case .all: return "这次记录里没有题目。"
        case .wrong: return "没有错题。"
        case .correct: return "没有答对的题目。"
        }
    }

    private var expandAnimation: Animation {
        reduceMotion ? .easeOut(duration: 0.16) : .spring(response: 0.38, dampingFraction: 0.86)
    }

    private func toggle(_ id: String) {
        LumenHaptic.light()
        if expandedIDs.contains(id) {
            expandedIDs.remove(id)
        } else {
            expandedIDs.insert(id)
        }
    }
}

struct QuizReviewQuestionCard: View {
    let index: Int
    let item: StudyQuizItem
    let snapshot: StudyQuizQuestionSnapshot?
    let isExpanded: Bool
    let onToggle: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button(action: onToggle) {
                collapsedHeader
            }
            .buttonStyle(.plain)
            .accessibilityLabel(headerAccessibilityLabel)
            .accessibilityHint(isExpanded ? "收起作答详情" : "展开作答详情和解析")
            .accessibilityIdentifier("quiz.review.card.\(index + 1)")
            .accessibilityAddTraits(.isButton)

            if isExpanded {
                expandedBody
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 14)
    }

    private var collapsedHeader: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center, spacing: 8) {
                Text(String(format: "%02d", index + 1))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.lumenInkTertiary)
                    .frame(width: 28, alignment: .leading)
                if let snapshot {
                    Label(snapshot.type.label, systemImage: snapshot.type.symbol)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .labelStyle(.titleAndIcon)
                }
                Spacer(minLength: 0)
                resultBadge
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
                    .rotationEffect(.degrees(isExpanded ? 180 : 0))
                    .animation(reduceMotion ? nil : .spring(response: 0.32, dampingFraction: 0.82), value: isExpanded)
            }
            if isExpanded, let snapshot, snapshot.stem.nonEmpty {
                StudyMarkdownText(markdown: snapshot.stem)
                    .textSelection(.enabled)
            } else {
                Text(stemPreview)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .multilineTextAlignment(.leading)
                    .lineLimit(3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !isExpanded {
                Text("点击展开作答详情和解析")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder
    private var expandedBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            LumenHairline()
            if let snapshot {
                if snapshot.title.nonEmpty, snapshot.title != snapshot.stem {
                    Text(snapshot.title)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                imageStrip(snapshot)
                answerReview(snapshot)
                answerSummary(snapshot)
                if !snapshot.analysis.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("解析")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.lumenInkSecondary)
                        StudyMarkdownText(markdown: snapshot.analysis)
                    }
                }
                if !snapshot.hint.isEmpty {
                    Text("提示：\(snapshot.hint)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                let meta = [snapshot.courseName, snapshot.source].filter { $0.nonEmpty }.joined(separator: " · ")
                if !meta.isEmpty {
                    Text(meta)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            } else {
                Text("题目快照不可用")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                if !item.userAnswer.isEmpty {
                    Text("我的作答：\(item.userAnswer)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            Button(action: onToggle) {
                Text("收起")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(maxWidth: .infinity, minHeight: 32)
            }
            .buttonStyle(LumenPressStyle())
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    @ViewBuilder
    private func imageStrip(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        if let imageFileNames = snapshot.imageFileNames, !imageFileNames.isEmpty {
            ScrollView(.horizontal) {
                HStack(alignment: .top, spacing: 10) {
                    ForEach(imageFileNames, id: \.self) { name in
                        if let image = UIImage(contentsOfFile: LumenFiles.studyImageURL(name).path) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFit()
                                .frame(maxWidth: 240, maxHeight: 160)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        }
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }

    @ViewBuilder
    private func answerReview(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        switch snapshot.type {
        case .single, .multiple:
            choiceReview(snapshot)
        case .judge:
            judgeReview(snapshot)
        case .blank:
            blankReview(snapshot)
        case .proof, .solution, .drawing, .other:
            selfAssessedReview(snapshot)
        }
    }

    @ViewBuilder
    private func choiceReview(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        let order = QuizReviewDisplay.optionOrder(item: item, snapshot: snapshot)
        if order.isEmpty {
            fallbackAnswerBlock(snapshot)
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Text("选项")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                ForEach(Array(order.enumerated()), id: \.offset) { displayIndex, originalIndex in
                    if snapshot.options.indices.contains(originalIndex) {
                        QuizReviewOptionRow(
                            letter: StudyQuizEvaluator.optionLetter(displayIndex),
                            text: snapshot.options[originalIndex],
                            isCorrect: StudyQuizEvaluator.correctOptionIndices(for: snapshot).contains(originalIndex),
                            isSelected: item.selectedOptions.contains(originalIndex)
                        )
                    }
                }
                Text("绿色为正确选项，红色为选错的选项。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }

    private func judgeReview(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        let expected = snapshot.answerBoolean ?? snapshot.answer.contains("正确")
        let selectedTrue = item.textAnswer == "true" || item.userAnswer == "正确"
        let selectedFalse = item.textAnswer == "false" || item.userAnswer == "错误"
        return VStack(alignment: .leading, spacing: 8) {
            Text("判断")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkSecondary)
            QuizReviewOptionRow(
                letter: "✓",
                text: "正确",
                isCorrect: expected,
                isSelected: selectedTrue
            )
            QuizReviewOptionRow(
                letter: "✗",
                text: "错误",
                isCorrect: !expected,
                isSelected: selectedFalse
            )
            Text("绿色为正确选项，红色为选错的选项。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
    }

    private func blankReview(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        let groups = snapshot.effectiveBlankGroups
        let answers = QuizReviewDisplay.blankAnswers(item: item, snapshot: snapshot)
        let count = max(groups.count, answers.count, 1)
        return VStack(alignment: .leading, spacing: 8) {
            Text("填空作答")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkSecondary)
            ForEach(0..<count, id: \.self) { blankIndex in
                let accepted = groups.indices.contains(blankIndex) ? groups[blankIndex] : []
                let userText = answers.indices.contains(blankIndex)
                    ? answers[blankIndex].trimmingCharacters(in: .whitespacesAndNewlines)
                    : ""
                let correct = QuizReviewDisplay.blankIsCorrect(answer: userText, accepted: accepted)
                VStack(alignment: .leading, spacing: 6) {
                    if count > 1 {
                        Text("第 \(blankIndex + 1) 空")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    answerPairRow(
                        title: "我的作答",
                        value: userText.isEmpty ? "未作答" : userText,
                        tint: userText.isEmpty ? Color.lumenInkTertiary : (correct ? Color.lumenMint : Color.lumenCoral),
                        fill: userText.isEmpty ? Color.lumenSurfaceAlt : (correct ? Color.lumenMintSoft : Color.lumenCoralSoft)
                    )
                    answerPairRow(
                        title: "正确答案",
                        value: accepted.isEmpty ? snapshot.correctAnswerText : accepted.joined(separator: " / "),
                        tint: Color.lumenMint,
                        fill: Color.lumenMintSoft
                    )
                }
            }
        }
    }

    private func selfAssessedReview(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        let userText = QuizReviewDisplay.userAnswerSummary(item: item, snapshot: snapshot)
        return VStack(alignment: .leading, spacing: 8) {
            Text("作答")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkSecondary)
            answerPairRow(
                title: "我的作答",
                value: userText.isEmpty ? "未作答" : userText,
                tint: item.result == "correct" ? Color.lumenMint : (item.result == "wrong" ? Color.lumenCoral : Color.lumenInkSecondary),
                fill: item.result == "correct" ? Color.lumenMintSoft : (item.result == "wrong" ? Color.lumenCoralSoft : Color.lumenSurfaceAlt)
            )
            if !snapshot.correctAnswerText.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("参考答案")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenMint)
                    StudyMarkdownText(markdown: snapshot.correctAnswerText)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(Color.lumenMintSoft)
                        )
                }
            }
        }
    }

    private func fallbackAnswerBlock(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            answerPairRow(
                title: "我的作答",
                value: {
                    let text = QuizReviewDisplay.userAnswerSummary(item: item, snapshot: snapshot)
                    return text.isEmpty ? "未作答" : text
                }(),
                tint: item.result == "correct" ? Color.lumenMint : Color.lumenCoral,
                fill: item.result == "correct" ? Color.lumenMintSoft : Color.lumenCoralSoft
            )
            answerPairRow(
                title: "正确答案",
                value: snapshot.correctAnswerText,
                tint: Color.lumenMint,
                fill: Color.lumenMintSoft
            )
        }
    }

    private func answerSummary(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        let userText = QuizReviewDisplay.userAnswerSummary(item: item, snapshot: snapshot)
        let correctText: String = {
            if snapshot.type.isChoice {
                let letters = QuizReviewDisplay.correctDisplayLetters(item: item, snapshot: snapshot)
                return letters.isEmpty ? snapshot.correctAnswerText : letters
            }
            return snapshot.correctAnswerText
        }()
        return HStack(alignment: .top, spacing: 8) {
            summaryChip(
                title: "我的作答",
                value: userText.isEmpty ? "未作答" : userText,
                tint: item.result == "correct" ? Color.lumenMint : (item.result == "wrong" ? Color.lumenCoral : Color.lumenInkSecondary)
            )
            summaryChip(
                title: "正确答案",
                value: correctText.isEmpty ? "—" : correctText,
                tint: Color.lumenMint
            )
        }
    }

    private func summaryChip(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
            Text(value)
                .font(.caption.weight(.semibold))
                .foregroundStyle(tint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.lumenSurfaceAlt)
        )
    }

    private func answerPairRow(title: String, value: String, tint: Color, fill: Color) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(tint)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInk)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(fill)
        )
    }

    @ViewBuilder
    private var resultBadge: some View {
        switch item.result {
        case "correct":
            badge("正确", color: Color.lumenMint)
        case "wrong":
            badge("错误", color: Color.lumenCoral)
        case "unanswered":
            badge("未做", color: Color.lumenInkTertiary)
        default:
            badge("未判定", color: Color.lumenAmber)
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.bold))
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private var stemPreview: String {
        if let snapshot {
            let stem = snapshot.stem.trimmingCharacters(in: .whitespacesAndNewlines)
            if !stem.isEmpty { return stem.replacingOccurrences(of: "\n", with: " ") }
            if snapshot.title.nonEmpty { return snapshot.title }
        }
        return "题目已删除"
    }

    private var headerAccessibilityLabel: String {
        let result: String
        switch item.result {
        case "correct": result = "正确"
        case "wrong": result = "错误"
        case "unanswered": result = "未做"
        default: result = "未判定"
        }
        return "第 \(index + 1) 题，\(result)，\(stemPreview)"
    }
}

private struct QuizReviewOptionRow: View {
    let letter: String
    let text: String
    let isCorrect: Bool
    let isSelected: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Text(letter)
                .font(.caption.weight(.bold))
                .foregroundStyle(letterForeground)
                .frame(width: 28, height: 28)
                .background(Circle().fill(letterBackground))
            StudyMarkdownText(markdown: text)
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 4) {
                if isSelected {
                    optionTag(isCorrect ? "你的选择" : "选错", color: isCorrect ? Color.lumenMint : Color.lumenCoral)
                }
                if isCorrect {
                    optionTag("正确答案", color: Color.lumenMint)
                }
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(rowFill)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(rowStroke, lineWidth: isCorrect || (isSelected && !isCorrect) ? 1 : 0.5)
        )
        .accessibilityElement(children: .combine)
        .accessibilityLabel(accessibilityText)
    }

    private var letterForeground: Color {
        if isCorrect { return .white }
        if isSelected { return .white }
        return Color.lumenAccent
    }

    private var letterBackground: Color {
        if isCorrect { return Color.lumenMint }
        if isSelected { return Color.lumenCoral }
        return Color.lumenAccentSoft
    }

    private var rowFill: Color {
        if isCorrect { return Color.lumenMintSoft }
        if isSelected { return Color.lumenCoralSoft }
        return Color.lumenSurfaceAlt
    }

    private var rowStroke: Color {
        if isCorrect { return Color.lumenMint.opacity(0.55) }
        if isSelected { return Color.lumenCoral.opacity(0.55) }
        return Color.lumenHairline
    }

    private func optionTag(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Capsule().fill(color.opacity(0.12)))
    }

    private var accessibilityText: String {
        var parts = ["选项 \(letter)", text]
        if isSelected { parts.append("你的选择") }
        if isCorrect { parts.append("正确答案") }
        if isSelected && !isCorrect { parts.append("选错") }
        return parts.joined(separator: "，")
    }
}
