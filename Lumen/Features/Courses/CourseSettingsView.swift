import Foundation
import SwiftUI
import SwiftData

// MARK: - Course settings
//
// The single entry point for semester, period table and courses. A native
// `Form` keeps the grouping (and the inset cards) that iOS users expect.

struct CourseSettingsView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Semester.startDate) private var semesters: [Semester]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query(sort: \Course.name) private var courses: [Course]
    @Environment(\.lumenClock24h) private var clock24h

    @State private var selectedSemesterID: String?
    @State private var semesterName = ""
    @State private var startDate = Date()
    @State private var totalWeeks = 18
    @State private var didLoad = false
    @State private var showNewSemester = false

    var body: some View {
        Form {
            Section {
                if semesters.isEmpty {
                    Text("还没有学期，先新建一个学期。")
                        .foregroundStyle(Color.lumenInkSecondary)
                } else {
                    Picker("当前学期", selection: semesterSelection) {
                        ForEach(semesters) { semester in
                            Text(semester.name.isEmpty ? "未命名学期" : semester.name)
                                .tag(Optional(semester.id))
                        }
                    }
                    .onChange(of: selectedSemesterID) { _, id in
                        switchSemester(id)
                    }
                }

                TextField("学期名称", text: $semesterName)
                DatePicker("学期开始日期", selection: $startDate, displayedComponents: .date)
                Stepper(value: $totalWeeks, in: 1...30) {
                    HStack {
                        Text("总周数")
                        Spacer()
                        Text("\(totalWeeks) 周")
                            .foregroundStyle(Color.lumenInkSecondary)
                            .monospacedDigit()
                    }
                }
                Button("保存当前学期") { saveSemester() }
                    .disabled(semesterName.trimmingCharacters(in: .whitespaces).isEmpty)
                Button {
                    showNewSemester = true
                } label: {
                    Label("新建学期", systemImage: "plus.circle")
                }
            } header: {
                Text("学期")
            } footer: {
                Text("切换学期不会删除任何旧数据。下个学期直接新建一个学期，旧课程、作业、考试和记忆卡都会保留。周次从所选日期所在周的周一开始计算。")
            }

            Section {
                NavigationLink(value: Route.vacationSettings) {
                    Label("假期模式设置", systemImage: "sun.max")
                }
            } header: {
                Text("学期之间")
            } footer: {
                Text("在学期之间加入假期，按时间自动切换假期模式；假期结束时间可用于关联作业截止时间。")
            }

            Section {
                NavigationLink(value: Route.periodEditor) {
                    HStack {
                        Text("课节时间")
                        Spacer()
                        Text("\(periods.count) 节")
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                if let first = periods.first, let last = periods.last {
                    Text("\(LumenText.timeLabel(first.startMinute, clock24h: clock24h)) – \(LumenText.timeLabel(last.endMinute, clock24h: clock24h))")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            } header: {
                Text("课节时间")
            }

            Section {
                if courses.isEmpty {
                    LumenEmptyState(
                        title: "还没有课程",
                        message: "添加课程后，按周自动出现在主页与时间线。",
                        systemImage: "books.vertical"
                    )
                } else {
                    ForEach(courses) { course in
                        NavigationLink(value: Route.courseForm(course.id)) {
                            CourseRow(course: course)
                        }
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                delete(course)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
                }
                NavigationLink(value: Route.courseForm(nil)) {
                    Label("添加课程", systemImage: "plus.circle")
                }
                .accessibilityIdentifier("course.add")
            } header: {
                Text("我的课程")
            } footer: {
                Text("一门课可以有多个上课时段，分别设置星期、周次、节次与教室。课程库跨学期保留，不会被新学期覆盖。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("课程设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: load)
        .sheet(isPresented: $showNewSemester) {
            NewSemesterSheet { name, date, weeks in
                createSemester(name: name, start: date, weeks: weeks)
                showNewSemester = false
            }
            .presentationDetents([.medium])
        }
    }

    private var semesterSelection: Binding<String?> {
        Binding(
            get: { selectedSemesterID ?? semesters.active?.id },
            set: { selectedSemesterID = $0 }
        )
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        guard let semester = semesters.active else { return }
        apply(semester)
    }

    private func apply(_ semester: Semester) {
        selectedSemesterID = semester.id
        semesterName = semester.name.isEmpty ? "我的学期" : semester.name
        startDate = semester.startDate
        totalWeeks = semester.totalWeeks
    }

    private func switchSemester(_ id: String?) {
        guard let id, let semester = semesters.first(where: { $0.id == id }) else { return }
        for item in semesters {
            item.isCurrent = item.id == id
        }
        semester.updatedAt = .now
        apply(semester)
        try? context.save()
    }

    private func saveSemester() {
        let name = semesterName.trimmingCharacters(in: .whitespaces)
        if let existing = semesters.active {
            existing.name = name.isEmpty ? "未命名学期" : name
            existing.startDate = Calendar.current.startOfDay(for: startDate)
            existing.totalWeeks = totalWeeks
            existing.updatedAt = .now
        } else {
            let semester = Semester(
                name: name.isEmpty ? "未命名学期" : name,
                startDate: Calendar.current.startOfDay(for: startDate),
                totalWeeks: totalWeeks,
                isCurrent: true
            )
            context.insert(semester)
            selectedSemesterID = semester.id
        }
        try? context.save()
        toast.show("学期设置已保存")
    }

    private func createSemester(name: String, start: Date, weeks: Int) {
        for item in semesters { item.isCurrent = false }
        let semester = Semester(
            name: name.trimmingCharacters(in: .whitespaces).isEmpty ? "新学期" : name.trimmingCharacters(in: .whitespaces),
            startDate: Calendar.current.startOfDay(for: start),
            totalWeeks: weeks,
            isCurrent: true
        )
        context.insert(semester)
        apply(semester)
        try? context.save()
        toast.show("已新建并切换到新学期")
    }

    private func delete(_ course: Course) {
        SyncTombstones.record("courses", id: course.id)
        for slot in course.slots { SyncTombstones.record("course_slots", id: slot.id) }
        withAnimation {
            for assignment in course.assignments { assignment.course = nil }
            for exam in course.exams { exam.course = nil }
            for resource in course.resources { resource.course = nil }
            for mistake in course.mistakes { mistake.course = nil }
            context.delete(course)
        }
        try? context.save()
        toast.show("课程已删除")
    }
}

private struct NewSemesterSheet: View {
    let onCreate: (String, Date, Int) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var startDate = Date()
    @State private var totalWeeks = 18

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("例如：2027 春季学期", text: $name)
                    DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
                    Stepper(value: $totalWeeks, in: 1...30) {
                        LabeledContent("总周数", value: "\(totalWeeks) 周")
                    }
                } footer: {
                    Text("新学期会立即设为当前学期。原来的课程、作业、考试、日程与记忆卡不会被删除。")
                }
            }
            .navigationTitle("新建学期")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        onCreate(name, startDate, totalWeeks)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

private struct CourseRow: View {
    let course: Course

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .fill(Color.lumenAccent(course.colorKey))
                .frame(width: 5, height: 34)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(course.name)
                        .font(.body.weight(.medium))
                        .foregroundStyle(Color.lumenInk)
                    if course.source == .xuexitong {
                        SourcePill(source: .xuexitong)
                    }
                }
                if !course.teacher.isEmpty {
                    Text(course.teacher)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Text(slotSummary)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .lineLimit(2)
                if course.hasOverlappingSlots {
                    Label("时段重叠，请检查", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Color.lumenAmber)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }

    private var slotSummary: String {
        guard !course.slots.isEmpty else { return "尚未设置上课时段" }
        return course.orderedSlots.map { slot in
            "\(slot.weekdayLabel) \(slot.periodLabel)"
        }.joined(separator: "；")
    }
}

// MARK: - Period editor

struct PeriodEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Environment(\.lumenClock24h) private var clock24h

    @State private var drafts: [PeriodDraft] = []
    @State private var didLoad = false

    private var hasInvalidOrder: Bool {
        drafts.contains { $0.endMinute <= $0.startMinute }
    }

    private var hasOverlap: Bool {
        let sorted = drafts.sorted { $0.startMinute < $1.startMinute }
        for index in 1..<max(sorted.count, 1) where index < sorted.count {
            if sorted[index].startMinute < sorted[index - 1].endMinute { return true }
        }
        return false
    }

    private var canSave: Bool { !drafts.isEmpty && !hasInvalidOrder && !hasOverlap }

    var body: some View {
        Form {
            Section {
                Stepper(value: Binding(
                    get: { drafts.count },
                    set: { resize(to: $0) }
                ), in: 1...16) {
                    HStack {
                        Text("课节数")
                        Spacer()
                        Text("\(drafts.count) 节")
                            .foregroundStyle(Color.lumenInkSecondary)
                            .monospacedDigit()
                    }
                }
                Button("恢复 12 节模板") { resetToTemplate() }
            } header: {
                Text("课节数量")
            } footer: {
                Text("先定义一节课有多长，课程再选择课节范围。")
            }

            Section {
                ForEach($drafts) { $draft in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text("第 \(draft.index) 节")
                                .font(.subheadline.weight(.medium))
                            Spacer()
                            Text("\(LumenText.timeLabel(draft.startMinute, clock24h: clock24h)) – \(LumenText.timeLabel(draft.endMinute, clock24h: clock24h))")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                                .monospacedDigit()
                        }
                        HStack(spacing: LumenSpacing.md) {
                            DatePicker(
                                "开始",
                                selection: Binding(
                                    get: { TimeFields.date(forMinute: draft.startMinute) },
                                    set: { draft.startMinute = TimeFields.minute(from: $0) }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                            Text("–").foregroundStyle(Color.lumenInkSecondary)
                            DatePicker(
                                "结束",
                                selection: Binding(
                                    get: { TimeFields.date(forMinute: draft.endMinute) },
                                    set: { draft.endMinute = TimeFields.minute(from: $0) }
                                ),
                                displayedComponents: .hourAndMinute
                            )
                            .labelsHidden()
                        }
                    }
                    .padding(.vertical, 2)
                }
            } header: {
                Text("第 1–\(drafts.count) 节")
            } footer: {
                if hasInvalidOrder {
                    Text("存在结束时间早于开始时间的课节。")
                        .foregroundStyle(Color.lumenCoral)
                } else if hasOverlap {
                    Text("课节时间存在重叠，请调整后再保存。")
                        .foregroundStyle(Color.lumenCoral)
                } else {
                    Text("点击开始或结束时间进行调整。")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("课节时间")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        drafts = periods.map {
            PeriodDraft(index: $0.index, startMinute: $0.startMinute, endMinute: $0.endMinute)
        }
        if drafts.isEmpty { resetToTemplate() }
    }

    private func resize(to count: Int) {
        if count <= drafts.count {
            drafts = Array(drafts.prefix(count))
        } else {
            for index in drafts.count..<count {
                let last = drafts.last
                let start = last?.endMinute ?? (8 * 60)
                drafts.append(
                    PeriodDraft(
                        index: index + 1,
                        startMinute: start + 10,
                        endMinute: start + 55
                    )
                )
            }
        }
    }

    private func resetToTemplate() {
        drafts = LumenSeeder.defaultPeriods.enumerated().map { offset, pair in
            PeriodDraft(index: offset + 1, startMinute: pair.0, endMinute: pair.1)
        }
    }

    private func save() {
        guard canSave else { return }
        let oldIndexes = Set(periods.map(\.index))
        let newIndexes = Set(drafts.map(\.index))
        for index in oldIndexes.subtracting(newIndexes) {
            SyncTombstones.record("period_slots", id: String(index))
        }
        for period in periods { context.delete(period) }
        for draft in drafts.sorted(by: { $0.index < $1.index }) {
            context.insert(PeriodSlot(index: draft.index, startMinute: draft.startMinute, endMinute: draft.endMinute))
        }
        try? context.save()
        toast.show("课节时间已保存")
        dismiss()
    }
}

struct PeriodDraft: Identifiable, Hashable {
    var id: Int { index }
    var index: Int
    var startMinute: Int
    var endMinute: Int
}
