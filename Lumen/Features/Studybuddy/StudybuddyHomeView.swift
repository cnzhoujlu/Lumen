import SwiftUI
import SwiftData

struct StudybuddyHomeView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var magicCards: [MagicCard]
    @Query private var vocabDecks: [VocabDeck]
    @Query private var questions: [StudyQuestion]
    @Query private var mistakes: [Mistake]
    @Query private var quizRecords: [StudyQuizRecord]
    @StateObject private var syncStore = StudySyncStore.shared

    private var columns: [GridItem] {
        horizontalSizeClass == .regular
            ? [GridItem(.flexible(), spacing: LumenSpacing.md), GridItem(.flexible(), spacing: LumenSpacing.md)]
            : [GridItem(.flexible(), spacing: LumenSpacing.md), GridItem(.flexible(), spacing: LumenSpacing.md)]
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                hero
                questionBankCard
                SectionHeader(title: "学习工具", subtitle: "手机上的学习资料与电脑端 Lumen Studybuddy 相连")
                LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                    NavigationLink(value: Route.magicCards) {
                        toolCard(
                            title: "MagicCards",
                            subtitle: "闪卡 · 知识点 · 自测",
                            symbol: "rectangle.stack.fill",
                            accent: Color.lumenViolet,
                            badge: "\(magicCards.count) 张"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.vocabHome) {
                        toolCard(
                            title: "LumenVocab",
                            subtitle: "单词书 · 生词本 · 题库",
                            symbol: "character.book.closed.fill",
                            accent: Color.lumenAmber,
                            badge: "\(vocabDecks.count) 本"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.studySync) {
                        toolCard(
                            title: "课程同步",
                            subtitle: "局域网双向同步",
                            symbol: "qrcode.viewfinder",
                            accent: Color.lumenAccent,
                            badge: syncStore.pairing == nil ? "未配对" : "已配对"
                        )
                    }
                    .buttonStyle(.plain)

                    NavigationLink(value: Route.mistakeBook) {
                        toolCard(
                            title: "错题本",
                            subtitle: "错题整理 · 复习与回顾",
                            symbol: "exclamationmark.bubble",
                            accent: Color.lumenCoral,
                            badge: "\(mistakes.count) 道"
                        )
                    }
                    .buttonStyle(.plain)
                }
                recentCard
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 100)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("Studybuddy")
        .navigationBarTitleDisplayMode(.large)
    }

    private var hero: some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 27, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 64, height: 64)
                .background(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.lumenViolet, Color.lumenAccent],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                )
            VStack(alignment: .leading, spacing: 4) {
                Text("Lumen Studybuddy")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Text("把题库、闪卡和单词放进同一个学习空间，也能和电脑端局域网互同步。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
    }

    private var questionBankCard: some View {
        NavigationLink(value: Route.questionBank) {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                HStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "checklist")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(LinearGradient(colors: [Color.lumenAccent, Color.lumenViolet], startPoint: .topLeading, endPoint: .bottomTrailing))
                        )
                    VStack(alignment: .leading, spacing: 2) {
                        Text("题库")
                            .font(.title3.weight(.bold))
                            .foregroundStyle(Color.lumenInk)
                        Text("自测 · 错题本 · 自测记录")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                HStack(spacing: LumenSpacing.md) {
                    statPill("\(questions.count)", "题库")
                    statPill("\(mistakes.count)", "错题")
                    statPill("\(quizRecords.count)", "自测")
                    Spacer(minLength: 0)
                }
            }
            .padding(LumenSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .fill(
                        LinearGradient(
                            colors: [Color.lumenAccent.opacity(0.12), Color.lumenViolet.opacity(0.06)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .strokeBorder(Color.lumenAccent.opacity(0.18), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
    }

    private func statPill(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value)
                .font(.headline.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.lumenInk)
            Text(label)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.lumenSurface.opacity(0.8)))
    }

    private func toolCard(
        title: String,
        subtitle: String,
        symbol: String,
        accent: Color,
        badge: String
    ) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent))
                Spacer(minLength: 0)
                Text(badge)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(accent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(accent.opacity(0.12)))
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private var recentCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "最近自测")
            if quizRecords.isEmpty {
                Text("还没有自测记录。进入题库添加题目，做完一套题后会显示在这里。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                ForEach(Array(quizRecords.sorted { $0.finishedAt > $1.finishedAt }.prefix(3).enumerated()), id: \.element.id) { offset, record in
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(record.kindRaw == "mistake-review" ? "错题复习" : "自测")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            Text(StudyQuizFormat.date(record.finishedAt))
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        Spacer(minLength: 0)
                        Text("\(record.correct)/\(record.total)")
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(record.wrong == 0 ? Color.lumenMint : Color.lumenCoral)
                    }
                    if offset < min(quizRecords.count, 3) - 1 {
                        LumenHairline()
                    }
                }
            }
        }
        .lumenCard()
    }
}

enum StudyQuizFormat {
    static func date(_ value: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "M月d日 HH:mm"
        return formatter.string(from: value)
    }
}
