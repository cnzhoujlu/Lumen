import Foundation
import SwiftUI
import SwiftData

// MARK: - Schedule

struct ScheduleFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query private var preferences: [AppPreferences]

    @State private var title = ""
    @State private var location = ""
    @State private var date = Date()
    @State private var startMinute = 9 * 60
    @State private var endMinute = 10 * 60
    @State private var category: ScheduleCategory = .study
    @State private var notes = ""
    @State private var reminderOffsets: [Int]?

    private var templates: [Int] { preferences.first?.scheduleTemplateMinutes ?? ReminderPreset.scheduleDefaults }
    private var timeValid: Bool { endMinute > startMinute }
    private var canSave: Bool {
        !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && timeValid
    }

    var body: some View {
        Form {
            Section {
                TextField("名称", text: $title, prompt: Text("例如：图书馆自习"))
                TextField("地点", text: $location, prompt: Text("可选，例如：图书馆 3F"))
            } header: {
                Text("日程信息")
            }

            Section {
                DatePicker("日期", selection: $date, displayedComponents: .date)
                DatePicker(
                    "开始",
                    selection: Binding(
                        get: { TimeFields.date(forMinute: startMinute) },
                        set: {
                            startMinute = TimeFields.minute(from: $0)
                            if endMinute <= startMinute {
                                endMinute = min(startMinute + 60, 23 * 60 + 59)
                            }
                        }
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
                Text("时间")
            }

            Section {
                Picker("类型", selection: $category) {
                    ForEach(ScheduleCategory.allCases) { item in
                        Label(item.label, systemImage: item.symbol).tag(item)
                    }
                }
                .pickerStyle(.menu)
            } header: {
                Text("日程类型")
            } footer: {
                Text("学习、讲座、缴费、聚会与用餐会在时间线上用不同颜色区分。")
            }

            Section("系统提醒") {
                ReminderOffsetsEditor(
                    title: "提醒时间",
                    value: reminderOffsets,
                    defaultOffsets: templates
                ) { reminderOffsets = $0 }
            }

            Section("备注") {
                TextField("需要带的东西、目标等", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("新建日程")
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
        let item = ScheduleItem(
            title: title.trimmingCharacters(in: .whitespacesAndNewlines),
            date: date,
            startMinute: startMinute,
            endMinute: endMinute,
            location: location.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
            category: category,
            reminderOffsets: reminderOffsets
        )
        context.insert(item)
        try? context.save()
        toast.show("日程已添加")
        dismiss()
    }
}

// MARK: - Notice

struct NoticeFormView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query private var preferences: [AppPreferences]

    @State private var title = ""
    @State private var summary = ""
    @State private var urgency = 1
    @State private var hasDeadline = true
    @State private var deadlineDate = Date()
    @State private var deadlineMinute = 18 * 60
    @State private var reminderOffsets: [Int]?

    private var templates: [Int] { preferences.first?.noticeTemplateMinutes ?? ReminderPreset.noticeDefaults }
    private var canSave: Bool { !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    var body: some View {
        Form {
            Section("通知信息") {
                TextField("标题", text: $title, prompt: Text("例如：选课系统开放"))
                TextField("摘要", text: $summary, prompt: Text("一句话说明要做什么"), axis: .vertical)
                    .lineLimit(2...4)

                Picker("紧迫度", selection: $urgency) {
                    Text("普通").tag(1)
                    Text("重要").tag(2)
                    Text("紧急").tag(3)
                }
                .pickerStyle(.segmented)
            }

            Section {
                Toggle("设置截止时间", isOn: $hasDeadline)
                if hasDeadline {
                    DatePicker("截止日期", selection: $deadlineDate, displayedComponents: .date)
                    DatePicker(
                        "截止时间",
                        selection: Binding(
                            get: { TimeFields.date(forMinute: deadlineMinute) },
                            set: { deadlineMinute = TimeFields.minute(from: $0) }
                        ),
                        displayedComponents: .hourAndMinute
                    )
                }
            } header: {
                Text("截止时间")
            } footer: {
                Text("关闭后，这条通知只会出现在通知模块，不进主页倒计时。")
            }

            Section("系统提醒") {
                if hasDeadline {
                    ReminderOffsetsEditor(
                        title: "提醒时间",
                        value: reminderOffsets,
                        defaultOffsets: templates
                    ) { reminderOffsets = $0 }
                } else {
                    Text("没有截止时间时不会安排提醒。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }

            Section {
                Text("相同截止时间下：普通 < 作业 < 重要 < 考试 < 紧急。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("新建提醒")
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
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let item = Notice(
            title: trimmed,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            deadlineDate: hasDeadline ? deadlineDate : nil,
            deadlineMinute: hasDeadline ? deadlineMinute : nil,
            urgencyLevel: urgency,
            reminderOffsets: hasDeadline ? reminderOffsets : nil
        )
        context.insert(item)
        try? context.save()
        toast.show("通知已添加")
        dismiss()
    }
}
