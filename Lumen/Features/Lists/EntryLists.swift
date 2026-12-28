import Foundation
import SwiftUI
import SwiftData

// MARK: - Shared toolbar
//
// The search field sits in the navigation bar, directly left of "+", because
// `.searchable` on a grouped List hides the field until the user pulls down.

private struct EntryListToolbar: View {
    @Binding var query: String
    @Binding var sortKey: EntrySortKey
    @Binding var ascending: Bool
    let addRoute: Route
    let addLabel: String
    let searchPrompt: String

    var body: some View {
        HStack(spacing: 8) {
            InlineSearchField(text: $query, placeholder: searchPrompt)
            EntrySortMenu(key: $sortKey, ascending: $ascending)
            NavigationLink(value: addRoute) {
                Image(systemName: "plus")
                    .font(.system(size: 15, weight: .semibold))
                    .frame(width: 32, height: 32)
            }
            .accessibilityLabel(addLabel)
        }
    }
}

private func sorted<T>(
    _ items: [T],
    key: EntrySortKey,
    ascending: Bool,
    deadline: (T) -> Date,
    course: (T) -> String
) -> [T] {
    let result = items.sorted { lhs, rhs in
        let isBefore: Bool
        switch key {
        case .deadline:
            isBefore = deadline(lhs) < deadline(rhs)
        case .course:
            let comparison = course(lhs).localizedCompare(course(rhs))
            if comparison == .orderedSame {
                isBefore = deadline(lhs) < deadline(rhs)
            } else {
                isBefore = comparison == .orderedAscending
            }
        }
        return ascending ? isBefore : !isBefore
    }
    return result
}

// MARK: - Assignments

