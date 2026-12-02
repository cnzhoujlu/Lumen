import Foundation
import SwiftUI
import SwiftData
import PhotosUI
import UIKit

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
    @State private var showDeleteConfirm = false

    // Customisation
    @State private var tags: [String] = []
    @State private var newTag = ""
    @State private var colorHex = ""
    @State private var linkURL = ""
    @State private var existingImages: [String] = []
    @State private var newImages: [UIImage] = []
    @State private var pickerItems: [PhotosPickerItem] = []

    var editing: ScheduleItem?

    init(editing: ScheduleItem? = nil) {
        self.editing = editing
        _title = State(initialValue: editing?.title ?? "")
        _location = State(initialValue: editing?.location ?? "")
        _date = State(initialValue: editing?.date ?? Date())
        _startMinute = State(initialValue: editing?.startMinute ?? 9 * 60)
        _endMinute = State(initialValue: editing?.endMinute ?? 10 * 60)
        _category = State(initialValue: editing?.category ?? .study)
        _notes = State(initialValue: editing?.notes ?? "")
        _reminderOffsets = State(initialValue: editing?.reminderOffsets)
        _tags = State(initialValue: editing?.tags ?? [])
        _colorHex = State(initialValue: editing?.colorHex ?? "")
        _linkURL = State(initialValue: editing?.linkURL ?? "")
        _existingImages = State(initialValue: editing?.imageFileNames ?? [])
    }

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
                Text("自定义颜色会覆盖类型默认色。")
            }

            Section {
                if tags.isEmpty {
                    Text("给日程加上标签，例如「会议」「实验」「运动」。列表视图会按标签分类。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                } else {
                    ScrollView(.horizontal) {
                        HStack(spacing: 8) {
                            ForEach(tags, id: \.self) { tag in
                                Button {
                                    tags.removeAll { $0 == tag }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: TagStyle.symbol(for: tag))
                                        Text(tag)
                                        Image(systemName: "xmark")
                                            .font(.system(size: 8, weight: .bold))
                                    }
                                    .font(.caption.weight(.medium))
                                    .foregroundStyle(Color.white)
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 6)
                                    .background(Capsule().fill(Color(hex: "0A84FF")))
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                HStack(spacing: LumenSpacing.sm) {
                    TextField("新标签", text: $newTag)
                        .textFieldStyle(.roundedBorder)
                    Button("添加") {
                        let tag = newTag.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !tag.isEmpty, !tags.contains(tag) else { return }
                        tags.append(tag)
                        newTag = ""
                    }
                    .buttonStyle(.bordered)
                }
            } header: {
                Text("标签")
            }

            Section {
                BlockColorPicker(hex: $colorHex)
            } header: {
                Text("时间线颜色")
            } footer: {
                Text("选中色块后，时间线里的这一日程会使用该颜色；再点一次恢复类型默认色。")
            }

            Section {
                if !existingImages.isEmpty || !newImages.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: LumenSpacing.sm) {
                            ForEach(existingImages, id: \.self) { name in
                                if let image = UIImage(contentsOfFile: LumenFiles.attachmentImageURL(name).path) {
                                    Image(uiImage: image)
                                        .resizable()
                                        .scaledToFill()
                                        .frame(width: 86, height: 86)
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .overlay(alignment: .topTrailing) {
                                            Button {
                                                existingImages.removeAll { $0 == name }
                                            } label: {
                                                Image(systemName: "xmark.circle.fill")
                                                    .foregroundStyle(.white, Color.black.opacity(0.55))
                                            }
                                            .buttonStyle(.plain)
                                            .padding(4)
                                        }
                                }
                            }
                            ForEach(Array(newImages.enumerated()), id: \.offset) { index, image in
                                Image(uiImage: image)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 86, height: 86)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .overlay(alignment: .topTrailing) {
                                        Button {
                                            newImages.remove(at: index)
                                        } label: {
                                            Image(systemName: "xmark.circle.fill")
                                                .foregroundStyle(.white, Color.black.opacity(0.55))
                                        }
                                        .buttonStyle(.plain)
                                        .padding(4)
                                    }
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }

                PhotosPicker(selection: $pickerItems, maxSelectionCount: 4, matching: .images) {
                    Label("添加照片", systemImage: "photo.on.rectangle.angled")
                }
                .onChange(of: pickerItems) { _, items in
                    Task { await loadImages(items) }
                }

                TextField("链接（可选）", text: $linkURL)
                    .keyboardType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } header: {
                Text("附件")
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

            if editing != nil {
                Section {
                    Button("删除日程", role: .destructive) {
                        showDeleteConfirm = true
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "新建日程" : "编辑日程")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("删除这条日程？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) { deleteSchedule() }
            Button("取消", role: .cancel) {}
        }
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

    private func deleteSchedule() {
        guard let editing else { return }
        SyncTombstones.record("schedules", id: editing.id)
        context.delete(editing)
        try? context.save()
        toast.show("日程已删除")
        dismiss()
    }

    private func loadImages(_ items: [PhotosPickerItem]) async {
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data) {
                newImages.append(image)
            }
        }
        pickerItems = []
    }

    private func save() {
        guard canSave else { return }
        var fileNames = existingImages
        for image in newImages {
            if let name = LumenFiles.saveAttachmentImage(image) {
                fileNames.append(name)
            }
        }

        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLocation = location.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanNotes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanLink = linkURL.trimmingCharacters(in: .whitespacesAndNewlines)

        if let editing {
            editing.title = cleanTitle
            editing.date = Calendar.current.startOfDay(for: date)
            editing.startMinute = startMinute
            editing.endMinute = endMinute
            editing.location = cleanLocation
            editing.notes = cleanNotes
            editing.category = category
            editing.reminderOffsets = reminderOffsets
            editing.tags = tags
            editing.colorHex = colorHex
            editing.imageFileNames = fileNames
            editing.linkURL = cleanLink
            editing.updatedAt = .now
        } else {
            let item = ScheduleItem(
                title: cleanTitle,
                date: date,
                startMinute: startMinute,
                endMinute: endMinute,
                location: cleanLocation,
                notes: cleanNotes,
                category: category,
                reminderOffsets: reminderOffsets,
                tags: tags,
                colorHex: colorHex,
                imageFileNames: fileNames,
                linkURL: cleanLink
            )
            context.insert(item)
        }
        try? context.save()
        toast.show(editing == nil ? "日程已添加" : "日程已更新")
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
    @State private var showOnHome = true

    var editing: Notice?

    init(editing: Notice? = nil) {
        self.editing = editing
        _title = State(initialValue: editing?.title ?? "")
        _summary = State(initialValue: editing?.summary ?? "")
        _urgency = State(initialValue: editing?.urgencyLevel ?? 1)
        _hasDeadline = State(initialValue: editing?.deadlineDate != nil)
        _deadlineDate = State(initialValue: editing?.deadlineDate ?? Date())
        _deadlineMinute = State(initialValue: editing?.deadlineMinute ?? 18 * 60)
        _reminderOffsets = State(initialValue: editing?.reminderOffsets)
        _showOnHome = State(initialValue: editing?.showOnHome ?? true)
    }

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
            Section {
                Toggle("在主页显示倒计时", isOn: $showOnHome)
            } header: {
                Text("主页")
            } footer: {
                Text("关闭后仍保留在全部通知里。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "新建提醒" : "编辑提醒")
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
        let cleanSummary = summary.trimmingCharacters(in: .whitespacesAndNewlines)

        if let editing {
            editing.title = trimmed
            editing.summary = cleanSummary
            editing.urgencyLevel = urgency
            editing.deadlineDate = hasDeadline ? deadlineDate : nil
            editing.deadlineMinute = hasDeadline ? deadlineMinute : nil
            editing.reminderOffsets = hasDeadline ? reminderOffsets : nil
            editing.showOnHome = showOnHome
            editing.updatedAt = .now
        } else {
            let item = Notice(
                title: trimmed,
                summary: cleanSummary,
                deadlineDate: hasDeadline ? deadlineDate : nil,
                deadlineMinute: hasDeadline ? deadlineMinute : nil,
                urgencyLevel: urgency,
                reminderOffsets: hasDeadline ? reminderOffsets : nil,
                showOnHome: showOnHome
            )
            context.insert(item)
        }
        try? context.save()
        toast.show(editing == nil ? "通知已添加" : "通知已更新")
        dismiss()
    }
}
