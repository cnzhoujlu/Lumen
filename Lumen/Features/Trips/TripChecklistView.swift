import SwiftUI
import SwiftData

struct TripChecklistView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Environment(\.dismiss) private var dismiss

    let event: TripEvent

    @State private var items: [TripListItem]
    @State private var showEditor = false
    @State private var showDeleteConfirm = false

    init(event: TripEvent) {
        self.event = event
        _items = State(initialValue: event.listItems)
    }

    private var done: Int { items.filter(\.done).count }
    private var total: Int { items.count }

    private var progress: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }

    private var progressText: String {
        if total == 0 { return "还没有物品" }
        if done == 0 { return "未开始" }
        if done >= total { return "全部完成" }
        return "已收好 \(done)/\(total)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                headerCard
                if items.isEmpty {
                    LumenEmptyState(
                        title: "清单还是空的",
                        message: "添加要收拾的物品，收拾时逐项勾选，做到不重不漏。",
                        systemImage: "checklist",
                        actionTitle: "编辑清单",
                        action: { showEditor = true }
                    )
                    .lumenCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                            checklistRow(item, index: index)
                            if index < items.count - 1 {
                                LumenHairline(leading: 52)
                            }
                        }
                    }
                    .lumenCard(padding: LumenSpacing.md)
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 140)
        }
        .background(LumenBackground())
        .navigationTitle(event.title.isEmpty ? event.kindInfo.title : event.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("完成") { dismiss() }
            }
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button("编辑") { showEditor = true }
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("删除清单")
            }
        }
        .onChange(of: items) { _, newValue in
            event.listItems = newValue
            try? context.save()
        }
        .sheet(isPresented: $showEditor, onDismiss: {
            items = event.listItems
        }) {
            if let trip = event.trip {
                NavigationStack {
                    TripListEditorView(
                        trip: trip,
                        kindInfo: event.kindInfo,
                        editing: event,
                        onFinish: { showEditor = false }
                    )
                }
            }
        }
        .alert("删除这个清单？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) { deleteEvent() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复。")
        }
    }

    private var headerCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(alignment: .top, spacing: LumenSpacing.md) {
                Image(systemName: event.kindInfo.symbol)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(event.kindInfo.accentKey))
                    .frame(width: 42, height: 42)
                    .background(Circle().fill(Color.lumenAccentSoft(event.kindInfo.accentKey)))
                VStack(alignment: .leading, spacing: 3) {
                    Text(progressText)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text("\(event.trip?.title ?? "旅程") · 截止 \(LumenText.shortDate(event.startDate)) \(LumenText.timeLabel(event.startMinute))")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer(minLength: 0)
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.lumenHairline)
                    Capsule()
                        .fill(Color.lumenMint)
                        .frame(width: max(proxy.size.width * progress, 4))
                }
            }
            .frame(height: 7)
            HStack(spacing: LumenSpacing.sm) {
                Button {
                    setAllDone(true)
                } label: {
                    Label("全部勾选", systemImage: "checkmark.circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .disabled(total == 0)
                Button {
                    setAllDone(false)
                } label: {
                    Label("全部取消", systemImage: "circle")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .disabled(done == 0)
                Spacer(minLength: 0)
            }
        }
        .lumenCard()
    }

    private func checklistRow(_ item: TripListItem, index: Int) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Button {
                guard items.indices.contains(index) else { return }
                items[index].done.toggle()
            } label: {
                Image(systemName: item.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(item.done ? Color.lumenMint : Color.lumenInkTertiary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(item.done ? "取消勾选" : "勾选")

            if !item.imageFileName.isEmpty {
                TripEventPhotoView(fileName: item.imageFileName)
                    .frame(width: 40, height: 40)
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
            }

            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(item.name.isEmpty ? "未命名物品" : item.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(item.done ? Color.lumenInkTertiary : Color.lumenInk)
                        .strikethrough(item.done)
                    if item.quantity > 1 {
                        Text("×\(item.quantity)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Color.lumenAccent)
                    }
                }
                if !item.note.isEmpty {
                    Text(item.note)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                ForEach(item.fields.filter { !$0.value.isEmpty || !$0.fileName.isEmpty }) { field in
                    HStack(spacing: 4) {
                        Image(systemName: field.kind.symbol)
                            .font(.caption2)
                        Text(field.label.isEmpty ? field.kind.title : field.label)
                            .font(.caption2.weight(.semibold))
                        Text(field.value.isEmpty ? field.fileName : field.value)
                            .font(.caption2)
                            .lineLimit(1)
                    }
                    .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .opacity(item.done ? 0.72 : 1)
    }

    private func setAllDone(_ value: Bool) {
        for index in items.indices {
            items[index].done = value
        }
    }

    private func deleteEvent() {
        context.delete(event)
        try? context.save()
        toast.show("清单已删除")
        dismiss()
    }
}
