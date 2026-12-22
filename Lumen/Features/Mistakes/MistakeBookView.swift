import SwiftUI
import SwiftData
import Foundation
import UIKit

// MARK: - Mistake book
//
// The list is a card feed rather than a plain table: each card carries the
// question type, the course, the stem, a peek at the answer and the review
// record. Cards are Buttons so UI tests can find them by identifier and VoiceOver
// announces one element per question.

struct MistakeBookContent: View {
    @Query(sort: \Mistake.createdAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]

    @State private var query = ""
    @State private var courseFilter: String?
    @State private var showReviewSetup = false
    @State private var showAddFromBank = false
    @State private var showAIImport = false

    private var courses: [String] {
        Array(Set(mistakes.map(\.effectiveCourseName).filter { !$0.isEmpty })).sorted()
    }

    private var filtered: [Mistake] {
        mistakes.filter { mistake in
            let matchesCourse = courseFilter == nil || mistake.effectiveCourseName == courseFilter
            guard matchesCourse else { return false }
            guard !query.isEmpty else { return true }
            return mistake.stem.localizedCaseInsensitiveContains(query)
                || mistake.effectiveCourseName.localizedCaseInsensitiveContains(query)
                || mistake.answer.localizedCaseInsensitiveContains(query)
        }
    }

    private var totalReviews: Int { mistakes.reduce(0) { $0 + $1.reviewCount } }
    private var totalCorrect: Int { mistakes.reduce(0) { $0 + $1.correctCount } }
    private var pendingCount: Int { mistakes.filter { $0.masteredAt == nil }.count }
    private var masteredCount: Int { mistakes.filter { $0.masteredAt != nil }.count }
    private var totalWrong: Int {
        mistakes.reduce(0) { $0 + max($1.wrongCount, $1.reviewCount - $1.correctCount) }
    }
    private var recentReviews: [StudyQuizRecord] {
        records.filter { $0.kindRaw == "mistake-review" }
            .sorted { $0.finishedAt > $1.finishedAt }
    }

    private var accuracy: Int {
        totalReviews == 0 ? 0 : Int((Double(totalCorrect) / Double(totalReviews) * 100).rounded())
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            summaryCard
            actionRow
            recentReviewSection

            if mistakes.isEmpty {
                LumenEmptyState(
                    title: "还没有错题",
                    message: "拍照或从相册导入题目，识别后可在这里复习与组卷。",
                    systemImage: "exclamationmark.bubble",
                    actionTitle: "录入错题",
                    action: nil
                )
                .lumenCard()
            } else {
                mistakeSearchField
                filterRow

                if filtered.isEmpty {
                    LumenEmptyState(
                        title: "没有匹配的错题",
                        message: "换一个关键词，或清除课程筛选。",
                        systemImage: "magnifyingglass"
                    )
                    .lumenCard()
                } else {
                    LazyVStack(spacing: LumenSpacing.md) {
                        ForEach(filtered) { mistake in
                            NavigationLink(value: Route.mistakeDetail(mistake.id)) {
                                MistakeCard(mistake: mistake)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mistake.card")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showReviewSetup) {
            MistakeReviewSetupView()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showAddFromBank) {
            MistakeAddFromBankView()
        }
        .sheet(isPresented: $showAIImport) {
            StudyAIImportView(target: .mistakes)
                .presentationDetents([.large])
        }
    }

    private var mistakeSearchField: some View {
        HStack(spacing: 10) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索题干、课程或答案", text: $query)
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
        .padding(.horizontal, 12)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private var summaryCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(mistakes.count)")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenInk)
                    Text("道错题")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text(totalReviews == 0 ? "—" : "\(accuracy)%")
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenAccent)
                    Text("复习正确率")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8), GridItem(.flexible(), spacing: 8)], spacing: 8) {
                mistakeStat(title: "待复习", value: "\(pendingCount)", tint: Color.lumenCoral)
                mistakeStat(title: "已掌握", value: "\(masteredCount)", tint: Color.lumenMint)
                mistakeStat(title: "累计错误", value: "\(totalWrong)", tint: Color.lumenAmber)
                mistakeStat(title: "复习次数", value: "\(totalReviews)", tint: Color.lumenAccent)
            }
        }
        .lumenCard()
    }

    private func mistakeStat(title: String, value: String, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.subheadline.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var actionRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: LumenSpacing.sm) {
                Button {
                    showReviewSetup = true
                } label: {
                    Label("开始复习", systemImage: "play.fill")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(mistakes.isEmpty)
                Button {
                    showAddFromBank = true
                } label: {
                    Label("从题库添加", systemImage: "plus.square.on.square")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                Button {
                    showAIImport = true
                } label: {
                    Label("AI 导入错题", systemImage: "sparkles")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
            }
        }
        .scrollIndicators(.hidden)
    }

    private var recentReviewSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: "最近复习", subtitle: "错题本复习会话")
            if recentReviews.isEmpty {
                Text("还没有错题本复习记录。点“开始复习”或“练这题”后会显示在这里。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lumenCard(padding: 12)
            } else {
                ForEach(Array(recentReviews.prefix(3))) { record in
                    NavigationLink(value: Route.quizRecord(record.id)) {
                        QuizRecordCard(record: record)
                    }
                    .buttonStyle(LumenPressStyle())
                }
            }
        }
    }

    private var filterRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: LumenSpacing.sm) {
                FilterChip(title: "全部", isSelected: courseFilter == nil) {
                    courseFilter = nil
                }
                ForEach(courses, id: \.self) { course in
                    FilterChip(title: course, isSelected: courseFilter == course) {
                        courseFilter = course
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

struct MistakeBookView: View {
    var body: some View {
        ScrollView {
            MistakeBookContent()
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.top, LumenSpacing.sm)
                .padding(.bottom, 168)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("错题本")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.mistakeEditor) {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("录入错题")
            }
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink(value: Route.mistakePaper) {
                    Image(systemName: "doc.badge.arrow.up")
                }
                .accessibilityLabel("组卷")
            }
        }
    }
}