struct AssignmentListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Assignment.dueDate) private var assignments: [Assignment]
    @Query(sort: \Semester.startDate, order: .reverse) private var semesters: [Semester]
    @Query private var preferences: [AppPreferences]

    @State private var query = ""
    @AppStorage("lumen.entrySortKey") private var sortKeyRaw = "deadline"
    @AppStorage("lumen.entrySortAscending") private var ascending = true

    private var sortKey: EntrySortKey {
        EntrySortKey(rawValue: preferences.first?.entrySortKeyRaw ?? sortKeyRaw) ?? .deadline
    }
    private var sortAscending: Bool { preferences.first?.entrySortAscending ?? ascending }
    private var showCompleted: Bool { preferences.first?.showCompletedAssignments ?? false }
    @State private var editing: Assignment?

    private var filtered: [Assignment] {
        guard !query.isEmpty else { return assignments }
        return assignments.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(query)
                || $0.notes.localizedCaseInsensitiveContains(query)
        }
    }

    private var open: [Assignment] {
        sorted(filtered.filter { !$0.done }, key: sortKey, ascending: sortAscending,
               deadline: \.dueDateTime, course: \.effectiveCourseName)
    }
    private var done: [Assignment] {
        filtered.filter(\.done).sorted { $0.updatedAt > $1.updatedAt }
    }

    private var openGroups: [(String, [Assignment])] {
        Dictionary(grouping: open) { semesterName(for: $0.dueDate) }
            .sorted { $0.key < $1.key }
    }

    private var doneGroups: [(String, [Assignment])] {
        Dictionary(grouping: done) { semesterName(for: $0.dueDate) }
            .sorted { $0.key < $1.key }
    }

    private func semesterName(for date: Date) -> String {
        semesters.first(where: { semester in
            let end = Calendar.current.date(byAdding: .weekOfYear, value: semester.totalWeeks, to: semester.startDate) ?? semester.startDate
            return date >= semester.startDate && date <= end
        })?.name ?? semesters.active?.name ?? "未分学期"
    }

    var body: some View {
        List {
            Section {
                EntryInsightsCard(mode: .assignment, assignments: assignments, exams: [], schedules: [])
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            }
            if filtered.isEmpty {
                Section {
                    LumenEmptyState(
                        title: "还没有作业",
                        message: "添加作业后，主页会显示最近截止倒计时。",
                        systemImage: "checkmark.seal",
                        actionTitle: "添加作业",
                        action: nil
                    )
                    .listRowBackground(Color.lumenSurface)
                }
            } else {
                ForEach(Array(openGroups.enumerated()), id: \.offset) { pair in
                    let group = pair.element
                    Section {
                        ForEach(group.1) { assignment in
                            assignmentRow(assignment)
                        }
                    } header: {
                        Text("\(group.0) · 待完成 · \(group.1.count)")
                    }
                }

                if showCompleted, !done.isEmpty {
                    ForEach(Array(doneGroups.enumerated()), id: \.offset) { pair in
                        let group = pair.element
                        Section("\(group.0) · 已完成 · \(group.1.count)") {
                            ForEach(group.1) { assignment in
                                assignmentRow(assignment)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 132, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("全部作业")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EntryListToolbar(
                    query: $query,
                    sortKey: Binding(
                        get: { sortKey },
                        set: { newValue in
                            sortKeyRaw = newValue.rawValue
                            preferences.first?.entrySortKeyRaw = newValue.rawValue
                            try? context.save()
                        }
                    ),
                    ascending: Binding(
                        get: { sortAscending },
                        set: { newValue in
                            ascending = newValue
                            preferences.first?.entrySortAscending = newValue
                            try? context.save()
                        }
                    ),
                    addRoute: .assignmentForm,
                    addLabel: "添加作业",
                    searchPrompt: "搜索作业"
                )
            }
        }
        .sheet(item: $editing) { assignment in
            NavigationStack {
                AssignmentFormView(editing: assignment)
            }
        }
        .task {
            await LumenNotificationService.shared.refresh(context: context)
        }
        .lumenAnimate(showCompleted)
        .lumenAnimate(sortKeyRaw)
        .overlay(alignment: .bottom) {
            if !filtered.isEmpty {
                Text("\(open.count) 项待完成 · \(filtered.count) 条记录")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .padding(.horizontal, LumenSpacing.lg)
                    .padding(.vertical, 8)
                    .lumenGlass(Capsule())
                    .padding(.bottom, LumenSpacing.sm)
            }
        }
    }

    @ViewBuilder
    private func assignmentRow(_ assignment: Assignment) -> some View {
        AssignmentListRow(assignment: assignment)
            .contentShape(Rectangle())
            .onTapGesture { editing = assignment }
            .swipeActions(edge: .leading, allowsFullSwipe: !assignment.done) {
                Button { toggle(assignment) } label: {
                    Label(assignment.done ? "恢复" : "完成", systemImage: assignment.done ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(assignment.done ? .blue : .green)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { delete(assignment) } label: {
                    Label("删除", systemImage: "trash")
                }
                if !assignment.done {
                    Button { toggleHome(assignment) } label: {
                        Label(assignment.showOnHome ? "隐藏" : "显示", systemImage: assignment.showOnHome ? "eye.slash" : "eye")
                    }
                    .tint(.indigo)
                }
            }
            .contextMenu {
                Button { editing = assignment } label: {
                    Label("编辑", systemImage: "square.and.pencil")
                }
                Button { toggleHome(assignment) } label: {
                    Label(assignment.showOnHome ? "不在主页显示" : "在主页显示", systemImage: assignment.showOnHome ? "eye.slash" : "eye")
                }
                Button(role: .destructive) { delete(assignment) } label: {
                    Label("删除", systemImage: "trash")
                }
            }
    }

    private func toggle(_ assignment: Assignment) {
        withAnimation(.snappy) {
            assignment.done.toggle()
            assignment.updatedAt = .now
        }
        try? context.save()
    }

    private func toggleHome(_ assignment: Assignment) {
        assignment.showOnHome.toggle()
        try? context.save()
        toast.show(assignment.showOnHome ? "已显示在主页" : "已从主页隐藏")
    }

    private func delete(_ assignment: Assignment) {
        SyncTombstones.record("assignments", id: assignment.id)
        withAnimation { context.delete(assignment) }
        try? context.save()
        toast.show("作业已删除")
    }
}

private struct AssignmentListRow: View {
    let assignment: Assignment
    @Environment(\.lumenClock24h) private var clock24h

    var body: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(assignment.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(assignment.done ? Color.lumenInkTertiary : Color.lumenInk)
                        .strikethrough(assignment.done)
                    if !assignment.showOnHome {
                        Image(systemName: "eye.slash")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: LumenSpacing.md) {
                    if !assignment.effectiveCourseName.isEmpty {
                        MetaLabel(systemImage: "book.closed", text: assignment.effectiveCourseName)
                    }
                    MetaLabel(
                        systemImage: "clock",
                        text: "\(LumenText.shortDate(assignment.dueDate)) \(LumenText.timeLabel(assignment.dueMinute, clock24h: clock24h))",
                        tint: assignment.dueDateTime < .now && !assignment.done ? Color.lumenCoral : Color.lumenInkSecondary
                    )
                }
                if !assignment.notes.isEmpty {
                    Text(assignment.notes)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
            }

            if !assignment.done {
                RelativeDeadlineText(target: assignment.dueDateTime)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Exams

struct ExamListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Exam.date) private var exams: [Exam]
    @Query(sort: \Semester.startDate, order: .reverse) private var semesters: [Semester]
    @Query private var preferences: [AppPreferences]

    @State private var query = ""
    @AppStorage("lumen.entrySortKey") private var sortKeyRaw = "deadline"
    @AppStorage("lumen.entrySortAscending") private var ascending = true

    private var sortKey: EntrySortKey {
        EntrySortKey(rawValue: preferences.first?.entrySortKeyRaw ?? sortKeyRaw) ?? .deadline
    }
    private var sortAscending: Bool { preferences.first?.entrySortAscending ?? ascending }
    @State private var editing: Exam?

    private var filtered: [Exam] {
        guard !query.isEmpty else { return exams }
        return exams.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(query)
                || $0.location.localizedCaseInsensitiveContains(query)
        }
    }

    private var open: [Exam] {
        sorted(filtered.filter { !$0.done }, key: sortKey, ascending: sortAscending,
               deadline: \.startDateTime, course: \.effectiveCourseName)
    }
    private var finished: [Exam] { filtered.filter(\.done).sorted { $0.date > $1.date } }

    private var openGroups: [(String, [Exam])] {
        Dictionary(grouping: open) { semesterName(for: $0.date) }
            .sorted { $0.key < $1.key }
    }

    private var finishedGroups: [(String, [Exam])] {
        Dictionary(grouping: finished) { semesterName(for: $0.date) }
            .sorted { $0.key < $1.key }
    }

    private func semesterName(for date: Date) -> String {
        semesters.first(where: { semester in
            let end = Calendar.current.date(byAdding: .weekOfYear, value: semester.totalWeeks, to: semester.startDate) ?? semester.startDate
            return date >= semester.startDate && date <= end
        })?.name ?? semesters.active?.name ?? "未分学期"
    }

    var body: some View {
        List {
            Section {
                EntryInsightsCard(mode: .exam, assignments: [], exams: exams, schedules: [])
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
            }
            if filtered.isEmpty {
                Section {
                    LumenEmptyState(
                        title: "还没有考试",
                        message: "添加考试后，会显示日期、考场与倒计时。",
                        systemImage: "graduationcap",
                        actionTitle: "添加考试",
                        action: nil
                    )
                    .listRowBackground(Color.lumenSurface)
                }
            } else {
                ForEach(Array(openGroups.enumerated()), id: \.offset) { pair in
                    let group = pair.element
                    Section("\(group.0) · 未完成 · \(group.1.count)") {
                        ForEach(group.1) { exam in
                            examRow(exam)
                        }
                    }
                }
                if !finished.isEmpty {
                    ForEach(Array(finishedGroups.enumerated()), id: \.offset) { pair in
                        let group = pair.element
                        Section("\(group.0) · 已完成 · \(group.1.count)") {
                            ForEach(group.1) { exam in
                                examRow(exam)
                            }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 132, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("全部考试")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                NavigationLink(value: Route.gradebook) {
                    Label("成绩本", systemImage: "tablecells")
                        .labelStyle(.titleAndIcon)
                        .font(.caption.weight(.semibold))
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                EntryListToolbar(
                    query: $query,
                    sortKey: Binding(
                        get: { sortKey },
                        set: { newValue in
                            sortKeyRaw = newValue.rawValue
                            preferences.first?.entrySortKeyRaw = newValue.rawValue
                            try? context.save()
                        }
                    ),
                    ascending: Binding(
                        get: { sortAscending },
                        set: { newValue in
                            ascending = newValue
                            preferences.first?.entrySortAscending = newValue
                            try? context.save()
                        }
                    ),
                    addRoute: .examForm,
                    addLabel: "添加考试",
                    searchPrompt: "搜索考试"
                )
            }
        }
        .sheet(item: $editing) { exam in
            NavigationStack {
                ExamFormView(editing: exam)
            }
        }
        .task {
            ExamLifecycle.markOverdueDone(exams: exams, context: context)
            await LumenNotificationService.shared.refresh(context: context)
        }
    }

    @ViewBuilder
    private func examRow(_ exam: Exam) -> some View {
        ExamListRow(exam: exam)
            .contentShape(Rectangle())
            .onTapGesture { editing = exam }
            .swipeActions(edge: .leading, allowsFullSwipe: !exam.done) {
                Button { toggle(exam) } label: {
                    Label(exam.done ? "恢复" : "完成", systemImage: exam.done ? "arrow.uturn.backward" : "checkmark")
                }
                .tint(exam.done ? .blue : .green)
            }
            .swipeActions(edge: .trailing) {
                Button(role: .destructive) { delete(exam) } label: {
                    Label("删除", systemImage: "trash")
                }
                if !exam.done {
                    Button { toggleHome(exam) } label: {
                        Label(exam.showOnHome ? "隐藏" : "显示", systemImage: exam.showOnHome ? "eye.slash" : "eye")
                    }
                    .tint(.indigo)
                }
            }
            .contextMenu {
                Button { editing = exam } label: {
                    Label("编辑", systemImage: "square.and.pencil")
                }
                Button { toggleHome(exam) } label: {
                    Label(exam.showOnHome ? "不在主页显示" : "在主页显示", systemImage: exam.showOnHome ? "eye.slash" : "eye")
                }
                Button(role: .destructive) { delete(exam) } label: {
                    Label("删除", systemImage: "trash")
                }
            }
    }

    private func toggle(_ exam: Exam) {
        withAnimation(.snappy) {
            exam.done.toggle()
            exam.updatedAt = .now
        }
        try? context.save()
    }

    private func toggleHome(_ exam: Exam) {
        exam.showOnHome.toggle()
        try? context.save()
        toast.show(exam.showOnHome ? "已显示在主页" : "已从主页隐藏")
    }

    private func delete(_ exam: Exam) {
        SyncTombstones.record("exams", id: exam.id)
        withAnimation { context.delete(exam) }
        try? context.save()
        toast.show("考试已删除")
    }
}

private struct ExamListRow: View {
    let exam: Exam
    @Environment(\.lumenClock24h) private var clock24h

    var body: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(exam.title)
                        .font(.body.weight(.medium))
                        .foregroundStyle(exam.done ? Color.lumenInkTertiary : Color.lumenInk)
                        .strikethrough(exam.done)
                    if !exam.showOnHome {
                        Image(systemName: "eye.slash")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    Spacer(minLength: 0)
                }
                HStack(spacing: LumenSpacing.md) {
                    MetaLabel(systemImage: "calendar", text: LumenText.dateLabel(exam.date))
                    MetaLabel(systemImage: "clock", text: LumenText.timeRange(exam.startMinute, exam.endMinute, clock24h: clock24h))
                }
                if !exam.location.isEmpty || !exam.effectiveCourseName.isEmpty {
                    MetaLabel(
                        systemImage: "mappin.and.ellipse",
                        text: [exam.effectiveCourseName, exam.location].filter { !$0.isEmpty }.joined(separator: " · ")
                    )
                }
                let format = ScheduleEngine.examFormatLabel(exam)
                if !format.isEmpty {
                    Text(format)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            if !exam.done {
                RelativeDeadlineText(target: exam.startDateTime)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Notices

struct NoticeListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Notice.createdAt, order: .reverse) private var notices: [Notice]
    @Query private var preferences: [AppPreferences]

    @State private var query = ""
    @AppStorage("lumen.entrySortKey") private var sortKeyRaw = "deadline"
    @AppStorage("lumen.entrySortAscending") private var ascending = true

    private var sortKey: EntrySortKey {
        EntrySortKey(rawValue: preferences.first?.entrySortKeyRaw ?? sortKeyRaw) ?? .deadline
    }
    private var sortAscending: Bool { preferences.first?.entrySortAscending ?? ascending }
    @State private var editing: Notice?

    private var filtered: [Notice] {
        guard !query.isEmpty else { return notices }
        return notices.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.summary.localizedCaseInsensitiveContains(query)
        }
    }

    private var unread: [Notice] {
        sorted(filtered.filter { !$0.read }, key: sortKey, ascending: sortAscending,
               deadline: { $0.deadlineDateTime ?? .distantFuture }, course: { _ in "" })
    }
    private var read: [Notice] { filtered.filter(\.read) }

    var body: some View {
        List {
            if filtered.isEmpty {
                Section {
                    LumenEmptyState(
                        title: "还没有通知",
                        message: "新建带截止时间的提醒，或从通知全文里批量识别。",
                        systemImage: "bell",
                        actionTitle: "新建提醒",
                        action: nil
                    )
                    .listRowBackground(Color.lumenSurface)
                }
            } else {
                if !unread.isEmpty {
                    Section("未读 · \(unread.count)") {
                        ForEach(unread) { notice in
                            NoticeListRow(notice: notice)
                                .contentShape(Rectangle())
                                .onTapGesture { editing = notice }
                                .swipeActions(edge: .leading) {
                                    Button { markRead(notice) } label: {
                                        Label("已读", systemImage: "envelope.open")
                                    }
                                    .tint(.blue)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { delete(notice) } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                    Button { toggleHome(notice) } label: {
                                        Label(notice.showOnHome ? "隐藏" : "显示", systemImage: notice.showOnHome ? "eye.slash" : "eye")
                                    }
                                    .tint(.indigo)
                                }
                                .contextMenu {
                                    Button { editing = notice } label: {
                                        Label("编辑", systemImage: "square.and.pencil")
                                    }
                                    Button { toggleHome(notice) } label: {
                                        Label(notice.showOnHome ? "不在主页显示" : "在主页显示", systemImage: notice.showOnHome ? "eye.slash" : "eye")
                                    }
                                    Button(role: .destructive) { delete(notice) } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
                if !read.isEmpty {
                    Section("已读 · \(read.count)") {
                        ForEach(read) { notice in
                            NoticeListRow(notice: notice)
                                .contentShape(Rectangle())
                                .onTapGesture { editing = notice }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) { delete(notice) } label: {
                                        Label("删除", systemImage: "trash")
                                    }
                                }
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .contentMargins(.bottom, 132, for: .scrollContent)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("全部通知")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                EntryListToolbar(
                    query: $query,
                    sortKey: Binding(
                        get: { sortKey },
                        set: { newValue in
                            sortKeyRaw = newValue.rawValue
                            preferences.first?.entrySortKeyRaw = newValue.rawValue
                            try? context.save()
                        }
                    ),
                    ascending: Binding(
                        get: { sortAscending },
                        set: { newValue in
                            ascending = newValue
                            preferences.first?.entrySortAscending = newValue
                            try? context.save()
                        }
                    ),
                    addRoute: .noticeForm,
                    addLabel: "新建提醒",
                    searchPrompt: "搜索通知"
                )
            }
        }
        .sheet(item: $editing) { notice in
            NavigationStack {
                NoticeFormView(editing: notice)
            }
        }
    }

    private func markRead(_ notice: Notice) {
        withAnimation { notice.read = true }
        try? context.save()
    }

    private func toggleHome(_ notice: Notice) {
        notice.showOnHome.toggle()
        try? context.save()
        toast.show(notice.showOnHome ? "已显示在主页" : "已从主页隐藏")
    }

    private func delete(_ notice: Notice) {
        SyncTombstones.record("notices", id: notice.id)
        withAnimation { context.delete(notice) }
        try? context.save()
    }
}

private struct NoticeListRow: View {
    let notice: Notice

    var body: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text(notice.title)
                        .font(.body.weight(notice.read ? .regular : .semibold))
                        .foregroundStyle(Color.lumenInk)
                    UrgencyPill(level: notice.urgencyLevel)
                    if !notice.showOnHome {
                        Image(systemName: "eye.slash")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    Spacer(minLength: 0)
                    if !notice.read {
                        Circle().fill(Color.lumenAccent).frame(width: 7, height: 7)
                    }
                }
                if !notice.summary.isEmpty {
                    Text(notice.summary)
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
                HStack(spacing: LumenSpacing.md) {
                    if let deadline = notice.deadlineDateTime {
                        MetaLabel(systemImage: "hourglass", text: "截止 \(LumenText.shortDate(deadline)) \(timeLabel(deadline))")
                    }
                    Text(LumenText.relativeTime(since: notice.createdAt))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }

            if let deadline = notice.deadlineDateTime, !notice.read {
                RelativeDeadlineText(target: deadline)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(.vertical, 2)
    }

    @Environment(\.lumenClock24h) private var clock24h

    private func timeLabel(_ date: Date) -> String {
        let minute = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
        return LumenText.timeLabel(minute, clock24h: clock24h)
    }
}
