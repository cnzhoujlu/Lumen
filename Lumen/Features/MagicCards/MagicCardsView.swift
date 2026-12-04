import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import UIKit

// MARK: - MagicCards home

enum MagicCardSort: String, CaseIterable, Identifiable {
    case recent, views, importance, quizzes, mastery
    var id: String { rawValue }
    var label: String {
        switch self {
        case .recent: return "添加时间"
        case .views: return "浏览次数"
        case .importance: return "重要程度"
        case .quizzes: return "自测次数"
        case .mastery: return "掌握状况"
        }
    }
}

enum MagicCardDisplay: String, CaseIterable, Identifiable {
    case large, small, list
    var id: String { rawValue }
    var label: String {
        switch self {
        case .large: return "大卡片"
        case .small: return "小卡片"
        case .list: return "列表"
        }
    }
}

struct MagicCardsView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \MagicCard.updatedAt, order: .reverse) private var cards: [MagicCard]
    @Query(sort: \Course.name) private var courses: [Course]

    @State private var search = ""
    @State private var sort: MagicCardSort = .recent
    @State private var display: MagicCardDisplay = .large
    @State private var selectedCourse = "all"
    @State private var selectedTags: Set<String> = []
    @State private var showFilter = false
    @State private var showEditor = false
    @State private var editingCard: MagicCard?
    @State private var selectedCard: MagicCard?
    @State private var showManagement = false
    @State private var showAIImport = false
    @State private var showSelfTest = false
    @State private var showPlaza = false
    @State private var showFileImporter = false
    @State private var importedFile: MagicImportedFile?
    @State private var showSearch = false

    private var isPad: Bool { sizeClass == .regular }

    private var allTags: [String] {
        Array(Set(cards.flatMap(\.tags))).sorted()
    }

    private var recent: [MagicCard] {
        Array(cards.sorted { $0.createdAt > $1.createdAt }.prefix(10))
    }

    private var filtered: [MagicCard] {
        var items = cards
        if selectedCourse != "all" {
            items = items.filter { $0.courseName == selectedCourse }
        }
        if !selectedTags.isEmpty {
            items = items.filter { !selectedTags.isDisjoint(with: Set($0.tags)) }
        }
        let keyword = search.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !keyword.isEmpty {
            items = items.filter { card in
                ([card.title, card.summary, card.content, card.courseName] + card.tags)
                    .joined(separator: " ")
                    .lowercased()
                    .contains(keyword)
            }
        }
        switch sort {
        case .recent: return items.sorted { $0.createdAt > $1.createdAt }
        case .views: return items.sorted { $0.viewCount > $1.viewCount }
        case .importance: return items.sorted { $0.importance > $1.importance }
        case .quizzes: return items.sorted { $0.quizCount > $1.quizCount }
        case .mastery: return items.sorted { $0.mastery > $1.mastery }
        }
    }

    var body: some View {
        Group {
            if isPad {
                NavigationSplitView {
                    libraryScroll
                        .navigationSplitViewColumnWidth(min: 360, ideal: 440, max: 560)
                } detail: {
                    detailPane
                }
            } else {
                libraryScroll
            }
        }
        .background(LumenBackground())
        .navigationTitle("MagicCards")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    showAIImport = true
                } label: {
                    Image(systemName: "icloud.and.arrow.down.fill")
                }
                .accessibilityLabel("AI 辅助导入")

                Button {
                    showManagement = true
                } label: {
                    Image(systemName: "folder.badge.gearshape")
                }
                .accessibilityLabel("卡片管理")

                Button {
                    showFileImporter = true
                } label: {
                    Image(systemName: "document.badge.arrow.up")
                }
                .accessibilityLabel("从文件导入")

                Button {
                    editingCard = nil
                    showEditor = true
                } label: {
                    Image(systemName: "plus.app.fill")
                }
                .accessibilityLabel("添加卡片")
            }
        }
        .safeAreaInset(edge: .bottom) {
            magicTabBar
        }
        .sheet(isPresented: $showEditor) {
            MagicCardEditor(card: editingCard, courses: courses, allCards: cards) { saved in
                if let editingCard {
                    apply(saved, to: editingCard)
                } else {
                    context.insert(saved)
                }
                try? context.save()
                showEditor = false
                toast.show("卡片已保存")
            }
            .presentationDetents([.large])
        }
        .sheet(item: phoneSelectedCard) { card in
            MagicCardDetailView(card: card) {
                delete(card)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showManagement) {
            MagicCardManagementView(cards: cards)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showSelfTest) {
            MagicSelfTestView(cards: cards)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showAIImport) {
            MagicAIImportView(courses: courses)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showPlaza) {
            MagicCardPlazaView()
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showFilter) {
            MagicCardFilterView(courses: courses, tags: allTags, selectedCourse: $selectedCourse, selectedTags: $selectedTags)
                .presentationDetents([.medium])
        }
        .sheet(isPresented: $showSearch) {
            MagicCardSearchSheet(cards: cards) { card in
                if isPad {
                    selectedCard = card
                } else {
                    selectedCard = card
                }
                showSearch = false
            }
            .presentationDetents([.medium, .large])
        }
        .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.plainText, .pdf, .image, .data], allowsMultipleSelection: false) { result in
            handleFileImport(result)
        }
        .sheet(item: $importedFile) { file in
            MagicFileImportReview(file: file, courses: courses) {
                importedFile = nil
            }
        }
    }

    private var libraryScroll: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                if !recent.isEmpty {
                    recentSection
                }
                allCardsHeader
                courseSwitcher
                cardsContent
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.sm)
            .padding(.bottom, 140)
            .frame(maxWidth: 1180)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
    }

    private var detailPane: some View {
        Group {
            if let selectedCard {
                MagicCardDetailView(card: selectedCard) {
                    delete(selectedCard)
                    self.selectedCard = nil
                }
            } else {
                VStack(spacing: LumenSpacing.md) {
                    Image(systemName: "rectangle.stack")
                        .font(.system(size: 44))
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text("选择一张卡片查看详情")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text("左侧可以继续筛选、搜索和管理卡片。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(LumenBackground())
            }
        }
    }

    private var phoneSelectedCard: Binding<MagicCard?> {
        Binding(
            get: { isPad ? nil : selectedCard },
            set: { selectedCard = $0 }
        )
    }

    private func delete(_ card: MagicCard) {
        MagicCardBackground.deleteFiles(of: card)
        context.delete(card)
        try? context.save()
        toast.show("卡片已删除")
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("MagicCards")
                .font(.system(size: isPad ? 36 : 30, weight: .bold))
                .foregroundStyle(Color.lumenInk)
            Text("记得住 看得见")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var recentSection: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Text("最近添加").font(.headline)
                Spacer()
            }

            ScrollView(.horizontal) {
                HStack(spacing: LumenSpacing.md) {
                    ForEach(recent) { card in
                        Button {
                            selectedCard = card
                        } label: {
                            MagicCardTile(card: card, size: .recent)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 4)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var allCardsHeader: some View {
        HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 2) {
                Text("全部卡片").font(.headline)
                Text("共 \(cards.count) 张 · 更新于 \(cards.first?.updatedAt.formatted(date: .abbreviated, time: .shortened) ?? "—")")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer()
            Menu {
                ForEach(MagicCardSort.allCases) { option in
                    Button {
                        sort = option
                    } label: {
                        if sort == option { Label(option.label, systemImage: "checkmark") } else { Text(option.label) }
                    }
                }
            } label: {
                Label(sort.label, systemImage: "arrow.up.arrow.down")
                    .font(.caption)
            }
            Menu {
                ForEach(MagicCardDisplay.allCases) { option in
                    Button {
                        display = option
                    } label: {
                        if display == option { Label(option.label, systemImage: "checkmark") } else { Text(option.label) }
                    }
                }
            } label: {
                Label(display.label, systemImage: "rectangle.grid.1x2")
                    .font(.caption)
            }
        }
    }

    private var courseSwitcher: some View {
        HStack(spacing: 8) {
            ScrollView(.horizontal) {
                HStack(spacing: 6) {
                    courseChip("全部", value: "all")
                    ForEach(courses) { course in
                        courseChip(course.name, value: course.name)
                    }
                }
            }
            .scrollIndicators(.hidden)

            Button { showFilter = true } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.caption.weight(.semibold))
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Color.lumenSurface))
                    .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("筛选器")
        }
    }

    private func courseChip(_ title: String, value: String) -> some View {
        Button {
            selectedCourse = value
        } label: {
            Text(title)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 11)
                .padding(.vertical, 7)
                .background(Capsule().fill(selectedCourse == value ? Color.lumenAccent : Color.lumenSurface))
                .foregroundStyle(selectedCourse == value ? .white : Color.lumenInkSecondary)
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private var cardsContent: some View {
        if filtered.isEmpty {
            LumenEmptyState(
                title: cards.isEmpty ? "还没有卡片" : "没有匹配的卡片",
                message: cards.isEmpty ? "添加第一张知识卡片，或从文件、AI Prompt 导入。" : "换一个关键词或筛选条件。",
                systemImage: "rectangle.stack"
            )
            .lumenCard()
        } else if display == .list {
            LazyVStack(spacing: LumenSpacing.sm) {
                ForEach(filtered) { card in
                    Button {
                        selectedCard = card
                    } label: {
                        MagicCardListRow(card: card)
                    }
                    .buttonStyle(.plain)
                }
            }
        } else {
            let columns = Array(repeating: GridItem(.flexible(), spacing: LumenSpacing.md), count: isPad ? (display == .small ? 4 : 3) : (display == .small ? 2 : 1))
            LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                ForEach(filtered) { card in
                    Button {
                        selectedCard = card
                    } label: {
                        MagicCardTile(card: card, size: display == .small ? .small : .large)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var magicTabBar: some View {
        HStack(spacing: 4) {
            magicTab("卡片库", icon: "tray.full", active: true) {}
            magicTab("自测", icon: "person.fill.questionmark", active: false) { showSelfTest = true }
            magicTab("卡片广场", icon: "network", active: false) { showPlaza = true }
            Button {
                showSearch = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.lumenInk)
                    .frame(width: 48, height: 44)
                    .background(Circle().fill(Color.lumenSurface))
            }
            .buttonStyle(.plain)
            .accessibilityLabel("搜索")
        }
        .padding(6)
        .background(.ultraThinMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.bottom, 4)
    }

    private func magicTab(_ title: String, icon: String, active: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 2) {
                Image(systemName: icon).font(.system(size: 17, weight: .semibold))
                Text(title).font(.system(size: 10, weight: .medium))
            }
            .foregroundStyle(active ? Color.lumenAccent : Color.lumenInkSecondary)
            .frame(maxWidth: .infinity, minHeight: 44)
            .background(
                Capsule().fill(active ? Color.lumenAccentSoft : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索卡片内容", text: $search)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !search.isEmpty {
                Button { search = "" } label: { Image(systemName: "xmark.circle.fill") }
                    .foregroundStyle(Color.lumenInkTertiary)
                    .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(.ultraThinMaterial)
        .background(RoundedRectangle(cornerRadius: 15, style: .continuous).fill(Color.lumenSurface.opacity(0.9)))
        .overlay(RoundedRectangle(cornerRadius: 15, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.bottom, 8)
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url) else {
            toast.show("无法读取文件")
            return
        }
        let ext = url.pathExtension.lowercased()
        if ext == "json" {
            importedFile = MagicImportedFile(name: url.lastPathComponent, data: data, kind: .json)
        } else if ["png", "jpg", "jpeg", "heic", "webp"].contains(ext) {
            importedFile = MagicImportedFile(name: url.lastPathComponent, data: data, kind: .image)
        } else if ext == "md" || ext == "markdown" || ext == "txt" {
            importedFile = MagicImportedFile(name: url.lastPathComponent, data: data, kind: .markdown)
        } else {
            importedFile = MagicImportedFile(name: url.lastPathComponent, data: data, kind: .document)
        }
    }

    private func apply(_ saved: MagicCard, to card: MagicCard) {
        card.title = saved.title
        card.summary = saved.summary
        card.content = saved.content
        card.courseName = saved.courseName
        card.tags = saved.tags
        card.icon = saved.icon
        card.importance = saved.importance
        card.backgroundKind = saved.backgroundKind
        card.backgroundValue = saved.backgroundValue
        card.backgroundImageName = saved.backgroundImageName
        card.attachmentNames = saved.attachmentNames
        card.questions = saved.questions
        card.quizTargetCount = saved.quizTargetCount
        card.sourceTitle = saved.sourceTitle
        card.chapter = saved.chapter
        card.page = saved.page
        card.sourceURL = saved.sourceURL
        card.reviewDate = saved.reviewDate
        card.isFavorite = saved.isFavorite
        card.isPinned = saved.isPinned
        card.relatedCardIDs = saved.relatedCardIDs
        card.secondaryTitle = saved.secondaryTitle
        card.secondaryContent = saved.secondaryContent
        card.formulaMode = saved.formulaMode
        card.updatedAt = .now
    }
}

// MARK: - Card visuals

struct MagicCardBackground: View {
    let card: MagicCard

    static func deleteFiles(of card: MagicCard) {
        if !card.backgroundImageName.isEmpty {
            LumenFiles.deleteMagicFile(named: card.backgroundImageName)
        }
        for name in card.attachmentNames {
            LumenFiles.deleteMagicFile(named: name)
        }
    }

    private var colors: [Color] {
        switch card.backgroundValue {
        case "mint": return [Color.lumenMint, Color.lumenAccent]
        case "violet": return [Color.lumenViolet, Color.lumenAccent]
        case "amber": return [Color.lumenAmber, Color.lumenCoral]
        case "coral": return [Color.lumenCoral, Color.lumenAmber]
        default: return [Color.lumenAccent, Color.lumenViolet]
        }
    }

    var body: some View {
        Group {
            if card.backgroundKind == "image", !card.backgroundImageName.isEmpty,
               let image = UIImage(contentsOfFile: LumenFiles.magicURL(card.backgroundImageName).path) {
                Image(uiImage: image).resizable().scaledToFill()
            } else if card.backgroundKind == "color" {
                Color.lumenAccent(card.backgroundValue)
            } else {
                LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            }
        }
    }
}

private enum MagicTileSize: Equatable { case recent, large, small }

private struct MagicCardTile: View {
    let card: MagicCard
    let size: MagicTileSize

    private var height: CGFloat {
        switch size {
        case .recent: return 150
        case .large: return 190
        case .small: return 146
        }
    }

    var body: some View {
        ZStack(alignment: .bottomLeading) {
            MagicCardBackground(card: card)
            LinearGradient(colors: [.clear, .black.opacity(0.52)], startPoint: .center, endPoint: .bottom)
            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                        .font(.caption)
                    Spacer()
                    Text("\(card.importance)")
                        .font(.caption2.weight(.bold))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(.white.opacity(0.2)))
                }
                .foregroundStyle(.white)
                Spacer()
                Text(card.title)
                    .font(size == .small ? .subheadline.weight(.semibold) : .headline)
                    .foregroundStyle(.white)
                    .lineLimit(2)
                if size != .small, !card.summary.isEmpty {
                    Text(card.summary)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.78))
                        .lineLimit(2)
                }
                HStack(spacing: 4) {
                    if !card.courseName.isEmpty {
                        Text(card.courseName).lineLimit(1)
                    }
                    Spacer()
                    MasteryDots(value: card.mastery, target: card.quizTargetCount)
                }
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.72))
            }
            .padding(12)
        }
        .frame(width: size == .recent ? 190 : nil, height: height)
        .clipShape(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 0.5))
    }
}