// MARK: - Card

private struct MistakeCard: View {
    let mistake: Mistake

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: LumenSpacing.sm) {
                Label(mistake.questionType.label, systemImage: mistake.questionType.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenAccentDeep("coral"))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.lumenCoralSoft))
                if !mistake.effectiveCourseName.isEmpty {
                    Text(mistake.effectiveCourseName)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Text(mistake.masteredAt == nil ? "待复习" : "已掌握")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(mistake.masteredAt == nil ? Color.lumenCoral : Color.lumenMint)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule().fill((mistake.masteredAt == nil ? Color.lumenCoral : Color.lumenMint).opacity(0.12))
                    )
                Spacer()
                if !mistake.imageFileNames.isEmpty {
                    Image(systemName: "photo")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                Text(LumenText.shortDate(mistake.createdAt))
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }

            Text(mistake.stem)
                .font(.body.weight(.medium))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(3)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)

            if !mistake.options.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    ForEach(Array(mistake.options.prefix(2).enumerated()), id: \.offset) { _, option in
                        Text(option)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                    }
                }
            }

            HStack(spacing: LumenSpacing.md) {
                if !mistake.answer.isEmpty {
                    Text("答案 \(mistake.answer)")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenMint)
                }
                Text("复习 \(mistake.reviewCount) 次 · 错 \(max(mistake.wrongCount, mistake.reviewCount - mistake.correctCount)) 次")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Detail

struct MistakeDetailView: View {
    let mistakeID: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query private var mistakes: [Mistake]

    @State private var showDeleteConfirm = false
    @State private var showPractice = false
    @State private var practiceRecordID: String?

    private var mistake: Mistake? {
        mistakes.first { $0.id == mistakeID }
    }

