import SwiftUI
import SwiftData
import QuickLook
import UIKit

// MARK: - Resource detail
//
// Preview (QuickLook covers PDF, Office, images, audio and video), progress,
// tags, notes, and a Markdown-style editor for text-like files.

struct ResourceDetailView: View {
    let resourceID: String

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    @Query private var resources: [StudyResource]
    @Query private var preferences: [AppPreferences]

    @State private var previewPresented = false
    @State private var showShare = false
    @State private var shareURL: URL?
    @State private var progress: Double = 0
    @State private var loaded = false
    @State private var newTag = ""
    @State private var newNote = ""
    @State private var editorPresented = false
    @State private var draftText = ""
    @State private var showDeleteConfirm = false

    private var resource: StudyResource? { resources.first { $0.id == resourceID } }

    var body: some View {
        ScrollView {
            if let resource {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    header(resource)

                    if let url = resource.fileURL {
                        previewCard(url: url)
                    } else {
                        missingFileCard
                    }

                    if resource.kind.isTextEditable {
                        editorCard(resource)
                    }

                    progressCard(resource)
                    tagsCard(resource)
                    notesCard(resource)

                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Label("删除这份资料", systemImage: "trash")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(Color.lumenCoral)
                }
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.top, LumenSpacing.xs)
                .padding(.bottom, 120)
            } else {
                LumenEmptyState(title: "资料不存在", message: "它可能已经被删除。", systemImage: "folder.badge.questionmark")
                    .lumenCard()
                    .padding(LumenSpacing.lg)
            }
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("资料")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $editorPresented) {
            MarkdownEditorView(text: $draftText) {
                guard let resource else { return }
                try? LumenFiles.writeText(draftText, to: resource.fileName)
                toast.show("正文已保存")
            }
        }
        .navigationDestination(isPresented: $previewPresented) {
            if let url = resource?.fileURL {
                QuickLookView(url: url)
                    .ignoresSafeArea(edges: .bottom)
                    .navigationTitle("阅读")
                    .navigationBarTitleDisplayMode(.inline)
            }
        }
        .sheet(isPresented: $showShare) {
            if let shareURL {
                ActivityView(items: [shareURL])
                    .ignoresSafeArea()
            }
        }
        .confirmationDialog("删除这份资料？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
            Button("删除", role: .destructive) {
                if let resource {
                    LumenFiles.deleteResource(named: resource.fileName)
                    context.delete(resource)
                    try? context.save()
                }
                dismiss()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("应用内保存的文件会一起删除。")
        }
        .onAppear(perform: load)
    }

    private func load() {
        guard !loaded, let resource else { return }
        loaded = true
        progress = Double(resource.progressPercent)
    }

    // MARK: Sections

    private func header(_ resource: StudyResource) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: resource.kind.symbol)
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(Color.lumenAccentSoft)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(resource.title)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                HStack(spacing: LumenSpacing.sm) {
                    Text(resource.kind.label)
                    if !resource.effectiveCourseName.isEmpty { Text(resource.effectiveCourseName) }
                    if resource.sizeBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: resource.sizeBytes, countStyle: .file))
                    }
                }
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                Text("导入于 \(resource.addedAt.formatted(date: .abbreviated, time: .shortened))")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer(minLength: 0)
        }
        .lumenCard()
    }

    private func previewCard(url: URL) -> some View {
        Button {
            if preferences.first?.openResourcesExternally == true {
                shareURL = url
                showShare = true
            } else {
                previewPresented = true
            }
        } label: {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: "eye")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
                VStack(alignment: .leading, spacing: 2) {
                    Text("预览文件")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                    Text("PDF / Office / 图片 / 音视频均由系统快速预览打开")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .lumenCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("resource.preview")
    }

    private var missingFileCard: some View {
        LumenEmptyState(
            title: "原文件已丢失",
            message: "文件可能已被清理。请重新导入一份。",
            systemImage: "exclamationmark.triangle"
        )
        .lumenCard()
    }

    private func editorCard(_ resource: StudyResource) -> some View {
        Button {
            draftText = LumenFiles.text(for: resource.fileName) ?? ""
            editorPresented = true
        } label: {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: "square.and.pencil")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(Color.lumenAmber)
                VStack(alignment: .leading, spacing: 2) {
                    Text("编辑正文")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                    Text("支持 Markdown 加粗、斜体、高亮与代码块，保存会写回文件")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .lumenCard()
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("resource.edit")
    }

    private func progressCard(_ resource: StudyResource) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Text("学习进度")
                    .font(.headline)
                Spacer()
                Text("\(Int(progress))%")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .monospacedDigit()
            }
            Slider(value: $progress, in: 0...100, step: 1)
                .tint(Color.lumenAccent)
            if !resource.lastPosition.isEmpty {
                Text("上次位置：\(resource.lastPosition)")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
            Button("保存进度") {
                resource.progressPercent = Int(progress)
                resource.lastOpenedAt = .now
                try? context.save()
                toast.show("进度已保存")
            }
            .buttonStyle(.bordered)
            .tint(Color.lumenAccent)
        }
        .lumenCard()
    }

    private func tagsCard(_ resource: StudyResource) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("标签")
                .font(.headline)

            if resource.tags.isEmpty {
                Text("还没有标签。给资料加上「期末」「重点」之类的标签，方便筛选。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            } else {
                ScrollView(.horizontal) {
                    HStack(spacing: LumenSpacing.sm) {
                        ForEach(resource.tags, id: \.self) { tag in
                            Button {
                                resource.tags.removeAll { $0 == tag }
                                try? context.save()
                            } label: {
                                HStack(spacing: 4) {
                                    Text("#\(tag)")
                                    Image(systemName: "xmark")
                                        .font(.system(size: 8, weight: .bold))
                                }
                                .font(.caption.weight(.medium))
                                .foregroundStyle(Color.lumenAccent)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Capsule().fill(Color.lumenAccentSoft))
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
                    guard !tag.isEmpty, !resource.tags.contains(tag) else { return }
                    resource.tags.append(tag)
                    newTag = ""
                    try? context.save()
                }
                .buttonStyle(.bordered)
            }
        }
        .lumenCard()
    }

    private func notesCard(_ resource: StudyResource) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Text("笔记")
                    .font(.headline)
                Spacer()
                Text("\(resource.notes.count) 条")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }

            ForEach(resource.orderedNotes) { note in
                VStack(alignment: .leading, spacing: 2) {
                    Text(note.content)
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInk)
                    Text(note.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                LumenHairline()
            }

            HStack(spacing: LumenSpacing.sm) {
                TextField("写一条笔记", text: $newNote)
                    .textFieldStyle(.roundedBorder)
                Button("添加") {
                    let content = newNote.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !content.isEmpty else { return }
                    let note = ResourceNote(content: content, resource: resource)
                    context.insert(note)
                    newNote = ""
                    try? context.save()
                }
                .buttonStyle(.bordered)
            }
        }
        .lumenCard()
    }
}

// MARK: - QuickLook

struct QuickLookView: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ controller: QLPreviewController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL

        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }

        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

// MARK: - Open in another app

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