private struct MagicCardListRow: View {
    let card: MagicCard

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            ZStack {
                MagicCardBackground(card: card)
                Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                    .foregroundStyle(.white)
            }
            .frame(width: 52, height: 64)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(card.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.lumenInk).lineLimit(1)
                Text(card.summary).font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(1)
                HStack(spacing: 6) {
                    if !card.courseName.isEmpty { Text(card.courseName) }
                    Text("#\(card.tags.prefix(2).joined(separator: " #"))")
                    Spacer()
                    MasteryDots(value: card.mastery, target: card.quizTargetCount)
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer(minLength: 0)
            Text("\(card.importance)")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenAmber)
        }
        .lumenCard()
    }
}

struct MasteryDots: View {
    let value: Int
    var target: Int = 5

    var body: some View {
        if target > 10 {
            Text("\(value)/\(target)")
                .font(.system(size: 10, weight: .semibold, design: .rounded))
                .monospacedDigit()
        } else {
            HStack(spacing: 2) {
                ForEach(0..<5, id: \.self) { index in
                    Circle()
                        .fill(index < value ? Color.lumenMint : Color.white.opacity(0.25))
                        .frame(width: 5, height: 5)
                }
            }
        }
    }
}

// MARK: - Search

struct MagicCardSearchSheet: View {
    let cards: [MagicCard]
    let onSelect: (MagicCard) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [MagicCard] {
        let keyword = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !keyword.isEmpty else { return Array(cards.prefix(30)) }
        return cards.filter { card in
            ([card.title, card.summary, card.content, card.courseName] + card.tags)
                .joined(separator: " ")
                .lowercased()
                .contains(keyword)
        }
    }

