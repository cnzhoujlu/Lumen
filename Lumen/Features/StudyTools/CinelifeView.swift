import SwiftUI
import SwiftData
import PhotosUI
import UIKit

// MARK: - Cinelife

enum CineMediaType: String, CaseIterable, Identifiable {
    case movie = "mov"
    case episode = "eps"

    var id: String { rawValue }
    var label: String { self == .movie ? "电影" : "剧集" }
}

struct CinelifeView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \CineEntry.updatedAt, order: .reverse) private var entries: [CineEntry]

    @State private var query = ""
    @State private var typeFilter = "all"
    @State private var sortMode = "recent"
    @State private var editing: CineEntry?
    @State private var showEditor = false
    @State private var showRanks = false
    @State private var selectedEntry: CineEntry?

    private var filtered: [CineEntry] {
        var items = entries
        if typeFilter != "all" {
            items = items.filter { $0.mediaTypeRaw == typeFilter }
        }
        let value = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !value.isEmpty {
            items = items.filter { entry in
                ([entry.title, entry.alias, entry.nation] + entry.directors + entry.actors + entry.tags)
                    .joined(separator: " ")
                    .lowercased()
                    .contains(value)
            }
        }
        switch sortMode {
        case "rating":
            return items.sorted { ($0.userRating ?? 0) > ($1.userRating ?? 0) }
        case "year":
            return items.sorted { $0.year > $1.year }
        case "title":
            return items.sorted { $0.title.localizedStandardCompare($1.title) == .orderedAscending }
        default:
            return items
        }
    }

    private var averageRating: Double {
        let ratings = entries.compactMap(\.userRating)
        guard !ratings.isEmpty else { return 0 }
        return ratings.reduce(0, +) / Double(ratings.count)
    }

    private func delete(_ entry: CineEntry) {
        LumenFiles.deleteCinePoster(named: entry.posterFileName)
        context.delete(entry)
        try? context.save()
        toast.show("已删除")
    }

    private func apply(_ saved: CineEntry, to entry: CineEntry) {
        entry.title = saved.title
        entry.alias = saved.alias
        entry.year = saved.year
        entry.nation = saved.nation
        entry.mediaTypeRaw = saved.mediaTypeRaw
        entry.directors = saved.directors
        entry.actors = saved.actors
        entry.tags = saved.tags
        entry.presetRating = saved.presetRating
        entry.watchDate = saved.watchDate
        entry.watchMethod = saved.watchMethod
        entry.userRating = saved.userRating
        entry.watchCount = saved.watchCount
        entry.notes = saved.notes
        entry.posterFileName = saved.posterFileName
        entry.updatedAt = .now
    }

    private func posterImage(_ entry: CineEntry) -> UIImage? {
        guard !entry.posterFileName.isEmpty else { return nil }
        return UIImage(contentsOfFile: LumenFiles.cinePosterURL(entry.posterFileName).path)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                statsGrid
                searchBar
                filters
                if filtered.isEmpty {
                    LumenEmptyState(
                        title: entries.isEmpty ? "还没有影视记录" : "没有匹配的记录",
                        message: entries.isEmpty ? "添加第一部电影或剧集，记录评分、观看方式和标签。" : "换一个关键词或筛选条件。",
                        systemImage: "film.stack"
                    )
                    .lumenCard()
                } else {
                    LazyVStack(spacing: LumenSpacing.sm) {
                        ForEach(filtered) { entry in
                            Button {
                                selectedEntry = entry
                            } label: {
                                cineRow(entry)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    delete(entry)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                Text("Cinelife 默认仅保存在本机，可在设置中开启云同步；海报图片与同步开关本身不会同步。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("Cinelife")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showRanks = true
                } label: {
                    Image(systemName: "chart.bar.xaxis")
                }
                .accessibilityLabel("排行榜")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    editing = nil
                    showEditor = true
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加影视")
            }
        }
        .sheet(isPresented: $showEditor) {
            CineEditor(entry: editing) { saved in
                if let editing {
                    apply(saved, to: editing)
                } else {
                    context.insert(saved)
                }
                try? context.save()
                showEditor = false
                toast.show("已保存")
            }
            .presentationDetents([.large])
        }
        .sheet(item: $selectedEntry) { entry in
            CineDetailView(entry: entry) {
                delete(entry)
            }
            .presentationDetents([.large])
        }
        .sheet(isPresented: $showRanks) {
            CineRankView(entries: entries)
                .presentationDetents([.medium, .large])
        }
    }

    private var statsGrid: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                stat("作品", "\(entries.count)")
                stat("电影", "\(entries.filter { $0.mediaTypeRaw == "mov" }.count)")
                stat("剧集", "\(entries.filter { $0.mediaTypeRaw == "eps" }.count)")
                stat("平均评分", averageRating > 0 ? String(format: "%.1f", averageRating) : "—")
            }
            if !entries.isEmpty {
                Text("累计观看 \(entries.reduce(0) { $0 + max($1.watchCount, 1) }) 次")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .lumenCard()
    }

    private func stat(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(value)
                .font(.title3.weight(.bold).monospacedDigit())
                .foregroundStyle(Color.lumenInk)
            Text(title)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass").foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索片名、导演、演员或标签", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 14)
        .frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 13).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 13).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private var filters: some View {
        HStack(spacing: 8) {
            Picker("类型", selection: $typeFilter) {
                Text("全部").tag("all")
                Text("电影").tag("mov")
                Text("剧集").tag("eps")
            }
            .pickerStyle(.menu)
            Picker("排序", selection: $sortMode) {
                Text("最近").tag("recent")
                Text("评分").tag("rating")
                Text("年份").tag("year")
                Text("片名").tag("title")
            }
            .pickerStyle(.menu)
            Spacer()
        }
        .font(.caption)
    }

    private func cineRow(_ entry: CineEntry) -> some View {
        HStack(spacing: LumenSpacing.md) {
            Group {
                if let image = posterImage(entry) {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFill()
                } else {
                    LinearGradient(
                        colors: entry.mediaTypeRaw == "mov" ? [Color.lumenViolet, Color.lumenAccent] : [Color.lumenAmber, Color.lumenCoral],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                    .overlay(
                        Image(systemName: entry.mediaTypeRaw == "mov" ? "film" : "tv")
                            .foregroundStyle(.white.opacity(0.9))
                    )
                }
            }
            .frame(width: 54, height: 74)
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(entry.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                Text("\(entry.year) · \(entry.nation.isEmpty ? "未填国家" : entry.nation) · \(entry.mediaTypeRaw == "mov" ? "电影" : "剧集")")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
                if !entry.tags.isEmpty {
                    Text(entry.tags.prefix(3).map { "#\($0)" }.joined(separator: " "))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenAccent)
                        .lineLimit(1)
                }
                if let date = entry.watchDate {
                    Text(date.formatted(date: .abbreviated, time: .omitted))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            Spacer(minLength: 0)
            VStack(alignment: .trailing, spacing: 2) {
                Text(entry.userRating.map { String(format: "%.1f", $0) } ?? "—")
                    .font(.title3.weight(.bold).monospacedDigit())
                    .foregroundStyle(Color.lumenAmber)
                Text("我的评分").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }
}

// MARK: - Detail

private struct CineDetailView: View {
    let entry: CineEntry
    let onDelete: () -> Void

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @State private var showEditor = false
    @State private var showDeleteConfirm = false

    private var poster: UIImage? {
        guard !entry.posterFileName.isEmpty else { return nil }
        return UIImage(contentsOfFile: LumenFiles.cinePosterURL(entry.posterFileName).path)
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    posterView
                    VStack(alignment: .leading, spacing: 8) {
                        Text(entry.title)
                            .font(.title2.weight(.bold))
                            .foregroundStyle(Color.lumenInk)
                        if !entry.alias.isEmpty {
                            Text(entry.alias)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        HStack(spacing: 6) {
                            detailPill("\(entry.year)")
                            detailPill(entry.nation.isEmpty ? "未填国家" : entry.nation)
                            detailPill(entry.mediaTypeRaw == "mov" ? "电影" : "剧集")
                        }
                    }

                    HStack(spacing: LumenSpacing.lg) {
                        ratingBlock("我的评分", entry.userRating)
                        ratingBlock("预制评分", entry.presetRating)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(entry.watchCount)").font(.title3.weight(.bold)).monospacedDigit()
                            Text("观看次数").font(.caption2).foregroundStyle(Color.lumenInkSecondary)
                        }
                    }
                    .lumenCard()

                    if !entry.directors.isEmpty {
                        detailSection("导演", entry.directors.joined(separator: " · "))
                    }
                    if !entry.actors.isEmpty {
                        detailSection("演员", entry.actors.joined(separator: " · "))
                    }
                    if !entry.tags.isEmpty {
                        detailSection("标签", entry.tags.map { "#\($0)" }.joined(separator: "  "))
                    }
                    if let watchDate = entry.watchDate {
                        detailSection("观看日期", watchDate.formatted(date: .long, time: .omitted))
                    }
                    if !entry.watchMethod.isEmpty {
                        detailSection("观看方式", entry.watchMethod)
                    }
                    if !entry.notes.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("备注").font(.headline)
                            Text(entry.notes)
                                .font(.subheadline)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .lumenCard()
                    }
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 30)
            }
            .background(LumenBackground())
            .navigationTitle("详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(role: .destructive) {
                        showDeleteConfirm = true
                    } label: {
                        Image(systemName: "trash")
                    }
                    .accessibilityLabel("删除")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("编辑") {
                        showEditor = true
                    }
                }
            }
            .confirmationDialog("删除这条记录？", isPresented: $showDeleteConfirm, titleVisibility: .visible) {
                Button("删除", role: .destructive) {
                    onDelete()
                    dismiss()
                }
                Button("取消", role: .cancel) {}
            }
            .sheet(isPresented: $showEditor) {
                CineEditor(entry: entry) { saved in
                    entry.title = saved.title
                    entry.alias = saved.alias
                    entry.year = saved.year
                    entry.nation = saved.nation
                    entry.mediaTypeRaw = saved.mediaTypeRaw
                    entry.directors = saved.directors
                    entry.actors = saved.actors
                    entry.tags = saved.tags
                    entry.presetRating = saved.presetRating
                    entry.watchDate = saved.watchDate
                    entry.watchMethod = saved.watchMethod
                    entry.userRating = saved.userRating
                    entry.watchCount = saved.watchCount
                    entry.notes = saved.notes
                    entry.posterFileName = saved.posterFileName
                    entry.updatedAt = .now
                    try? context.save()
                    showEditor = false
                    toast.show("已保存")
                }
                .presentationDetents([.large])
            }
        }
    }

    @ViewBuilder
    private var posterView: some View {
        if let poster {
            Image(uiImage: poster)
                .resizable()
                .scaledToFill()
                .frame(maxWidth: .infinity)
                .frame(height: 260)
                .clipShape(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: entry.mediaTypeRaw == "mov" ? [Color.lumenViolet, Color.lumenAccent] : [Color.lumenAmber, Color.lumenCoral],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .frame(height: 180)
                .overlay(
                    Image(systemName: entry.mediaTypeRaw == "mov" ? "film" : "tv")
                        .font(.system(size: 44))
                        .foregroundStyle(.white.opacity(0.8))
                )
        }
    }

    private func detailPill(_ text: String) -> some View {
        Text(text)
            .font(.caption2)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenSurfaceAlt))
            .foregroundStyle(Color.lumenInkSecondary)
    }

    private func ratingBlock(_ title: String, _ value: Double?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value.map { String(format: "%.1f", $0) } ?? "—")
                .font(.title3.weight(.bold))
                .foregroundStyle(Color.lumenAmber)
                .monospacedDigit()
            Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private func detailSection(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }
}

