import SwiftUI
import SwiftData

// MARK: - Global search button
//
// Sits in the top-right corner of every tab root, next to the existing header
// actions. Search covers courses, assignments, exams, notices, schedules,
// mistakes and resources.

struct GlobalSearchButton: View {
    @State private var presented = false

    var body: some View {
        Button {
            presented = true
        } label: {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(Color.lumenInk)
                .frame(width: 38, height: 38)
                .background(Circle().fill(Color.lumenSurface))
                .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("全局搜索")
        .accessibilityIdentifier("global.search")
        .sheet(isPresented: $presented) {
            GlobalSearchView()
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - Global search

struct GlobalSearchView: View {
    @Environment(\.dismiss) private var dismiss

    @Query private var courses: [Course]
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var notices: [Notice]
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]
    @Query private var schedules: [ScheduleItem]

    @State private var query = ""
    @State private var editingAssignment: Assignment?
    @State private var editingExam: Exam?
    @State private var editingNotice: Notice?

    private var keyword: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchedCourses: [Course] {
        guard !keyword.isEmpty else { return [] }
        return courses.filter {
            $0.name.localizedCaseInsensitiveContains(keyword)
                || $0.teacher.localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedAssignments: [Assignment] {
        guard !keyword.isEmpty else { return [] }
        return assignments.filter {
            $0.title.localizedCaseInsensitiveContains(keyword)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(keyword)
                || $0.notes.localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedExams: [Exam] {
        guard !keyword.isEmpty else { return [] }
        return exams.filter {
            $0.title.localizedCaseInsensitiveContains(keyword)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(keyword)
                || $0.location.localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedNotices: [Notice] {
        guard !keyword.isEmpty else { return [] }
        return notices.filter {
            $0.title.localizedCaseInsensitiveContains(keyword)
                || $0.summary.localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedSchedules: [ScheduleItem] {
        guard !keyword.isEmpty else { return [] }
        return schedules.filter {
            $0.title.localizedCaseInsensitiveContains(keyword)
                || $0.location.localizedCaseInsensitiveContains(keyword)
                || $0.notes.localizedCaseInsensitiveContains(keyword)
                || $0.tags.joined(separator: " ").localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedMistakes: [Mistake] {
        guard !keyword.isEmpty else { return [] }
        return mistakes.filter {
            $0.stem.localizedCaseInsensitiveContains(keyword)
                || $0.answer.localizedCaseInsensitiveContains(keyword)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(keyword)
        }
    }

    private var matchedResources: [StudyResource] {
        guard !keyword.isEmpty else { return [] }
        return resources.filter {
            $0.title.localizedCaseInsensitiveContains(keyword)
                || $0.effectiveCourseName.localizedCaseInsensitiveContains(keyword)
                || $0.tags.joined(separator: " ").localizedCaseInsensitiveContains(keyword)
        }
    }

    private var total: Int {
        matchedCourses.count + matchedAssignments.count + matchedExams.count
            + matchedNotices.count + matchedSchedules.count + matchedMistakes.count
            + matchedResources.count
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    searchField

                    if keyword.isEmpty {
                        hint
                    } else if total == 0 {
                        LumenEmptyState(
                            title: "没有找到匹配内容",
                            message: "试试课程名、作业标题、标签或通知里的关键词。",
                            systemImage: "magnifyingglass"
                        )
                        .lumenCard()
                    } else {
                        resultSections
                    }
                }
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.top, LumenSpacing.sm)
                .padding(.bottom, 120)
            }
            .background(LumenBackground())
            .navigationTitle("全局搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
            .sheet(item: $editingAssignment) { item in
                NavigationStack { AssignmentFormView(editing: item) }
            }
            .sheet(item: $editingExam) { item in
                NavigationStack { ExamFormView(editing: item) }
            }
            .sheet(item: $editingNotice) { item in
                NavigationStack { NoticeFormView(editing: item) }
            }
        }
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkTertiary)
            TextField("搜索课程、作业、考试、通知、错题、资料…", text: $query)
                .textFieldStyle(.plain)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(Capsule().fill(Color.lumenSurfaceAlt))
        .accessibilityIdentifier("global.search.field")
    }

    private var hint: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("一个入口搜遍整个应用")
                .font(.headline)
            Text("课程、作业、考试、通知、日程、错题与资料都会以卡片形式返回，倒计时和预览照常显示。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
            HStack(spacing: 8) {
                ForEach(["高数", "截止", "期末", "会议"], id: \.self) { sample in
                    Button("#\(sample)") { query = sample }
                        .font(.caption.weight(.medium))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                        .buttonStyle(.plain)
                }
            }
        }
        .lumenCard()
    }

    @ViewBuilder
    private var resultSections: some View {
        if !matchedAssignments.isEmpty {
            section("作业 · \(matchedAssignments.count)") {
                ForEach(matchedAssignments) { item in
                    resultCard(
                        symbol: "checkmark.seal",
                        title: item.title,
                        subtitle: "\(item.effectiveCourseName) · \(LumenText.shortDate(item.dueDate)) \(LumenText.timeLabel(item.dueMinute))",
                        trailing: item.done ? nil : item.dueDateTime
                    ) {
                        editingAssignment = item
                    }
                }
            }
        }

        if !matchedExams.isEmpty {
            section("考试 · \(matchedExams.count)") {
                ForEach(matchedExams) { item in
                    resultCard(
                        symbol: "graduationcap",
                        title: item.title,
                        subtitle: [item.effectiveCourseName, item.location].filter { !$0.isEmpty }.joined(separator: " · "),
                        trailing: item.done ? nil : item.startDateTime
                    ) {
                        editingExam = item
                    }
                }
            }
        }

        if !matchedNotices.isEmpty {
            section("通知 · \(matchedNotices.count)") {
                ForEach(matchedNotices) { item in
                    resultCard(
                        symbol: "bell",
                        title: item.title,
                        subtitle: item.summary,
                        trailing: item.deadlineDateTime
                    ) {
                        editingNotice = item
                    }
                }
            }
        }

        if !matchedSchedules.isEmpty {
            section("日程 · \(matchedSchedules.count)") {
                ForEach(matchedSchedules) { item in
                    NavigationLink {
                        ScheduleFormView(editing: item)
                    } label: {
                        resultCardBody(
                            symbol: "calendar",
                            title: item.title,
                            subtitle: "\(LumenText.shortDate(item.date)) · \(LumenText.timeRange(item.startMinute, item.endMinute))",
                            trailing: nil,
                            extra: item.tags.map { "#\($0)" }.joined(separator: "  ")
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        if !matchedCourses.isEmpty {
            section("课程 · \(matchedCourses.count)") {
                ForEach(matchedCourses) { item in
                    NavigationLink {
                        CourseFormView(courseID: item.id)
                    } label: {
                        resultCardBody(
                            symbol: "book.closed",
                            title: item.name,
                            subtitle: [item.teacher, "\(item.slots.count) 节课"].filter { !$0.isEmpty }.joined(separator: " · "),
                            trailing: nil,
                            extra: nil
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        if !matchedMistakes.isEmpty {
            section("错题 · \(matchedMistakes.count)") {
                ForEach(matchedMistakes) { item in
                    NavigationLink {
                        MistakeDetailView(mistakeID: item.id)
                    } label: {
                        resultCardBody(
                            symbol: "exclamationmark.bubble",
                            title: String(item.stem.prefix(48)),
                            subtitle: [item.effectiveCourseName, item.questionType.label].filter { !$0.isEmpty }.joined(separator: " · "),
                            trailing: nil,
                            extra: nil
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }

        if !matchedResources.isEmpty {
            section("资料 · \(matchedResources.count)") {
                ForEach(matchedResources) { item in
                    NavigationLink {
                        ResourceDetailView(resourceID: item.id)
                    } label: {
                        resultCardBody(
                            symbol: item.kind.symbol,
                            title: item.title,
                            subtitle: [item.kind.label, item.effectiveCourseName].filter { !$0.isEmpty }.joined(separator: " · "),
                            trailing: nil,
                            extra: item.tags.map { "#\($0)" }.joined(separator: "  ")
                        )
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func section<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            SectionHeader(title: title)
            VStack(spacing: LumenSpacing.sm) {
                content()
            }
        }
    }

    private func resultCard(
        symbol: String,
        title: String,
        subtitle: String,
        trailing: Date?,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            resultCardBody(symbol: symbol, title: title, subtitle: subtitle, trailing: trailing, extra: nil)
        }
        .buttonStyle(.plain)
    }

    private func resultCardBody(
        symbol: String,
        title: String,
        subtitle: String,
        trailing: Date?,
        extra: String?
    ) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 36, height: 36)
                .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color.lumenAccentSoft))

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                if !subtitle.isEmpty {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
                if let extra, !extra.isEmpty {
                    Text(extra)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAccent)
                        .lineLimit(1)
                }
            }

            Spacer(minLength: 0)

            if let trailing {
                RelativeDeadlineText(target: trailing)
                    .multilineTextAlignment(.trailing)
            }
        }
        .padding(LumenSpacing.md)
        .background(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).fill(Color.lumenSurface))
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }
}