    var body: some View {
        NavigationStack {
            List(results) { card in
                Button {
                    onSelect(card)
                    dismiss()
                } label: {
                    HStack(spacing: LumenSpacing.md) {
                        ZStack {
                            MagicCardBackground(card: card)
                            Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                                .foregroundStyle(.white)
                        }
                        .frame(width: 42, height: 52)
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(card.title).font(.subheadline.weight(.semibold)).foregroundStyle(Color.lumenInk).lineLimit(1)
                            Text(card.summary.isEmpty ? card.courseName : card.summary)
                                .font(.caption).foregroundStyle(Color.lumenInkSecondary).lineLimit(1)
                        }
                    }
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
            .searchable(text: $query, prompt: "搜索标题、内容、课程或标签")
            .navigationTitle("搜索卡片")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

// MARK: - Detail

struct MagicCardDetailView: View {
    let card: MagicCard
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @State private var showEditor = false
    @State private var showDelete = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    HStack(alignment: .top, spacing: LumenSpacing.md) {
                        ZStack {
                            MagicCardBackground(card: card)
                            Image(systemName: card.icon.isEmpty ? "sparkles" : card.icon)
                                .font(.title3)
                                .foregroundStyle(.white)
                        }
                        .frame(width: 64, height: 78)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))

                        VStack(alignment: .leading, spacing: 5) {
                            Text(card.title)
                                .font(.title.weight(.bold))
                                .foregroundStyle(Color.lumenInk)
                                .fixedSize(horizontal: false, vertical: true)
                            if !card.summary.isEmpty {
                                Text(card.summary)
                                    .font(.subheadline)
                                    .foregroundStyle(Color.lumenInkSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            if !card.courseName.isEmpty || !card.tags.isEmpty {
                                HStack(spacing: 6) {
                                    if !card.courseName.isEmpty { chip(card.courseName) }
                                    ForEach(card.tags.prefix(3), id: \.self) { chip("#\($0)") }
                                }
                            }
                        }
                        Spacer(minLength: 0)
                    }

                    if !card.content.isEmpty {
                        MarkdownText(markdown: card.content)
                            .font(.body)
                            .lumenCard()
                    } else if !card.summary.isEmpty {
                        Text(card.summary).font(.body).foregroundStyle(Color.lumenInkSecondary).lumenCard()
                    }

                    HStack(spacing: 10) {
                        stat("重要度", "\(card.importance)")
                        stat("浏览", "\(card.viewCount)")
                        stat("自测", "\(card.quizCount)/\(max(card.quizTargetCount, 1))")
                        stat("掌握", "\(card.mastery)/\(max(card.quizTargetCount, 1))")
                    }
                    .lumenCard()

                    if !card.sourceTitle.isEmpty || !card.chapter.isEmpty || !card.page.isEmpty || !card.sourceURL.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("来源").font(.headline)
                            Text([card.sourceTitle, card.chapter, card.page].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                            if !card.sourceURL.isEmpty, let url = URL(string: card.sourceURL) {
                                Link(card.sourceURL, destination: url).font(.caption2)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard()
                    }

                    if !card.attachmentNames.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("附件").font(.headline)
                            ForEach(card.attachmentNames, id: \.self) { name in
                                HStack {
                                    Image(systemName: "paperclip")
                                    Text(name).lineLimit(1)
                                    Spacer()
                                    ShareLink(item: LumenFiles.magicURL(name)) {
                                        Image(systemName: "square.and.arrow.up")
                                    }
                                }
                                .font(.caption)
                            }
                        }
                        .lumenCard()
                    }

                    if !card.questions.isEmpty {
                        Label("\(card.questions.count) 道自测题", systemImage: "checkmark.circle")
                            .font(.subheadline)
                            .foregroundStyle(Color.lumenMint)
                            .lumenCard()
                    }
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 30)
            }
            .background(LumenBackground())
            .navigationTitle("卡片详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) { showDelete = true } label: { Image(systemName: "trash") }
                        .accessibilityLabel("删除卡片")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") { showEditor = true }
                }
            }
            .confirmationDialog("删除这张卡片？", isPresented: $showDelete, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    onDelete()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $showEditor) {
                MagicCardEditor(card: card, courses: [], allCards: []) { saved in
                    card.title = saved.title
                    card.summary = saved.summary
                    card.content = saved.content
                    card.courseName = saved.courseName
                    card.tags = saved.tags
                    card.icon = saved.icon
                    card.importance = saved.importance
                    card.backgroundKind = saved.backgroundKind
                    card.backgroundValue = saved.backgroundValue
                    card.backgroundImageName = saved.backgroundImageName
                    card.attachmentNames = saved.attachmentNames
                    card.questions = saved.questions
                    card.quizTargetCount = saved.quizTargetCount
                    card.sourceTitle = saved.sourceTitle
                    card.chapter = saved.chapter
                    card.page = saved.page
                    card.sourceURL = saved.sourceURL
                    card.reviewDate = saved.reviewDate
                    card.isFavorite = saved.isFavorite
                    card.isPinned = saved.isPinned
                    card.relatedCardIDs = saved.relatedCardIDs
                    card.secondaryTitle = saved.secondaryTitle
                    card.secondaryContent = saved.secondaryContent
                    card.formulaMode = saved.formulaMode
                    card.mastery = saved.mastery
                    card.updatedAt = .now
                    try? context.save()
                    showEditor = false
                    toast.show("卡片已更新")
                }
                .presentationDetents([.large])
            }
            .onAppear {
                card.viewCount += 1
                try? context.save()
            }
        }
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.headline).foregroundStyle(Color.lumenInk)
            Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenSurfaceAlt))
            .foregroundStyle(Color.lumenInkSecondary)
    }
}

