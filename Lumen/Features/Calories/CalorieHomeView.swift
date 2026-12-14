import SwiftUI
import SwiftData
import Combine

enum CalorieEditorMode {
    case manual
    case photo
    case duplicate
}

struct CalorieEditorRoute: Identifiable {
    let id = UUID()
    var editingEntry: CalorieEntry?
    var seedEntry: CalorieEntry?
    var seedFavorite: CalorieFavorite?
    var mode: CalorieEditorMode

    init(
        editingEntry: CalorieEntry? = nil,
        seedEntry: CalorieEntry? = nil,
        seedFavorite: CalorieFavorite? = nil,
        mode: CalorieEditorMode = .manual
    ) {
        self.editingEntry = editingEntry
        self.seedEntry = seedEntry
        self.seedFavorite = seedFavorite
        self.mode = mode
    }
}

private struct CalorieLimitsRoute: Identifiable {
    let id = UUID()
    var settings: CalorieGoalSettings
}

struct CalorieHomeView: View {
    @Environment(\.modelContext) private var context
    @Environment(ToastCenter.self) private var toast
    @Query(sort: \CalorieEntry.eatenAt, order: .reverse) private var entries: [CalorieEntry]
    @Query(sort: \CalorieFavorite.lastUsedAt, order: .reverse) private var favorites: [CalorieFavorite]
    @Query private var goalSettings: [CalorieGoalSettings]

    @State private var editorRoute: CalorieEditorRoute?
    @State private var limitEditor: CalorieLimitsRoute?
    @State private var now = Date()

    private var settings: CalorieGoalSettings? { goalSettings.first }

    private var todayEntries: [CalorieEntry] {
        CalorieSummary.todayEntries(entries, now: now)
    }

    private var monthEntries: [CalorieEntry] {
        CalorieSummary.monthEntries(entries, now: now)
    }

    private var todayTotal: Double {
        CalorieSummary.total(todayEntries)
    }

    private var monthTotal: Double {
        CalorieSummary.total(monthEntries)
    }

    private var customEntries: [CalorieEntry] {
        guard let settings else { return [] }
        return CalorieSummary.entries(entries, from: settings.customStart, to: settings.customEnd)
    }

    private var customTotal: Double {
        CalorieSummary.total(customEntries)
    }

    private var dayGroups: [CalorieDayGroup] {
        let grouped = Dictionary(grouping: entries) { CalorieDates.startOfDay($0.eatenAt) }
        return grouped.keys.sorted(by: >).map { day in
            CalorieDayGroup(
                day: day,
                entries: grouped[day, default: []].sorted { $0.eatenAt > $1.eatenAt }
            )
        }
    }

