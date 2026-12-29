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
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]

    @State private var title = ""
    @State private var courseID: String?
    @State private var dueDate = Date()
    @State private var dueMinute = 23 * 60
    @State private var dueSecond = 0
    @State private var notes = ""
    @State private var reminderOffsets: [Int]?
    @State private var showOnHome = true
    @State private var useVacationEnd = false
    @State private var linkedVacationID: String?
    @State private var vacationOriginalDueDate: Date?
    @State private var vacationOriginalDueMinute: Int?
    @State private var vacationOriginalDueSecond: Int?
    @State private var didLoadDefaults = false

    var editing: Assignment?

    init(editing: Assignment? = nil) {
        self.editing = editing
        _title = State(initialValue: editing?.title ?? "")
        _courseID = State(initialValue: editing?.course?.id)
        _dueDate = State(initialValue: editing?.dueDate ?? Date())
        _dueMinute = State(initialValue: editing?.dueMinute ?? 23 * 60)
        _dueSecond = State(initialValue: editing?.dueSecond ?? 0)
        _notes = State(initialValue: editing?.notes ?? "")
        _reminderOffsets = State(initialValue: editing?.reminderOffsets)
        _showOnHome = State(initialValue: editing?.showOnHome ?? true)
        _useVacationEnd = State(initialValue: editing?.vacationID != nil)
        _linkedVacationID = State(initialValue: editing?.vacationID)
        _vacationOriginalDueDate = State(initialValue: editing?.vacationOriginalDueDate)
        _vacationOriginalDueMinute = State(initialValue: editing?.vacationOriginalDueMinute)
        _vacationOriginalDueSecond = State(initialValue: editing?.vacationOriginalDueSecond)
    }

    private var prefs: AppPreferences? { preferences.first }
    private var templates: [Int] { prefs?.assignmentTemplateMinutes ?? ReminderPreset.assignmentDefaults }
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    /// Prefer the vacation already linked to the assignment, otherwise offer
    /// the vacation that is currently active. This keeps an already-linked
    /// assignment editable even after its holiday has ended.
    private var vacationForLink: Vacation? {
        if let linkedVacationID {
            return vacations.first { $0.id == linkedVacationID }
        }
        return vacations.first { $0.isEnabled && $0.isActive() }
    }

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
                if let vacation = vacationForLink {
                    Toggle(
                        "假期结束时提交",
                        isOn: Binding(
                            get: { useVacationEnd },
                            set: { newValue in
                                useVacationEnd = newValue
                                if newValue {
                                    if editing == nil || editing?.vacationID == nil,
                                       vacationOriginalDueDate == nil {
                                        vacationOriginalDueDate = dueDate
                                        vacationOriginalDueMinute = dueMinute
                                        vacationOriginalDueSecond = dueSecond
                                    }
                                    linkedVacationID = vacation.id
                                    dueDate = vacation.endDate
                                    dueMinute = vacation.endMinute
                                    dueSecond = 0
                                } else {
                                    if let originalDate = vacationOriginalDueDate {
                                        dueDate = originalDate
                                        dueMinute = vacationOriginalDueMinute ?? dueMinute
                                        dueSecond = vacationOriginalDueSecond ?? dueSecond
                                    }
                                    vacationOriginalDueDate = nil
                                    vacationOriginalDueMinute = nil
                                    vacationOriginalDueSecond = nil
                                    linkedVacationID = nil
                                }
                            }
                        )
                    )
                    Text("将自动关联“\(vacation.name)”的结束时间：\(vacation.endDateTime.formatted(.dateTime.year().month().day().hour().minute()))")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                DatePicker("截止日期", selection: $dueDate, displayedComponents: .date)
                    .disabled(useVacationEnd)
                DatePicker(
                    "截止时间",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: dueMinute) },
                        set: { dueMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                .disabled(useVacationEnd)
                if useVacationEnd {
                    Label("截止时间跟随假期结束时间，修改假期时会自动同步。", systemImage: "sun.max")
                        .font(.caption)
                        .foregroundStyle(Color.lumenAmber)
                }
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

            Section {
                Toggle("在主页显示倒计时", isOn: $showOnHome)
            } header: {
                Text("主页")
            } footer: {
                Text("关闭后仍会出现在全部作业中，只是不占用主页版面。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "新建作业" : "编辑作业")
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
            if editing != nil, vacationForLink == nil {
                useVacationEnd = false
                linkedVacationID = nil
                vacationOriginalDueDate = nil
                vacationOriginalDueMinute = nil
                vacationOriginalDueSecond = nil
            }
            guard editing == nil, !didLoadDefaults else { return }
            didLoadDefaults = true
            if dueDate < Calendar.current.startOfDay(for: .now) { dueDate = .now }
        }
    }

    private func save() {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let course = courses.first { $0.id == courseID }
        let vacation = useVacationEnd ? vacationForLink : nil
        let finalDueDate = vacation.map { Calendar.current.startOfDay(for: $0.endDate) } ?? dueDate
        let finalDueMinute = vacation?.endMinute ?? dueMinute
        let finalDueSecond = vacation == nil ? dueSecond : 0

        if let editing {
            editing.title = trimmed
            editing.courseName = course?.name ?? ""
            editing.course = course
            editing.dueDate = Calendar.current.startOfDay(for: finalDueDate)
            editing.dueMinute = finalDueMinute
            editing.dueSecond = finalDueSecond
            editing.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            editing.reminderOffsets = reminderOffsets
            editing.showOnHome = showOnHome
            editing.vacationID = vacation?.id
            editing.vacationOriginalDueDate = vacation == nil ? nil : vacationOriginalDueDate
            editing.vacationOriginalDueMinute = vacation == nil ? nil : vacationOriginalDueMinute
            editing.vacationOriginalDueSecond = vacation == nil ? nil : vacationOriginalDueSecond
            editing.updatedAt = .now
        } else {
            let item = Assignment(
                title: trimmed,
                courseName: course?.name ?? "",
                dueDate: finalDueDate,
                dueMinute: finalDueMinute,
                dueSecond: finalDueSecond,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                reminderOffsets: reminderOffsets,
                showOnHome: showOnHome,
                course: course,
                vacationID: vacation?.id,
                vacationOriginalDueDate: vacation == nil ? nil : vacationOriginalDueDate,
                vacationOriginalDueMinute: vacation == nil ? nil : vacationOriginalDueMinute,
                vacationOriginalDueSecond: vacation == nil ? nil : vacationOriginalDueSecond
            )
            context.insert(item)
        }
        try? context.save()
        toast.show(editing == nil ? "作业已添加" : "作业已更新")
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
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
    @Query(sort: \Vacation.startDate) private var vacations: [Vacation]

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
    @State private var showOnHome = true
    @State private var colorHex = ""
    @State private var allowReminderDuringVacation = false

    var editing: Exam?

    init(editing: Exam? = nil) {
        self.editing = editing
        _title = State(initialValue: editing?.title ?? "")
        _courseID = State(initialValue: editing?.course?.id)
        _location = State(initialValue: editing?.location ?? "")
        _date = State(initialValue: editing?.date ?? Date())
        _startMinute = State(initialValue: editing?.startMinute ?? 9 * 60)
        _endMinute = State(initialValue: editing?.endMinute ?? 11 * 60)
        _openBook = State(initialValue: editing?.openBook)
        _deliveryMode = State(initialValue: editing?.deliveryMode ?? .offline)
        _scoreType = State(initialValue: editing?.scoreType ?? .raw)
        _scoreNote = State(initialValue: editing?.scoreNote ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
        _reminderOffsets = State(initialValue: editing?.reminderOffsets)
        _showOnHome = State(initialValue: editing?.showOnHome ?? true)
        _colorHex = State(initialValue: editing?.colorHex ?? "")
        _allowReminderDuringVacation = State(initialValue: editing?.allowReminderDuringVacation ?? false)
    }

    private var prefs: AppPreferences? { preferences.first }
    private var templates: [Int] { prefs?.examTemplateMinutes ?? ReminderPreset.examDefaults }
    private var timeValid: Bool { endMinute > startMinute }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && timeValid
    }

    private var examStartDateTime: Date {
        Calendar.current.date(
            bySettingHour: startMinute / 60,
            minute: startMinute % 60,
            second: 0,
            of: date
        ) ?? date
    }

    private var vacationAffectsExamReminders: Bool {
        if vacations.contains(where: { $0.contains(dateTime: examStartDateTime) }) {
            return true
        }
        let offsets = (reminderOffsets?.isEmpty == false ? reminderOffsets : nil) ?? templates
        return offsets.contains { offset in
            guard let fire = Calendar.current.date(byAdding: .minute, value: -offset, to: examStartDateTime) else {
                return false
            }
            let effectiveFire = prefs?.deferredNotificationDate(fire) ?? fire
            return vacations.contains { $0.contains(dateTime: effectiveFire) }
        }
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
                BlockColorPicker(hex: $colorHex)
                Text(colorHex.isEmpty ? "自定义颜色：未选择" : "自定义颜色：#\(colorHex)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } header: {
                Text("时间线颜色")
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

            if vacationAffectsExamReminders {
                Section {
                    Toggle("假期期间仍提醒", isOn: $allowReminderDuringVacation)
                } header: {
                    Text("假期提醒")
                } footer: {
                    Text("假期模式下，落在假期内的考试及提醒默认静默；打开后这场考试仍会按上面的提醒时间发送通知。")
                }
            }

            Section("备注") {
                TextField("座位号、允许携带的物品等", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }

            Section {
                Toggle("在主页显示倒计时", isOn: $showOnHome)
            } header: {
                Text("主页")
            } footer: {
                Text("关闭后仍保留在全部考试里。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "新建考试" : "编辑考试")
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
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanScoreNote = scoreNote.trimmingCharacters(in: .whitespacesAndNewlines)

        if let editing {
            editing.title = cleanTitle
            editing.courseName = course?.name ?? ""
            editing.course = course
            editing.date = Calendar.current.startOfDay(for: date)
            editing.startMinute = startMinute
            editing.endMinute = endMinute
            editing.location = cleanLocation
            editing.notes = cleanNotes
            editing.reminderOffsets = reminderOffsets
            editing.openBook = openBook
            editing.deliveryMode = deliveryMode
            editing.scoreType = scoreType
            editing.scoreNote = cleanScoreNote
            editing.showOnHome = showOnHome
            editing.colorHex = colorHex
            editing.allowReminderDuringVacation = allowReminderDuringVacation
            editing.updatedAt = .now
        } else {
            let item = Exam(
                title: cleanTitle,
                courseName: course?.name ?? "",
                date: date,
                startMinute: startMinute,
                endMinute: endMinute,
                location: cleanLocation,
                notes: cleanNotes,
                reminderOffsets: reminderOffsets,
                openBook: openBook,
                deliveryMode: deliveryMode,
                scoreType: scoreType,
                scoreNote: cleanScoreNote,
                showOnHome: showOnHome,
                colorHex: colorHex,
                course: course,
                allowReminderDuringVacation: allowReminderDuringVacation
            )
            context.insert(item)
        }
        try? context.save()
        toast.show(editing == nil ? "考试已添加" : "考试已更新")
        Task {
            await LumenNotificationService.shared.refresh(context: context)
        }
        dismiss()
    }
}