    var body: some View {
        ScrollView {
            if let mistake {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    header(mistake)

                    if !mistake.imageFileNames.isEmpty {
                        imagePlaceholder(mistake)
                    }

                    sectionCard(title: "题目") {
                        Text(mistake.stem)
                            .font(.body)
                            .foregroundStyle(Color.lumenInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !mistake.options.isEmpty {
                        sectionCard(title: "选项") {
                            VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                                ForEach(Array(mistake.options.enumerated()), id: \.offset) { _, option in
                                    optionRow(option, answer: mistake.answer)
                                }
                            }
                        }
                    }

                    sectionCard(title: "正确答案") {
                        Text(mistake.answer.isEmpty ? "尚未填写" : mistake.answer)
                            .font(.title3.weight(.semibold))
                            .foregroundStyle(mistake.answer.isEmpty ? Color.lumenInkTertiary : Color.lumenMint)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    if !mistake.explanation.isEmpty {
                        sectionCard(title: "解析 / 易错点") {
                            Text(mistake.explanation)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !mistake.userAnswer.isEmpty {
                        sectionCard(title: "我的错答") {
                            Text(mistake.userAnswer)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenCoral)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    if !mistake.errorTags.isEmpty {
                        sectionCard(title: "错因标签") {
                            ScrollView(.horizontal) {
                                HStack(spacing: 6) {
                                    ForEach(mistake.errorTags, id: \.self) { tag in
                                        Text(tag)
                                            .font(.caption2.weight(.semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 4)
                                            .background(Capsule().fill(Color.lumenCoralSoft))
                                            .foregroundStyle(Color.lumenCoral)
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }

                    if !mistake.errorAnalysis.isEmpty {
                        sectionCard(title: "错因分析") {
                            Text(mistake.errorAnalysis)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInk)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }

                    reviewCard(mistake)

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除这道错题", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.lumenCoral)
                }
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.bottom, 120)
            } else {
                LumenEmptyState(
                    title: "错题不存在",
                    message: "它可能已经被删除。",
                    systemImage: "questionmark.folder"
                )
                .lumenCard()
                .padding(LumenSpacing.lg)
            }
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("错题详情")
        .navigationBarTitleDisplayMode(.inline)
        // Immersive detail: the floating tab bar would otherwise sit on top of
        // the answer/explanation cards.
        .toolbar(.hidden, for: .tabBar)
        .accessibilityIdentifier("mistake.detail")
        .confirmationDialog("删除这道错题？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let mistake {
                    context.delete(mistake)
                    try? context.save()
                }
                toast.show("错题已删除")
                dismiss()
            }
            Button("取消", role: .cancel) {}
        }
        .fullScreenCover(isPresented: $showPractice) {
            if let practiceRecordID {
                QuizSessionView(recordID: practiceRecordID, onReturnHome: {
                    showPractice = false
                })
            }
        }
    }

    // MARK: Sections

    private func header(_ mistake: Mistake) -> some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: mistake.questionType.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.lumenAccentDeep("coral"))
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.lumenCoralSoft)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(mistake.questionType.label)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                HStack(spacing: LumenSpacing.sm) {
                    if !mistake.effectiveCourseName.isEmpty {
                        Text(mistake.effectiveCourseName)
                    }
                    Text(LumenText.relativeTime(since: mistake.createdAt))
                }
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer()
            Text(mistake.masteredAt == nil ? "待复习" : "已掌握")
                .font(.caption2.weight(.semibold))
                .foregroundStyle(mistake.masteredAt == nil ? Color.lumenCoral : Color.lumenMint)
        }
        .lumenCard()
    }

    private func imagePlaceholder(_ mistake: Mistake) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: LumenSpacing.md) {
                ForEach(mistake.imageFileNames.prefix(3), id: \.self) { name in
                    Group {
                        if let image = UIImage(contentsOfFile: LumenFiles.mistakeImageURL(name).path) {
                            Image(uiImage: image)
                                .resizable()
                                .scaledToFill()
                        } else {
                            VStack(spacing: 6) {
                                Image(systemName: "photo")
                                    .font(.system(size: 20, weight: .regular))
                                    .foregroundStyle(Color.lumenInkTertiary)
                                Text("题图占位")
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkTertiary)
                            }
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(Color.lumenSurfaceAlt)
                        }
                    }
                    .frame(maxWidth: .infinity, minHeight: 110, maxHeight: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                    )
                    .accessibilityLabel("题图：\(name)")
                }
            }
        }
        .lumenCard()
    }

    private func optionRow(_ option: String, answer: String) -> some View {
        let letter = option.first.map(String.init) ?? ""
        let isAnswer = answer.uppercased().contains(letter.uppercased()) && !letter.isEmpty
        return HStack(alignment: .top, spacing: LumenSpacing.sm) {
            Text(letter)
                .font(.caption.weight(.bold))
                .foregroundStyle(isAnswer ? Color.white : Color.lumenInkSecondary)
                .frame(width: 22, height: 22)
                .background(Circle().fill(isAnswer ? Color.lumenMint : Color.lumenSurfaceAlt))
            Text(option)
                .font(.subheadline)
                .foregroundStyle(isAnswer ? Color.lumenMint : Color.lumenInk)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
    }

    private func reviewCard(_ mistake: Mistake) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            SectionHeader(
                title: "复习记录",
                subtitle: "已复习 \(mistake.reviewCount) 次 · 正确 \(mistake.correctCount) 次"
            )
            Button {
                startPractice(mistake)
            } label: {
                Label("练这题", systemImage: "play.circle.fill")
                    .frame(maxWidth: .infinity, minHeight: 44)
            }
            .buttonStyle(.bordered)
            .tint(Color.lumenAccent)
            HStack(spacing: LumenSpacing.md) {
                Button {
                    record(mistake, correct: true)
                } label: {
                    Label("记住了", systemImage: "checkmark.circle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenMint)

                Button {
                    record(mistake, correct: false)
                } label: {
                    Label("没记住", systemImage: "arrow.counterclockwise.circle")
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenCoral)
            }
        }
        .lumenCard()
    }

    private func sectionCard<Content: View>(
        title: String,
        @ViewBuilder content: () -> Content
    ) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
            content()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    // MARK: Actions

    private func record(_ mistake: Mistake, correct: Bool) {
        mistake.reviewCount += 1
        if correct {
            mistake.correctCount += 1
            mistake.correctStreak += 1
            mistake.lastCorrectAt = .now
            if mistake.correctStreak >= 2 { mistake.masteredAt = .now }
        } else {
            mistake.wrongCount += 1
            mistake.correctStreak = 0
            mistake.lastWrongAt = .now
            mistake.masteredAt = nil
        }
        mistake.lastReviewedAt = .now
        try? context.save()
        toast.show(correct ? "已记录：掌握" : "已记录：需再练")
    }

    private func startPractice(_ mistake: Mistake) {
        let snapshot = StudyQuizQuestionSnapshot(mistake: mistake)
        let snapshots = [snapshot.id: snapshot]
        var config = StudyQuizConfig()
        config.questionCount = 1
        config.gradingMode = "immediate"
        config.autoAddMistakes = false
        config.shuffleOptions = false
        let record = StudyQuizSessionFactory.createRecord(
            context: context,
            kind: "mistake-review",
            config: config,
            questionIDs: [snapshot.id],
            snapshots: snapshots,
            defaultTitle: StudyQuizTitle.mistakeReviewTitle
        )
        practiceRecordID = record.id
        showPractice = true
    }
}
