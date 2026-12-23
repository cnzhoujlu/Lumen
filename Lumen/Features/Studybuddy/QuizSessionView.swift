import SwiftUI
import SwiftData
import Combine
import Foundation
import UIKit

struct QuizSessionView: View {
    var onReturnHome: (() -> Void)?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(\.scenePhase) private var scenePhase

    @State private var activeRecordID: String
    @State private var record: StudyQuizRecord?
    @State private var state: StudyQuizSessionState?
    @State private var loaded = false
    @State private var finished = false

    @State private var showAnswerCard = false
    @State private var showEndConfirm = false
    @State private var showAbandonConfirm = false

    @State private var selectedOptions: Set<Int> = []
    @State private var textAnswer = ""
    @State private var blankAnswers: [String] = []
    @State private var judgeAnswer: Bool? = nil
    @State private var revealed = false
    @State private var questionStartedAt = Date()
    @State private var addedMistakes = false
    @State private var lastTickDate = Date()

    @State private var timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    init(recordID: String, onReturnHome: (() -> Void)? = nil) {
        self.onReturnHome = onReturnHome
        _activeRecordID = State(initialValue: recordID)
    }

    private var currentIndex: Int {
        min(max(state?.currentIndex ?? 0, 0), max((state?.items.count ?? 1) - 1, 0))
    }

    private var currentItem: StudyQuizItem? {
        guard let state, state.items.indices.contains(currentIndex) else { return nil }
        return state.items[currentIndex]
    }

    private var currentSnapshot: StudyQuizQuestionSnapshot? {
        guard let item = currentItem else { return nil }
        return state?.questionSnapshots[item.questionID]
    }

    private var canEdit: Bool {
        currentItem?.result == nil
    }

