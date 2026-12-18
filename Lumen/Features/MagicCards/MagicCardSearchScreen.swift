import SwiftUI
import SwiftData
import Foundation

/// Standalone flashcard search. Unlike the old search sheet, results open the
/// complete card information inside this screen so the user can read a card
/// without leaving the search flow.
struct MagicCardSearchScreen: View {
    @Query(sort: \MagicCard.updatedAt, order: .reverse) private var cards: [MagicCard]
    @State private var query = ""
    @State private var selectedCard: MagicCard?
    @FocusState private var searchFocused: Bool

    private var results: [MagicCard] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = keyword.isEmpty ? Array(cards.prefix(30)) : cards.filter { card in
            ([card.title, card.summary, card.content, card.courseName] + card.tags)
                .joined(separator: " ")
                .lowercased()
                .contains(keyword)
        }
        return base
    }

    var body: some View {
        Group {
            if let selectedCard {
                fullInfo(selectedCard)
            } else {
                searchContent
            }
        }
        .background(LumenBackground())
        .navigationTitle("搜索闪卡")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private var searchContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                searchField

                if results.isEmpty {
                    LumenEmptyState(
                        title: query.isEmpty ? "没有闪卡" : "没有找到匹配的闪卡",
                        message: query.isEmpty ? "先在闪卡页添加或导入卡片，再来搜索。" : "试试标题、正文、课程名或标签中的关键词。",
                        systemImage: "magnifyingglass"
                    )
                    .lumenCard()
                } else {
                    HStack {
                        Text(query.isEmpty ? "最近更新" : "搜索结果")
                            .font(.headline)
                        Spacer()
                        Text("\(results.count) 张")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    LazyVStack(spacing: LumenSpacing.sm) {
                        ForEach(results) { card in
                            Button {
                                searchFocused = false
                                selectedCard = card
                            } label: {
                                searchRow(card)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 90)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .onAppear {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                searchFocused = true
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索标题、正文、课程或标签", text: $query)
                .focused($searchFocused)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 48)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    private func searchRow(_ card: MagicCard) -> some View {
        HStack(spacing: LumenSpacing.md) {
            ZStack {
                MagicCardBackground(card: card)
                Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                    .foregroundStyle(.white)
            }
            .frame(width: 58, height: 72)
            .clipShape(RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 4) {
                Text(card.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                Text(card.summary.isEmpty ? card.courseName : card.summary)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
                HStack(spacing: 6) {
                    if !card.courseName.isEmpty {
                        Text(card.courseName)
                    }
                    if !card.tags.isEmpty {
                        Text(card.tags.prefix(3).map { "#\($0)" }.joined(separator: " "))
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 12)
    }

    private func fullInfo(_ card: MagicCard) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                Button {
                    selectedCard = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
                        searchFocused = true
                    }
                } label: {
                    Label("返回搜索结果", systemImage: "chevron.left")
                        .font(.subheadline.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenAccent)

                HStack(alignment: .top, spacing: LumenSpacing.md) {
                    ZStack {
                        MagicCardBackground(card: card)
                        Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                            .font(.title3)
                            .foregroundStyle(.white)
                    }
                    .frame(width: 76, height: 96)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                    VStack(alignment: .leading, spacing: 6) {
                        Text(card.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color.lumenInk)
                            .fixedSize(horizontal: false, vertical: true)
                        if !card.summary.isEmpty {
                            Text(card.summary)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !card.courseName.isEmpty {
                            Text(card.courseName)
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.lumenAccentSoft))
                                .foregroundStyle(Color.lumenAccentDeep("blue"))
                        }
                    }
                    Spacer(minLength: 0)
                }

                if !card.tags.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(card.tags, id: \.self) { tag in
                                Text("#\(tag)")
                                    .font(.caption2)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Color.lumenSurfaceAlt))
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                if !card.content.isEmpty {
                    MarkdownText(markdown: card.content)
                        .font(.body)
                        .lumenCard()
                } else if !card.summary.isEmpty {
                    Text(card.summary)
                        .font(.body)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lumenCard()
                }

                if !card.secondaryTitle.isEmpty || !card.secondaryContent.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(card.secondaryTitle.isEmpty ? "补充内容" : card.secondaryTitle)
                            .font(.headline)
                            .foregroundStyle(Color.lumenInk)
                        if !card.secondaryContent.isEmpty {
                            MarkdownText(markdown: card.secondaryContent)
                                .font(.subheadline)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard()
                }

                HStack(spacing: 14) {
                    infoStat("重要度", "\(card.importance)")
                    infoStat("回顾", "\(card.reviewIndex)")
                    infoStat("浏览", "\(card.viewCount)")
                    infoStat("自测", "\(card.quizCount)/\(max(card.quizTargetCount, 1))")
                }
                .lumenCard()

                if !card.sourceTitle.isEmpty || !card.chapter.isEmpty || !card.page.isEmpty || !card.sourceURL.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("来源").font(.headline)
                        Text([card.sourceTitle, card.chapter, card.page].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                        if !card.sourceURL.isEmpty, let url = URL(string: card.sourceURL) {
                            Link(card.sourceURL, destination: url).font(.caption2)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard()
                }

                if !card.attachmentNames.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("附件").font(.headline)
                        ForEach(card.attachmentNames, id: \.self) { name in
                            Label(name, systemImage: "paperclip")
                                .font(.caption)
                                .lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .lumenCard()
                }

                if !card.questions.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Label("\(card.questions.count) 道自测题", systemImage: "checkmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenMint)
                        ForEach(card.questions) { question in
                            VStack(alignment: .leading, spacing: 3) {
                                Text(question.prompt)
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                Text("答案：\(answerText(for: question))")
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard()
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 90)
        }
        .scrollIndicators(.hidden)
    }

    private func infoStat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func answerText(for question: MagicQuizQuestion) -> String {
        if question.answer.isEmpty {
            return question.answers.joined(separator: " / ")
        }
        return question.answer
    }
}