// MARK: - Markdown renderer

struct MarkdownText: View {
    let markdown: String

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(markdown.components(separatedBy: "\n").enumerated()), id: \.offset) { _, line in
                if line.hasPrefix("### ") {
                    Text(line.dropFirst(4)).font(.headline)
                } else if line.hasPrefix("## ") {
                    Text(line.dropFirst(3)).font(.title3.weight(.semibold))
                } else if line.hasPrefix("# ") {
                    Text(line.dropFirst(2)).font(.title2.weight(.bold))
                } else if line.hasPrefix("- ") || line.hasPrefix("* ") {
                    HStack(alignment: .top, spacing: 6) {
                        Circle().fill(Color.lumenAccent).frame(width: 4, height: 4).padding(.top, 7)
                        Text(line.dropFirst(2)).font(.subheadline)
                    }
                } else if line.hasPrefix("> ") {
                    HStack(alignment: .top, spacing: 6) {
                        Rectangle().fill(Color.lumenAccent).frame(width: 2)
                        Text(line.dropFirst(2)).font(.subheadline).foregroundStyle(Color.lumenInkSecondary)
                    }
                } else if !line.trimmingCharacters(in: .whitespaces).isEmpty {
                    Text(inline(line)).font(.subheadline).foregroundStyle(Color.lumenInk)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func inline(_ text: String) -> AttributedString {
        (try? AttributedString(markdown: text, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(text)
    }
}

// MARK: - Filters

private struct MagicCardFilterView: View {
    let courses: [Course]
    let tags: [String]
    @Binding var selectedCourse: String
    @Binding var selectedTags: Set<String>
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("课程") {
                    Picker("课程", selection: $selectedCourse) {
                        Text("全部课程").tag("all")
                        ForEach(courses) { Text($0.name).tag($0.name) }
                    }
                }
                Section("标签") {
                    if tags.isEmpty {
                        Text("还没有标签").foregroundStyle(Color.lumenInkSecondary)
                    }
                    ForEach(tags, id: \.self) { tag in
                        Button {
                            if selectedTags.contains(tag) { selectedTags.remove(tag) } else { selectedTags.insert(tag) }
                        } label: {
                            HStack {
                                Text("#\(tag)").foregroundStyle(Color.lumenInk)
                                Spacer()
                                Image(systemName: selectedTags.contains(tag) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selectedTags.contains(tag) ? Color.lumenAccent : Color.lumenInkTertiary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("筛选器")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
