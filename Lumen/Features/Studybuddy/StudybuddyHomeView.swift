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

    private var selfTestRecords: [StudyQuizRecord] {
        quizRecords
            .filter { $0.kindRaw == "self-test" }
            .sorted {
                if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
                return $0.finishedAt > $1.finishedAt
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                questionBankCard
                SectionHeader(title: "学习工具", subtitle: "手机上的学习资料与电脑端 Lumen Studybuddy 相连")
                LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                    NavigationLink(value: Route.magicCards) {
                        toolCard(
                            title: "闪卡",
                            subtitle: "知识点 · 浏览 · 搜索",
                            symbol: "rectangle.stack.fill",
                            accent: Color.lumenViolet,
                            badge: "\(magicCards.count) 张"
                        )
                    }
                    .buttonStyle(LumenPressStyle())

                    NavigationLink(value: Route.vocabHome) {
                        toolCard(
                            title: "LumenVocab",
                            subtitle: "单词书 · 生词本 · 题库",
                            symbol: "character.book.closed.fill",
                            accent: Color.lumenAmber,
                            badge: "\(vocabDecks.count) 本"
                        )
                    }
                    .buttonStyle(LumenPressStyle())

                    NavigationLink(value: Route.studySync) {
                        toolCard(
                            title: "课程同步",
                            subtitle: "局域网双向同步",
                            symbol: "qrcode.viewfinder",
                            accent: Color.lumenAccent,
                            badge: syncStore.pairing == nil ? "未配对" : "已配对"
                        )
                    }
                    .buttonStyle(LumenPressStyle())

                }
                recentCard
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 168)
            .frame(maxWidth: 1080, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
    }

    private var header: some View {
        HStack(alignment: .center, spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Studybuddy")
                    .lumenScreenTitle(prominent: horizontalSizeClass == .regular)
                Text("把题库、闪卡和单词放进同一个学习空间，也能和电脑端局域网互同步。")
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: LumenSpacing.sm)
            Image(systemName: "graduationcap.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(Color.lumenViolet)
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.lumenVioletSoft)
                )
                .accessibilityHidden(true)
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
                    statPill("\(selfTestRecords.count)", "自测")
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
            .shadow(color: Color.lumenAccent.opacity(0.10), radius: 14, y: 6)
        }
        .buttonStyle(LumenPressStyle())
        .accessibilityIdentifier("questionbank.entry")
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
                    .foregroundStyle(accent)
                    .frame(width: 42, height: 42)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(accent.opacity(0.14)))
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
            HStack(alignment: .firstTextBaseline) {
                Text("最近自测")
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Spacer(minLength: LumenSpacing.sm)
                NavigationLink(value: Route.quizHistory) {
                    Label("全部自测", systemImage: "arrow.right")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(LumenPressStyle())
                .accessibilityIdentifier("studybuddy.allSessions")
                .foregroundStyle(Color.lumenAccent)
            }
            if selfTestRecords.isEmpty {
                HStack(alignment: .top, spacing: LumenSpacing.sm) {
                    Image(systemName: "checkmark.circle")
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Color.lumenMint)
                        .accessibilityHidden(true)
                    Text("还没有自测记录。进入题库添加题目，做完一套题后会显示在这里。")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            } else {
                ForEach(Array(selfTestRecords.prefix(3).enumerated()), id: \.element.id) { offset, record in
                    NavigationLink(value: Route.quizRecord(record.id)) {
                        QuizRecordSummary(record: record)
                    }
                    .buttonStyle(LumenPressStyle())
                    if offset < min(selfTestRecords.count, 3) - 1 {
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