// MARK: - Editor

private struct CineEditor: View {
    let entry: CineEntry?
    let onSave: (CineEntry) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var alias = ""
    @State private var year = Calendar.current.component(.year, from: .now)
    @State private var nation = ""
    @State private var mediaType = "mov"
    @State private var directors = ""
    @State private var actors = ""
    @State private var tags = ""
    @State private var presetRating = ""
    @State private var userRating = ""
    @State private var watchMethod = ""
    @State private var watchCount = 1
    @State private var hasWatchDate = false
    @State private var watchDate = Date()
    @State private var notes = ""
    @State private var posterItem: PhotosPickerItem?
    @State private var posterImage: UIImage?
    @State private var posterChanged = false

    var body: some View {
        NavigationStack {
            Form {
                Section("基本信息") {
                    TextField("片名", text: $title)
                    TextField("原名 / 别名", text: $alias)
                    HStack {
                        TextField("年份", value: $year, format: .number)
                            .keyboardType(.numberPad)
                        TextField("国家 / 地区", text: $nation)
                    }
                    Picker("类型", selection: $mediaType) {
                        ForEach(CineMediaType.allCases) { Text($0.label).tag($0.rawValue) }
                    }
                    .pickerStyle(.segmented)
                }

                Section("海报") {
                    if let posterImage {
                        Image(uiImage: posterImage)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }
                    PhotosPicker(selection: $posterItem, matching: .images) {
                        Label(posterImage == nil ? "添加海报" : "更换海报", systemImage: "photo")
                    }
                    if posterImage != nil {
                        Button("移除海报", role: .destructive) {
                            posterImage = nil
                            posterChanged = true
                        }
                    }
                }

                Section("主创与标签") {
                    TextField("导演（逗号分隔）", text: $directors)
                    TextField("演员（逗号分隔）", text: $actors)
                    TextField("标签（逗号分隔）", text: $tags)
                }

                Section("评分") {
                    TextField("预制评分（可选）", text: $presetRating)
                        .keyboardType(.decimalPad)
                    TextField("我的评分（0–10）", text: $userRating)
                        .keyboardType(.decimalPad)
                }

                Section("观看") {
                    Toggle("记录观看日期", isOn: $hasWatchDate)
                    if hasWatchDate {
                        DatePicker("观看日期", selection: $watchDate, displayedComponents: .date)
                    }
                    TextField("观看方式（影院 / 流媒体 / 下载）", text: $watchMethod)
                    Stepper("观看次数 \(watchCount)", value: $watchCount, in: 1...99)
                }

                Section("备注") {
                    TextField("短评、台词或观看笔记", text: $notes, axis: .vertical)
                        .lineLimit(3...6)
                }
            }
            .navigationTitle(entry == nil ? "添加影视" : "编辑影视")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear(perform: load)
            .onChange(of: posterItem) { _, item in
                guard let item else { return }
                Task {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let image = UIImage(data: data) {
                        posterImage = image
                        posterChanged = true
                    }
                }
            }
        }
    }