    private var hasDraftAnswer: Bool {
        guard let snapshot = currentSnapshot else { return false }
        switch snapshot.type {
        case .single, .multiple:
            return !selectedOptions.isEmpty
        case .judge:
            return judgeAnswer != nil
        case .blank:
            return blankAnswers.contains { $0.nonEmpty }
        case .proof, .solution, .drawing, .other:
            return true
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                if loaded {
                    if finished {
                        if let record {
                            QuizSettlementView(
                                record: record,
                                state: state,
                                addedMistakes: addedMistakes,
                                onRetryWrong: retryWrong,
                                onReplay: replaySession,
                                onReturnHome: returnHome
                            )
                        } else {
                            missingView
                        }
                    } else if let record, let state {
                        sessionContent(record: record, state: state)
                    } else {
                        missingView
                    }
                } else {
                    ProgressView("正在载入自测…")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .background(LumenBackground())
            .navigationTitle(record?.resolvedTitle ?? "自测")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(finished ? "返回" : "关闭") { closeSession() }
                }
                ToolbarItem(placement: .primaryAction) {
                    if !finished, state != nil {
                        Menu {
                            Button {
                                showAnswerCard = true
                            } label: {
                                Label("答题卡", systemImage: "square.grid.3x3")
                            }
                            Button {
                                togglePause()
                            } label: {
                                Label(state?.paused == true ? "继续计时" : "暂停", systemImage: state?.paused == true ? "play.fill" : "pause.fill")
                            }
                            Divider()
                            Button(role: .destructive) {
                                showEndConfirm = true
                            } label: {
                                Label("结束自测", systemImage: "flag.checkered")
                            }
                            Button(role: .destructive) {
                                showAbandonConfirm = true
                            } label: {
                                Label("放弃本次自测", systemImage: "xmark.circle")
                            }
                        } label: {
                            Image(systemName: "ellipsis.circle")
                        }
                    }
                }
            }
            .onAppear {
                if !loaded { loadSession() }
            }
            .onReceive(timer) { _ in
                tick()
            }
            .onDisappear {
                if !finished {
                    commitDraft()
                    saveProgress()
                }
            }
            .onChange(of: scenePhase) { _, newPhase in
                if newPhase != .active, !finished {
                    commitDraft()
                    saveProgress()
                }
            }
            .sheet(isPresented: $showAnswerCard) {
                if let state {
                    QuizAnswerCardView(
                        state: state,
                        currentIndex: currentIndex,
                        onSelect: { index in
                            showAnswerCard = false
                            goTo(index)
                        }
                    )
                }
            }
            .alert("结束自测？", isPresented: $showEndConfirm) {
                Button("结束", role: .destructive) { finish(reason: "ended") }
                Button("继续答题", role: .cancel) {}
            } message: {
                Text(unfinishedCountMessage)
            }
            .confirmationDialog("放弃本次自测？", isPresented: $showAbandonConfirm, titleVisibility: .visible) {
                Button("放弃本次自测", role: .destructive) { finish(reason: "abandoned") }
                Button("继续答题", role: .cancel) {}
            } message: {
                Text("本次记录会保留为“已放弃”，仍可在全部自测中查看。")
            }
        }
    }

    private var missingView: some View {
        LumenEmptyState(
            title: "无法打开这次自测",
            message: "记录可能已经被删除，或题目数据不完整。",
            systemImage: "exclamationmark.triangle"
        )
        .lumenCard()
        .padding(LumenSpacing.lg)
    }

    private var unfinishedCountMessage: String {
        guard let state else { return "确定结束本次自测吗？" }
        let count = state.items.filter { item in
            if let result = item.result { return result == "unanswered" }
            return !item.userAnswer.nonEmpty && !item.skipped
        }.count
        if count == 0 { return "所有题目都已作答，结束后将生成结算结果。" }
        return "还有 \(count) 道题未作答。结束后这些题会显示为未做，并计入错题复习范围。"
    }

    // MARK: - Session content

    private func sessionContent(record: StudyQuizRecord, state: StudyQuizSessionState) -> some View {
        ZStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.md) {
                    sessionHeader(record: record, state: state)
                    if let item = currentItem, let snapshot = currentSnapshot {
                        questionCard(item: item, snapshot: snapshot, state: state)
                        answerControls(item: item, snapshot: snapshot, state: state)
                    } else {
                        LumenEmptyState(
                            title: "题目缺失",
                            message: "这道题没有可用的快照。可以跳过或结束本次自测。",
                            systemImage: "questionmark.square.dashed"
                        )
                        .lumenCard()
                    }
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 90)
            }
            .scrollDismissesKeyboard(.interactively)
            .allowsHitTesting(!state.paused)

            if state.paused {
                VStack(spacing: LumenSpacing.md) {
                    Image(systemName: "pause.circle.fill")
                        .font(.system(size: 54, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                    Text("已暂停")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                    Text("计时已冻结，题目和答题卡保持原样。")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Button {
                        togglePause()
                    } label: {
                        Label("继续答题", systemImage: "play.fill")
                            .font(.headline)
                            .padding(.horizontal, 24)
                            .frame(minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                }
                .padding(LumenSpacing.xl)
                .frame(maxWidth: 360)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .padding(LumenSpacing.lg)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(.regularMaterial)
            }
        }
    }

    private func sessionHeader(record: StudyQuizRecord, state: StudyQuizSessionState) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(record.resolvedTitle)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(record.typeLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(record.isMistakeReview ? Color.lumenCoral : Color.lumenAccent)
                        Text(record.statusLabel)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(Color.lumenAccent)
                    }
                }
                Spacer(minLength: 8)
                Label(QuizSessionTime.display(state: state), systemImage: state.config.timeLimitMinutes != nil ? "timer" : "clock")
                    .font(.subheadline.weight(.semibold).monospacedDigit())
                    .foregroundStyle(Color.lumenAccent)
            }
            ProgressView(value: Double(currentIndex + 1), total: Double(max(state.items.count, 1)))
                .tint(Color.lumenAccent)
            HStack {
                Text("第 \(currentIndex + 1) / \(state.items.count) 题")
                Spacer()
                Text(state.config.gradingMode == "immediate" ? "立即判断" : "结束后统一判断")
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenInkSecondary)
        }
        .lumenCard(padding: 14)
    }

    private func questionCard(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot, state: StudyQuizSessionState) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: 8) {
                Label(snapshot.type.label, systemImage: snapshot.type.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                if !snapshot.source.isEmpty {
                    Text(snapshot.source)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if !snapshot.courseName.isEmpty {
                    Text(snapshot.courseName)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(1)
                }
            }
            StudyMarkdownText(markdown: snapshot.stem)
                .textSelection(.enabled)
            if let imageFileNames = snapshot.imageFileNames, !imageFileNames.isEmpty {
                ScrollView(.horizontal) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(imageFileNames, id: \.self) { name in
                            if let image = UIImage(contentsOfFile: LumenFiles.studyImageURL(name).path) {
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFit()
                                    .frame(maxWidth: 280, maxHeight: 200)
                                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
            answerInput(item: item, snapshot: snapshot, state: state)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    @ViewBuilder
    private func answerInput(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot, state: StudyQuizSessionState) -> some View {
        switch snapshot.type {
        case .single, .multiple:
            let order = displayOptionOrder(item: item, snapshot: snapshot)
            VStack(spacing: 8) {
                ForEach(Array(order.enumerated()), id: \.offset) { displayIndex, originalIndex in
                    if snapshot.options.indices.contains(originalIndex) {
                        optionButton(
                            text: snapshot.options[originalIndex],
                            letter: StudyQuizEvaluator.optionLetter(displayIndex),
                            selected: selectedOptions.contains(originalIndex),
                            multiple: snapshot.type == .multiple
                        ) {
                            toggleOption(originalIndex, multiple: snapshot.type == .multiple)
                        }
                        .disabled(!canEdit || state.paused)
                    }
                }
            }
        case .judge:
            HStack(spacing: 10) {
                judgeButton(title: "正确", value: true, selected: judgeAnswer == true)
                judgeButton(title: "错误", value: false, selected: judgeAnswer == false)
            }
            .disabled(!canEdit || state.paused)
        case .blank:
            let groups = snapshot.effectiveBlankGroups
            let count = max(groups.count, 1)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(0..<count, id: \.self) { index in
                    VStack(alignment: .leading, spacing: 4) {
                        if count > 1 {
                            Text("第 \(index + 1) 空")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        TextField(count > 1 ? "填写第 \(index + 1) 空" : "填写答案", text: Binding(
                            get: { index < blankAnswers.count ? blankAnswers[index] : "" },
                            set: { value in
                                if blankAnswers.count <= index {
                                    blankAnswers.append(contentsOf: Array(repeating: "", count: index + 1 - blankAnswers.count))
                                }
                                if blankAnswers.indices.contains(index) {
                                    blankAnswers[index] = value
                                }
                            }
                        ))
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .padding(.horizontal, 12)
                        .frame(minHeight: 46)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color.lumenSurfaceAlt)
                        )
                    }
                }
            }
            .disabled(!canEdit || state.paused)
            .onChange(of: blankAnswers) { _, _ in
                if canEdit, !state.paused {
                    commitDraft()
                    clearMarkedUnknownForCurrent()
                }
            }
        case .proof, .solution, .drawing, .other:
            TextEditor(text: $textAnswer)
                .font(.body)
                .padding(8)
                .frame(minHeight: 130)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.lumenSurfaceAlt)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                )
                .disabled(!canEdit || state.paused)
                .onChange(of: textAnswer) { _, _ in
                    if canEdit, !state.paused {
                        commitDraft()
                        clearMarkedUnknownForCurrent()
                    }
                }
        }
    }

    private func displayOptionOrder(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> [Int] {
        if item.optionOrder.isEmpty {
            return Array(snapshot.options.indices)
        }
        return item.optionOrder.filter { snapshot.options.indices.contains($0) }
    }

    private func optionButton(text: String, letter: String, selected: Bool, multiple: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 10) {
                Text(letter)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(selected ? Color.white : Color.lumenAccent)
                    .frame(width: 28, height: 28)
                    .background(
                        Circle().fill(selected ? Color.lumenAccent : Color.lumenAccentSoft)
                    )
                StudyMarkdownText(markdown: text)
                if selected {
                    Image(systemName: multiple ? "checkmark.square.fill" : "checkmark.circle.fill")
                        .foregroundStyle(Color.lumenAccent)
                }
            }
            .padding(12)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(selected ? Color.lumenAccentSoft : Color.lumenSurfaceAlt)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(selected ? Color.lumenAccent : Color.lumenHairline, lineWidth: selected ? 1 : 0.5)
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(LumenPressStyle())
    }

    private func judgeButton(title: String, value: Bool, selected: Bool) -> some View {
        Button {
            guard state?.paused != true else { return }
            judgeAnswer = value
            commitDraft()
            clearMarkedUnknownForCurrent()
            saveProgress()
        } label: {
            Text(title)
                .font(.headline)
                .foregroundStyle(selected ? Color.white : Color.lumenInk)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(selected ? Color.lumenAccent : Color.lumenSurfaceAlt)
                )
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: selected ? 0 : 0.5)
                )
        }
        .buttonStyle(LumenPressStyle())
    }

    @ViewBuilder
    private func answerControls(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot, state: StudyQuizSessionState) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            if let result = item.result,
               state.config.gradingMode == "immediate" || snapshot.type.isSelfAssessed {
                resultBanner(item: item, snapshot: snapshot, result: result)
            }
            if snapshot.type.isSelfAssessed, revealed, item.result == nil {
                referenceBanner(snapshot)
            }

            if item.result == nil {
                if snapshot.type.isSelfAssessed {
                    if !revealed {
                        Button {
                            revealed = true
                            commitDraft()
                            saveProgress()
                        } label: {
                            Label("查看参考答案", systemImage: "eye")
                                .font(.headline)
                                .frame(maxWidth: .infinity, minHeight: 48)
                        }
                        .buttonStyle(.bordered)
                    } else {
                        HStack(spacing: 10) {
                            Button {
                                selfAssess(correct: true)
                            } label: {
                                Label("我答对了", systemImage: "checkmark.circle.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.lumenMint)
                            Button {
                                selfAssess(correct: false)
                            } label: {
                                Label("没答对", systemImage: "xmark.circle.fill")
                                    .font(.headline)
                                    .frame(maxWidth: .infinity, minHeight: 48)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(Color.lumenCoral)
                        }
                    }
                } else {
                    Button {
                        submitObjective(item: item, snapshot: snapshot, state: state)
                    } label: {
                        Label(
                            state.config.gradingMode == "immediate" ? "提交答案" : "保存并下一题",
                            systemImage: state.config.gradingMode == "immediate" ? "checkmark.circle" : "arrow.right.circle"
                        )
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                    .disabled(!hasDraftAnswer)
                }
            } else if item.result != nil {
                Button {
                    advance()
                } label: {
                    Label(currentIndex == state.items.count - 1 ? "完成自测" : "下一题", systemImage: "arrow.right")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
            }

            HStack(spacing: LumenSpacing.sm) {
                if currentIndex > 0 {
                    Button {
                        goTo(currentIndex - 1)
                    } label: {
                        Label("上一题", systemImage: "chevron.left")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                if item.result == nil {
                    Button {
                        markUnknown()
                    } label: {
                        Label("不会", systemImage: "questionmark.circle")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    Button {
                        skipCurrent()
                    } label: {
                        Label("跳过", systemImage: "forward.end")
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
                Spacer(minLength: 0)
            }
        }
        .disabled(state.paused)
    }

    private func resultBanner(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot, result: String) -> some View {
        let isCorrect = result == "correct"
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: isCorrect ? "checkmark.circle.fill" : "xmark.circle.fill")
                    .foregroundStyle(isCorrect ? Color.lumenMint : Color.lumenCoral)
                Text(isCorrect ? "回答正确" : (result == "unanswered" ? "未作答" : "回答错误"))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
            }
            if !snapshot.correctAnswerText.isEmpty {
                StudyMarkdownText(markdown: "**正确答案：**" + correctDisplay(snapshot))
            }
            if !snapshot.analysis.isEmpty {
                StudyMarkdownText(markdown: snapshot.analysis)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill((isCorrect ? Color.lumenMint : Color.lumenCoral).opacity(0.09))
        )
    }

    private func referenceBanner(_ snapshot: StudyQuizQuestionSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("参考答案")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkSecondary)
            StudyMarkdownText(markdown: "**" + correctDisplay(snapshot) + "**")
            if !snapshot.analysis.isEmpty {
                StudyMarkdownText(markdown: snapshot.analysis)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color.lumenSurfaceAlt)
        )
    }

    private func correctDisplay(_ snapshot: StudyQuizQuestionSnapshot) -> String {
        switch snapshot.type {
        case .single, .multiple:
            let indices = StudyQuizEvaluator.correctOptionIndices(for: snapshot).sorted()
            let texts = indices.compactMap { snapshot.options.indices.contains($0) ? snapshot.options[$0] : nil }
            if !texts.isEmpty { return texts.joined(separator: " / ") }
            return snapshot.answer
        default:
            return snapshot.correctAnswerText
        }
    }

    // MARK: - Actions

    private func loadSession() {
        let id = activeRecordID
        let descriptor = FetchDescriptor<StudyQuizRecord>(predicate: #Predicate { $0.id == id })
        guard let found = try? context.fetch(descriptor).first else {
            loaded = true
            return
        }
        record = found
        addedMistakes = false
        if let state = found.sessionState {
            self.state = state
            finished = found.statusRaw != "in_progress"
            loadDraft(from: state)
        } else if found.statusRaw == "in_progress" {
            let questions = (try? context.fetch(FetchDescriptor<StudyQuestion>())) ?? []
            let selected = questions.filter { found.questionIDs.contains($0.id) }
            let snapshots = StudyQuizSessionFactory.snapshots(for: selected)
            var config = StudyQuizConfig()
            config.questionCount = selected.count
            let ids = found.questionIDs.filter { snapshots[$0] != nil }
            let state = StudyQuizSessionState(
                config: config,
                questionIDs: ids,
                items: StudyQuizSessionFactory.items(for: ids, snapshots: snapshots, config: config),
                questionSnapshots: snapshots
            )
            self.state = state
            finished = false
            loadDraft(from: state)
        } else {
            finished = true
        }
        loaded = true
        lastTickDate = Date()
    }

    private func loadDraft(from state: StudyQuizSessionState) {
        let index = min(max(state.currentIndex, 0), max(state.items.count - 1, 0))
        guard state.items.indices.contains(index) else {
            selectedOptions = []
            textAnswer = ""
            blankAnswers = []
            judgeAnswer = nil
            revealed = false
            return
        }
        let item = state.items[index]
        let snapshot = state.questionSnapshots[item.questionID]
        selectedOptions = Set(item.selectedOptions)
        textAnswer = snapshot?.type == .judge ? "" : item.textAnswer
        if snapshot?.type == .blank {
            let count = max(snapshot?.effectiveBlankGroups.count ?? 1, 1)
            var answers = item.blankAnswers ?? [item.textAnswer]
            while answers.count < count { answers.append("") }
            blankAnswers = answers
        } else {
            blankAnswers = []
        }
        if snapshot?.type == .judge {
            judgeAnswer = item.textAnswer == "true" ? true : (item.textAnswer == "false" ? false : nil)
        } else {
            judgeAnswer = nil
        }
        revealed = item.result != nil || item.selfAssessed != nil
        questionStartedAt = Date()
    }

    private func buildItemFromDraft() -> StudyQuizItem? {
        guard let state, state.items.indices.contains(currentIndex),
              let snapshot = state.questionSnapshots[state.items[currentIndex].questionID] else { return nil }
        var item = state.items[currentIndex]
        item.selectedOptions = Array(selectedOptions).sorted()
        switch snapshot.type {
        case .judge:
            if let judgeAnswer {
                item.textAnswer = judgeAnswer ? "true" : "false"
            } else {
                item.textAnswer = ""
            }
            item.blankAnswers = nil
        case .single, .multiple:
            item.textAnswer = ""
            item.blankAnswers = nil
        case .blank:
            let count = max(snapshot.effectiveBlankGroups.count, 1)
            var answers = blankAnswers
            while answers.count < count { answers.append("") }
            item.blankAnswers = answers
            item.textAnswer = answers.first ?? ""
        default:
            item.textAnswer = textAnswer
            item.blankAnswers = nil
        }
        item.userAnswer = StudyQuizEvaluator.userAnswerText(item: item, snapshot: snapshot)
        return item
    }

    private func commitDraft() {
        guard !finished, var state, state.items.indices.contains(currentIndex),
              let item = buildItemFromDraft() else { return }
        state.currentIndex = currentIndex
        state.items[currentIndex] = item
        self.state = state
    }

    private func toggleOption(_ index: Int, multiple: Bool) {
        guard canEdit, state?.paused != true else { return }
        if multiple {
            if selectedOptions.contains(index) {
                selectedOptions.remove(index)
            } else {
                selectedOptions.insert(index)
            }
        } else {
            selectedOptions = [index]
        }
        commitDraft()
        clearMarkedUnknownForCurrent()
        saveProgress()
    }

    private func clearMarkedUnknownForCurrent() {
        guard var state, state.items.indices.contains(currentIndex),
              state.items[currentIndex].markedUnknown == true else { return }
        state.items[currentIndex].markedUnknown = nil
        self.state = state
    }

    private func submitObjective(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot, state: StudyQuizSessionState) {
        guard self.state?.paused != true,
              var workingState = self.state, workingState.items.indices.contains(currentIndex),
              var updated = buildItemFromDraft() else { return }
        let now = Date()
        updated.markedUnknown = nil
        updated.elapsedMs = max(0, Int(now.timeIntervalSince(questionStartedAt) * 1000))
        if workingState.config.gradingMode == "immediate" {
            updated.result = StudyQuizEvaluator.isCorrect(item: updated, snapshot: snapshot) ? "correct" : "wrong"
            updated.answeredAt = now
            workingState.items[currentIndex] = updated
            self.state = workingState
            saveProgress()
        } else {
            updated.result = nil
            updated.answeredAt = now
            workingState.items[currentIndex] = updated
            self.state = workingState
            saveProgress()
            advance()
        }
    }

    private func selfAssess(correct: Bool) {
        guard self.state?.paused != true,
              var workingState = self.state, workingState.items.indices.contains(currentIndex),
              var updated = buildItemFromDraft(), let snapshot = workingState.questionSnapshots[updated.questionID] else { return }
        let now = Date()
        updated.userAnswer = StudyQuizEvaluator.userAnswerText(item: updated, snapshot: snapshot)
        updated.selfAssessed = correct
        updated.result = correct ? "correct" : "wrong"
        updated.answeredAt = now
        updated.elapsedMs = max(0, Int(now.timeIntervalSince(questionStartedAt) * 1000))
        workingState.items[currentIndex] = updated
        self.state = workingState
        revealed = true
        if !snapshot.id.hasPrefix("mistake:") {
            let questionID = snapshot.id
            let descriptor = FetchDescriptor<StudyQuestion>(predicate: #Predicate { $0.id == questionID })
            if let question = try? context.fetch(descriptor).first {
                question.needsReview = true
                question.updatedAt = .now
            }
        }
        saveProgress()
    }

    private func markUnknown() {
        guard canEdit, self.state?.paused != true,
              var workingState = self.state, workingState.items.indices.contains(currentIndex),
              var updated = buildItemFromDraft(), let snapshot = workingState.questionSnapshots[updated.questionID] else { return }
        let now = Date()
        updated.userAnswer = "不会"
        updated.textAnswer = "不会"
        updated.blankAnswers = nil
        updated.markedUnknown = true
        updated.selfAssessed = snapshot.type.isSelfAssessed ? false : nil
        if workingState.config.gradingMode == "immediate" || snapshot.type.isSelfAssessed {
            updated.result = "wrong"
        } else {
            updated.result = nil
        }
        updated.answeredAt = now
        updated.elapsedMs = max(0, Int(now.timeIntervalSince(questionStartedAt) * 1000))
        workingState.items[currentIndex] = updated
        self.state = workingState
        revealed = true
        saveProgress()
        if workingState.config.gradingMode == "after", !snapshot.type.isSelfAssessed {
            advance()
        }
    }

    private func skipCurrent() {
        guard self.state?.paused != true, let item = currentItem, item.result == nil else { return }
        if var workingState = state, workingState.items.indices.contains(currentIndex) {
            workingState.items[currentIndex].skipped = true
            workingState.items[currentIndex].result = nil
            workingState.items[currentIndex].selectedOptions = []
            workingState.items[currentIndex].textAnswer = ""
            workingState.items[currentIndex].blankAnswers = nil
            workingState.items[currentIndex].userAnswer = ""
            workingState.items[currentIndex].selfAssessed = nil
            workingState.items[currentIndex].markedUnknown = nil
            state = workingState
        }
        selectedOptions = []
        textAnswer = ""
        blankAnswers = []
        judgeAnswer = nil
        revealed = false
        saveProgress()
        advance()
    }

    private func advance() {
        guard let state else { return }
        if currentIndex + 1 >= state.items.count {
            finish(reason: "completed")
        } else {
            goTo(currentIndex + 1)
        }
    }

    private func goTo(_ index: Int) {
        commitDraft()
        saveProgress()
        guard var state, state.items.indices.contains(index) else { return }
        state.currentIndex = index
        self.state = state
        loadDraft(from: state)
        saveProgress()
    }

    private func togglePause() {
        commitDraft()
        guard var state = self.state else { return }
        lastTickDate = Date()
        state.paused.toggle()
        self.state = state
        questionStartedAt = Date()
        saveProgress()
    }

    private func saveProgress() {
        guard let record, let state else { return }
        record.detailJSON = StudyQuizSessionFactory.encode(state)
        record.elapsedMs = state.elapsedMs
        record.updatedAt = .now
        try? context.save()
    }

    private func tick() {
        guard !finished else { return }
        let now = Date()
        let delta = max(0, Int(now.timeIntervalSince(lastTickDate) * 1000))
        lastTickDate = now
        guard var state, let record, record.statusRaw == "in_progress", !state.paused else { return }
        state.elapsedMs += delta
        self.state = state
        if let limit = state.config.timeLimitMinutes, state.elapsedMs >= limit * 60_000 {
            finish(reason: "timeout")
            return
        }
        if state.elapsedMs % 5000 == 0 {
            saveProgress()
        }
    }

    private func finish(reason: String) {
        guard !finished, var state, let record else { return }
        let now = Date()
        for index in state.items.indices {
            let item = state.items[index]
            guard let snapshot = state.questionSnapshots[item.questionID] else { continue }
            state.items[index] = StudyQuizEvaluator.finalizeResult(
                item: item,
                snapshot: snapshot,
                immediate: state.config.gradingMode == "immediate",
                now: now
            )
        }
        let correct = state.items.filter { $0.result == "correct" }.count
        let wrong = state.items.filter { $0.result == "wrong" }.count
        let unanswered = state.items.filter { $0.result == "unanswered" }.count

        record.statusRaw = reason == "abandoned" ? "abandoned" : "completed"
        if reason == "abandoned" {
            record.endReasonRaw = "abandoned"
        } else if reason == "timeout" {
            record.endReasonRaw = "timeout"
        } else if reason == "ended" {
            record.endReasonRaw = unanswered > 0 ? "ended" : "completed"
        } else {
            record.endReasonRaw = "completed"
        }
        record.finishedAt = now
        record.total = state.items.count
        record.correct = correct
        record.wrong = wrong
        record.elapsedMs = state.elapsedMs
        record.detailJSON = StudyQuizSessionFactory.encode(state)
        record.updatedAt = now
        self.state = state
        try? context.save()

        if reason != "abandoned" {
            let hasMistakeItems = state.items.contains {
                $0.result == "wrong" || $0.result == "unanswered"
            }
            if record.kindRaw == "mistake-review" {
                StudyMistakeRecorder.record(record: record, state: state, context: context, mode: .mistakeReview)
            } else if state.config.autoAddMistakes {
                StudyMistakeRecorder.record(record: record, state: state, context: context, mode: .selfTest)
                if hasMistakeItems { addedMistakes = true }
            }
        }

        if record.kindRaw == "mistake-review" {
            addedMistakes = true
        }
        finished = true
    }

    private func retryWrong() {
        guard let record, let state else { return }
        let ids = state.items.filter { $0.result == "wrong" || $0.result == "unanswered" }.map(\.questionID)
        guard !ids.isEmpty else { return }
        var config = state.config
        config.questionCount = ids.count
        let title = StudyQuizTitle.retryWrongDefault(parentTitle: record.resolvedTitle)
        let newRecord = StudyQuizSessionFactory.createRecord(
            context: context,
            kind: "self-test",
            config: config,
            questionIDs: ids,
            snapshots: state.questionSnapshots,
            defaultTitle: title,
            retryKindRaw: "wrong",
            parentSessionID: record.id,
            parentTitle: record.resolvedTitle
        )
        switchTo(newRecord)
    }

    private func replaySession() {
        guard let record, let state else { return }
        let ids = record.questionIDs.isEmpty ? state.questionIDs : record.questionIDs
        guard !ids.isEmpty else { return }
        var config = state.config
        config.questionCount = ids.count
        let title = StudyQuizTitle.replayDefault(parentTitle: record.resolvedTitle)
        let newRecord = StudyQuizSessionFactory.createRecord(
            context: context,
            kind: record.kindRaw,
            config: config,
            questionIDs: ids,
            snapshots: state.questionSnapshots,
            defaultTitle: title,
            retryKindRaw: record.retryKindRaw,
            replayOf: record.id,
            parentTitle: record.resolvedTitle
        )
        switchTo(newRecord)
    }

    private func switchTo(_ newRecord: StudyQuizRecord) {
        activeRecordID = newRecord.id
        record = newRecord
        state = newRecord.sessionState
        addedMistakes = false
        finished = false
        loaded = true
        lastTickDate = Date()
        if let state = newRecord.sessionState {
            loadDraft(from: state)
        }
    }

    private func closeSession() {
        if !finished {
            commitDraft()
            saveProgress()
        }
        returnHome()
    }

    private func returnHome() {
        if let onReturnHome {
            onReturnHome()
        } else {
            dismiss()
        }
    }
}

private struct QuizAnswerCardView: View {
    let state: StudyQuizSessionState
    let currentIndex: Int
    let onSelect: (Int) -> Void

    @Environment(\.dismiss) private var dismiss

    private let columns = [GridItem(.adaptive(minimum: 54), spacing: 10)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.md) {
                    HStack(spacing: LumenSpacing.md) {
                        legend(color: Color.lumenMint, text: "正确")
                        legend(color: Color.lumenCoral, text: "错误")
                        legend(color: Color.lumenAmber, text: "待判定")
                        legend(color: Color.lumenInkTertiary, text: "未做")
                    }
                    .font(.caption2)
                    LazyVGrid(columns: columns, spacing: 10) {
                        ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                            Button {
                                onSelect(index)
                                dismiss()
                            } label: {
                                VStack(spacing: 3) {
                                    Text("\(index + 1)")
                                        .font(.subheadline.weight(.semibold).monospacedDigit())
                                    Text(statusText(item))
                                        .font(.system(size: 9, weight: .semibold))
                                }
                                .foregroundStyle(index == currentIndex ? Color.white : statusColor(item))
                                .frame(maxWidth: .infinity, minHeight: 50)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(index == currentIndex ? Color.lumenAccent : statusColor(item).opacity(0.12))
                                )
                                .overlay(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .strokeBorder(index == currentIndex ? Color.clear : statusColor(item).opacity(0.35), lineWidth: 0.8)
                                )
                            }
                            .buttonStyle(LumenPressStyle())
                        }
                    }
                }
                .padding(LumenSpacing.lg)
            }
            .background(LumenBackground())
            .navigationTitle("答题卡")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func legend(color: Color, text: String) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 8, height: 8)
            Text(text)
        }
    }

    private func statusText(_ item: StudyQuizItem) -> String {
        switch item.result {
        case "correct": return "正确"
        case "wrong": return "错误"
        case "unanswered": return "未做"
        default: return item.isAnswered ? "待判" : "未做"
        }
    }

    private func statusColor(_ item: StudyQuizItem) -> Color {
        switch item.result {
        case "correct": return Color.lumenMint
        case "wrong": return Color.lumenCoral
        case "unanswered": return Color.lumenInkTertiary
        default: return item.isAnswered ? Color.lumenAmber : Color.lumenInkTertiary
        }
    }
}

enum QuizSessionTime {
    static func display(state: StudyQuizSessionState) -> String {
        if let limit = state.config.timeLimitMinutes {
            let remaining = max(0, limit * 60_000 - state.elapsedMs)
            return format(remaining)
        }
        return format(state.elapsedMs)
    }

    static func format(_ milliseconds: Int) -> String {
        let totalSeconds = max(0, milliseconds / 1000)
        let hours = totalSeconds / 3600
        let minutes = (totalSeconds % 3600) / 60
        let seconds = totalSeconds % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%02d:%02d", minutes, seconds)
    }
}
