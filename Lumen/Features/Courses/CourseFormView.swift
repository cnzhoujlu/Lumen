import Foundation
import SwiftUI
import SwiftData

// MARK: - Course form
//
// A course owns one or more meeting slots. Each slot repeats weekly inside a
// week range, optionally only on odd or even weeks — the same model the Android
// app uses, including the "multiple meeting times" switch.

struct CourseFormView: View {
    let courseID: String?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]
    @Query(sort: \PeriodSlot.index) private var periods: [PeriodSlot]
    @Query private var semesters: [Semester]

    @State private var name = ""
    @State private var teacher = ""
    @State private var colorKey = "blue"
    @State private var colorHex = ""
    @State private var slots: [SlotDraft] = []
    @State private var multiSlot = false
    @State private var didLoad = false
    @State private var showDeleteConfirm = false

    private var editingCourse: Course? {
        guard let courseID else { return nil }
        return courses.first { $0.id == courseID }
    }

    private var maxWeek: Int { semesters.active?.totalWeeks ?? 18 }
    private var periodCount: Int { max(periods.count, 1) }

    private var duplicateName: Bool {
        courses.contains {
            $0.id != courseID
                && $0.name.trimmingCharacters(in: .whitespaces).lowercased()
                    == name.trimmingCharacters(in: .whitespaces).lowercased()
        }
    }

    private var slotErrors: [String] {
        var errors: [String] = []
        for (index, slot) in slots.enumerated() {
            if slot.weekdays.isEmpty {
                errors.append("时段 \(index + 1) 还没选择上课日")
            }
            if slot.endPeriod < slot.startPeriod {
                errors.append("时段 \(index + 1) 的结束节次早于开始节次")
            }
            if slot.endWeek < slot.startWeek {
                errors.append("时段 \(index + 1) 的结束周早于开始周")
            }
        }
        let drafts = slots
        for i in drafts.indices {
            for j in (i + 1)..<max(drafts.count, i + 1) where j < drafts.count {
                if drafts[i].overlaps(drafts[j]) {
                    errors.append("时段 \(i + 1) 与时段 \(j + 1) 时间重叠")
                }
            }
        }
        return errors
    }

    private var canSave: Bool {
        !name.trimmingCharacters(in: .whitespaces).isEmpty
            && !duplicateName
            && !slots.isEmpty
            && slotErrors.isEmpty
    }

    var body: some View {
        Form {
            Section {
                TextField("课程名称", text: $name, prompt: Text("例如：高等数学"))
                TextField("任课老师", text: $teacher, prompt: Text("可选"))
            } header: {
                Text("课程信息")
            } footer: {
                if duplicateName {
                    Text("已存在同名课程。请返回课程设置，直接编辑该课程并添加上课时段。")
                        .foregroundStyle(Color.lumenCoral)
                } else {
                    Text("每个时段可以单独填写老师；留空则使用这里的默认老师。")
                }
            }

            Section {
                Toggle("多个上课时段", isOn: $multiSlot.animation(.snappy))
                if multiSlot {
                    ForEach($slots) { $slot in
                        SlotEditor(
                            slot: $slot,
                            index: slots.firstIndex(where: { $0.id == slot.id }) ?? 0,
                            maxWeek: maxWeek,
                            periodCount: periodCount,
                            canDelete: slots.count > 1
                        ) {
                            slots.removeAll { $0.id == slot.id }
                        }
                        .padding(.vertical, 4)
                    }
                    Button {
                        withAnimation(.snappy) {
                            slots.append(SlotDraft.make(periodCount: periodCount, maxWeek: maxWeek))
                        }
                    } label: {
                        Label("添加上课时段", systemImage: "plus.circle")
                    }
                    .disabled(slots.count >= 8)
                } else if !slots.isEmpty {
                    SlotEditor(
                        slot: Binding(
                            get: { slots[0] },
                            set: { slots[0] = $0 }
                        ),
                        index: 0,
                        maxWeek: maxWeek,
                        periodCount: periodCount,
                        canDelete: false,
                        onDelete: {}
                    )
                } else {
                    Button {
                        slots = [SlotDraft.make(periodCount: periodCount, maxWeek: maxWeek)]
                    } label: {
                        Label("添加上课时段", systemImage: "plus.circle")
                    }
                }

                if !slotErrors.isEmpty {
                    VStack(alignment: .leading, spacing: 2) {
                        ForEach(slotErrors, id: \.self) { error in
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.caption)
                                .foregroundStyle(Color.lumenCoral)
                        }
                    }
                }
            } header: {
                Text("上课安排")
            } footer: {
                Text("默认为单时段；可开启“多个上课时段”分别设置星期、周次、节次、教室与老师。")
            }

            Section {
                HStack(spacing: LumenSpacing.lg) {
                    ForEach(["blue", "mint", "violet"], id: \.self) { key in
                        Button {
                            colorKey = key
                        } label: {
                            Circle()
                                .fill(Color.lumenAccent(key))
                                .frame(width: 32, height: 32)
                                .overlay(
                                    Circle()
                                        .strokeBorder(Color.lumenInk.opacity(colorKey == key ? 0.9 : 0), lineWidth: 2)
                                )
                                .overlay {
                                    if colorKey == key {
                                        Image(systemName: "checkmark")
                                            .font(.caption.weight(.bold))
                                            .foregroundStyle(.white)
                                    }
                                }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(colorName(key))
                        .accessibilityAddTraits(colorKey == key ? .isSelected : [])
                    }
                    Spacer()
                }
                .padding(.vertical, 4)

                BlockColorPicker(hex: $colorHex)
                Text(colorHex.isEmpty ? "自定义颜色：未选择" : "自定义颜色：#\(colorHex)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } header: {
                Text("课程颜色")
            } footer: {
                Text("用于主页与时间线区分课程；自定义颜色优先于预设颜色。")
            }

            if editingCourse != nil {
                Section {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除这门课程", systemImage: "trash")
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editingCourse == nil ? "添加课程" : "编辑课程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
        .confirmationDialog("删除课程？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除课程", role: .destructive) { deleteCourse() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("关联的作业与考试会保留，但不再属于任何课程。")
        }
        .onAppear(perform: load)
    }

    private func colorName(_ key: String) -> String {
        switch key {
        case "mint": return "薄荷"
        case "violet": return "紫罗兰"
        default: return "蓝色"
        }
    }

    private func load() {
        guard !didLoad else { return }
        didLoad = true
        if let course = editingCourse {
            name = course.name
            teacher = course.teacher
            colorKey = course.colorKey
            colorHex = course.colorHex
            multiSlot = course.slots.count > 1
            slots = course.orderedSlots.map { SlotDraft($0) }
        }
        if slots.isEmpty {
            slots = [SlotDraft.make(periodCount: periodCount, maxWeek: maxWeek)]
        }
    }

    private func save() {
        guard canSave else { return }
        let trimmedName = name.trimmingCharacters(in: .whitespaces)
        let trimmedTeacher = teacher.trimmingCharacters(in: .whitespaces)

        let course: Course
        if let editingCourse {
            editingCourse.name = trimmedName
            editingCourse.teacher = trimmedTeacher
            editingCourse.colorKey = colorKey
            editingCourse.colorHex = colorHex
            editingCourse.updatedAt = .now
            let existingSlots = editingCourse.slots
            for slot in existingSlots { SyncTombstones.record("course_slots", id: slot.id) }
            editingCourse.slots = []
            for slot in existingSlots { context.delete(slot) }
            course = editingCourse
        } else {
            let created = Course(name: trimmedName, teacher: trimmedTeacher, colorKey: colorKey, colorHex: colorHex)
            context.insert(created)
            course = created
        }

        for draft in slots {
            let slot = CourseSlot(
                weekdays: draft.weekdays.sorted(),
                startPeriod: draft.startPeriod,
                endPeriod: draft.endPeriod,
                startWeek: draft.startWeek,
                endWeek: draft.endWeek,
                parity: draft.parity,
                room: draft.room.trimmingCharacters(in: .whitespaces),
                teacher: draft.teacher.trimmingCharacters(in: .whitespaces),
                course: course
            )
            context.insert(slot)
        }

        try? context.save()
        toast.show(editingCourse == nil ? "课程已添加" : "课程已保存")
        dismiss()
    }

    private func deleteCourse() {
        guard let course = editingCourse else { return }
        for assignment in course.assignments { assignment.course = nil }
        for exam in course.exams { exam.course = nil }
        for resource in course.resources { resource.course = nil }
        for mistake in course.mistakes { mistake.course = nil }
        SyncTombstones.record("courses", id: course.id)
        for slot in course.slots { SyncTombstones.record("course_slots", id: slot.id) }
        context.delete(course)
        try? context.save()
        toast.show("课程已删除")
        dismiss()
    }
}

// MARK: - Slot draft

struct SlotDraft: Identifiable, Hashable {
    var id = UUID()
    var weekdays: Set<Int> = []
    var startPeriod = 1
    var endPeriod = 2
    var startWeek = 1
    var endWeek = 16
    var parity: WeekParity = .all
    var room = ""
    var teacher = ""

    static func make(periodCount: Int, maxWeek: Int) -> SlotDraft {
        SlotDraft(
            weekdays: [1],
            startPeriod: 1,
            endPeriod: min(2, periodCount),
            startWeek: 1,
            endWeek: maxWeek
        )
    }

    init() {}

    init(_ slot: CourseSlot) {
        weekdays = Set(slot.weekdays)
        startPeriod = slot.startPeriod
        endPeriod = slot.endPeriod
        startWeek = slot.startWeek
        endWeek = slot.endWeek
        parity = slot.parity
        room = slot.room
        teacher = slot.teacher
    }

    init(weekdays: Set<Int>, startPeriod: Int, endPeriod: Int, startWeek: Int, endWeek: Int, parity: WeekParity = .all, room: String = "", teacher: String = "") {
        self.weekdays = weekdays
        self.startPeriod = startPeriod
        self.endPeriod = endPeriod
        self.startWeek = startWeek
        self.endWeek = endWeek
        self.parity = parity
        self.room = room
        self.teacher = teacher
    }

    func overlaps(_ other: SlotDraft) -> Bool {
        guard !weekdays.isDisjoint(with: other.weekdays) else { return false }
        guard endPeriod >= other.startPeriod, other.endPeriod >= startPeriod else { return false }
        guard endWeek >= other.startWeek, other.endWeek >= startWeek else { return false }
        if parity == .all || other.parity == .all { return true }
        return parity == other.parity
    }
}

// MARK: - Slot editor

private struct SlotEditor: View {
    @Binding var slot: SlotDraft
    let index: Int
    let maxWeek: Int
    let periodCount: Int
    let canDelete: Bool
    var onDelete: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Text("时段 \(index + 1)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Spacer()
                if canDelete {
                    Button(role: .destructive, action: onDelete) {
                        Text("删除")
                            .font(.caption.weight(.medium))
                    }
                    .buttonStyle(.plain)
                }
            }

            weekdayPicker

            HStack(spacing: LumenSpacing.md) {
                Stepper(value: $slot.startPeriod, in: 1...periodCount) {
                    Text("开始 \(slot.startPeriod) 节")
                        .font(.subheadline)
                }
                .labelsHidden()
                Text("第 \(slot.startPeriod) 节开始")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }

            HStack(spacing: LumenSpacing.md) {
                Stepper(value: $slot.endPeriod, in: min(slot.startPeriod, periodCount)...periodCount) {
                    Text("结束")
                }
                .labelsHidden()
                Text("第 \(slot.endPeriod) 节结束")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }

            HStack(spacing: LumenSpacing.md) {
                Stepper(value: $slot.startWeek, in: 1...maxWeek) {
                    Text("起始周")
                        .font(.subheadline)
                }
                .labelsHidden()
                Text("起始第 \(slot.startWeek) 周")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
            }

            HStack(spacing: LumenSpacing.md) {
                Stepper(value: $slot.endWeek, in: min(slot.startWeek, maxWeek)...maxWeek) {
                    Text("结束周")
                        .font(.subheadline)
                }
                .labelsHidden()
                Text("结束第 \(slot.endWeek) 周")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
            }

            Picker("单双周", selection: $slot.parity) {
                ForEach(WeekParity.allCases) { parity in
                    Text(parity.label).tag(parity)
                }
            }
            .pickerStyle(.segmented)

            TextField("教室", text: $slot.room, prompt: Text("该时段的教室，可留空"))
                .textFieldStyle(.roundedBorder)

            TextField("该时段老师", text: $slot.teacher, prompt: Text("留空则使用课程默认老师"))
                .textFieldStyle(.roundedBorder)
        }
        .padding(LumenSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurfaceAlt)
        )
        .onChange(of: slot.startPeriod) { _, newValue in
            if slot.endPeriod < newValue { slot.endPeriod = newValue }
        }
        .onChange(of: slot.startWeek) { _, newValue in
            if slot.endWeek < newValue { slot.endWeek = newValue }
        }
    }

    private var weekdayPicker: some View {
        HStack(spacing: 6) {
            ForEach(1...7, id: \.self) { day in
                Button {
                    if slot.weekdays.contains(day) {
                        slot.weekdays.remove(day)
                    } else {
                        slot.weekdays.insert(day)
                    }
                } label: {
                    Text(LumenText.weekdays[day - 1].replacingOccurrences(of: "周", with: ""))
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(slot.weekdays.contains(day) ? Color.white : Color.lumenInk)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(slot.weekdays.contains(day) ? Color.lumenAccent : Color.lumenSurface)
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(LumenText.weekdays[day - 1])
                .accessibilityAddTraits(slot.weekdays.contains(day) ? .isSelected : [])
            }
        }
    }
}