    private func load() {
        guard let entry else { return }
        title = entry.title
        alias = entry.alias
        year = entry.year
        nation = entry.nation
        mediaType = entry.mediaTypeRaw
        directors = entry.directors.joined(separator: ", ")
        actors = entry.actors.joined(separator: ", ")
        tags = entry.tags.joined(separator: ", ")
        presetRating = entry.presetRating.map { String(format: "%.1f", $0) } ?? ""
        userRating = entry.userRating.map { String(format: "%.1f", $0) } ?? ""
        watchMethod = entry.watchMethod
        watchCount = max(entry.watchCount, 1)
        hasWatchDate = entry.watchDate != nil
        watchDate = entry.watchDate ?? Date()
        notes = entry.notes
        posterImage = UIImage(contentsOfFile: LumenFiles.cinePosterURL(entry.posterFileName).path)
    }

    private func save() {
        var posterFileName = entry?.posterFileName ?? ""
        if posterChanged {
            if !posterFileName.isEmpty {
                LumenFiles.deleteCinePoster(named: posterFileName)
            }
            posterFileName = posterImage.flatMap { LumenFiles.saveCinePoster($0) } ?? ""
        }

        let value = CineEntry(
            id: entry?.id ?? UUID().uuidString,
            title: title.trimmingCharacters(in: .whitespaces),
            alias: alias.trimmingCharacters(in: .whitespaces),
            year: year,
            nation: nation.trimmingCharacters(in: .whitespaces),
            mediaType: mediaType,
            directors: list(directors),
            actors: list(actors),
            tags: list(tags),
            presetRating: Double(presetRating),
            watchDate: hasWatchDate ? watchDate : nil,
            watchMethod: watchMethod.trimmingCharacters(in: .whitespaces),
            userRating: Double(userRating).map { min(max($0, 0), 10) },
            watchCount: max(watchCount, 1),
            notes: notes,
            posterFileName: posterFileName,
            createdAt: entry?.createdAt ?? .now,
            updatedAt: .now
        )
        onSave(value)
        dismiss()
    }

