import SwiftUI
import SwiftData

struct QuizRecordSummary: View {
    let record: StudyQuizRecord

    private var statusColor: Color {
        switch record.statusLabel {
        case "进行中": return Color.lumenAccent
        case "已完成": return Color.lumenMint
        case "超时", "中途退出": return Color.lumenCoral
        default: return Color.lumenInkTertiary
        }
    }

    private var typeColor: Color {
        if record.isMistakeReview { return Color.lumenCoral }
        if record.retryKindRaw == "wrong" { return Color.lumenAmber }
        return Color.lumenAccent
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(record.resolvedTitle)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text("\(record.correct)/\(record.total)")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(record.wrong == 0 ? Color.lumenMint : Color.lumenCoral)
            }
            HStack(spacing: 6) {
                Text(record.typeLabel)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(typeColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(typeColor.opacity(0.12)))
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
                    .foregroundStyle(statusColor)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(statusColor.opacity(0.12)))
            }
            HStack(spacing: 8) {
                Text(StudyQuizFormat.date(record.finishedAt))
                Text("·")
                Text("\(record.total) 题")
                if record.statusRaw == "in_progress" {
                    Text("· 可继续")
                } else if record.total > 0 {
                    Text("· \(Int((Double(record.correct) / Double(record.total) * 100).rounded()))%")
                }
                Spacer(minLength: 0)
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct QuizRecordCard: View {
    let record: StudyQuizRecord

    var body: some View {
        QuizRecordSummary(record: record)
            .lumenCard(padding: 14)
    }
}

struct QuizRecordList: View {
    let records: [StudyQuizRecord]
    let emptyTitle: String
    let emptyMessage: String

    init(
        records: [StudyQuizRecord],
        emptyTitle: String = "还没有自测记录",
        emptyMessage: String = "从题库开始一次自测后，全部记录会显示在这里。"
    ) {
        self.records = records
        self.emptyTitle = emptyTitle
        self.emptyMessage = emptyMessage
    }

    var body: some View {
        if records.isEmpty {
            LumenEmptyState(
                title: emptyTitle,
                message: emptyMessage,
                systemImage: "clock.arrow.circlepath"
            )
            .lumenCard()
        } else {
            LazyVStack(spacing: LumenSpacing.sm) {
                ForEach(records) { record in
                    NavigationLink(value: Route.quizRecord(record.id)) {
                        QuizRecordCard(record: record)
                    }
                    .buttonStyle(LumenPressStyle())
                }
            }
        }
    }
}

struct QuizHistoryView: View {
    @Query(sort: \StudyQuizRecord.updatedAt, order: .reverse) private var records: [StudyQuizRecord]

    private var selfTestRecords: [StudyQuizRecord] {
        records.filter { $0.kindRaw == "self-test" }
            .sorted {
                if $0.finishedAt != $1.finishedAt { return $0.finishedAt > $1.finishedAt }
                return $0.updatedAt > $1.updatedAt
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if !selfTestRecords.isEmpty {
                    Text("共 \(selfTestRecords.count) 条自测记录")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                QuizRecordList(records: selfTestRecords)
                if selfTestRecords.isEmpty {
                    NavigationLink(value: Route.questionBank) {
                        Label("去开始自测", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 42)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("全部自测")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }
}

struct QuizRecordDetailView: View {
    let recordID: String

    @Environment(\.modelContext) private var context
    @Query private var records: [StudyQuizRecord]
    @State private var titleDraft = ""
    @State private var showTitleEditor = false
    @State private var showSession = false

    private var record: StudyQuizRecord? {
        records.first { $0.id == recordID }
    }

    var body: some View {
        ScrollView {
            if let record {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    QuizRecordCard(record: record)

                    if record.statusRaw == "in_progress" {
                        Button {
                            showSession = true
                        } label: {
                            Label(record.isMistakeReview ? "继续这次复习" : "继续这次自测", systemImage: "play.fill")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(Color.lumenAccent)
                    }

                    Button {
                        titleDraft = record.title
                        showTitleEditor = true
                    } label: {
                        Label(record.isMistakeReview ? "修改复习名" : "修改自测名", systemImage: "pencil")
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.bordered)

                    sessionDetail(record)
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 120)
            } else {
                LumenEmptyState(
                    title: "记录不存在",
                    message: "它可能已经被删除。",
                    systemImage: "questionmark.folder"
                )
                .lumenCard()
                .padding(LumenSpacing.lg)
            }
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle((record?.isMistakeReview ?? false) ? "复习详情" : "自测详情")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .sheet(isPresented: $showTitleEditor) {
            NavigationStack {
                Form {
                    TextField("自测名称（留空恢复默认）", text: $titleDraft)
                }
                .navigationTitle((record?.isMistakeReview ?? false) ? "修改复习名" : "修改自测名")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button("取消") { showTitleEditor = false }
                    }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("保存") {
                            if let record {
                                let trimmed = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
                                record.title = trimmed.isEmpty
                                    ? record.defaultTitle
                                    : StudyQuizTitle.truncate(trimmed)
                                if record.title.isEmpty {
                                    record.title = record.defaultTitleFromState
                                }
                                record.updatedAt = .now
                                try? context.save()
                            }
                            showTitleEditor = false
                        }
                    }
                }
            }
        }
        .fullScreenCover(isPresented: $showSession) {
            if let record {
                QuizSessionView(recordID: record.id)
            }
        }
        .onAppear {
            if let record {
                titleDraft = record.title
            }
        }
    }

    @ViewBuilder
    private func sessionDetail(_ record: StudyQuizRecord) -> some View {
        if let state = record.sessionState {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                HStack {
                    Text("题目明细")
                        .font(.headline)
                    Spacer()
                    Text("已判定 \(state.items.filter { $0.result != nil }.count)/\(state.items.count)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                    if let snapshot = state.questionSnapshots[item.questionID] {
                        VStack(alignment: .leading, spacing: 6) {
                            HStack(spacing: 6) {
                                Text("\(index + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(Color.lumenInkSecondary)
                                Text(snapshot.stem.replacingOccurrences(of: "\n", with: " "))
                                    .font(.subheadline)
                                    .foregroundStyle(Color.lumenInk)
                                    .lineLimit(2)
                                Spacer(minLength: 0)
                                resultBadge(item)
                            }
                            if !item.userAnswer.isEmpty {
                                Text("我的答案：\(item.userAnswer)")
                                    .font(.caption)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                            Text("正确答案：\(snapshot.correctAnswerText)")
                                .font(.caption)
                                .foregroundStyle(Color.lumenMint)
                            if !snapshot.analysis.isEmpty {
                                Text(snapshot.analysis)
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkSecondary)
                                    .lineLimit(3)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard(padding: 12)
                    }
                }
            }
        } else {
            Text("这条记录来自旧版本，没有逐题明细。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .lumenCard()
        }
    }

    @ViewBuilder
    private func resultBadge(_ item: StudyQuizItem) -> some View {
        switch item.result {
        case "correct":
            Text("对").font(.caption2.weight(.bold)).foregroundStyle(Color.lumenMint)
        case "wrong":
            Text("错").font(.caption2.weight(.bold)).foregroundStyle(Color.lumenCoral)
        case "unanswered":
            Text("未做").font(.caption2.weight(.bold)).foregroundStyle(Color.lumenInkTertiary)
        default:
            Text("未判定").font(.caption2.weight(.bold)).foregroundStyle(Color.lumenAmber)
        }
    }
}
