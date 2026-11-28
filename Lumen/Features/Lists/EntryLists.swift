import Foundation
import SwiftUI
import SwiftData

// MARK: - Assignments

struct AssignmentListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Assignment.dueDate) private var assignments: [Assignment]

    @State private var query = ""

    private var filtered: [Assignment] {
        guard !query.isEmpty else { return assignments }
        return assignments.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(query)
        }
    }

    private var open: [Assignment] { filtered.filter { !$0.done }.sorted { $0.dueDateTime < $1.dueDateTime } }
    private var done: [Assignment] { filtered.filter(\.done).sorted { $0.updatedAt > $1.updatedAt } }

    var body: some View {
        List {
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
                Section {
                    ForEach(open) { assignment in
                        AssignmentListRow(assignment: assignment)
                            .swipeActions(edge: .leading, allowsFullSwipe: true) {
                                Button {
                                    toggle(assignment)
                                } label: {
                                    Label("完成", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    delete(assignment)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                } header: {
                    Text("待完成 · \(open.count)")
                }

                if !done.isEmpty {
                    Section("已完成 · \(done.count)") {
                        ForEach(done) { assignment in
                            AssignmentListRow(assignment: assignment)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        toggle(assignment)
                                    } label: {
                                        Label("恢复", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.blue)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        delete(assignment)
                                    } label: {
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
        .navigationTitle("全部作业")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索作业或课程")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    AssignmentFormView()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加作业")
            }
        }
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

    private func toggle(_ assignment: Assignment) {
        withAnimation(.snappy) {
            assignment.done.toggle()
            assignment.updatedAt = .now
        }
        try? context.save()
    }

    private func delete(_ assignment: Assignment) {
        withAnimation {
            context.delete(assignment)
        }
        try? context.save()
        toast.show("作业已删除")
    }
}

private struct AssignmentListRow: View {
    let assignment: Assignment

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(assignment.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(assignment.done ? Color.lumenInkTertiary : Color.lumenInk)
                    .strikethrough(assignment.done)
                Spacer(minLength: 0)
                if assignment.source == .xuexitong {
                    SourcePill(source: .xuexitong)
                }
            }
            HStack(spacing: LumenSpacing.md) {
                if !assignment.effectiveCourseName.isEmpty {
                    MetaLabel(systemImage: "book.closed", text: assignment.effectiveCourseName)
                }
                MetaLabel(
                    systemImage: "clock",
                    text: "\(LumenText.shortDate(assignment.dueDate)) \(LumenText.timeLabel(assignment.dueMinute))",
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
        .padding(.vertical, 2)
    }
}

// MARK: - Exams

struct ExamListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Exam.date) private var exams: [Exam]

    @State private var query = ""

    private var filtered: [Exam] {
        guard !query.isEmpty else { return exams }
        return exams.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(query)
                || $0.location.localizedCaseInsensitiveContains(query)
        }
    }

    private var open: [Exam] { filtered.filter { !$0.done }.sorted { $0.startDateTime < $1.startDateTime } }
    private var finished: [Exam] { filtered.filter(\.done).sorted { $0.date > $1.date } }

    var body: some View {
        List {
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
                Section("未完成 · \(open.count)") {
                    ForEach(open) { exam in
                        ExamListRow(exam: exam)
                            .swipeActions(edge: .leading) {
                                Button {
                                    toggle(exam)
                                } label: {
                                    Label("完成", systemImage: "checkmark")
                                }
                                .tint(.green)
                            }
                            .swipeActions(edge: .trailing) {
                                Button(role: .destructive) {
                                    delete(exam)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                    }
                }
                if !finished.isEmpty {
                    Section("已完成 · \(finished.count)") {
                        ForEach(finished) { exam in
                            ExamListRow(exam: exam)
                                .swipeActions(edge: .leading) {
                                    Button {
                                        toggle(exam)
                                    } label: {
                                        Label("恢复", systemImage: "arrow.uturn.backward")
                                    }
                                    .tint(.blue)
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
        .searchable(text: $query, prompt: "搜索考试、课程或考场")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    ExamFormView()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加考试")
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

    private func delete(_ exam: Exam) {
        withAnimation { context.delete(exam) }
        try? context.save()
        toast.show("考试已删除")
    }
}

private struct ExamListRow: View {
    let exam: Exam

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(exam.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(exam.done ? Color.lumenInkTertiary : Color.lumenInk)
                    .strikethrough(exam.done)
                Spacer(minLength: 0)
                if exam.source == .xuexitong {
                    SourcePill(source: .xuexitong)
                }
            }
            HStack(spacing: LumenSpacing.md) {
                MetaLabel(systemImage: "calendar", text: LumenText.dateLabel(exam.date))
                MetaLabel(systemImage: "clock", text: LumenText.timeRange(exam.startMinute, exam.endMinute))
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
        .padding(.vertical, 2)
    }
}

// MARK: - Notices

struct NoticeListView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \Notice.createdAt, order: .reverse) private var notices: [Notice]

    @State private var query = ""

    private var filtered: [Notice] {
        guard !query.isEmpty else { return notices }
        return notices.filter {
            $0.title.localizedCaseInsensitiveContains(query)
                || $0.summary.localizedCaseInsensitiveContains(query)
        }
    }

    private var unread: [Notice] { filtered.filter { !$0.read } }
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
                                .swipeActions(edge: .leading) {
                                    Button {
                                        markRead(notice)
                                    } label: {
                                        Label("已读", systemImage: "envelope.open")
                                    }
                                    .tint(.blue)
                                }
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        delete(notice)
                                    } label: {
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
                                .swipeActions(edge: .trailing) {
                                    Button(role: .destructive) {
                                        delete(notice)
                                    } label: {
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
        .searchable(text: $query, prompt: "搜索通知")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                NavigationLink {
                    NoticeFormView()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("新建提醒")
            }
        }
    }

    private func markRead(_ notice: Notice) {
        withAnimation { notice.read = true }
        try? context.save()
    }

    private func delete(_ notice: Notice) {
        withAnimation { context.delete(notice) }
        try? context.save()
    }
}

private struct NoticeListRow: View {
    let notice: Notice

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Text(notice.title)
                    .font(.body.weight(notice.read ? .regular : .semibold))
                    .foregroundStyle(Color.lumenInk)
                UrgencyPill(level: notice.urgencyLevel)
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
        .padding(.vertical, 2)
    }

    private func timeLabel(_ date: Date) -> String {
        let minute = Calendar.current.component(.hour, from: date) * 60 + Calendar.current.component(.minute, from: date)
        return LumenText.timeLabel(minute)
    }
}
