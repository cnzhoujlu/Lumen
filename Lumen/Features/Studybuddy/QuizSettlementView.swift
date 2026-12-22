import SwiftUI
import SwiftData

struct QuizSettlementView: View {
    let record: StudyQuizRecord
    let state: StudyQuizSessionState?
    let addedMistakes: Bool
    let onRetryWrong: () -> Void
    let onReplay: () -> Void
    let onReturnHome: () -> Void

    @Environment(\.modelContext) private var context
    @Query private var mistakes: [Mistake]
    @State private var localAdded = false
    @State private var titleText: String
    @State private var showTitleEditor = false
    @State private var titleDraft = ""

    init(
        record: StudyQuizRecord,
        state: StudyQuizSessionState?,
        addedMistakes: Bool,
        onRetryWrong: @escaping () -> Void,
        onReplay: @escaping () -> Void,
        onReturnHome: @escaping () -> Void
    ) {
        self.record = record
        self.state = state
        self.addedMistakes = addedMistakes
        self.onRetryWrong = onRetryWrong
        self.onReplay = onReplay
        self.onReturnHome = onReturnHome
        _titleText = State(initialValue: record.resolvedTitle)
    }

    private var items: [StudyQuizItem] { state?.items ?? [] }
    private var correctCount: Int { items.isEmpty ? record.correct : items.filter { $0.result == "correct" }.count }
    private var wrongItems: [StudyQuizItem] { items.filter { $0.result == "wrong" } }
    private var unansweredItems: [StudyQuizItem] { items.filter { $0.result == "unanswered" } }
    private var retryItems: [StudyQuizItem] {
        items.filter { $0.result == "wrong" || $0.result == "unanswered" }
    }
    private var total: Int { items.isEmpty ? record.total : items.count }
    private var judgedCount: Int { correctCount + wrongItems.count }
    private var unansweredCount: Int { items.isEmpty ? max(record.total - record.correct - record.wrong, 0) : unansweredItems.count }
    private var elapsedMs: Int { record.elapsedMs > 0 ? record.elapsedMs : (state?.elapsedMs ?? 0) }
    private var alreadyAdded: Bool {
        addedMistakes || localAdded || mistakes.contains { $0.sourceSessionIDs.contains(record.id) }
    }

    private var accuracy: String {
        guard total > 0 else { return "—" }
        return "\(Int((Double(correctCount) / Double(total) * 100).rounded()))%"
    }

