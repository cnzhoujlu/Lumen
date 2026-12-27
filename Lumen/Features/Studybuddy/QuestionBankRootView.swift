import SwiftUI
import SwiftData

struct StudyCourseGroup: Identifiable {
    let rawName: String
    let displayName: String
    let questions: [StudyQuestion]
    let course: Course?

    var id: String { rawName }
}

struct StudyStatTile: View {
    let title: String
    let value: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 12)
    }
}

struct StudyQuestionRow: View {
    let question: StudyQuestion
    let stats: StudyQuestionStats?
    var showsCourse = true

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Label(question.type.label, systemImage: question.type.symbol)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                if question.favorite {
                    Image(systemName: "star.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAmber)
                }
                if question.pinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenViolet)
                }
                if question.needsReview {
                    Text("待复习")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(Color.lumenCoral)
                }
                Spacer(minLength: 0)
                if let difficulty = question.difficulty {
                    Text("难度 \(difficulty)")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            Text(question.displayTitle)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
            HStack(spacing: 8) {
                if showsCourse, !question.courseName.isEmpty {
                    Text(question.courseName)
                        .lineLimit(1)
                }
                if !question.source.isEmpty {
                    Text(question.source)
                        .lineLimit(1)
                }
                if let stats, stats.attempts > 0 {
                    Text("作答 \(stats.attempts)")
                    if let accuracy = stats.accuracy {
                        Text("正确率 \(Int((accuracy * 100).rounded()))%")
                    }
                } else {
                    Text("未练过")
                }
                Spacer(minLength: 0)
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
}

struct StudyQuestionNavigationList: View {
    let questions: [StudyQuestion]
    let stats: [String: StudyQuestionStats]
    var showsCourse = true

    var body: some View {
        LazyVStack(spacing: LumenSpacing.sm) {
            ForEach(questions) { question in
                NavigationLink(destination: StudybuddyLoadGate(kind: .questionDetail) {
                    QuestionDetailView(questionID: question.id)
                }) {
                    StudyQuestionRow(question: question, stats: stats[question.id], showsCourse: showsCourse)
                }
                .buttonStyle(LumenPressStyle())
            }
        }
    }
}

struct QuestionBankHomeView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query(sort: \Mistake.lastReviewedAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]
    @Query(sort: \Course.name) private var courses: [Course]

    @State private var section = 0
    @State private var editingQuestion: StudyQuestion?
    @State private var showEditor = false
    @State private var showAIImport = false
    @State private var aiTarget: StudyAITarget = .questions
    @State private var showSetup = false
    @State private var showBatch = false
    @State private var resumeRecordID: String?
    @State private var showResume = false

    private var selfTestRecords: [StudyQuizRecord] {
        records
            .filter { $0.kindRaw == "self-test" }
            .sorted {
                if $0.updatedAt != $1.updatedAt { return $0.updatedAt > $1.updatedAt }
                return $0.finishedAt > $1.finishedAt
            }
    }

    private var inProgressRecords: [StudyQuizRecord] {
        records
            .filter { $0.statusRaw == "in_progress" }
            .sorted { $0.updatedAt > $1.updatedAt }
    }

    private var recentQuestions: [StudyQuestion] {
        questions.sorted { left, right in
            if left.pinned != right.pinned { return left.pinned && !right.pinned }
            return left.createdAt > right.createdAt
        }
    }

    private var courseGroups: [StudyCourseGroup] {
        var courseByName: [String: Course] = [:]
        for course in courses {
            let key = course.name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            if courseByName[key] == nil { courseByName[key] = course }
        }
        let grouped = Dictionary(grouping: questions) { question in
            question.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return grouped.map { entry in
            let name = entry.key
            let groupQuestions = entry.value
            let matchedCourse = courseByName[name.lowercased()]
            return StudyCourseGroup(
                rawName: name,
                displayName: matchedCourse?.name ?? (name.isEmpty ? "未归属课程" : name),
                questions: groupQuestions,
                course: matchedCourse
            )
        }
        .sorted { $0.displayName.localizedCaseInsensitiveCompare($1.displayName) == .orderedAscending }
    }

    var body: some View {
        let stats = StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
        let mistakeIndex = StudyMistakeIndex(mistakes)
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                workspacePicker
                if section == 0 {
                    selfTestContent(stats: stats, mistakeIndex: mistakeIndex)
                } else if section == 1 {
                    mistakeContent
                } else {
                    recordContent
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 110)
            .frame(maxWidth: 980, alignment: .leading)
            .frame(maxWidth: .infinity)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("题库")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button {
                    aiTarget = section == 1 ? .mistakes : .questions
                    showAIImport = true
                } label: {
                    Label("AI 导入", systemImage: "sparkles")
                }
            }
            if section == 1 {
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.mistakePaper) {
                        Image(systemName: "doc.badge.arrow.up")
                    }
                    .accessibilityLabel("错题组卷")
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink(value: Route.mistakeEditor) {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("录入错题")
                }
            } else {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        showBatch = true
                    } label: {
                        Label("批量修改", systemImage: "square.and.pencil")
                    }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editingQuestion = nil
                        showEditor = true
                    } label: {
                        Label("添加题目", systemImage: "plus")
                    }
                }
            }
        }
        .sheet(isPresented: $showEditor) {
            QuestionEditorView(question: editingQuestion)
        }
        .sheet(isPresented: $showAIImport) {
            StudyAIImportView(target: aiTarget)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showSetup) {
            QuizSetupView()
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showBatch) {
            QuestionBatchEditView(lockedCourseName: nil)
        }
        .fullScreenCover(isPresented: $showResume) {
            if let id = resumeRecordID {
                QuizSessionView(recordID: id, onReturnHome: { showResume = false })
            }
        }
    }

    private var workspacePicker: some View {
        Picker("题库工作区", selection: $section) {
            Text("自测").tag(0)
            Text("错题本 \(mistakes.count)").tag(1)
            Text("自测记录 \(selfTestRecords.count)").tag(2)
        }
        .pickerStyle(.segmented)
    }

    private func selfTestContent(
        stats: [String: StudyQuestionStats],
        mistakeIndex: StudyMistakeIndex
    ) -> some View {
        let recent = Array(recentQuestions.prefix(4))
        let groups = courseGroups
        let favoriteCount = questions.filter(\.favorite).count
        return VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            if let inProgress = inProgressRecords.first {
                resumeCard(inProgress)
            }
            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: LumenSpacing.sm),
                    GridItem(.flexible(), spacing: LumenSpacing.sm),
                    GridItem(.flexible(), spacing: LumenSpacing.sm),
                    GridItem(.flexible(), spacing: LumenSpacing.sm),
                ],
                spacing: LumenSpacing.sm
            ) {
                StudyStatTile(title: "题库", value: "\(questions.count)", tint: Color.lumenAccent)
                StudyStatTile(title: "收藏", value: "\(favoriteCount)", tint: Color.lumenAmber)
                StudyStatTile(title: "错题", value: "\(mistakes.count)", tint: Color.lumenCoral)
                StudyStatTile(title: "自测", value: "\(selfTestRecords.count)", tint: Color.lumenMint)
            }
            Button {
                showSetup = true
            } label: {
                Label("开始自测", systemImage: "play.fill")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(questions.isEmpty)
            .accessibilityIdentifier("questionbank.start")

            if questions.isEmpty {
                LumenEmptyState(
                    title: "题库还是空的",
                    message: "先添加第一道题，或者通过 AI 导入生成题库。",
                    systemImage: "checklist"
                )
                .lumenCard()
            } else {
                SectionHeader(title: "最近添加", subtitle: "按置顶和添加时间排序")
                LazyVStack(spacing: LumenSpacing.sm) {
                    ForEach(recent) { question in
                        NavigationLink(destination: StudybuddyLoadGate(kind: .questionDetail) {
                            QuestionDetailView(questionID: question.id)
                        }) {
                            StudyQuestionRow(question: question, stats: stats[question.id])
                        }
                        .buttonStyle(LumenPressStyle())
                    }
                }

                HStack(alignment: .firstTextBaseline) {
                    Text("最近自测")
                        .font(.headline)
                    Spacer()
                    NavigationLink(value: Route.quizHistory) {
                        Label("全部自测", systemImage: "arrow.right")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(LumenPressStyle())
                    .foregroundStyle(Color.lumenAccent)
                }
                if selfTestRecords.isEmpty {
                    Text("还没有自测记录。可以从上方开始一次自测。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lumenCard(padding: 12)
                } else {
                    LazyVStack(spacing: LumenSpacing.sm) {
                        ForEach(Array(selfTestRecords.prefix(4))) { record in
                            NavigationLink(value: Route.quizRecord(record.id)) {
                                QuizRecordCard(record: record)
                            }
                            .buttonStyle(LumenPressStyle())
                        }
                    }
                }

                SectionHeader(title: "课程", subtitle: "按课程 → 来源 → 文件夹浏览")
                LazyVGrid(columns: [GridItem(.flexible(), spacing: LumenSpacing.md), GridItem(.flexible(), spacing: LumenSpacing.md)], spacing: LumenSpacing.md) {
                    ForEach(groups) { group in
                        NavigationLink(destination: StudybuddyLoadGate(kind: .questionTree) {
                            QuestionBankCourseView(
                                courseName: group.rawName,
                                displayName: group.displayName,
                                colorKey: group.course?.colorKey ?? "blue"
                            )
                        }) {
                            courseTile(group, stats: stats, mistakeIndex: mistakeIndex)
                        }
                        .buttonStyle(LumenPressStyle())
                        .accessibilityIdentifier("questionbank.course.\(group.rawName.isEmpty ? "unassigned" : group.rawName)")
                    }
                }
            }
        }
    }

    private func resumeCard(_ record: StudyQuizRecord) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label(record.isMistakeReview ? "进行中的错题复习" : "进行中的自测", systemImage: "play.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                Spacer()
                Text(record.resolvedTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
            }
            Text("\(record.total) 题 · 上次更新 \(StudyQuizFormat.date(record.updatedAt))")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            Button {
                resumeRecordID = record.id
                showResume = true
            } label: {
                Label("继续答题", systemImage: "arrow.right.circle.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 42)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
        }
        .lumenCard()
    }

    private func courseTile(
        _ group: StudyCourseGroup,
        stats: [String: StudyQuestionStats],
        mistakeIndex: StudyMistakeIndex
    ) -> some View {
        let color = Color.lumenAccent(group.course?.colorKey ?? "blue")
        let unattempted = group.questions.filter { (stats[$0.id]?.attempts ?? 0) == 0 }.count
        let wrong = group.questions.filter {
            (stats[$0.id]?.wrong ?? 0) > 0 || mistakeIndex.matches($0)
        }.count
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(String(group.displayName.prefix(1)))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 34, height: 34)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(color)
                    )
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            Text(group.displayName)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
            if let teacher = group.course?.teacher, !teacher.isEmpty {
                Text(teacher)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(1)
            }
            Text("\(group.questions.count) 道题目")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
            HStack(spacing: 6) {
                if unattempted > 0 {
                    Text("\(unattempted) 未练")
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                if wrong > 0 {
                    Text("\(wrong) 错题")
                        .foregroundStyle(Color.lumenCoral)
                }
                Spacer(minLength: 0)
            }
            .font(.caption2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard(padding: 14)
    }

    private var mistakeContent: some View {
        MistakeBookContent()
    }

    private var recordContent: some View {
        QuizRecordList(records: selfTestRecords)
    }
}