    private func list(_ text: String) -> [String] {
        text.split(whereSeparator: { $0 == "," || $0 == "，" || $0 == "、" })
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }
}

// MARK: - Rankings

private struct CineRankView: View {
    let entries: [CineEntry]
    @Environment(\.dismiss) private var dismiss

    private func ranks(_ values: (CineEntry) -> [String]) -> [(String, Int)] {
        var counts: [String: Int] = [:]
        for entry in entries {
            for value in values(entry) where !value.isEmpty {
                counts[value, default: 0] += 1
            }
        }
        return counts.sorted { $0.value > $1.value }.prefix(10).map { ($0.key, $0.value) }
    }

    var body: some View {
        NavigationStack {
            List {
                rankSection("导演", ranks: ranks { $0.directors })
                rankSection("演员", ranks: ranks { $0.actors })
                rankSection("标签", ranks: ranks { $0.tags })
                Section("高分作品") {
                    ForEach(entries.sorted { ($0.userRating ?? 0) > ($1.userRating ?? 0) }.prefix(10)) { entry in
                        HStack {
                            Text(entry.title)
                            Spacer()
                            Text(entry.userRating.map { String(format: "%.1f", $0) } ?? "—")
                                .foregroundStyle(Color.lumenAmber)
                        }
                    }
                }
            }
            .navigationTitle("Cinelife 排行榜")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
        }
    }

    private func rankSection(_ title: String, ranks: [(String, Int)]) -> some View {
        Section(title) {
            if ranks.isEmpty {
                Text("暂无数据").foregroundStyle(Color.lumenInkSecondary)
            } else {
                ForEach(Array(ranks.enumerated()), id: \.offset) { index, item in
                    HStack {
                        Text("\(index + 1)").foregroundStyle(Color.lumenInkTertiary).frame(width: 22)
                        Text(item.0)
                        Spacer()
                        Text("\(item.1)").foregroundStyle(Color.lumenInkSecondary)
                    }
                }
            }
        }
    }
}
