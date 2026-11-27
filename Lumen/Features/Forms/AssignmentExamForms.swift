import Foundation
import SwiftUI
import SwiftData

// MARK: - Assignment

struct AssignmentFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var preferences: [AppPreferences]

    @State private var title = ""
    @State private var courseID: String?
    @State private var dueDate = Date()
    @State private var dueMinute = 23 * 60
    @State private var notes = ""
    @State private var reminderOffsets: [Int]?
    @State private var didLoadDefaults = false

    private var prefs: AppPreferences? { preferences.first }
    private var templates: [Int] { prefs?.assignmentTemplateMinutes ?? ReminderPreset.assignmentDefaults }
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section {
                TextField("作业名称", text: $title, prompt: Text("例如：计算机组成原理实验"))
                    .textInputAutocapitalization(.never)

                Picker("所属课程", selection: $courseID) {
                    Text("不关联课程").tag(String?.none)
                    ForEach(courses) { course in
                        Text(course.name).tag(String?.some(course.id))
                    }
                }
                .pickerStyle(.navigationLink)

                if courses.isEmpty {
                    Text("还没有本地课程。可以先在课程设置中添加，或暂时不关联课程。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            } header: {
                Text("作业信息")
            } footer: {
                Text("只记录任务本身，不读取也不保存任何题目正文。")
            }

            Section("截止时间") {
                DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                DatePicker(
                    "截止时间",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: dueMinute) },
                        set: { dueMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
            }

            Section("系统提醒") {
                ReminderOffsetsEditor(
                    title: "提醒时间",
                    value: reminderOffsets,
                    defaultOffsets: templates
                ) { reminderOffsets = $0 }
            }

            Section("备注") {
                TextField("提交方式、实验要求摘要等", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("新建作业")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
        .onAppear {
            guard !didLoadDefaults else { return }
            didLoadDefaults = true
            if dueDate < Calendar.current.startOfDay(for: .now) { dueDate = .now }
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let course = courses.first { $0.id == courseID }
        let item = Assignment(
            title: trimmed,
            courseName: course?.name ?? "",
            dueDate: dueDate,
            dueMinute: dueMinute,
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            reminderOffsets: reminderOffsets,
            course: course
        )
        context.insert(item)
        try? context.save()
        toast.show("作业已添加")
        dismiss()
    }
}

// MARK: - Exam

struct ExamFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \Course.name) private var courses: [Course]
    @Query private var preferences: [AppPreferences]

    @State private var title = ""
    @State private var courseID: String?
    @State private var location = ""
    @State private var date = Date()
    @State private var startMinute = 9 * 60
    @State private var endMinute = 11 * 60
    @State private var openBook: Bool?
    @State private var deliveryMode: ExamDeliveryMode = .offline
    @State private var scoreType: ExamScoreType = .raw
    @State private var scoreNote = ""
    @State private var notes = ""
    @State private var reminderOffsets: [Int]?

    private var prefs: AppPreferences? { preferences.first }
    private var templates: [Int] { prefs?.examTemplateMinutes ?? ReminderPreset.examDefaults }
    private var timeValid: Bool { endMinute > startMinute }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && timeValid
    }

    var body: some View {
        Form {
            Section {
                TextField("考试名称", text: $title, prompt: Text("例如：线性代数 · 期中测试"))
                Picker("所属课程", selection: $courseID) {
                    Text("不关联课程").tag(String?.none)
                    ForEach(courses) { course in
                        Text(course.name).tag(String?.some(course.id))
                    }
                }
                .pickerStyle(.navigationLink)
                TextField("考场", text: $location, prompt: Text("例如：教三 201"))
            } header: {
                Text("考试信息")
            }

            Section {
                DatePicker("考试日期", selection: $date, displayedComponents: .date)
                DatePicker(
                    "开卷",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: startMinute) },
                        set: { startMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                DatePicker(
                    "结束",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: endMinute) },
                        set: { endMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                if !timeValid {
                    Label("结束时间需晚于开始时间", systemImage: "exclamationmark.triangle")
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                }
            } header: {
                Text("考试时间")
            }

            Section("考试形式") {
                Picker("是否开卷", selection: $openBook) {
                    Text("未设置").tag(Bool?.none)
                    Text("开卷").tag(Bool?.some(true))
                    Text("闭卷").tag(Bool?.some(false))
                }
                .pickerStyle(.segmented)

                Picker("考试方式", selection: $deliveryMode) {
                    ForEach(ExamDeliveryMode.allCases) { mode in
                        Text(mode.label).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Picker("计分方式", selection: $scoreType) {
                    ForEach(ExamScoreType.allCases) { type in
                        Text(type.label).tag(type)
                    }
                }
                .pickerStyle(.menu)

                TextField("计分说明", text: $scoreNote, prompt: Text("例如：平时 30% + 期末 70%"))
            }

            Section("系统提醒") {
                ReminderOffsetsEditor(
                    title: "提醒时间",
                    value: reminderOffsets,
                    defaultOffsets: templates
                ) { reminderOffsets = $0 }
            }

            Section("备注") {
                TextField("座位号、允许携带的物品等", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("新建考试")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") { save() }
                    .disabled(!canSave)
            }
        }
    }

    private func save() {
        guard canSave else { return }
        let course = courses.first { $0.id == courseID }
        let item = Exam(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            courseName: course?.name ?? "",
            date: date,
            startMinute: startMinute,
            endMinute: endMinute,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            reminderOffsets: reminderOffsets,
            openBook: openBook,
            deliveryMode: deliveryMode,
            scoreType: scoreType,
            scoreNote: scoreNote.trimmingCharacters(in: .whitespacesAndNewlines),
            course: course
        )
        context.insert(item)
        try? context.save()
        toast.show("考试已添加")
        dismiss()
    }
}
