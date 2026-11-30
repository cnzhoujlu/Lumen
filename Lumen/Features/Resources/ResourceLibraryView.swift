import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// MARK: - Resource library
//
// Files are copied into Application Support/Lumen/Resources on import; the
// library never depends on the original picker URL again.

struct ResourceLibraryView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast

    @Query(sort: \StudyResource.addedAt, order: .reverse) private var resources: [StudyResource]

    @State private var importPresented = false
    @State private var query = ""
    @State private var tagFilter: String?

    private var allTags: [String] {
        Array(Set(resources.flatMap(\.tags))).sorted()
    }

    private var filtered: [StudyResource] {
        resources.filter { resource in
            let matchesTag = tagFilter == nil || resource.tags.contains(tagFilter ?? "")
            let matchesQuery = query.isEmpty
                || resource.title.localizedCaseInsensitiveContains(query)
                || resource.effectiveCourseName.localizedCaseInsensitiveContains(query)
                || resource.tags.joined(separator: " ").localizedCaseInsensitiveContains(query)
            return matchesTag && matchesQuery
        }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                if !allTags.isEmpty {
                    tagRow
                }

                if resources.isEmpty {
                    LumenEmptyState(
                        title: "资料库还是空的",
                        message: "导入 PDF、课件、代码、Markdown、音视频，文件会复制到应用内，随时可打标签、记进度与笔记。",
                        systemImage: "folder.badge.plus",
                        actionTitle: "导入文件",
                        action: { importPresented = true }
                    )
                    .lumenCard()
                } else if filtered.isEmpty {
                    LumenEmptyState(title: "没有匹配的资料", message: "换一个关键词或清除标签筛选。", systemImage: "magnifyingglass")
                        .lumenCard()
                } else {
                    LazyVStack(spacing: LumenSpacing.sm) {
                        ForEach(filtered) { resource in
                            NavigationLink(value: Route.resourceDetail(resource.id)) {
                                ResourceCard(resource: resource)
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("resource.card")
                            .contextMenu {
                                Button(role: .destructive) { delete(resource) } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.xs)
            .padding(.bottom, 168)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("资料库")
        .navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, prompt: "搜索标题、课程或标签")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    importPresented = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("导入资料")
                .accessibilityIdentifier("resource.import")
            }
        }
        .fileImporter(
            isPresented: $importPresented,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            importFiles(result)
        }
    }

    private var tagRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: LumenSpacing.sm) {
                FilterChip(title: "全部", isSelected: tagFilter == nil) { tagFilter = nil }
                ForEach(allTags, id: \.self) { tag in
                    FilterChip(title: tag, isSelected: tagFilter == tag) { tagFilter = tag }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func importFiles(_ result: Result<[URL], Error>) {
        switch result {
        case .failure(let error):
            toast.show("导入失败：\(error.localizedDescription)")
        case .success(let urls):
            var imported = 0
            for url in urls {
                do {
                    let (fileName, size) = try LumenFiles.importFile(from: url)
                    let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? ""
                    let title = url.deletingPathExtension().lastPathComponent
                    let resource = StudyResource(
                        title: title.isEmpty ? url.lastPathComponent : title,
                        fileName: fileName,
                        displayName: url.lastPathComponent,
                        mimeType: mime,
                        sizeBytes: size
                    )
                    context.insert(resource)
                    imported += 1
                } catch {
                    toast.show("无法导入 \(url.lastPathComponent)")
                }
            }
            try? context.save()
            if imported > 0 {
                toast.show("已导入 \(imported) 份资料")
            }
        }
    }

    private func delete(_ resource: StudyResource) {
        LumenFiles.deleteResource(named: resource.fileName)
        context.delete(resource)
        try? context.save()
        toast.show("资料已删除")
    }
}

// MARK: - Card

struct ResourceCard: View {
    let resource: StudyResource

    var body: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: resource.kind.symbol)
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 44, height: 44)
                .background(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color.lumenAccentSoft)
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(resource.title)
                    .font(.body.weight(.medium))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)

                HStack(spacing: LumenSpacing.sm) {
                    Text(resource.kind.label)
                    if !resource.effectiveCourseName.isEmpty {
                        Text(resource.effectiveCourseName)
                    }
                    if resource.sizeBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: resource.sizeBytes, countStyle: .file))
                    }
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)

                if !resource.tags.isEmpty {
                    Text(resource.tags.map { "#\($0)" }.joined(separator: "  "))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAccent)
                        .lineLimit(1)
                }

                if resource.progressPercent > 0 {
                    LumenProgressBar(value: Double(resource.progressPercent) / 100, height: 3)
                        .padding(.top, 2)
                }
            }

            Spacer(minLength: 0)

            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(LumenSpacing.md)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .accessibilityElement(children: .combine)
    }
}
