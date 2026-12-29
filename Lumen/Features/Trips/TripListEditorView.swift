import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import UIKit
import Foundation

struct TripListEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \TripEvent.startDate) private var allEvents: [TripEvent]

    let trip: Trip
    let kindInfo: TripEventKindInfo
    let editing: TripEvent?
    var onFinish: (() -> Void)?

    @State private var title: String
    @State private var dueDate: Date
    @State private var dueMinute: Int
    @State private var listItems: [TripListItem]
    @State private var notes: String

    init(trip: Trip, kindInfo: TripEventKindInfo, editing: TripEvent? = nil, onFinish: (() -> Void)? = nil) {
        self.trip = trip
        self.kindInfo = kindInfo
        self.editing = editing
        self.onFinish = onFinish
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let defaultDate = min(max(today, calendar.startOfDay(for: trip.startDate)), calendar.startOfDay(for: trip.endDate))
        _title = State(initialValue: editing?.title ?? kindInfo.title)
        _dueDate = State(initialValue: editing?.startDate ?? defaultDate)
        _dueMinute = State(initialValue: editing?.startMinute ?? 21 * 60)
        _listItems = State(initialValue: editing?.listItems ?? [])
        _notes = State(initialValue: editing?.notes ?? "")
    }

    private var templates: [TripEvent] {
        allEvents.filter {
            $0.kindRaw == kindInfo.rawValue && $0.id != editing?.id && !$0.listItems.isEmpty
        }
    }

    private var supportsCustomFields: Bool {
        kindInfo.rawValue == "customList" || kindInfo.rawValue == "shoppingList"
    }

    var body: some View {
        Form {
            Section("清单信息") {
                TextField("清单标题", text: $title, prompt: Text(kindInfo.title))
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

            if !templates.isEmpty {
                Section {
                    Menu {
                        ForEach(templates) { template in
                            Button("\(template.title) · \(template.trip?.title ?? "旅程")") {
                                applyTemplate(template)
                            }
                        }
                    } label: {
                        Label("套用已有清单", systemImage: "doc.on.doc")
                    }
                } header: {
                    Text("快速开始")
                } footer: {
                    Text("会复制原有清单的物品与自定义字段，但不会复制勾选状态。")
                }
            }

            Section {
                ForEach(Array(listItems.enumerated()), id: \.element.id) { index, item in
                    TripListItemEditorRow(
                        item: binding(for: item.id),
                        allowCustomFields: supportsCustomFields,
                        onDelete: { removeItem(item) }
                    )
                    if index < listItems.count - 1 {
                        LumenHairline(leading: 0)
                    }
                }
                if listItems.count < 500 {
                    Button {
                        listItems.append(makeNewItem())
                    } label: {
                        Label("添加物品", systemImage: "plus.circle")
                    }
                } else {
                    Text("已达到 500 项上限")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            } header: {
                HStack {
                    Text("清单项")
                    Spacer()
                    Text("\(listItems.count)/500")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            } footer: {
                Text(supportsCustomFields
                     ? "清单项可以添加位置、链接、图片、文件等自定义字段；自定义清单尤其适合记录复杂信息。"
                     : "物品可以设置数量、备注和图片。")
            }

            Section("备注") {
                TextField("补充说明", text: $notes, axis: .vertical)
                    .lineLimit(3...6)
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "新建\(kindInfo.title)" : "编辑\(kindInfo.title)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
            }
        }
    }

    private func binding(for id: String) -> Binding<TripListItem> {
        Binding(
            get: {
                listItems.first(where: { $0.id == id }) ?? TripListItem()
            },
            set: { newValue in
                guard let index = listItems.firstIndex(where: { $0.id == id }) else { return }
                listItems[index] = newValue
            }
        )
    }

    private func removeItem(_ item: TripListItem) {
        listItems.removeAll { $0.id == item.id }
    }

    private func makeNewItem() -> TripListItem {
        var item = TripListItem()
        if kindInfo.rawValue == "shoppingList" {
            var budget = TripListField()
            budget.kind = .text
            budget.label = "预算"
            var place = TripListField()
            place.kind = .location
            place.label = "购买地点"
            var link = TripListField()
            link.kind = .link
            link.label = "商品链接"
            item.fields = [budget, place, link]
        }
        return item
    }

    private func applyTemplate(_ template: TripEvent) {
        listItems = template.listItems.map { item in
            var copy = item
            copy.id = UUID().uuidString
            copy.done = false
            copy.fields = copy.fields.map { field in
                var copied = field
                copied.id = UUID().uuidString
                return copied
            }
            return copy
        }
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            title = template.title
        }
    }

    private func save() {
        let calendar = Calendar.current
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? kindInfo.title : cleanTitle
        let finalDate = calendar.startOfDay(for: dueDate)
        let finalEndMinute = min(dueMinute + 30, 24 * 60)

        let target: TripEvent
        if let editing {
            target = editing
        } else {
            target = TripEvent(
                title: finalTitle,
                kind: kindInfo.kind,
                startDate: finalDate,
                startMinute: dueMinute,
                endDate: finalDate,
                endMinute: finalEndMinute,
                isAllDay: false,
                listItems: listItems,
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                trip: trip
            )
            context.insert(target)
        }

        if editing != nil {
            target.title = finalTitle
            target.kind = kindInfo.kind
            target.startDate = finalDate
            target.startMinute = dueMinute
            target.endDate = finalDate
            target.endMinute = finalEndMinute
            target.isAllDay = false
            target.listItems = listItems
            target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            target.updatedAt = .now
        }

        try? context.save()
        toast.show(editing == nil ? "\(kindInfo.title)已创建" : "\(kindInfo.title)已更新")
        if let onFinish {
            onFinish()
        } else {
            dismiss()
        }
    }
}

// MARK: - List item editor

private struct TripListItemEditorRow: View {
    @Binding var item: TripListItem
    let allowCustomFields: Bool
    var onDelete: () -> Void

    @State private var photoItem: PhotosPickerItem?

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: LumenSpacing.sm) {
                TextField("物品名称", text: $item.name, prompt: Text("例如：护照"))
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "minus.circle")
                }
                .buttonStyle(.plain)
            }
            HStack(spacing: LumenSpacing.md) {
                Stepper(value: $item.quantity, in: 1...999) {
                    Text("数量 \(item.quantity)")
                        .font(.caption.weight(.semibold))
                }
                Spacer(minLength: 0)
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(item.imageFileName.isEmpty ? "添加图片" : "更换图片", systemImage: "photo")
                        .font(.caption)
                }
            }
            if !item.imageFileName.isEmpty {
                HStack(spacing: LumenSpacing.sm) {
                    TripEventPhotoView(fileName: item.imageFileName)
                        .frame(width: 52, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button("移除图片", role: .destructive) {
                        item.imageFileName = ""
                    }
                    .font(.caption)
                }
            }
            TextField("备注（品牌、规格等）", text: $item.note)
                .font(.caption)

            if allowCustomFields {
                ForEach($item.fields) { $field in
                    TripListFieldRow(field: $field) {
                        item.fields.removeAll { $0.id == field.id }
                    }
                }
                Menu {
                    ForEach(TripListFieldKind.allCases) { kind in
                        Button {
                            var field = TripListField()
                            field.kind = kind
                            item.fields.append(field)
                        } label: {
                            Label(kind.title, systemImage: kind.symbol)
                        }
                    }
                } label: {
                    Label("添加自定义字段", systemImage: "plus.circle")
                        .font(.caption)
                }
            }
        }
        .padding(.vertical, 6)
        .onChange(of: photoItem) { _, picked in
            guard let picked else { return }
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let name = LumenFiles.saveTripPhoto(image) {
                    await MainActor.run {
                        item.imageFileName = name
                        photoItem = nil
                    }
                } else {
                    await MainActor.run { photoItem = nil }
                }
            }
        }
    }
}