    var body: some View {
        List {
            Section {
                dashboard
                    .listRowInsets(EdgeInsets(top: 0, leading: 20, bottom: 0, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }

            if !favorites.isEmpty {
                Section {
                    favoritesRow
                        .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } header: {
                    Text("收藏")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }

            if entries.isEmpty {
                Section {
                    LumenEmptyState(
                        title: "还没有热量记录",
                        message: "拍一张食品包装上的营养成分表，或手动填写；每条记录都会保留原始标签值和按食用量换算后的值。",
                        systemImage: "flame"
                    )
                    .lumenCard()
                    .listRowInsets(EdgeInsets(top: 8, leading: 20, bottom: 8, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
                }
            } else {
                ForEach(dayGroups) { group in
                    Section {
                        ForEach(group.entries) { entry in
                            Button {
                                editorRoute = CalorieEditorRoute(editingEntry: entry)
                            } label: {
                                CalorieRecordCard(entry: entry)
                            }
                            .buttonStyle(.plain)
                            .listRowInsets(EdgeInsets(top: 4, leading: 20, bottom: 4, trailing: 20))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                                Button(role: .destructive) {
                                    deleteEntry(entry)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                            .contextMenu {
                                Button {
                                    editorRoute = CalorieEditorRoute(seedEntry: entry, mode: .duplicate)
                                } label: {
                                    Label("再记一次", systemImage: "plus.square.on.square")
                                }
                                Button(role: .destructive) {
                                    deleteEntry(entry)
                                } label: {
                                    Label("删除", systemImage: "trash")
                                }
                            }
                        }
                    } header: {
                        HStack {
                            Text(CalorieDates.dayLabel(group.day, now: now))
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInkSecondary)
                            Spacer()
                            Text(CalorieFormat.kcal(CalorieSummary.total(group.entries)))
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                }
            }

            Section {
                Text("照片与记录仅保存在本机，不上传云端。热量和营养素数据仅供参考，不构成医疗建议。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .listRowInsets(EdgeInsets(top: 18, leading: 20, bottom: 20, trailing: 20))
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("热量监控")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        editorRoute = CalorieEditorRoute(mode: .photo)
                    } label: {
                        Label("拍照识别", systemImage: "camera.fill")
                    }
                    Button {
                        editorRoute = CalorieEditorRoute(mode: .manual)
                    } label: {
                        Label("手动记录", systemImage: "square.and.pencil")
                    }
                    Divider()
                    Button {
                        openLimits()
                    } label: {
                        Label("设置热量上限", systemImage: "target")
                    }
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("添加热量记录")
            }
        }
        .sheet(item: $editorRoute) { route in
            CalorieEntryEditorView(
                editingEntry: route.editingEntry,
                seedEntry: route.seedEntry,
                seedFavorite: route.seedFavorite,
                initialMode: route.mode
            )
        }
        .sheet(item: $limitEditor) { route in
            CalorieLimitsView(settings: route.settings)
        }
        .onAppear {
            _ = CalorieGoalSettings.fetchOrCreate(context)
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { value in
            now = value
        }
    }

    // MARK: Dashboard

    private var dashboard: some View {
        VStack(alignment: .leading, spacing: 12) {
            dailyCard

            if let settings {
                if settings.monthlyEnabled {
                    goalCard(
                        title: "本月",
                        subtitle: CalorieDates.monthLabel(now),
                        total: monthTotal,
                        limit: settings.monthlyLimit,
                        tint: .lumenViolet
                    )
                }
                if settings.customEnabled {
                    goalCard(
                        title: "自定义区间",
                        subtitle: CalorieDates.customRangeLabel(start: settings.customStart, end: settings.customEnd),
                        total: customTotal,
                        limit: settings.customLimit,
                        tint: .lumenAmber
                    )
                }
            }

            HStack(spacing: 10) {
                Button {
                    editorRoute = CalorieEditorRoute(mode: .photo)
                } label: {
                    Label("拍照识别", systemImage: "camera.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)

                Button {
                    editorRoute = CalorieEditorRoute(mode: .manual)
                } label: {
                    Label("手动记录", systemImage: "square.and.pencil")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 46)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
            }
        }
    }

    private var dailyCard: some View {
        let total = todayTotal
        let limit = settings?.dailyLimit ?? 0
        let hasGoal = (settings?.dailyEnabled ?? false) && limit > 0
        let progress = hasGoal ? total / max(limit, 1) : 0
        let over = hasGoal && total > limit
        let tint: Color = over ? .lumenCoral : (progress >= 0.8 ? .lumenAmber : .lumenAccent)

        return HStack(alignment: .center, spacing: 18) {
            ZStack {
                CalorieRing(progress: progress, tint: tint, lineWidth: 10)
                VStack(spacing: 1) {
                    Text("\(Int(total.rounded()))")
                        .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    Text("kcal")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .frame(width: 108, height: 108)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text("今日摄入")
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    if hasGoal {
                        Text(over ? "已超出" : "进行中")
                            .font(.caption2.weight(.bold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Capsule().fill(over ? Color.lumenCoralSoft : Color.lumenAccentSoft))
                            .foregroundStyle(over ? Color.lumenCoral : Color.lumenAccent)
                    }
                }

                if hasGoal {
                    Text("每日上限 \(Int(limit.rounded())) kcal")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text(over
                        ? "已超出 \(Int((total - limit).rounded())) kcal"
                        : "还可摄入 \(Int(max(limit - total, 0).rounded())) kcal")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(over ? Color.lumenCoral : tint)
                } else {
                    Text("还没有设置每日上限")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Button("设置上限") {
                        openLimits()
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .buttonStyle(.plain)
                }

                Text("已记录 \(todayEntries.count) 条")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .lumenCard(padding: 16)
    }

    private func goalCard(title: String, subtitle: String, total: Double, limit: Double, tint: Color) -> some View {
        let progress = limit > 0 ? total / limit : 0
        let over = limit > 0 && total > limit

        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenInk)
                    Text(subtitle)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                Spacer()
                Text(CalorieFormat.kcal(total))
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(over ? Color.lumenCoral : tint)
            }

            if limit > 0 {
                ProgressView(value: min(max(progress, 0), 1))
                    .tint(over ? Color.lumenCoral : tint)
                HStack {
                    Text(over
                        ? "已超出 \(Int((total - limit).rounded())) kcal"
                        : "还可摄入 \(Int(max(limit - total, 0).rounded())) kcal")
                        .font(.caption2)
                        .foregroundStyle(over ? Color.lumenCoral : Color.lumenInkSecondary)
                    Spacer()
                    Text("上限 \(Int(limit.rounded())) kcal")
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            } else {
                Text("尚未设置上限")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard(padding: 14)
    }

    // MARK: Favorites

    private var favoritesRow: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                ForEach(favorites) { favorite in
                    Button {
                        editorRoute = CalorieEditorRoute(seedFavorite: favorite, mode: .manual)
                    } label: {
                        CalorieFavoriteCard(favorite: favorite)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            editorRoute = CalorieEditorRoute(seedFavorite: favorite, mode: .manual)
                        } label: {
                            Label("记录一餐", systemImage: "plus.circle")
                        }
                        Button(role: .destructive) {
                            deleteFavorite(favorite)
                        } label: {
                            Label("取消收藏", systemImage: "bookmark.slash")
                        }
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    // MARK: Actions

    private func openLimits() {
        limitEditor = CalorieLimitsRoute(settings: settings ?? CalorieGoalSettings.fetchOrCreate(context))
    }

    private func deleteEntry(_ entry: CalorieEntry) {
        let imageNames = entry.imageFileNames
        context.delete(entry)
        try? context.save()
        for name in imageNames {
            LumenFiles.deleteCalorieImage(named: name)
        }
        toast.show("已删除记录")
    }

    private func deleteFavorite(_ favorite: CalorieFavorite) {
        context.delete(favorite)
        try? context.save()
        toast.show("已取消收藏")
    }
}

private struct CalorieDayGroup: Identifiable {
    let day: Date
    let entries: [CalorieEntry]

    var id: Date { day }
}

private struct CalorieRecordCard: View {
    let entry: CalorieEntry

    private var timeText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "HH:mm"
        return formatter.string(from: entry.eatenAt)
    }

    private var brandLine: String {
        [entry.brand, entry.manufacturer]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private var macroSummary: String {
        let facts = entry.scaledFacts
        let items: [(String, String)] = [
            ("protein", "蛋白"),
            ("fat", "脂肪"),
            ("carbohydrate", "碳水"),
            ("sodium", "钠")
        ]
        return items.compactMap { key, name in
            guard let fact = facts.first(where: { $0.key == key }) else { return nil }
            return "\(name) \(CalorieFormat.nutrient(fact.value, unit: fact.unit))"
        }
        .joined(separator: " · ")
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            CaloriePhotoThumbnail(fileNames: entry.imageFileNames, size: 58, cornerRadius: 14)

            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(entry.foodName)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(CalorieFormat.kcal(entry.totalKcal))
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.lumenAccent)
                        .layoutPriority(1)
                }

                HStack(spacing: 6) {
                    Label(entry.mealType.title, systemImage: entry.mealType.symbol)
                        .font(.caption2.weight(.semibold))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                        .foregroundStyle(Color.lumenAccent)
                    Text(timeText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(entry.amountDescription)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                if !brandLine.isEmpty {
                    Text(brandLine)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                }

                if !macroSummary.isEmpty {
                    Text(macroSummary)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 17, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
    }
}

private struct CalorieFavoriteCard: View {
    let favorite: CalorieFavorite

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: "bookmark.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAmber)
                Spacer()
                if favorite.energyKcal > 0 {
                    Text(CalorieFormat.kcal(favorite.energyKcal))
                        .font(.caption2.weight(.semibold).monospacedDigit())
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            Text(favorite.name)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(2)
            Text(favorite.basisDescription)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(10)
        .frame(width: 150, height: 84, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 15, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .contentShape(RoundedRectangle(cornerRadius: 15, style: .continuous))
    }
}

// MARK: - Limits sheet

struct CalorieLimitsView: View {
    let settings: CalorieGoalSettings

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss

    @State private var dailyEnabled: Bool
    @State private var dailyLimit: Double
    @State private var monthlyEnabled: Bool
    @State private var monthlyLimit: Double
    @State private var customEnabled: Bool
    @State private var customLimit: Double
    @State private var customStart: Date
    @State private var customEnd: Date
    @State private var validationMessage: String?

    init(settings: CalorieGoalSettings) {
        self.settings = settings
        _dailyEnabled = State(initialValue: settings.dailyEnabled)
        _dailyLimit = State(initialValue: settings.dailyLimit)
        _monthlyEnabled = State(initialValue: settings.monthlyEnabled)
        _monthlyLimit = State(initialValue: settings.monthlyLimit)
        _customEnabled = State(initialValue: settings.customEnabled)
        _customLimit = State(initialValue: settings.customLimit)
        _customStart = State(initialValue: settings.customStart)
        _customEnd = State(initialValue: settings.customEnd)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle("启用每日上限", isOn: $dailyEnabled)
                    TextField("每日上限（kcal）", value: $dailyLimit, format: .number)
                        .keyboardType(.decimalPad)
                        .disabled(!dailyEnabled)
                } footer: {
                    Text("按自然日 0 点重置。")
                }

                Section {
                    Toggle("启用每月上限", isOn: $monthlyEnabled)
                    TextField("每月上限（kcal）", value: $monthlyLimit, format: .number)
                        .keyboardType(.decimalPad)
                        .disabled(!monthlyEnabled)
                } footer: {
                    Text("按自然月统计。")
                }

                Section {
                    Toggle("启用自定义区间上限", isOn: $customEnabled)
                    TextField("区间上限（kcal）", value: $customLimit, format: .number)
                        .keyboardType(.decimalPad)
                        .disabled(!customEnabled)
                    DatePicker("开始日期", selection: $customStart, displayedComponents: .date)
                        .disabled(!customEnabled)
                    DatePicker("结束日期", selection: $customEnd, displayedComponents: .date)
                        .disabled(!customEnabled)
                } footer: {
                    Text("适合考试周、旅行或健身周期；起止日期都按自然日计算。")
                }

                Section {
                    Button("保存设置") {
                        save()
                    }
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .buttonStyle(.borderedProminent)
                    .tint(Color.lumenAccent)
                }
            }
            .navigationTitle("热量上限")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .alert("无法保存", isPresented: Binding(
                get: { validationMessage != nil },
                set: { if !$0 { validationMessage = nil } }
            )) {
                Button("好", role: .cancel) { validationMessage = nil }
            } message: {
                Text(validationMessage ?? "")
            }
        }
    }

    private func save() {
        if dailyEnabled, dailyLimit <= 0 {
            validationMessage = "每日上限需要大于 0"
            return
        }
        if monthlyEnabled, monthlyLimit <= 0 {
            validationMessage = "每月上限需要大于 0"
            return
        }
        if customEnabled, customLimit <= 0 {
            validationMessage = "自定义区间上限需要大于 0"
            return
        }
        if customEnabled,
           CalorieDates.startOfDay(customStart) > CalorieDates.startOfDay(customEnd) {
            validationMessage = "自定义开始日期不能晚于结束日期"
            return
        }

        settings.dailyEnabled = dailyEnabled
        settings.dailyLimit = dailyLimit
        settings.monthlyEnabled = monthlyEnabled
        settings.monthlyLimit = monthlyLimit
        settings.customEnabled = customEnabled
        settings.customLimit = customLimit
        settings.customStart = customStart
        settings.customEnd = customEnd
        settings.updatedAt = .now
        try? context.save()
        dismiss()
    }
}
