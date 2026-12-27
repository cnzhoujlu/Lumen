import SwiftUI
import SwiftData

struct QuestionBreadcrumb: View {
    let items: [String]

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 5) {
                ForEach(Array(items.enumerated()), id: \.offset) { index, item in
                    if index > 0 {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    Text(item)
                        .font(.caption2.weight(index == items.count - 1 ? .semibold : .regular))
                        .foregroundStyle(index == items.count - 1 ? Color.lumenInk : Color.lumenInkSecondary)
                        .lineLimit(1)
                }
            }
        }
    }
}

struct StudySourceGroup: Identifiable {
    let source: String
    let questions: [StudyQuestion]
    var id: String { source }
}

struct QuestionSourceTile: View {
    let source: String
    let count: Int
    let colorKey: String
    let destination: QuestionBankSourceView

    var body: some View {
        NavigationLink(destination: StudybuddyLoadGate(kind: .questionTree) { destination }) {
            HStack(spacing: 12) {
                Image(systemName: "folder.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent(colorKey))
                    .frame(width: 38, height: 38)
                    .background(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(Color.lumenAccentSoft(colorKey))
                    )
                VStack(alignment: .leading, spacing: 2) {
                    Text(source)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(1)
                    Text("\(count) 道题目")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard(padding: 12)
        }
        .buttonStyle(LumenPressStyle())
        .accessibilityIdentifier("questionbank.source.\(source)")
    }
}

struct QuestionBankCourseView: View {
    let courseName: String
    let displayName: String
    let colorKey: String

    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]
    @Query(sort: \Mistake.lastReviewedAt, order: .reverse) private var mistakes: [Mistake]

    @State private var filter = StudyQuestionFilter()
    @State private var sortKey: StudyQuestionSortKey = .createdAt
    @State private var sortDescending = true
    @State private var showFilters = false
    @State private var showSetup = false
    @State private var showBatch = false
    @State private var showEditor = false

    private var scopedQuestions: [StudyQuestion] {
        questions.filter {
            $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
        }
    }

    private var filtering: Bool {
        filter.isActive || filter.text.nonEmpty
    }

    private func displayedQuestions(stats: [String: StudyQuestionStats]) -> [StudyQuestion] {
        let matched = StudyQuizSessionFactory.filteredQuestions(scopedQuestions, filter: filter, stats: stats, mistakes: mistakes)
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    private var sourceGroups: [StudySourceGroup] {
        let nonEmpty = scopedQuestions.filter { $0.source.nonEmpty }
        return Dictionary(grouping: nonEmpty, by: \.source)
            .map { StudySourceGroup(source: $0.key, questions: $0.value) }
            .sorted { $0.source.localizedCaseInsensitiveCompare($1.source) == .orderedAscending }
    }

    private func noSourceQuestions(stats: [String: StudyQuestionStats]) -> [StudyQuestion] {
        let matched = scopedQuestions.filter { !$0.source.nonEmpty }
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    var body: some View {
        let stats = StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
        let displayed = displayedQuestions(stats: stats)
        let unsourced = noSourceQuestions(stats: stats)
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if !filtering {
                    QuestionBreadcrumb(items: ["全部题目", displayName])
                }
                QuestionBrowserControls(
                    filter: $filter,
                    sortKey: $sortKey,
                    sortDescending: $sortDescending,
                    onShowFilters: { showFilters = true }
                )

                if filtering {
                    filterResults(questions: displayed, stats: stats)
                } else if scopedQuestions.isEmpty {
                    LumenEmptyState(
                        title: "这门课程还没有题目",
                        message: "点右上角加号添加题目，或从 AI 导入题库。",
                        systemImage: "tray"
                    )
                    .lumenCard()
                } else {
                    courseSections(unsourced: unsourced, stats: stats)
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 110)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(displayName)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showSetup = true
                } label: {
                    Label("自测当前课程", systemImage: "play.fill")
                }
                .disabled(scopedQuestions.isEmpty)
                Button {
                    showBatch = true
                } label: {
                    Label("批量修改", systemImage: "square.and.pencil")
                }
                Button {
                    showEditor = true
                } label: {
                    Label("添加题目", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            QuestionFilterSheet(filter: $filter, questions: scopedQuestions)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showSetup) {
            QuizSetupView(lockedCourseName: courseName)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showBatch) {
            QuestionBatchEditView(lockedCourseName: courseName)
        }
        .sheet(isPresented: $showEditor) {
            QuestionEditorView(
                question: nil,
                presetCourseName: courseName,
                presetSource: nil,
                presetFolderID: nil
            )
        }
    }

    @ViewBuilder
    private func filterResults(questions: [StudyQuestion], stats: [String: StudyQuestionStats]) -> some View {
        if questions.isEmpty {
            LumenEmptyState(
                title: "没有匹配的题目",
                message: "换个关键词或筛选条件试试。",
                systemImage: "magnifyingglass"
            )
            .lumenCard()
        } else {
            StudyQuestionNavigationList(questions: questions, stats: stats, showsCourse: false)
        }
    }

    @ViewBuilder
    private func courseSections(unsourced: [StudyQuestion], stats: [String: StudyQuestionStats]) -> some View {
        if !sourceGroups.isEmpty {
            SectionHeader(title: "来源", subtitle: "自动按题目来源聚合")
            LazyVStack(spacing: LumenSpacing.sm) {
                ForEach(sourceGroups) { group in
                    QuestionSourceTile(
                        source: group.source,
                        count: group.questions.count,
                        colorKey: colorKey,
                        destination: QuestionBankSourceView(
                            courseName: courseName,
                            courseDisplayName: displayName,
                            source: group.source,
                            colorKey: colorKey
                        )
                    )
                }
            }
        }
        if !unsourced.isEmpty {
            SectionHeader(title: "未归属来源", subtitle: "\(unsourced.count) 道题目")
            StudyQuestionNavigationList(questions: unsourced, stats: stats, showsCourse: false)
        }
    }
}

struct QuestionBankSourceView: View {
    let courseName: String
    let courseDisplayName: String
    let source: String
    let colorKey: String

    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]
    @Query(sort: \Mistake.lastReviewedAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuestionFolder.name) private var folders: [StudyQuestionFolder]

    @State private var filter = StudyQuestionFilter()
    @State private var sortKey: StudyQuestionSortKey = .createdAt
    @State private var sortDescending = true
    @State private var showFilters = false
    @State private var showFolderEditor = false
    @State private var showSetup = false
    @State private var showBatch = false
    @State private var showEditor = false

    private var scopedQuestions: [StudyQuestion] {
        questions.filter {
            $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                && $0.source == source
        }
    }

    private var sourceFolders: [StudyQuestionFolder] {
        folders.filter {
            $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                && $0.source == source
        }
    }

    private var childFolders: [StudyQuestionFolder] {
        StudyQuestionFolderService.children(
            courseName: courseName,
            source: source,
            parentID: nil,
            folders: sourceFolders
        )
    }

    private var rootQuestions: [StudyQuestion] {
        let matched = scopedQuestions.filter { $0.folderID == nil }
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    private var stats: [String: StudyQuestionStats] {
        StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
    }

    private var filtering: Bool {
        filter.isActive || filter.text.nonEmpty
    }

    private var displayedQuestions: [StudyQuestion] {
        let matched = StudyQuizSessionFactory.filteredQuestions(scopedQuestions, filter: filter, stats: stats, mistakes: mistakes)
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    private var color: Color {
        Color.lumenAccent(colorKey)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if !filtering {
                    QuestionBreadcrumb(items: ["全部题目", courseDisplayName, source])
                }
                QuestionBrowserControls(
                    filter: $filter,
                    sortKey: $sortKey,
                    sortDescending: $sortDescending,
                    onShowFilters: { showFilters = true }
                )

                if filtering {
                    filterResults
                } else {
                    sourceHeader
                    folderSection
                    rootQuestionSection
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 110)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(source)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showSetup = true
                } label: {
                    Label("自测当前来源", systemImage: "play.fill")
                }
                .disabled(scopedQuestions.isEmpty)
                Button {
                    showBatch = true
                } label: {
                    Label("批量修改", systemImage: "square.and.pencil")
                }
                Button {
                    showFolderEditor = true
                } label: {
                    Label("新建文件夹", systemImage: "folder.badge.plus")
                }
                Button {
                    showEditor = true
                } label: {
                    Label("添加题目", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            QuestionFilterSheet(filter: $filter, questions: scopedQuestions, showsSourceFilter: false)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showFolderEditor) {
            QuestionFolderEditorView(courseName: courseName, source: source, parentID: nil)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSetup) {
            QuizSetupView(lockedCourseName: courseName, lockedSource: source)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showBatch) {
            QuestionBatchEditView(
                lockedCourseName: courseName,
                lockedSourceName: source
            )
        }
        .sheet(isPresented: $showEditor) {
            QuestionEditorView(
                question: nil,
                presetCourseName: courseName,
                presetSource: source,
                presetFolderID: nil
            )
        }
    }

    private var sourceHeader: some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(color.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(source)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Text("\(scopedQuestions.count) 道题目 · 来源文件夹")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer(minLength: 0)
        }
        .lumenCard(padding: 12)
    }

    @ViewBuilder
    private var folderSection: some View {
        HStack {
            Text("文件夹")
                .font(.headline)
            Spacer()
            Button {
                showFolderEditor = true
            } label: {
                Label("新建", systemImage: "folder.badge.plus")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenAccent)
        }
        if childFolders.isEmpty {
            Text("还没有自定义文件夹，可以新建文件夹整理这个来源。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .lumenCard(padding: 12)
        } else {
            LazyVStack(spacing: LumenSpacing.sm) {
                ForEach(childFolders) { folder in
                    let ids = StudyQuestionFolderService.descendantIDs(of: folder.id, in: sourceFolders).union([folder.id])
                    let count = scopedQuestions.filter { question in
                        question.folderID.map { ids.contains($0) } ?? false
                    }.count
                    QuestionFolderTile(
                        folder: folder,
                        count: count,
                        colorKey: colorKey,
                        courseName: courseName,
                        courseDisplayName: courseDisplayName,
                        source: source
                    )
                }
            }
        }
    }

    @ViewBuilder
    private var rootQuestionSection: some View {
        SectionHeader(title: "未归档题目", subtitle: "\(rootQuestions.count) 道")
        if rootQuestions.isEmpty {
            LumenEmptyState(
                title: "这一级还没有题目",
                message: rootQuestions.isEmpty && childFolders.isEmpty
                    ? "添加题目，或新建文件夹后把题目移进去。"
                    : "题目都在子文件夹里，也可以直接添加新题目。",
                systemImage: "tray"
            )
            .lumenCard()
        } else {
            StudyQuestionNavigationList(questions: rootQuestions, stats: stats, showsCourse: false)
        }
    }

    @ViewBuilder
    private var filterResults: some View {
        if displayedQuestions.isEmpty {
            LumenEmptyState(
                title: "没有匹配的题目",
                message: "换个关键词或筛选条件试试。",
                systemImage: "magnifyingglass"
            )
            .lumenCard()
        } else {
            StudyQuestionNavigationList(questions: displayedQuestions, stats: stats, showsCourse: false)
        }
    }
}

struct QuestionBankFolderView: View {
    let courseName: String
    let courseDisplayName: String
    let source: String
    let folderID: String
    let colorKey: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Query(sort: \StudyQuestion.updatedAt, order: .reverse) private var questions: [StudyQuestion]
    @Query(sort: \StudyQuizRecord.finishedAt, order: .reverse) private var records: [StudyQuizRecord]
    @Query(sort: \Mistake.lastReviewedAt, order: .reverse) private var mistakes: [Mistake]
    @Query(sort: \StudyQuestionFolder.name) private var folders: [StudyQuestionFolder]

    @State private var filter = StudyQuestionFilter()
    @State private var sortKey: StudyQuestionSortKey = .createdAt
    @State private var sortDescending = true
    @State private var showFilters = false
    @State private var showFolderEditor = false
    @State private var showFolderMove = false
    @State private var editingFolder: StudyQuestionFolder?
    @State private var newFolderParentID: String?
    @State private var showDeleteConfirm = false
    @State private var showSetup = false
    @State private var showBatch = false
    @State private var showEditor = false

    private var folder: StudyQuestionFolder? {
        folders.first { $0.id == folderID }
    }

    private var sourceFolders: [StudyQuestionFolder] {
        folders.filter {
            $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                && $0.source == source
        }
    }

    private var sourceQuestions: [StudyQuestion] {
        questions.filter {
            $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                && $0.source == source
        }
    }

    private var childFolders: [StudyQuestionFolder] {
        StudyQuestionFolderService.children(
            courseName: courseName,
            source: source,
            parentID: folderID,
            folders: sourceFolders
        )
    }

    private var directQuestions: [StudyQuestion] {
        let matched = sourceQuestions.filter { $0.folderID == folderID }
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    private var stats: [String: StudyQuestionStats] {
        StudyQuestionStatistics.build(records: records, mistakes: mistakes, questions: questions)
    }

    private var filtering: Bool {
        filter.isActive || filter.text.nonEmpty
    }

    private var displayedQuestions: [StudyQuestion] {
        let matched = StudyQuizSessionFactory.filteredQuestions(sourceQuestions, filter: filter, stats: stats, mistakes: mistakes)
        return StudyQuizSessionFactory.sortQuestions(matched, key: sortKey, descending: sortDescending, stats: stats)
    }

    private var breadcrumbItems: [String] {
        var result = ["全部题目", courseDisplayName, source]
        result.append(contentsOf: StudyQuestionFolderService.path(
            to: folderID,
            courseName: courseName,
            source: source,
            folders: sourceFolders
        ).map(\.name))
        return result
    }

    private var color: Color {
        Color.lumenAccent(colorKey)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if let folder {
                    if !filtering {
                        QuestionBreadcrumb(items: breadcrumbItems)
                    }
                    QuestionBrowserControls(
                        filter: $filter,
                        sortKey: $sortKey,
                        sortDescending: $sortDescending,
                        onShowFilters: { showFilters = true }
                    )
                    if filtering {
                        filterResults
                    } else {
                        folderHeader(folder)
                        folderActions(folder)
                        childFolderSection
                        directQuestionSection(folder)
                    }
                } else {
                    LumenEmptyState(
                        title: "文件夹不存在",
                        message: "它可能已经被删除。",
                        systemImage: "folder.badge.questionmark"
                    )
                    .lumenCard()
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 110)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(folder?.name ?? "文件夹")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button {
                    showSetup = true
                } label: {
                    Label("自测当前来源", systemImage: "play.fill")
                }
                .disabled(sourceQuestions.isEmpty)
                Button {
                    showBatch = true
                } label: {
                    Label("批量修改", systemImage: "square.and.pencil")
                }
                Button {
                    showEditor = true
                } label: {
                    Label("添加题目", systemImage: "plus")
                }
            }
        }
        .sheet(isPresented: $showFilters) {
            QuestionFilterSheet(filter: $filter, questions: sourceQuestions, showsSourceFilter: false)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showFolderEditor) {
            QuestionFolderEditorView(
                courseName: courseName,
                source: source,
                parentID: editingFolder?.parentID ?? newFolderParentID,
                folder: editingFolder
            )
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showFolderMove) {
            if let folder {
                QuestionFolderMoveSheet(folder: folder)
                    .presentationDetents([.medium, .large])
            }
        }
        .sheet(isPresented: $showSetup) {
            QuizSetupView(lockedCourseName: courseName, lockedSource: source)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showBatch) {
            QuestionBatchEditView(
                lockedCourseName: courseName,
                lockedSourceName: source
            )
        }
        .sheet(isPresented: $showEditor) {
            QuestionEditorView(
                question: nil,
                presetCourseName: courseName,
                presetSource: source,
                presetFolderID: folderID
            )
        }
        .alert("删除文件夹？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) { deleteFolder() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("将删除该文件夹及所有子文件夹，题目会移到上一级文件夹，不会被删除。")
        }
    }

    private func folderHeader(_ folder: StudyQuestionFolder) -> some View {
        HStack(spacing: 12) {
            Image(systemName: "folder.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(color)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(color.opacity(0.12))
                )
            VStack(alignment: .leading, spacing: 2) {
                Text(folder.name)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                Text("\(source) · \(courseDisplayName)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer(minLength: 0)
        }
        .lumenCard(padding: 12)
    }

    private func folderActions(_ folder: StudyQuestionFolder) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Button {
                    editingFolder = nil
                    newFolderParentID = folder.id
                    showFolderEditor = true
                } label: {
                    Label("子文件夹", systemImage: "folder.badge.plus")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button {
                    editingFolder = folder
                    newFolderParentID = nil
                    showFolderEditor = true
                } label: {
                    Label("重命名", systemImage: "pencil")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button {
                    showFolderMove = true
                } label: {
                    Label("移动", systemImage: "folder")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Label("删除", systemImage: "trash")
                }
                .buttonStyle(.bordered)
                .controlSize(.small)
                Spacer(minLength: 0)
            }
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private var childFolderSection: some View {
        if !childFolders.isEmpty {
            SectionHeader(title: "子文件夹", subtitle: "\(childFolders.count) 个")
            LazyVStack(spacing: LumenSpacing.sm) {
                ForEach(childFolders) { child in
                    let ids = StudyQuestionFolderService.descendantIDs(of: child.id, in: sourceFolders).union([child.id])
                    let count = sourceQuestions.filter { question in
                        question.folderID.map { ids.contains($0) } ?? false
                    }.count
                    QuestionFolderTile(
                        folder: child,
                        count: count,
                        colorKey: colorKey,
                        courseName: courseName,
                        courseDisplayName: courseDisplayName,
                        source: source
                    )
                }
            }
        }
    }

    @ViewBuilder
    private func directQuestionSection(_ folder: StudyQuestionFolder) -> some View {
        SectionHeader(title: "本文件夹题目", subtitle: "\(directQuestions.count) 道")
        if directQuestions.isEmpty {
            LumenEmptyState(
                title: "这个文件夹还没有题目",
                message: "添加题目后会自动归入这个文件夹；也可以在题目详情里移动现有题目。",
                systemImage: "tray"
            )
            .lumenCard()
        } else {
            StudyQuestionNavigationList(questions: directQuestions, stats: stats, showsCourse: false)
        }
    }

    @ViewBuilder
    private var filterResults: some View {
        if displayedQuestions.isEmpty {
            LumenEmptyState(
                title: "没有匹配的题目",
                message: "搜索范围是整个来源，换个关键词或筛选条件试试。",
                systemImage: "magnifyingglass"
            )
            .lumenCard()
        } else {
            StudyQuestionNavigationList(questions: displayedQuestions, stats: stats, showsCourse: false)
        }
    }

    private func deleteFolder() {
        guard let folder else { return }
        let ids = StudyQuestionFolderService.descendantIDs(of: folder.id, in: sourceFolders).union([folder.id])
        for question in questions where (question.folderID.map { ids.contains($0) } ?? false) {
            question.folderID = folder.parentID
            question.updatedAt = .now
        }
        for candidate in folders where ids.contains(candidate.id) {
            context.delete(candidate)
        }
        try? context.save()
        dismiss()
    }
}
