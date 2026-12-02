import SwiftUI
import SwiftData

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
                                editing = entry
                                showEditor = true
                            } label: {
                                cineRow(entry)
                            }
                            .buttonStyle(.plain)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    context.delete(entry)
                                    try? context.save()
                                    toast.show("已删除")
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
                Text("Cinelife 默认仅保存在本机，不参与 Lumen 云同步；没有预置片库。")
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
                    editing.title = saved.title
                    editing.alias = saved.alias
                    editing.year = saved.year
                    editing.nation = saved.nation
                    editing.mediaTypeRaw = saved.mediaTypeRaw
                    editing.directors = saved.directors
                    editing.actors = saved.actors
                    editing.tags = saved.tags
                    editing.presetRating = saved.presetRating
                    editing.watchDate = saved.watchDate
                    editing.watchMethod = saved.watchMethod
                    editing.userRating = saved.userRating
                    editing.watchCount = saved.watchCount
                    editing.notes = saved.notes
                    editing.updatedAt = .now
                } else {
                    context.insert(saved)
                }
                try? context.save()
                showEditor = false
                toast.show("已保存")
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
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(LinearGradient(
                    colors: entry.mediaTypeRaw == "mov" ? [Color.lumenViolet, Color.lumenAccent] : [Color.lumenAmber, Color.lumenCoral],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
                .frame(width: 54, height: 74)
                .overlay(
                    Image(systemName: entry.mediaTypeRaw == "mov" ? "film" : "tv")
                        .foregroundStyle(.white.opacity(0.9))
                )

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
    }

    private func save() {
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