// MARK: - Custom field editor

private struct TripListFieldRow: View {
    @Binding var field: TripListField
    var onDelete: () -> Void

    @State private var photoItem: PhotosPickerItem?
    @State private var showFileImporter = false
    @State private var errorMessage = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: field.kind.symbol)
                    .font(.caption)
                    .foregroundStyle(Color.lumenAccent)
                TextField("字段名", text: $field.label)
                    .font(.caption.weight(.semibold))
                Button(role: .destructive, action: onDelete) {
                    Image(systemName: "minus.circle")
                        .font(.caption)
                }
                .buttonStyle(.plain)
            }

            switch field.kind {
            case .text:
                TextField("值", text: $field.value)
                    .font(.caption)
            case .link:
                TextField("URL", text: $field.value)
                    .font(.caption)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            case .location:
                TextField("位置", text: $field.value)
                    .font(.caption)
            case .image:
                if !field.fileName.isEmpty {
                    HStack(spacing: 8) {
                        TripEventPhotoView(fileName: field.fileName)
                            .frame(width: 46, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Button("移除图片", role: .destructive) {
                            field.fileName = ""
                        }
                        .font(.caption)
                    }
                }
                PhotosPicker(selection: $photoItem, matching: .images) {
                    Label(field.fileName.isEmpty ? "选择图片" : "更换图片", systemImage: "photo")
                        .font(.caption)
                }
            case .file:
                if !field.fileName.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "paperclip")
                        Text(field.fileName)
                            .font(.caption)
                            .lineLimit(1)
                        Button("移除", role: .destructive) {
                            field.fileName = ""
                        }
                        .font(.caption)
                    }
                }
                Button {
                    showFileImporter = true
                } label: {
                    Label(field.fileName.isEmpty ? "选择文件" : "更换文件", systemImage: "folder")
                        .font(.caption)
                }
            }
        }
        .padding(.vertical, 3)
        .onChange(of: photoItem) { _, picked in
            guard let picked else { return }
            Task {
                if let data = try? await picked.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let name = LumenFiles.saveTripPhoto(image) {
                    await MainActor.run {
                        field.fileName = name
                        photoItem = nil
                    }
                } else {
                    await MainActor.run { photoItem = nil }
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                if let url = urls.first, let imported = try? LumenFiles.importFile(from: url) {
                    field.fileName = imported.fileName
                }
            case .failure(let error):
                errorMessage = error.localizedDescription
            }
        }
        .alert("无法添加文件", isPresented: Binding(
            get: { !errorMessage.isEmpty },
            set: { if !$0 { errorMessage = "" } }
        )) {
            Button("好", role: .cancel) { errorMessage = "" }
        } message: {
            Text(errorMessage)
        }
    }
}