    private var judgedAccuracy: String {
        guard judgedCount > 0 else { return "—" }
        return "\(Int((Double(correctCount) / Double(judgedCount) * 100).rounded()))%"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                summaryGrid
                actionSection
                detailSection
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 120)
        }
        .scrollIndicators(.hidden)
        .onAppear {
            titleText = record.resolvedTitle
        }
        .sheet(isPresented: $showTitleEditor) {
            NavigationStack {
                Form {
                    Section {
                        TextField(record.isMistakeReview ? "复习名称（留空恢复默认）" : "自测名称（留空恢复默认）", text: $titleDraft)
                    } footer: {
                        Text("默认标题：\(record.defaultTitle.isEmpty ? record.defaultTitleFromState : record.defaultTitle)")
                    }
                }
                .navigationTitle(record.isMistakeReview ? "修改复习名" : "修改自测名")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showTitleEditor = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") { saveTitle() }
                    }
                }
            }
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(titleText)
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 6) {
                        Text(record.typeLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(record.isMistakeReview ? Color.lumenCoral : Color.lumenAccent)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(
                                Capsule().fill((record.isMistakeReview ? Color.lumenCoral : Color.lumenAccent).opacity(0.12))
                            )
                        if record.showsReplayTag {
                            Text("复现")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(Color.lumenViolet)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 3)
                                .background(Capsule().fill(Color.lumenViolet.opacity(0.12)))
                        }
                        Text(record.statusLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenMint)
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(Capsule().fill(Color.lumenMint.opacity(0.12)))
                    }
                }
                Spacer(minLength: 8)
                Button {
                    titleDraft = record.title
                    showTitleEditor = true
                } label: {
                    Label("改名", systemImage: "pencil")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                .accessibilityLabel(record.isMistakeReview ? "修改复习名" : "修改自测名")
            }
            Text("\(StudyQuizFormat.date(record.finishedAt)) · 用时 \(QuizSessionTime.format(elapsedMs))")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 16)
    }

    private var summaryGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) {
            summaryCard(title: "总题数", value: "\(total)", caption: "已判定 \(judgedCount)")
            summaryCard(title: "正确率", value: accuracy, caption: "正确 / 总题数")
            summaryCard(title: "已判定正确率", value: judgedAccuracy, caption: "正确 / 已判定")
            summaryCard(title: "未做", value: "\(unansweredCount)", caption: "跳过 / 超时 / 提前结束")
            summaryCard(title: "正确", value: "\(correctCount)", caption: "答对")
            summaryCard(title: "错误", value: "\(wrongItems.count)", caption: "答错")
        }
    }

    private func summaryCard(title: String, value: String, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.lumenInk)
            Text(caption)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 12)
    }

    private var actionSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("下一步")
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Button {
                onRetryWrong()
            } label: {
                Label(retryButtonTitle, systemImage: "arrow.counterclockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 46)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(retryItems.isEmpty)

            Button {
                onReplay()
            } label: {
                Label(record.isMistakeReview ? "复现本次错题复习" : "复现本次自测", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.bordered)
            .disabled((state?.questionSnapshots.isEmpty ?? true))

            if !record.isMistakeReview, record.statusRaw != "abandoned" {
                Button {
                    addWrongToMistakes()
                } label: {
                    Label(addMistakesTitle, systemImage: "tray.and.arrow.down")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(.bordered)
                .disabled(alreadyAdded || wrongItems.isEmpty || state == nil)
            }

            Button {
                onReturnHome()
            } label: {
                Label(record.isMistakeReview ? "返回错题本" : "返回自测首页", systemImage: "house")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.bordered)
        }
    }

    private var retryButtonTitle: String {
        if retryItems.isEmpty { return "没有可重练的题目" }
        if retryItems.contains(where: { $0.result == "unanswered" }) {
            return "重练错题与未做（\(retryItems.count) 题）"
        }
        return "\(record.isMistakeReview ? "重练本次错题" : "本轮错题重练")（\(retryItems.count) 题）"
    }

    private var addMistakesTitle: String {
        if wrongItems.isEmpty { return "没有可加入的错题" }
        if alreadyAdded { return "已加入错题本" }
        return "加入错题本（\(wrongItems.count) 题）"
    }

    @ViewBuilder
    private var detailSection: some View {
        if let state {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("逐题明细")
                        .font(.headline)
                    Spacer()
                    Text("\(state.items.count) 题")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                    settlementItem(index: index, item: item, snapshot: state.questionSnapshots[item.questionID], state: state)
                }
            }
        } else {
            Text("这条记录来自旧版本，没有逐题明细。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .lumenCard()
        }
    }

    private func settlementItem(index: Int, item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot?, state: StudyQuizSessionState) -> some View {
        DisclosureGroup {
            VStack(alignment: .leading, spacing: 8) {
                if let snapshot {
                    if !snapshot.analysis.isEmpty {
                        Text("解析")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.lumenInkSecondary)
                        Text(snapshot.analysis)
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text("正确答案：\(snapshot.correctAnswerText)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenMint)
                    if !snapshot.source.isEmpty || !snapshot.courseName.isEmpty {
                        Text([snapshot.courseName, snapshot.source].filter { $0.nonEmpty }.joined(separator: " · "))
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                } else {
                    Text("题目快照不可用")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                if !item.userAnswer.isEmpty {
                    Text("我的答案：\(item.userAnswer)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 8)
        } label: {
            HStack(alignment: .top, spacing: 8) {
                Text(String(format: "%02d", index + 1))
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.lumenInkTertiary)
                VStack(alignment: .leading, spacing: 3) {
                    Text(snapshot?.title.nonEmpty == true ? (snapshot?.title ?? "") : (snapshot?.stem ?? "题目已删除"))
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    if let snapshot {
                        Text(snapshot.stem)
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
                settlementBadge(item)
            }
        }
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private func settlementBadge(_ item: StudyQuizItem) -> some View {
        switch item.result {
        case "correct":
            Text("正确")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.lumenMint)
        case "wrong":
            Text("错误")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.lumenCoral)
        case "unanswered":
            Text("未做")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
        default:
            Text("未判定")
                .font(.caption2.weight(.bold))
                .foregroundStyle(Color.lumenAmber)
        }
    }

    private func addWrongToMistakes() {
        guard let state else { return }
        StudyMistakeRecorder.record(
            record: record,
            state: state,
            context: context,
            mode: .manualAdd
        )
        localAdded = true
        try? context.save()
    }

    private func saveTitle() {
        let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            record.title = record.defaultTitle.isEmpty ? record.defaultTitleFromState : record.defaultTitle
        } else {
            record.title = StudyQuizTitle.truncate(trimmed)
        }
        record.updatedAt = .now
        try? context.save()
        titleText = record.resolvedTitle
        showTitleEditor = false
    }
}
