import SwiftUI
import UIKit
import SwiftData

struct DeskpadConsoleView: View {
    @ObservedObject var client: DeskpadClient

    @Environment(\.dismiss) private var dismiss

    @StateObject private var layout = DeskpadLayoutStore.shared
    @StateObject private var quick = DeskpadQuickStore.shared
    @StateObject private var presets = DeskpadPresetStore.shared
    @StateObject private var macros = DeskpadMacroStore.shared
    @StateObject private var games = DeskpadGameStore.shared
    @StateObject private var zones = DeskpadZoneStore.shared
    @StateObject private var shortcutSlots = DeskpadShortcutSlotStore.shared
    @StateObject private var systemSlots = DeskpadSystemSlotStore.shared
    @StateObject private var quickSlots = DeskpadQuickSlotStore.shared

    @Query(sort: \Assignment.dueDate) private var assignments: [Assignment]
    @Query(sort: \Exam.date) private var exams: [Exam]
    @Query(sort: \ScheduleItem.date) private var schedules: [ScheduleItem]

    @State private var showSidebar = false
    @State private var showAddModule = false
    @State private var showLayoutEditor = false
    @State private var showQuickEditor = false
    @State private var showSavePreset = false
    @State private var showShortcutLibrary = false
    @State private var showAudioDetail = false
    @State private var showMacroEditor = false
    @State private var presetName = ""
    @State private var clipboardDraft = ""
    @State private var snippets: [String] = []
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?
    @State private var pendingPower: String?
    @State private var timerEnd: Date?
    @State private var timerRemaining: Int = 25 * 60
    @State private var timerRunning = false
    @State private var dragOffsets: [String: CGSize] = [:]
    @State private var showZoneEditor = false
    @State private var showFixedLayoutEditor = false
    @State private var editingZone: DeskpadZoneID = .topLeft
    @State private var page = 0
    @State private var pageDragOffset: CGFloat = 0
    @State private var selectedConfigID: String?
    @State private var showSizeEditor = false
    @State private var gameStartedAt: Date?
    @State private var showGamePicker = false
    @State private var showGameSessions = false
    @State private var showGameImport = false
    @State private var gameImportText = ""
    @State private var gamePickerConfigID = ""
    @AppStorage("lumen.deskpad.background") private var backgroundEffect = "aurora"
    @State private var isEditing = false

    private var gridGap: CGFloat { 8 }

    var body: some View {
        ZStack(alignment: .leading) {
            LumenBackground().ignoresSafeArea()
            DeskpadAmbientBackground(style: backgroundEffect)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            VStack(spacing: 0) {
                header
                fixedDashboard
            }
            if showSidebar {
                Color.black.opacity(0.18)
                    .ignoresSafeArea()
                    .onTapGesture { withAnimation(.snappy) { showSidebar = false } }
                sidebar
                    .transition(.move(edge: .leading).combined(with: .opacity))
                    .zIndex(2)
            }
        }
        .statusBarHidden()
        .onAppear {
            UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
            client.refreshVolume()
            client.refreshAudio()
            client.refreshMedia()
            client.refreshFocusedApp()
            client.refreshInput()
            loadSnippets()
            for macro in macros.macros where macro.autoRun {
                Task { await runMacro(macro) }
            }
        }
        .onDisappear {
            UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
            timerRunning = false
        }
        .sheet(isPresented: $showAddModule) {
            DeskpadAddModuleSheet(layout: layout, page: 0)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showZoneEditor) {
            DeskpadZoneEditor(zones: zones, zone: editingZone, shortcutSlots: shortcutSlots, systemSlots: systemSlots, quickSlots: quickSlots, quickItems: quick.items)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showFixedLayoutEditor, onDismiss: {
            isEditing = false
        }) {
            DeskpadFixedLayoutEditor(zones: zones, shortcutSlots: shortcutSlots, systemSlots: systemSlots, quickSlots: quickSlots, quickItems: quick.items)
                .presentationDetents([.large])
        }
        .sheet(isPresented: $showLayoutEditor) {
            DeskpadLayoutEditor(layout: layout)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showQuickEditor) {
            DeskpadQuickEditor(store: quick)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSavePreset) {
            DeskpadPresetNameSheet(name: $presetName) {
                presets.save(name: presetName, modules: layout.modules)
                presetName = ""
                showSavePreset = false
                showToast("预设已保存")
            }
            .presentationDetents([.height(220)])
        }
        .sheet(isPresented: $showShortcutLibrary) {
            DeskpadShortcutLibrary { keys in
                client.shortcut(keys)
                showToast("已发送")
            }
            .presentationDetents([.medium])
        }
        .sheet(isPresented: $showAudioDetail) {
            DeskpadAudioDetailView(client: client)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showMacroEditor) {
            DeskpadMacroEditor(store: macros)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showGamePicker) {
            DeskpadGamePicker(client: client) { game in
                layout.setGame(gamePickerConfigID, name: game.name, exe: game.exe)
                showGamePicker = false
            }
            .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showGameSessions) {
            DeskpadGameSessionsView(store: games, gameID: gamePickerConfigID.isEmpty ? "" : (layout.modules.first(where: { $0.id == gamePickerConfigID }).map { $0.gameExe.isEmpty ? $0.customTitle : $0.gameExe } ?? ""))
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showSizeEditor) {
            if let selectedConfigID {
                DeskpadSizeEditor(layout: layout, configID: selectedConfigID)
                    .presentationDetents([.height(320)])
            }
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.lumenInk.opacity(0.88)))
                    .padding(.bottom, 16)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    // MARK: Header

    private var header: some View {
        HStack(spacing: LumenSpacing.sm) {
            Button {
                haptic()
                withAnimation(.snappy) { showSidebar.toggle() }
            } label: {
                Image(systemName: "sidebar.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.lumenSurface))
            }
            .buttonStyle(DeskpadPressStyle())

            Button {
                haptic()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .bold))
                    .frame(width: 34, height: 34)
            }
            .buttonStyle(DeskpadPressStyle())

            VStack(alignment: .leading, spacing: 1) {
                Text(client.serverName)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                HStack(spacing: 5) {
                    Circle().fill(client.status.isConnected ? Color.lumenMint : Color.lumenCoral)
                        .frame(width: 5, height: 5)
                    Text(client.status.isConnected ? (client.latency.map { "\($0) ms" } ?? "已连接") : "连接已断开")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .lineLimit(1)

            Text("默认")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(Color.lumenInkTertiary)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(Capsule().fill(Color.lumenSurfaceAlt))

            Spacer()

            TimelineView(.periodic(from: .now, by: 1)) { context in
                VStack(spacing: 0) {
                    Text(context.date.formatted(.dateTime.month().day().weekday(.abbreviated)))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(context.date.formatted(date: .omitted, time: .standard))
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color.lumenInk)
                }
            }

            Spacer()

            HStack(spacing: 7) {
                headerPowerButton("power", label: "关机", action: "shutdown", tint: Color.lumenCoral)
                headerPowerButton("arrow.clockwise", label: "重启", action: "restart", tint: Color.lumenAmber)
                headerButton(isEditing ? "checkmark" : "pencil", label: isEditing ? "完成编辑" : "编辑") {
                    withAnimation(.snappy) { isEditing.toggle() }
                    if isEditing { showFixedLayoutEditor = true }
                }
                headerButton("rectangle.portrait.and.arrow.right", label: "断开") {
                    client.disconnect()
                    dismiss()
                }
            }
        }
        .padding(.horizontal, LumenSpacing.md)
        .padding(.vertical, 8)
    }

    private func headerPowerButton(_ symbol: String, label: String, action: String, tint: Color) -> some View {
        let pending = pendingPower == action
        return Button {
            haptic()
            if pending {
                client.system(action)
                pendingPower = nil
                showToast("已发送\(label)指令")
            } else {
                pendingPower = action
                showToast("再按一次确认\(label)")
            }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 13, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(pending ? tint : tint.opacity(0.12)))
                .foregroundStyle(pending ? .white : tint)
        }
        .buttonStyle(DeskpadPressStyle())
        .accessibilityLabel(label)
    }

    private func headerButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Circle().fill(Color.lumenSurface))
        }
        .buttonStyle(DeskpadPressStyle())
        .foregroundStyle(Color.lumenInkSecondary)
        .accessibilityLabel(label)
    }

    // MARK: Fixed dashboard

    private var fixedDashboard: some View {
        GeometryReader { proxy in
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    zoneCard(.topLeft, height: proxy.size.height)
                    zoneCard(.topRight, height: proxy.size.height)
                }
                .frame(maxHeight: .infinity)
                HStack(spacing: 8) {
                    zoneCard(.middleLeft, height: proxy.size.height)
                    zoneCard(.middleRight, height: proxy.size.height)
                }
                .frame(maxHeight: .infinity)
                HStack(spacing: 8) {
                    zoneCard(.bottomLeft, height: proxy.size.height)
                    zoneCard(.bottomRight, height: proxy.size.height)
                }
                .frame(maxHeight: .infinity)
            }
            .padding(.horizontal, 12)
            .padding(.bottom, 12)
        }
    }

    private func zoneCard(_ id: DeskpadZoneID, height: CGFloat) -> some View {
        let zone = zones.zone(id)
        let active = [zone.left, zone.right].compactMap { $0 }.filter { $0 != .empty }
        return ZStack(alignment: .topTrailing) {
            Group {
                if active.count == 1 {
                    zoneSide(active[0], zone: id)
                } else if active.count >= 2 {
                    HStack(spacing: 8) {
                        zoneSide(active[0], zone: id)
                        zoneSide(active[1], zone: id)
                    }
                } else {
                    Color.clear
                }
            }
            .allowsHitTesting(!isEditing)

            if isEditing {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.lumenAccent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
                    .allowsHitTesting(false)
                Text("编辑")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.lumenAccent)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Capsule().fill(Color.lumenSurface))
                    .padding(8)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            guard isEditing else { return }
            haptic()
            showFixedLayoutEditor = true
        }
    }

    @ViewBuilder
    private func zoneSide(_ module: DeskpadModule, zone: DeskpadZoneID) -> some View {
        if module == .empty {
            Color.clear
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                if module != .overview && module != .launch {
                    HStack(spacing: 5) {
                        Image(systemName: module.symbol)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(module.tint)
                        Text(module.title)
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(Color.lumenInkSecondary)
                        Spacer(minLength: 0)
                    }
                }
                zoneContent(module)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .padding(module == .launch ? 0 : 11)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                if module == .launch {
                    Color.clear
                } else {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .fill(Color.lumenSurface)
                        .shadow(color: .black.opacity(0.035), radius: 8, y: 3)
                }
            }
            .overlay {
                if module != .launch {
                    RoundedRectangle(cornerRadius: 17, style: .continuous)
                        .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 17, style: .continuous))
        }
    }

    @ViewBuilder
    private func zoneContent(_ module: DeskpadModule) -> some View {
        switch module {
        case .overview: overviewContent
        case .shortcuts: fixedShortcutGrid
        case .system: fixedSystemGrid
        case .launch: fixedQuickGrid
        case .empty: Color.clear
        case .volume: ScrollView { volumeContent(width: 6) }.scrollIndicators(.hidden)
        default:
            moduleContent(module, config: DeskpadModuleConfig(kind: module, width: 6, height: 3))
        }
    }

    private var overviewContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            connectionContent
            Divider().opacity(0.35)
            mediaContent
            Spacer(minLength: 0)
        }
    }

    private var fixedShortcutGrid: some View {
        VStack(spacing: 5) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        let keys = shortcutSlots.keys[index]
                        let preset = DeskpadShortcutPreset.all.first(where: { $0.keys == keys })
                        Button {
                            guard let preset else { return }
                            haptic()
                            client.shortcut(preset.keys)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: preset?.symbol ?? "plus")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(preset?.title ?? "未设置")
                                    .font(.system(size: 9, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(preset == nil ? Color.lumenInkTertiary : Color.lumenInk)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.lumenSurfaceAlt))
                        }
                        .buttonStyle(DeskpadPressStyle())
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var fixedSystemGrid: some View {
        VStack(spacing: 5) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        let action = DeskpadSystemAction.all.first(where: { $0.id == systemSlots.ids[index] })
                        Button {
                            guard let action else { return }
                            performSystemAction(action.id)
                        } label: {
                            VStack(spacing: 3) {
                                Image(systemName: action?.symbol ?? "plus")
                                    .font(.system(size: 14, weight: .semibold))
                                Text(action == nil ? "未设置" : (pendingPower == action?.id ? "确认" : action!.title))
                                    .font(.system(size: 9, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(action == nil ? Color.lumenInkTertiary : Color.lumenInk)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 9).fill(Color.lumenSurfaceAlt))
                        }
                        .buttonStyle(DeskpadPressStyle())
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private var fixedQuickGrid: some View {
        VStack(spacing: 6) {
            ForEach(0..<2, id: \.self) { row in
                HStack(spacing: 6) {
                    ForEach(0..<3, id: \.self) { column in
                        let index = row * 3 + column
                        let item = quick.items.first(where: { $0.id == quickSlots.ids[index] })
                        Button {
                            guard let item else { return }
                            haptic()
                            client.launch(item.target)
                        } label: {
                            VStack(spacing: 5) {
                                Image(systemName: item?.symbol ?? "plus")
                                    .font(.system(size: 20, weight: .semibold))
                                Text(item?.title ?? "未设置")
                                    .font(.system(size: 10, weight: .semibold))
                                    .lineLimit(1)
                            }
                            .foregroundStyle(item == nil ? Color.lumenInkTertiary : .white)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .background(RoundedRectangle(cornerRadius: 12).fill(item.map { Color.lumenAccent($0.colorKey) } ?? Color.lumenSurfaceAlt))
                        }
                        .buttonStyle(DeskpadPressStyle())
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func performSystemAction(_ id: String) {
        haptic()
        if id == "shutdown" || id == "restart" {
            if pendingPower == id {
                client.system(id)
                pendingPower = nil
            } else {
                pendingPower = id
                showToast("再按一次确认")
            }
            return
        }
        switch id {
        case "switch": client.shortcut("alt+tab")
        case "minimize": client.window("minimize")
        case "desktop": client.system("showDesktop")
        case "screenshot": client.system("screenshot")
        case "lock": client.system("lock")
        case "sleep": client.system("sleep")
        default: break
        }
    }

    // MARK: Floating sidebar

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Text("Deskpad")
                    .font(.headline.weight(.bold))
                Spacer()
                Button {
                    withAnimation(.snappy) { showSidebar = false }
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption.weight(.bold))
                        .frame(width: 26, height: 26)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenInkTertiary)
            }

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("默认布局")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenInkTertiary)
                        .textCase(.uppercase)
                        .tracking(1.2)

                    ForEach(DeskpadZoneID.allCases) { id in
                        let zone = zones.zone(id)
                        Button {
                            haptic()
                            showFixedLayoutEditor = true
                            showSidebar = false
                        } label: {
                            sidebarRow(
                                id.title,
                                symbol: zone.left.symbol,
                                detail: zone.right == nil ? zone.left.title : "\(zone.left.title) + \(zone.right?.title ?? "")"
                            )
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        haptic()
                        isEditing.toggle()
                        showSidebar = false
                        if isEditing { showFixedLayoutEditor = true }
                    } label: {
                        Label(isEditing ? "完成编辑" : "进入编辑模式", systemImage: "pencil")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.lumenAccent)

                    Button { haptic(); showQuickEditor = true } label: {
                        sidebarRow("快捷方式库", symbol: "square.grid.2x2", detail: "图标 / 颜色 / 路径")
                    }
                    .buttonStyle(.plain)

                    Divider().opacity(0.4)
                    Text("外观")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenInkTertiary)
                        .textCase(.uppercase)
                        .tracking(1.2)
                    Picker("背景光效", selection: $backgroundEffect) {
                        Text("极光").tag("aurora")
                        Text("边缘 RGB").tag("rgb")
                        Text("关闭").tag("none")
                    }
                    .pickerStyle(.segmented)

                    Divider().opacity(0.4)
                    Text("当前设备")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenInkTertiary)
                        .textCase(.uppercase)
                        .tracking(1.2)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(client.pairing?.displayHost ?? "—")
                            .font(.caption.weight(.semibold))
                        Text(client.capabilities.isEmpty ? "正在读取能力…" : "\(client.capabilities.count) 项能力")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }
                .padding(.bottom, 20)
            }
            .scrollIndicators(.hidden)
        }
        .padding(18)
        .frame(width: 260)
        .frame(maxHeight: .infinity)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
        .padding(.leading, 12)
        .padding(.vertical, 12)
    }

    private func sidebarRow(_ title: String, symbol: String, detail: String) -> some View {
        HStack(spacing: 9) {
            Image(systemName: symbol)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 28, height: 28)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.lumenAccentSoft))
            VStack(alignment: .leading, spacing: 1) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(Color.lumenInk)
                Text(detail).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            }
            Spacer(minLength: 0)
        }
        .contentShape(Rectangle())
    }

    // MARK: Grid

    private var grid: some View {
        GeometryReader { proxy in
            HStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { index in
                    pageCanvas(index: index, size: proxy.size)
                        .frame(width: proxy.size.width, height: proxy.size.height)
                        .allowsHitTesting(index == page)
                }
            }
            .frame(width: proxy.size.width * 3, alignment: .leading)
            .offset(x: -CGFloat(page) * proxy.size.width + pageDragOffset)
        }
        .clipped()
        .frame(maxHeight: .infinity)
    }

    private func pageCanvas(index: Int, size: CGSize) -> some View {
        let configs = layout.visible.filter { config in
            config.page == index &&
            (config.kind != .presentation || client.presentationAvailable || config.variant == "force")
        }
        let rows = max(layout.rowCount(for: index), 1)
        let availableHeight = max(size.height - 8, 240)
        let row = min(96, max(44, (availableHeight - gridGap * CGFloat(rows - 1)) / CGFloat(rows)))
        let cell = max(18, (size.width - 32 - gridGap * 11) / 12)
        return ZStack(alignment: .topLeading) {
            ForEach(configs) { config in
                let drag = dragOffsets[config.id] ?? .zero
                let width = max(cell * CGFloat(config.width) + gridGap * CGFloat(config.width - 1), 72)
                let height = max(row * CGFloat(config.height) + gridGap * CGFloat(config.height - 1), 56)
                moduleCard(config)
                    .frame(width: width, height: height, alignment: .topLeading)
                    .offset(
                        x: CGFloat(config.column) * (cell + gridGap) + drag.width,
                        y: CGFloat(config.row) * (row + gridGap) + drag.height
                    )
                    .zIndex(drag == .zero ? 1 : 10)
                    .allowsHitTesting(!isEditing)
                    .overlay {
                        if isEditing {
                            editOverlay(config: config, cell: cell, rowHeight: row)
                        }
                    }
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
        .padding(.horizontal, 16)
    }

    private func editOverlay(config: DeskpadModuleConfig, cell: CGFloat, rowHeight: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            Color.clear.contentShape(Rectangle())
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.lumenAccent, style: StrokeStyle(lineWidth: 1.5, dash: [6, 4]))
            HStack {
                Image(systemName: "arrow.up.and.down.and.arrow.left.and.right")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(Color.lumenAccent)
                Spacer()
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(Color.lumenAccent)
            }
            .padding(8)
        }
        .gesture(
            DragGesture(minimumDistance: 4)
                .onChanged { value in
                    dragOffsets[config.id] = value.translation
                }
                .onEnded { value in
                    let stepX = cell + gridGap
                    let stepY = rowHeight + gridGap
                    let targetColumn = config.column + Int((value.translation.width / stepX).rounded())
                    let targetRow = config.row + Int((value.translation.height / stepY).rounded())
                    withAnimation(.snappy) {
                        layout.move(config.id, toColumn: max(0, targetColumn), row: max(0, targetRow))
                        dragOffsets[config.id] = .zero
                    }
                    haptic()
                }
        )
        .onTapGesture {
            haptic()
            selectedConfigID = config.id
            showSizeEditor = true
        }
    }

    @ViewBuilder
    private func moduleCard(_ config: DeskpadModuleConfig) -> some View {
        let module = config.kind
        VStack(alignment: .leading, spacing: 8) {
            if module != .launch {
                HStack(spacing: 5) {
                    Image(systemName: module.symbol)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(module.tint)
                    Text(module.title)
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(Color.lumenInkSecondary)
                    Spacer(minLength: 0)
                    if module == .connection {
                        Circle().fill(client.status.isConnected ? Color.lumenMint : Color.lumenCoral)
                            .frame(width: 4, height: 4)
                    }
                    if module == .volume {
                        Button {
                            haptic()
                            showAudioDetail = true
                        } label: {
                            Image(systemName: "info.circle")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            moduleContent(module, config: config)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(module == .launch ? 0 : 12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background {
            if module == .launch {
                Color.clear
            } else {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(Color.lumenSurface)
                    .shadow(color: .black.opacity(0.035), radius: 8, y: 3)
            }
        }
        .overlay {
            if module != .launch {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .dynamicTypeSize(.large)
    }

    @ViewBuilder
    private func moduleContent(_ module: DeskpadModule, config: DeskpadModuleConfig) -> some View {
        switch module {
        case .connection: connectionContent
        case .overview: overviewContent
        case .empty: Color.clear
        case .volume: volumeContent(width: config.width)
        case .media: mediaContent
        case .clipboard: clipboardContent
        case .launch: shortcutContent(config: config)
        case .shortcuts: shortcutsContent
        case .shortcut: singleShortcutContent(config: config)
        case .input: inputMonitorContent(rate: config.variant)
        case .inputKey: inputKeyContent(config: config)
        case .inputStats: inputStatsContent
        case .gametime: gameTimeContent(config: config)
        case .system: systemContent
        case .presentation: presentationContent
        case .clock: clockContent
        case .timer: timerContent
        case .agenda: agendaContent
        case .assignments: assignmentsContent
        case .exams: examsContent
        case .macros: macrosContent
        }
    }

    // MARK: Connection

    private var connectionContent: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(client.computerName.isEmpty ? client.serverName : client.computerName)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .lineLimit(1)
            Text(client.computerModel.isEmpty ? client.pairing?.displayHost ?? "—" : client.computerModel)
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
            HStack(spacing: 8) {
                Text("端口 \(client.pairing?.port ?? 0)")
                Text("开机 \(client.bootTimeLabel)")
            }
            .font(.system(size: 9, weight: .medium, design: .monospaced))
            .foregroundStyle(Color.lumenInkTertiary)
        }
    }

    // MARK: Volume

    @ViewBuilder
    private func volumeContent(width: Int) -> some View {
        let compact = width <= 2
        let detailed = width >= 4
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: client.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenViolet)
                Slider(value: Binding(get: { client.volume }, set: { client.setVolume($0) }), in: 0...100)
                    .tint(Color.lumenViolet)
                Text("\(Int(client.volume))")
                    .font(.caption2.monospacedDigit().weight(.semibold))
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(width: 24)
                Button { client.toggleMute() } label: {
                    Image(systemName: client.muted ? "speaker.wave.2" : "speaker.slash")
                        .font(.caption2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenViolet)
            }

            Menu {
                ForEach(client.audioDevices) { device in
                    Button(device.name) { client.selectAudioDevice(device.id) }
                }
            } label: {
                HStack(spacing: 3) {
                    Image(systemName: "hifispeaker")
                    Text(client.outputDevice).lineLimit(1)
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.up.chevron.down")
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
            }

            if !compact {
                let apps = detailed ? client.audioSessions : Array(client.audioSessions.prefix(3))
                if apps.isEmpty {
                    Text("没有检测到正在发声的应用")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                } else {
                    ForEach(apps) { app in
                        HStack(spacing: 5) {
                            Text(app.name)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(Color.lumenInkSecondary)
                                .lineLimit(1)
                                .frame(width: 60, alignment: .leading)
                            Slider(value: Binding(get: { app.volume }, set: { client.setAppVolume(app.id, volume: $0) }), in: 0...100)
                                .tint(app.color)
                            Text("\(Int(app.volume))")
                                .font(.system(size: 8, design: .monospaced))
                                .foregroundStyle(Color.lumenInkTertiary)
                                .frame(width: 18)
                        }
                    }
                }
            }
        }
    }

    // MARK: Media

    private var mediaContent: some View {
        VStack(alignment: .leading, spacing: 7) {
            if client.nowPlayingTitle.isEmpty {
                Text("没有检测到正在播放的媒体")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            } else {
                Text(client.nowPlayingTitle)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                if !client.nowPlayingArtist.isEmpty {
                    Text(client.nowPlayingArtist)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                }
                ProgressView(value: client.mediaProgress, total: max(client.mediaDuration, 1))
                    .tint(Color.lumenAccent)
                HStack {
                    Text(timeLabel(client.mediaProgress))
                    Spacer()
                    Text(timeLabel(client.mediaDuration))
                }
                .font(.system(size: 8, design: .monospaced))
                .foregroundStyle(Color.lumenInkTertiary)
            }
            HStack(spacing: 9) {
                mediaButton("backward.fill") { client.media("previous") }
                mediaButton(client.isPlaying ? "pause.fill" : "play.fill", prominent: true) { client.media("playPause") }
                mediaButton("forward.fill") { client.media("next") }
                Spacer()
                Button { client.refreshMedia() } label: {
                    Image(systemName: "arrow.clockwise").font(.caption2)
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }

    // MARK: Clipboard

    private var clipboardContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextEditor(text: $clipboardDraft)
                .font(.system(size: 10))
                .frame(minHeight: 52, maxHeight: .infinity)
                .scrollContentBackground(.hidden)
                .padding(5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.lumenSurfaceAlt))
            HStack(spacing: 5) {
                smallAction("读取", symbol: "arrow.down.to.line") {
                    Task {
                        if let text = await client.requestClipboard() {
                            clipboardDraft = text
                            rememberSnippet(text)
                            showToast("已读取电脑剪切板")
                        } else if client.clipboardSensitive {
                            clipboardDraft = ""
                            showToast("敏感应用：已阻止读取剪切板")
                        }
                    }
                }
                smallAction("发送", symbol: "arrow.up.to.line") {
                    client.setClipboard(clipboardDraft)
                    showToast("已发送到电脑")
                }
                smallAction("保存", symbol: "pin") { saveSnippet() }
            }
            if !snippets.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 5) {
                        ForEach(snippets.prefix(8), id: \.self) { snippet in
                            Button {
                                clipboardDraft = snippet
                                client.setClipboard(snippet)
                                showToast("已设为电脑剪切板")
                            } label: {
                                Text(snippet).font(.caption2).lineLimit(1)
                                    .padding(.horizontal, 7).frame(height: 24)
                                    .background(Capsule().fill(Color.lumenAmber.opacity(0.12)))
                                    .foregroundStyle(Color.lumenAmber)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    clipboardDraft = snippet
                                    client.setClipboard(snippet)
                                } label: { Label("设为电脑剪切板", systemImage: "desktopcomputer") }
                                Button {
                                    UIPasteboard.general.string = snippet
                                    showToast("已复制到手机剪切板")
                                } label: { Label("复制到手机", systemImage: "iphone") }
                            }
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        }
        .task {
            while !Task.isCancelled {
                if let text = await client.requestClipboard(), !text.isEmpty, !client.clipboardSensitive {
                    clipboardDraft = text
                    rememberSnippet(text)
                }
                try? await Task.sleep(nanoseconds: 4_000_000_000)
            }
        }
    }

    // MARK: Quick launch

    private func shortcutContent(config: DeskpadModuleConfig) -> some View {
        let item = quick.items.first(where: { $0.id == config.shortcutID }) ?? quick.items.first
        return VStack(alignment: .leading, spacing: 6) {
            if let item {
                Button {
                    haptic()
                    client.launch(item.target)
                } label: {
                    VStack(spacing: 7) {
                        Image(systemName: item.symbol)
                            .font(.system(size: 25, weight: .semibold))
                        Text(item.title)
                            .font(.caption.weight(.semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(
                        RoundedRectangle(cornerRadius: 14)
                            .fill(Color.lumenAccent(item.colorKey))
                    )
                }
                .buttonStyle(DeskpadPressStyle())
            } else {
                Text("还没有快捷方式").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }

    private func singleShortcutContent(config: DeskpadModuleConfig) -> some View {
        let title = config.customTitle.isEmpty ? config.shortcutKeys.uppercased() : config.customTitle
        let symbol = config.customSymbol.isEmpty ? "command" : config.customSymbol
        return Button {
            haptic()
            client.shortcut(config.shortcutKeys)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol)
                    .font(.system(size: 25, weight: .semibold))
                Text(title).font(.caption.weight(.bold)).lineLimit(1)
                Text(config.shortcutKeys).font(.system(size: 8, design: .monospaced)).opacity(0.8)
            }
            .foregroundStyle(.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(RoundedRectangle(cornerRadius: 15).fill(Color.lumenAccent(config.customColor)))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func inputMonitorContent(rate: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                inputMetric("键盘", value: client.inputStats.keys, symbol: "keyboard")
                inputMetric("点击", value: client.inputStats.clicks, symbol: "cursorarrow.click")
            }
            HStack(spacing: 10) {
                inputMetric("日均按键", value: client.inputStats.averageKeys, symbol: "calendar")
                inputMetric("日均点击", value: client.inputStats.averageClicks, symbol: "cursorarrow")
            }
            HStack(spacing: 3) {
                ForEach(Array(topInputKeys.enumerated()), id: \.offset) { pair in
                    let item = pair.element
                    Text("\(item.0) \(item.1)")
                        .font(.system(size: 8, weight: .medium))
                        .padding(.horizontal, 5).padding(.vertical, 3)
                        .background(Capsule().fill(Color.lumenAmber.opacity(0.12)))
                        .foregroundStyle(Color.lumenAmber)
                }
            }
            Button { client.refreshInput() } label: {
                Label("刷新统计", systemImage: "arrow.clockwise").font(.caption2)
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenAccent)
        }
        .task(id: rate) {
            while !Task.isCancelled {
                client.refreshInput()
                let seconds = rate == "3" ? 3.0 : 1.0
                try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            }
        }
    }

    private var topInputKeys: [(String, Int)] {
        client.inputStats.perKey.sorted { $0.value > $1.value }.prefix(3).map { ($0.key, $0.value) }
    }

    private func inputKeyContent(config: DeskpadModuleConfig) -> some View {
        let key = config.inputKey.isEmpty ? "A" : config.inputKey
        let value = client.inputStats.perKey[key] ?? 0
        return VStack(alignment: .leading, spacing: 5) {
            Text(key).font(.system(size: 22, weight: .bold, design: .rounded))
                .foregroundStyle(Color.lumenCoral)
            Text("\(value) 次").font(.caption.weight(.semibold)).foregroundStyle(Color.lumenInk)
            Text("累计按键").font(.system(size: 8)).foregroundStyle(Color.lumenInkTertiary)
        }
    }

    private var inputStatsContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("\(client.inputStats.keys + client.inputStats.clicks)")
                    .font(.system(size: 25, weight: .bold, design: .rounded).monospacedDigit())
                Text("次输入").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            }
            Text("键盘 \(client.inputStats.keys) · 鼠标 \(client.inputStats.clicks)")
                .font(.caption2).foregroundStyle(Color.lumenInkSecondary)
            Text("日均 \(client.inputStats.averageKeys + client.inputStats.averageClicks) 次 · \(client.inputStats.daily.count) 天")
                .font(.system(size: 8)).foregroundStyle(Color.lumenInkTertiary)
        }
    }

    private func inputMetric(_ title: String, value: Int, symbol: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Label(title, systemImage: symbol).font(.system(size: 9, weight: .medium)).foregroundStyle(Color.lumenInkTertiary)
            Text("\(value)").font(.system(size: 18, weight: .bold, design: .rounded).monospacedDigit()).foregroundStyle(Color.lumenInk)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func gameTimeContent(config: DeskpadModuleConfig) -> some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let gameID = config.gameExe.isEmpty ? config.customTitle : config.gameExe
            let running = gameStartedAt != nil
            let stored = games.total(for: gameID)
            let elapsed = stored + (gameStartedAt.map { context.date.timeIntervalSince($0) } ?? 0)
            VStack(alignment: .leading, spacing: 5) {
                Text(gameLabel(elapsed))
                    .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(running ? Color.lumenCoral : Color.lumenInk)
                Text(config.customTitle.isEmpty ? "未设置游戏" : config.customTitle)
                    .font(.caption2).foregroundStyle(Color.lumenInkTertiary).lineLimit(1)
                Text(client.gameRunning ? "已检测到游戏运行" : "等待游戏启动")
                    .font(.system(size: 8))
                    .foregroundStyle(client.gameRunning ? Color.lumenMint : Color.lumenInkTertiary)
                HStack(spacing: 5) {
                    Button(running ? "停止" : "开始") {
                        if let start = gameStartedAt {
                            games.add(gameID: gameID, gameName: config.customTitle, start: start, end: context.date)
                            gameStartedAt = nil
                        } else {
                            gameStartedAt = context.date
                        }
                    }
                    .font(.caption2.weight(.semibold))
                    .buttonStyle(.borderedProminent)
                    .tint(running ? Color.lumenCoral : Color.lumenMint)
                    Button("选择") {
                        gamePickerConfigID = config.id
                        showGamePicker = true
                    }
                    .font(.caption2)
                    Button("记录") {
                        gamePickerConfigID = config.id
                        showGameSessions = true
                    }
                    .font(.caption2)
                }
                HStack(spacing: 5) {
                    Button("导入时长") {
                        gamePickerConfigID = config.id
                        gameImportText = ""
                        showGameImport = true
                    }
                    .font(.system(size: 9))
                    Text("今日 \(gameLabel(games.today(for: gameID)))")
                        .font(.system(size: 9))
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
            .task(id: gameID) {
                while !Task.isCancelled {
                    client.refreshGameStatus(exe: gameID)
                    try? await Task.sleep(nanoseconds: 5_000_000_000)
                }
            }
            .onChange(of: client.gameRunning) { _, isRunning in
                if isRunning, gameStartedAt == nil {
                    gameStartedAt = Date()
                } else if !isRunning, let start = gameStartedAt {
                    games.add(gameID: gameID, gameName: config.customTitle, start: start, end: Date())
                    gameStartedAt = nil
                }
            }
            .alert("导入已有游戏时长", isPresented: $showGameImport) {
                TextField("小时，例如 12.5", text: $gameImportText)
                    .keyboardType(.decimalPad)
                Button("导入") {
                    if let hours = Double(gameImportText) {
                        games.importTime(gameID: gameID, gameName: config.customTitle, hours: hours)
                    }
                    gameImportText = ""
                }
                Button("取消", role: .cancel) {}
            } message: {
                Text("导入到「\(config.customTitle)」的总时长中。")
            }
        }
    }

    private func gameLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }

    // MARK: Shortcuts

    private var shortcutsContent: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(client.focusedApp.isEmpty ? "当前应用：未读取" : "当前应用：\(client.focusedApp)")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 5) {
                shortcutButton("复制", keys: "ctrl+c", symbol: "doc.on.doc")
                shortcutButton("粘贴", keys: "ctrl+v", symbol: "doc.on.clipboard")
                shortcutButton("撤销", keys: "ctrl+z", symbol: "arrow.uturn.backward")
                shortcutButton("保存", keys: "ctrl+s", symbol: "square.and.arrow.down")
                shortcutButton("切换", keys: "alt+tab", symbol: "arrow.left.arrow.right")
                shortcutButton("Esc", keys: "escape", symbol: "xmark.circle")
            }
            Button { haptic(); showShortcutLibrary = true } label: {
                Label("更多快捷键", systemImage: "ellipsis.circle")
                    .font(.caption2.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenAccent)
        }
    }

    // MARK: System / window

    private var systemContent: some View {
        VStack(spacing: 5) {
            HStack(spacing: 5) {
                systemButton("切换窗口", symbol: "arrow.left.arrow.right") { client.shortcut("alt+tab") }
                systemButton("最小化", symbol: "minus.square") { client.window("minimize") }
                systemButton("显示桌面", symbol: "rectangle.on.rectangle") { client.system("showDesktop") }
            }
            HStack(spacing: 5) {
                systemButton("截屏", symbol: "camera.fill") { client.system("screenshot") }
                systemButton("锁屏", symbol: "lock.fill") { client.system("lock") }
                systemButton("休眠", symbol: "moon.zzz.fill") { client.system("sleep") }
            }
            HStack(spacing: 5) {
                powerButton("关机", symbol: "power", action: "shutdown", tint: Color.lumenCoral)
                powerButton("重启", symbol: "arrow.clockwise", action: "restart", tint: Color.lumenAmber)
            }
        }
    }

    private func powerButton(_ title: String, symbol: String, action: String, tint: Color) -> some View {
        let pending = pendingPower == action
        return Button {
            haptic()
            if pending {
                client.system(action)
                pendingPower = nil
                showToast("已发送\(title)指令")
            } else {
                pendingPower = action
                showToast("再按一次确认\(title)")
            }
        } label: {
            Label(pending ? "确认\(title)" : title, systemImage: symbol)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(pending ? .white : tint)
                .frame(maxWidth: .infinity, minHeight: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(pending ? tint : tint.opacity(0.1)))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    // MARK: Presentation

    private var presentationContent: some View {
        HStack(spacing: 5) {
            presentationButton("上一页", symbol: "chevron.left") { client.shortcut("pageup") }
            presentationButton("下一页", symbol: "chevron.right") { client.shortcut("pagedown") }
            presentationButton("黑屏", symbol: "rectangle.slash") { client.shortcut("b") }
        }
    }

    // MARK: Clock / timer

    private var clockContent: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            VStack(alignment: .leading, spacing: 1) {
                Text(context.date.formatted(date: .omitted, time: .shortened))
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(Color.lumenInk)
                Text(context.date.formatted(.dateTime.weekday(.wide).month().day()))
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
    }

    private var timerContent: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let remaining = timerEnd.map { max(0, Int($0.timeIntervalSince(context.date))) } ?? timerRemaining
            VStack(alignment: .leading, spacing: 5) {
                Text(timeLabel(Double(remaining)))
                    .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(timerEnd == nil ? Color.lumenInk : Color.lumenCoral)
                HStack(spacing: 5) {
                    timerButton(timerRunning ? "pause.fill" : "play.fill") {
                        if timerRunning {
                            timerRunning = false
                            timerEnd = nil
                        } else {
                            timerEnd = Date().addingTimeInterval(TimeInterval(max(timerRemaining, 1)))
                            timerRunning = true
                        }
                    }
                    timerButton("arrow.counterclockwise") {
                        timerRunning = false
                        timerEnd = nil
                        timerRemaining = 25 * 60
                    }
                    Button("25m") { timerRemaining = 25 * 60; timerEnd = Date().addingTimeInterval(1500); timerRunning = true }
                        .font(.caption2)
                    Button("5m") { timerRemaining = 5 * 60; timerEnd = Date().addingTimeInterval(300); timerRunning = true }
                        .font(.caption2)
                }
            }
        }
    }

    // MARK: Agenda / assignments / exams

    private var agendaContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            let upcoming = schedules.filter { $0.date >= Calendar.current.startOfDay(for: .now) }.prefix(3)
            if upcoming.isEmpty {
                Text("今天没有日程").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            } else {
                ForEach(Array(upcoming)) { item in
                    HStack(spacing: 5) {
                        Circle().fill(Color.lumenAccent).frame(width: 4, height: 4)
                        Text(item.title).font(.caption2).lineLimit(1)
                        Spacer()
                        Text(item.date.formatted(.dateTime.hour().minute())).font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }
            }
        }
    }

    private var assignmentsContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            let pending = assignments.filter { !$0.done }.prefix(3)
            if pending.isEmpty {
                Text("没有未完成作业").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            } else {
                ForEach(Array(pending)) { item in
                    HStack(spacing: 5) {
                        Image(systemName: "circle").font(.system(size: 8)).foregroundStyle(Color.lumenAmber)
                        Text(item.title).font(.caption2).lineLimit(1)
                        Spacer()
                        Text(item.dueDate.formatted(.dateTime.month().day())).font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }
            }
        }
    }

    private var examsContent: some View {
        VStack(alignment: .leading, spacing: 4) {
            let upcoming = exams.filter { $0.date >= Calendar.current.startOfDay(for: .now) }.prefix(3)
            if upcoming.isEmpty {
                Text("近期没有考试").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
            } else {
                ForEach(Array(upcoming)) { item in
                    HStack(spacing: 5) {
                        Image(systemName: "graduationcap.fill").font(.system(size: 8)).foregroundStyle(Color.lumenMint)
                        Text(item.title).font(.caption2).lineLimit(1)
                        Spacer()
                        Text(item.date.formatted(.dateTime.month().day())).font(.system(size: 8, design: .monospaced))
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                }
            }
        }
    }

    private var macrosContent: some View {
        VStack(alignment: .leading, spacing: 5) {
            if macros.macros.isEmpty {
                Text("还没有宏，创建一串操作后一键执行")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            } else {
                ForEach(macros.macros.prefix(4)) { macro in
                    HStack(spacing: 5) {
                        Button {
                            haptic()
                            Task { await runMacro(macro) }
                        } label: {
                            HStack(spacing: 5) {
                                Image(systemName: macro.autoRun ? "bolt.badge.clock.fill" : "bolt.fill")
                                    .font(.system(size: 9, weight: .semibold))
                                Text(macro.name).font(.caption2.weight(.semibold)).lineLimit(1)
                                Spacer()
                                Text("\(macro.steps.count) 步").font(.system(size: 8)).foregroundStyle(Color.lumenInkTertiary)
                            }
                            .foregroundStyle(Color.lumenInk)
                            .frame(maxWidth: .infinity, minHeight: 27)
                            .padding(.horizontal, 7)
                            .background(RoundedRectangle(cornerRadius: 7).fill(Color.lumenSurfaceAlt))
                        }
                        .buttonStyle(DeskpadPressStyle())
                    }
                }
            }
            Button { haptic(); showMacroEditor = true } label: {
                Label("编辑宏", systemImage: "plus")
                    .font(.caption2.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenAccent)
        }
    }

    private func runMacro(_ macro: DeskpadMacro) async {
        for step in macro.steps {
            switch step.kind {
            case .shortcut: client.shortcut(step.value)
            case .launch: client.launch(step.value)
            case .media: client.media(step.value)
            case .system: client.system(step.value)
            case .clipboard: client.setClipboard(step.value)
            case .delay: break
            }
            let delay = max(step.delay, step.kind == .delay ? (Double(step.value) ?? 0) : 0)
            if delay > 0 {
                try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            }
        }
        showToast("宏「\(macro.name)」执行完成")
    }

    private func mediaButton(_ symbol: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button { haptic(); action() } label: {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 14 : 11, weight: .bold))
                .foregroundStyle(prominent ? .white : Color.lumenInk)
                .frame(width: prominent ? 34 : 28, height: prominent ? 34 : 28)
                .background(Circle().fill(prominent ? Color.lumenAccent : Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func smallAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { haptic(); action() } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 8, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 25)
        }
        .buttonStyle(.bordered)
        .tint(Color.lumenAccent)
    }

    private func shortcutButton(_ title: String, keys: String, symbol: String) -> some View {
        Button { haptic(); client.shortcut(keys) } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 8, weight: .semibold))
            }
            .foregroundStyle(Color.lumenInk)
            .frame(maxWidth: .infinity, minHeight: 35)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func systemButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { haptic(); action() } label: {
            VStack(spacing: 3) {
                Image(systemName: symbol).font(.system(size: 10, weight: .semibold))
                Text(title).font(.system(size: 8, weight: .medium)).lineLimit(1)
            }
            .foregroundStyle(Color.lumenInk)
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 7).fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func presentationButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button { haptic(); action() } label: {
            Label(title, systemImage: symbol)
                .font(.system(size: 8, weight: .semibold))
                .frame(maxWidth: .infinity, minHeight: 32)
        }
        .buttonStyle(.bordered)
        .tint(Color.lumenAmber)
    }

    private func timerButton(_ symbol: String, action: @escaping () -> Void) -> some View {
        Button { haptic(); action() } label: {
            Image(systemName: symbol)
                .font(.system(size: 10, weight: .bold))
                .frame(width: 26, height: 26)
                .background(Circle().fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func timeLabel(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%d:%02d", total / 60, total % 60)
    }

    private func saveSnippet() {
        rememberSnippet(clipboardDraft)
        showToast("片段已保存")
    }

    private func rememberSnippet(_ value: String) {
        let text = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        snippets.removeAll { $0 == text }
        snippets.insert(text, at: 0)
        snippets = Array(snippets.prefix(30))
        UserDefaults.standard.set(snippets, forKey: "lumen.deskpad.snippets")
    }

    private func loadSnippets() {
        snippets = UserDefaults.standard.stringArray(forKey: "lumen.deskpad.snippets") ?? []
    }

    private func changePage(_ next: Int) {
        let target = min(max(next, 0), 2)
        guard target != page else { return }
        withAnimation(.easeInOut(duration: 0.28)) {
            page = target
            pageDragOffset = 0
            dragOffsets.removeAll()
        }
    }

    private func showToast(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task {
            try? await Task.sleep(nanoseconds: 1_600_000_000)
            if !Task.isCancelled { toast = nil }
        }
    }

    private func haptic() {
        UIImpactFeedbackGenerator(style: .soft).impactOccurred()
    }
}

// MARK: - Add module

private struct DeskpadAddModuleSheet: View {
    @ObservedObject var layout: DeskpadLayoutStore
    let page: Int
    @StateObject private var quick = DeskpadQuickStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("模块") {
                    ForEach(DeskpadModule.allCases.filter { $0 != .launch && $0 != .empty }) { module in
                        let existing = layout.modules.first(where: { $0.kind == module && $0.page == page })
                        Button {
                            if let existing { layout.remove(existing.id) } else { layout.add(module, page: page) }
                        } label: {
                            HStack {
                                Image(systemName: module.symbol).foregroundStyle(module.tint).frame(width: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(module.title).foregroundStyle(Color.lumenInk)
                                    Text(module.subtitle).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                                }
                                Spacer()
                                Image(systemName: existing != nil ? "checkmark.circle.fill" : "plus.circle")
                                    .foregroundStyle(existing != nil ? Color.lumenAccent : Color.lumenInkTertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                Section {
                    ForEach(quick.items) { item in
                        Button {
                            layout.add(.launch, page: page, shortcutID: item.id)
                        } label: {
                            HStack {
                                Image(systemName: item.symbol).foregroundStyle(Color.lumenAccent(item.colorKey)).frame(width: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(item.title).foregroundStyle(Color.lumenInk)
                                    Text("独立快捷方式模块").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        dismiss()
                    } label: {
                        Label("先编辑快捷方式库", systemImage: "square.grid.2x2")
                    }
                } header: {
                    Text("快捷方式 · 可无限添加")
                } footer: {
                    Text("每个快捷方式都是独立模块，添加后可以单独拖动和调整大小。")
                }
                Section {
                    ForEach(DeskpadShortcutPreset.all) { preset in
                        Button {
                            layout.addShortcut(preset, page: page)
                        } label: {
                            HStack {
                                Image(systemName: preset.symbol)
                                    .foregroundStyle(Color.lumenAccent(preset.color))
                                    .frame(width: 26)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(preset.title).foregroundStyle(Color.lumenInk)
                                    Text(preset.keys.uppercased()).font(.system(size: 9, design: .monospaced)).foregroundStyle(Color.lumenInkTertiary)
                                }
                                Spacer()
                                Image(systemName: "plus.circle").foregroundStyle(Color.lumenAccent)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                } header: {
                    Text("预置快捷键 · 每个都是独立模块")
                }
            }
            .navigationTitle("添加模块")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}

// MARK: - Layout editor

private struct DeskpadLayoutEditor: View {
    @ObservedObject var layout: DeskpadLayoutStore
    @StateObject private var quick = DeskpadQuickStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($layout.modules) { $config in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Image(systemName: config.kind.symbol).foregroundStyle(config.kind.tint)
                                Text(config.kind.title).font(.subheadline.weight(.semibold))
                                Spacer()
                                Toggle("", isOn: $config.enabled).labelsHidden()
                            }
                            if config.kind == .launch {
                                Picker("快捷方式", selection: $config.shortcutID) {
                                    Text("未选择").tag(String?.none)
                                    ForEach(quick.items) { item in
                                        Text(item.title).tag(Optional(item.id))
                                    }
                                }
                            }
                            if config.kind == .shortcut {
                                TextField("按钮文字", text: $config.customTitle)
                                TextField("快捷键，例如 ctrl+c", text: $config.shortcutKeys)
                                TextField("SF Symbol", text: $config.customSymbol)
                                Picker("背景色", selection: $config.customColor) {
                                    ForEach(["blue", "violet", "mint", "amber", "coral"], id: \.self) { key in
                                        Text(key).tag(key)
                                    }
                                }
                            }
                            if config.kind == .inputKey {
                                TextField("按键名，例如 A / 鼠标左键", text: $config.inputKey)
                            }
                            if config.kind == .gametime {
                                TextField("游戏 exe 名称", text: $config.customTitle)
                            }
                            if config.kind == .input || config.kind == .inputKey {
                                Picker("刷新率", selection: $config.variant) {
                                    Text("1 秒").tag("1")
                                    Text("3 秒").tag("3")
                                }
                                .pickerStyle(.segmented)
                            }
                            HStack {
                                Stepper("宽度 \(config.width)", value: $config.width, in: 1...12)
                                Stepper("高度 \(config.height)", value: $config.height, in: 1...4)
                            }
                            .font(.caption)
                            if config.kind == .presentation {
                                Toggle("没有 PPT 时也固定显示", isOn: $config.forcePresentation)
                                    .font(.caption)
                            }
                        }
                    }
                    .onDelete { layout.modules.remove(atOffsets: $0) }
                } footer: {
                    Text("模块位置可以直接在控制台拖动。这里可以调整精确宽高和删除模块。")
                }
            }
            .navigationTitle("模块与尺寸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}

// MARK: - Save preset

private struct DeskpadPresetNameSheet: View {
    @Binding var name: String
    let onSave: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("预设名称") {
                    TextField("例如：剪辑、演示、夜间", text: $name)
                }
            }
            .navigationTitle("保存预设")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存", action: onSave).disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

// MARK: - Shortcut library

private struct DeskpadShortcutLibrary: View {
    let onSend: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    private let shortcuts: [(String, String, String)] = [
        ("复制", "ctrl+c", "doc.on.doc"), ("粘贴", "ctrl+v", "doc.on.clipboard"),
        ("剪切", "ctrl+x", "scissors"), ("撤销", "ctrl+z", "arrow.uturn.backward"),
        ("重做", "ctrl+y", "arrow.uturn.forward"), ("全选", "ctrl+a", "selection.pin.in.out"),
        ("保存", "ctrl+s", "square.and.arrow.down"), ("查找", "ctrl+f", "magnifyingglass"),
        ("切换应用", "alt+tab", "arrow.left.arrow.right"), ("关闭窗口", "alt+f4", "xmark.rectangle"),
        ("任务管理器", "ctrl+shift+escape", "gauge"), ("锁屏", "win+l", "lock")
    ]

    var body: some View {
        NavigationStack {
            List(Array(shortcuts.enumerated()), id: \.offset) { pair in
                let item = pair.element
                Button { onSend(item.1); dismiss() } label: {
                    Label(item.0, systemImage: item.2)
                        .foregroundStyle(Color.lumenInk)
                }
            }
            .navigationTitle("快捷键库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }
}

// MARK: - Audio detail

private struct DeskpadAudioDetailView: View {
    @ObservedObject var client: DeskpadClient
    @Environment(\.dismiss) private var dismiss
    @StateObject private var groups = DeskpadAudioGroupStore.shared
    @State private var showNewGroup = false

    var body: some View {
        NavigationStack {
            List {
                Section("输出") {
                    LabeledContent("设备", value: client.outputDevice)
                    LabeledContent("全局音量", value: "\(Int(client.volume))%")
                }
                Section("应用音量") {
                    if client.audioSessions.isEmpty {
                        Text("没有检测到应用音频").foregroundStyle(Color.lumenInkTertiary)
                    } else {
                        ForEach(client.audioSessions) { app in
                            HStack {
                                Text(app.name).lineLimit(1)
                                Slider(value: Binding(
                                    get: { app.volume },
                                    set: { client.setAppVolume(app.id, volume: $0) }
                                ), in: 0...100)
                                .tint(app.color)
                                Text("\(Int(app.volume))%").foregroundStyle(Color.lumenInkTertiary).frame(width: 34)
                            }
                        }
                    }
                }
                Section {
                    ForEach(groups.groups) { group in
                        let members = client.audioSessions.filter { group.members.contains($0.id) }
                        let average = members.isEmpty ? 50.0 : members.map(\.volume).reduce(0, +) / Double(members.count)
                        HStack {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(group.name).font(.caption.weight(.semibold))
                                Text("\(members.count) 个应用").font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                            }
                            Slider(value: Binding(
                                get: { average },
                                set: { value in
                                    for app in members { client.setAppVolume(app.id, volume: value) }
                                }
                            ), in: 0...100)
                            .tint(Color.lumenAccent)
                        }
                    }
                    .onDelete { indexes in
                        for index in indexes { groups.delete(groups.groups[index]) }
                    }
                    Button {
                        showNewGroup = true
                    } label: {
                        Label("新建应用组", systemImage: "plus.circle")
                    }
                } header: {
                    Text("应用组")
                }
            }
            .navigationTitle("音频详情")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } }
            }
            .sheet(isPresented: $showNewGroup) {
                DeskpadAudioGroupEditor(client: client) { name, members in
                    groups.saveGroup(name: name, members: members)
                    showNewGroup = false
                }
                .presentationDetents([.medium])
            }
        }
    }
}

private struct DeskpadAudioGroupEditor: View {
    @ObservedObject var client: DeskpadClient
    let onCreate: (String, [String]) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var selected: Set<String> = []

    var body: some View {
        NavigationStack {
            Form {
                Section("名称") {
                    TextField("例如：浏览器 + 音乐", text: $name)
                }
                Section("选择应用") {
                    if client.audioSessions.isEmpty {
                        Text("没有检测到应用音频").foregroundStyle(Color.lumenInkTertiary)
                    }
                    ForEach(client.audioSessions) { app in
                        Button {
                            if selected.contains(app.id) { selected.remove(app.id) } else { selected.insert(app.id) }
                        } label: {
                            HStack {
                                Text(app.name)
                                Spacer()
                                Image(systemName: selected.contains(app.id) ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(selected.contains(app.id) ? Color.lumenAccent : Color.lumenInkTertiary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .navigationTitle("新建应用组")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") { onCreate(name, Array(selected)); dismiss() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty || selected.isEmpty)
                }
            }
        }
    }
}

// MARK: - Quick editor

private struct DeskpadQuickEditor: View {
    @ObservedObject var store: DeskpadQuickStore
    @Environment(\.dismiss) private var dismiss
    @State private var newTitle = ""
    @State private var newTarget = ""
    @State private var newSymbol = "arrow.up.forward.app"
    @State private var newColor = "violet"
    @State private var newLarge = false

    var body: some View {
        NavigationStack {
            List {
                Section("方块") {
                    ForEach($store.items) { $item in
                        VStack(alignment: .leading, spacing: 5) {
                            HStack {
                                TextField("名称", text: $item.title)
                                TextField("SF Symbol", text: $item.symbol).frame(width: 80)
                            }
                            TextField("应用路径或网址", text: $item.target)
                                .font(.caption)
                            HStack {
                                Picker("颜色", selection: $item.colorKey) {
                                    ForEach(["blue", "violet", "mint", "amber", "coral"], id: \.self) { key in
                                        Text(key).tag(key)
                                    }
                                }
                                .pickerStyle(.menu)
                                Toggle("大号", isOn: $item.isLarge)
                            }
                            .font(.caption)
                        }
                    }
                    .onDelete { store.items.remove(atOffsets: $0) }
                }
                Section("添加方块") {
                    TextField("名称", text: $newTitle)
                    TextField("路径或网址", text: $newTarget)
                    TextField("SF Symbol", text: $newSymbol)
                    Picker("颜色", selection: $newColor) {
                        ForEach(["blue", "violet", "mint", "amber", "coral"], id: \.self) { key in
                            Text(key).tag(key)
                        }
                    }
                    Toggle("大号方块", isOn: $newLarge)
                    Button("添加") {
                        let title = newTitle.trimmingCharacters(in: .whitespaces)
                        let target = newTarget.trimmingCharacters(in: .whitespaces)
                        guard !title.isEmpty, !target.isEmpty else { return }
                        store.items.append(DeskpadQuickItem(title: title, target: target, symbol: newSymbol.isEmpty ? "arrow.up.forward.app" : newSymbol, colorKey: newColor, isLarge: newLarge))
                        newTitle = ""; newTarget = ""; newSymbol = "arrow.up.forward.app"; newLarge = false
                    }
                }
            }
            .navigationTitle("快速打开")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
            }
        }
    }
}

// MARK: - Macro editor

private struct DeskpadMacroEditor: View {
    @ObservedObject var store: DeskpadMacroStore
    @Environment(\.dismiss) private var dismiss
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                Section("新建宏") {
                    HStack {
                        TextField("例如：打开浏览器并复制链接", text: $newName)
                        Button("添加") {
                            let name = newName.trimmingCharacters(in: .whitespaces)
                            guard !name.isEmpty else { return }
                            store.macros.append(DeskpadMacro(name: name, steps: [
                                DeskpadMacroStep(kind: .shortcut, value: "ctrl+c", delay: 0.3)
                            ]))
                            newName = ""
                        }
                    }
                }
                Section("宏") {
                    ForEach($store.macros) { $macro in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                TextField("名称", text: $macro.name)
                                Toggle("连接后自动执行", isOn: $macro.autoRun)
                                    .labelsHidden()
                            }
                            ForEach($macro.steps) { $step in
                                VStack(alignment: .leading, spacing: 4) {
                                    Picker("动作", selection: $step.kind) {
                                        ForEach(DeskpadMacroStepKind.allCases) { kind in
                                            Text(kind.title).tag(kind)
                                        }
                                    }
                                    .pickerStyle(.menu)
                                    TextField("值：快捷键/路径/播放动作/系统动作", text: $step.value)
                                        .font(.caption)
                                    HStack {
                                        Text("执行后等待").font(.caption2)
                                        Slider(value: $step.delay, in: 0...5, step: 0.1)
                                        Text(String(format: "%.1fs", step.delay)).font(.caption2).frame(width: 36)
                                    }
                                }
                                .padding(.vertical, 2)
                            }
                            .onDelete { indexes in
                                macro.steps.remove(atOffsets: indexes)
                            }
                            Button {
                                macro.steps.append(DeskpadMacroStep(kind: .shortcut, value: "ctrl+c", delay: 0.3))
                            } label: {
                                Label("添加步骤", systemImage: "plus")
                                    .font(.caption2)
                            }
                            .buttonStyle(.plain)
                            .foregroundStyle(Color.lumenAccent)
                        }
                    }
                    .onDelete { store.macros.remove(atOffsets: $0) }
                }
            }
            .navigationTitle("宏与自动化")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") {
                        store.save()
                        dismiss()
                    }
                }
            }
        }
    }
}

// MARK: - Ambient background

private struct DeskpadAmbientBackground: View {
    let style: String

    var body: some View {
        if style == "none" {
            Color.clear
        } else if style == "rgb" {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                let angle = context.date.timeIntervalSinceReferenceDate * 55
                GeometryReader { proxy in
                    ZStack {
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(
                                AngularGradient(
                                    colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                                    center: .center,
                                    angle: .degrees(angle)
                                ),
                                lineWidth: 10
                            )
                            .blur(radius: 12)
                            .opacity(0.75)
                        RoundedRectangle(cornerRadius: 34, style: .continuous)
                            .strokeBorder(
                                AngularGradient(
                                    colors: [.red, .orange, .yellow, .green, .cyan, .blue, .purple, .red],
                                    center: .center,
                                    angle: .degrees(angle)
                                ),
                                lineWidth: 2.5
                            )
                            .opacity(0.9)
                    }
                    .padding(5)
                    .frame(width: proxy.size.width, height: proxy.size.height)
                }
            }
            .allowsHitTesting(false)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
                let angle = context.date.timeIntervalSinceReferenceDate * 0.25
                AngularGradient(
                    colors: [Color.lumenViolet, Color.lumenMint, Color.lumenAccent, Color.lumenViolet],
                    center: .center,
                    angle: .degrees(angle)
                )
                .blur(radius: 95)
                .opacity(0.18)
                .scaleEffect(1.35)
            }
            .allowsHitTesting(false)
        }
    }
}

// MARK: - Game picker

private struct DeskpadGamePicker: View {
    @ObservedObject var client: DeskpadClient
    let onSelect: (DeskpadSteamGame) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var search = ""

    private var filtered: [DeskpadSteamGame] {
        guard !search.isEmpty else { return client.steamGames }
        return client.steamGames.filter { $0.name.localizedCaseInsensitiveContains(search) }
    }

    var body: some View {
        NavigationStack {
            List(filtered) { game in
                Button {
                    onSelect(game)
                    dismiss()
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(game.name).foregroundStyle(Color.lumenInk)
                        Text(game.exe).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                    }
                }
                .buttonStyle(.plain)
            }
            .searchable(text: $search, prompt: "搜索 Steam 游戏")
            .overlay {
                if client.steamGames.isEmpty {
                    VStack(spacing: 8) { Image(systemName: "gamecontroller").font(.largeTitle); Text("没有找到 Steam 游戏"); Text("请确认 Steam 库存在，或关闭后重试").font(.caption) }
                }
            }
            .navigationTitle("Steam 游戏库")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
            .task { client.refreshSteamGames() }
        }
    }
}

private struct DeskpadGameSessionsView: View {
    @ObservedObject var store: DeskpadGameStore
    let gameID: String
    @Environment(\.dismiss) private var dismiss

    private var sessions: [DeskpadGameSession] {
        store.sessions.filter { $0.gameID == gameID }.sorted { $0.start > $1.start }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("总计") {
                    LabeledContent("总时长", value: formatDuration(store.total(for: gameID)))
                    LabeledContent("今日", value: formatDuration(store.today(for: gameID)))
                    LabeledContent("分段", value: "\(sessions.count) 段")
                }
                Section("分段记录") {
                    if sessions.isEmpty {
                        Text("还没有游戏记录").foregroundStyle(Color.lumenInkTertiary)
                    }
                    ForEach(sessions) { session in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(session.manual ? "手动导入" : "自动记录")
                                .font(.caption.weight(.semibold))
                            Text("\(session.start.formatted(date: .abbreviated, time: .shortened)) · \(formatDuration(session.duration))")
                                .font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                    .onDelete { indexes in
                        for index in indexes { store.delete(sessions[index]) }
                    }
                }
            }
            .navigationTitle("游戏记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("关闭") { dismiss() } } }
        }
    }

    private func formatDuration(_ seconds: Double) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02d:%02d:%02d", total / 3600, (total / 60) % 60, total % 60)
    }
}

// MARK: - Size editor

private struct DeskpadSizeEditor: View {
    @ObservedObject var layout: DeskpadLayoutStore
    let configID: String
    @Environment(\.dismiss) private var dismiss
    @State private var width: Int
    @State private var height: Int

    init(layout: DeskpadLayoutStore, configID: String) {
        self.layout = layout
        self.configID = configID
        let config = layout.modules.first(where: { $0.id == configID })
        _width = State(initialValue: config?.width ?? 6)
        _height = State(initialValue: config?.height ?? 2)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("常用尺寸") {
                    HStack(spacing: 6) {
                        sizePreset("小", 3, 2)
                        sizePreset("中", 4, 2)
                        sizePreset("宽", 6, 2)
                        sizePreset("大", 6, 3)
                        sizePreset("整行", 12, 2)
                    }
                }
                Section("精细尺寸") {
                    Stepper("宽度 \(width) / 12", value: $width, in: 1...12)
                    Stepper("高度 \(height) 行", value: $height, in: 1...4)
                }
            }
            .navigationTitle("卡片尺寸")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        layout.resize(configID, width: width, height: height)
                        dismiss()
                    }
                }
            }
        }
    }

    private func sizePreset(_ title: String, _ width: Int, _ height: Int) -> some View {
        Button {
            self.width = width
            self.height = height
            layout.resize(configID, width: width, height: height)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.bordered)
    }
}

// MARK: - Fixed zone editor

private struct DeskpadZoneEditor: View {
    @ObservedObject var zones: DeskpadZoneStore
    let zone: DeskpadZoneID
    @ObservedObject var shortcutSlots: DeskpadShortcutSlotStore
    @ObservedObject var systemSlots: DeskpadSystemSlotStore
    @ObservedObject var quickSlots: DeskpadQuickSlotStore
    let quickItems: [DeskpadQuickItem]
    @Environment(\.dismiss) private var dismiss

    @State private var left: DeskpadModule
    @State private var right: DeskpadModule?
    @State private var split: Bool

    init(zones: DeskpadZoneStore, zone: DeskpadZoneID, shortcutSlots: DeskpadShortcutSlotStore, systemSlots: DeskpadSystemSlotStore, quickSlots: DeskpadQuickSlotStore, quickItems: [DeskpadQuickItem]) {
        self.zones = zones
        self.zone = zone
        self.shortcutSlots = shortcutSlots
        self.systemSlots = systemSlots
        self.quickSlots = quickSlots
        self.quickItems = quickItems
        let config = zones.zone(zone)
        _left = State(initialValue: config.left)
        _right = State(initialValue: config.right)
        _split = State(initialValue: config.right != nil)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("布局") {
                    Toggle("左右分屏（大模块 / 两个小模块）", isOn: $split)
                    if !split {
                        Picker("大模块", selection: $left) {
                            ForEach(DeskpadModule.allCases.filter { $0 != .overview || zone == .topLeft }) { module in
                                Label(module.title, systemImage: module.symbol).tag(module)
                            }
                        }
                    } else {
                        Picker("左侧小模块", selection: $left) {
                            ForEach(DeskpadModule.allCases) { module in
                                Label(module.title, systemImage: module.symbol).tag(module)
                            }
                        }
                        Picker("右侧小模块", selection: Binding(
                            get: { right ?? .clock },
                            set: { right = $0 }
                        )) {
                            ForEach(DeskpadModule.allCases) { module in
                                Label(module.title, systemImage: module.symbol).tag(module)
                            }
                        }
                    }
                }

                if left == .shortcuts {
                    shortcutSlotsSection
                }
                if left == .system {
                    systemSlotsSection
                }
                if left == .launch {
                    quickSlotsSection
                }
            }
            .navigationTitle("编辑 \(zone.title)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("取消") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("应用") {
                        zones.update(zone, left: left, right: split ? (right ?? .clock) : nil)
                        dismiss()
                    }
                }
            }
            .onChange(of: split) { _, value in
                if value, right == nil { right = .clock }
                if !value { right = nil }
            }
        }
    }

    private var shortcutSlotsSection: some View {
        Section("快捷键六个栏位 · 首次进入请选择") {
            ForEach(0..<6, id: \.self) { index in
                Picker("栏位 \(index + 1)", selection: Binding(
                    get: { shortcutSlots.keys[index] },
                    set: { shortcutSlots.keys[index] = $0 }
                )) {
                    Text("未设置").tag("")
                    ForEach(DeskpadShortcutPreset.all) { preset in
                        Text(preset.title).tag(preset.keys)
                    }
                }
            }
        }
    }

    private var systemSlotsSection: some View {
        Section("系统与窗口六个栏位 · 首次进入请选择") {
            ForEach(0..<6, id: \.self) { index in
                Picker("栏位 \(index + 1)", selection: Binding(
                    get: { systemSlots.ids[index] },
                    set: { systemSlots.ids[index] = $0 }
                )) {
                    Text("未设置").tag("")
                    ForEach(DeskpadSystemAction.all) { action in
                        Label(action.title, systemImage: action.symbol).tag(action.id)
                    }
                }
            }
        }
    }

    private var quickSlotsSection: some View {
        Section("自定义快捷方式六个栏位 · 首次进入请选择") {
            ForEach(0..<6, id: \.self) { index in
                Picker("栏位 \(index + 1)", selection: Binding(
                    get: { quickSlots.ids[index] },
                    set: { quickSlots.ids[index] = $0 }
                )) {
                    Text("未设置").tag("")
                    ForEach(quickItems) { item in
                        Text(item.title).tag(item.id)
                    }
                }
            }
        }
    }
}

// MARK: - Twelve-slot fixed layout editor

private struct DeskpadFixedLayoutEditor: View {
    @ObservedObject var zones: DeskpadZoneStore
    @ObservedObject var shortcutSlots: DeskpadShortcutSlotStore
    @ObservedObject var systemSlots: DeskpadSystemSlotStore
    @ObservedObject var quickSlots: DeskpadQuickSlotStore
    let quickItems: [DeskpadQuickItem]
    @Environment(\.dismiss) private var dismiss
    @State private var slotEditorKind: SlotEditorKind?

    private let rows: [(DeskpadZoneID, DeskpadZoneID)] = [
        (.topLeft, .topRight),
        (.middleLeft, .middleRight),
        (.bottomLeft, .bottomRight)
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(Array(rows.enumerated()), id: \.offset) { pair in
                        HStack(spacing: 10) {
                            zoneEditor(pair.element.0)
                            zoneEditor(pair.element.1)
                        }
                    }
                }
                .padding(12)
            }
            .navigationTitle("编辑默认布局")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
            }
            .sheet(item: $slotEditorKind) { kind in
                DeskpadSlotEditor(kind: kind, shortcutSlots: shortcutSlots, systemSlots: systemSlots, quickSlots: quickSlots, quickItems: quickItems)
                    .presentationDetents([.large])
            }
        }
    }

    private func zoneEditor(_ id: DeskpadZoneID) -> some View {
        let zone = zones.zone(id)
        let split = zone.right != nil
        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(id.title).font(.caption.weight(.bold))
                Spacer()
                Toggle("分割", isOn: Binding(
                    get: { zone.right != nil },
                    set: { on in
                        if on {
                            let left = zone.left.supportedScales.contains(.small) ? zone.left : .media
                            let right = (zone.right.flatMap { $0.supportedScales.contains(.small) ? $0 : nil }) ?? .clock
                            zones.update(id, left: left, right: right)
                        } else {
                            let left = zone.left.supportedScales.contains(.large) ? zone.left : .connection
                            zones.update(id, left: left, right: nil)
                        }
                    }
                ))
                .labelsHidden()
                .scaleEffect(0.8)
                Text("分割").font(.system(size: 9, weight: .medium)).foregroundStyle(Color.lumenInkTertiary)
            }
            HStack(spacing: 6) {
                slotButton(id: id, side: .left, module: zone.left, split: split)
                slotButton(id: id, side: .right, module: zone.right, split: split)
            }
            if zone.left == .shortcuts || zone.right == .shortcuts {
                slotEditorButton("编辑六个快捷键栏位", kind: .shortcuts)
            }
            if zone.left == .system || zone.right == .system {
                slotEditorButton("编辑六个系统栏位", kind: .system)
            }
            if zone.left == .launch || zone.right == .launch {
                slotEditorButton("编辑六个快捷方式栏位", kind: .quick)
            }
        }
        .padding(8)
        .background(RoundedRectangle(cornerRadius: 14).fill(Color.lumenSurface))
        .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
    }

    private enum SlotSide { case left, right }

    private func slotEditorButton(_ title: String, kind: SlotEditorKind) -> some View {
        Button {
            slotEditorKind = kind
        } label: {
            Label(title, systemImage: "square.grid.3x2")
                .font(.system(size: 9, weight: .semibold))
        }
        .buttonStyle(.plain)
        .foregroundStyle(Color.lumenAccent)
    }

    private func slotButton(id: DeskpadZoneID, side: SlotSide, module: DeskpadModule?, split: Bool) -> some View {
        let scale: DeskpadModuleScale = split ? .small : .large
        let options = DeskpadModule.allCases.filter { $0 != .empty && $0.supportedScales.contains(scale) }
        return Group {
            if !split && side == .right {
                VStack(spacing: 4) {
                    Image(systemName: "rectangle.split.2x1").font(.system(size: 14, weight: .semibold))
                    Text("整块").font(.system(size: 9, weight: .semibold))
                }
                .foregroundStyle(Color.lumenInkTertiary)
                .frame(maxWidth: .infinity, minHeight: 62)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.lumenSurfaceAlt))
                .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
            } else {
                Menu {
                    Button("空位置") { set(id: id, side: side, module: .empty) }
                    ForEach(options) { option in
                        Button {
                            set(id: id, side: side, module: option)
                        } label: {
                            Text("\(option.title)  [\(option.scaleLabel)]")
                        }
                    }
                } label: {
                    VStack(spacing: 4) {
                        Image(systemName: module?.symbol ?? "plus")
                            .font(.system(size: 15, weight: .semibold))
                        Text(module == nil ? "选择" : (module == .empty ? "空" : "\(module!.title) · \(module!.scaleLabel)"))
                            .font(.system(size: 9, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(module == nil || module == .empty ? Color.lumenInkTertiary : Color.lumenInk)
                    .frame(maxWidth: .infinity, minHeight: 62)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.lumenSurfaceAlt))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                }
            }
        }
    }

    private func set(id: DeskpadZoneID, side: SlotSide, module: DeskpadModule) {
        let zone = zones.zone(id)
        switch side {
        case .left:
            zones.update(id, left: module, right: zone.right)
        case .right:
            zones.update(id, left: zone.left, right: module)
        }
    }
}

// MARK: - Slot libraries

private enum SlotEditorKind: String, Identifiable {
    case shortcuts, system, quick
    var id: String { rawValue }
}

private struct DeskpadSlotEditor: View {
    let kind: SlotEditorKind
    @ObservedObject var shortcutSlots: DeskpadShortcutSlotStore
    @ObservedObject var systemSlots: DeskpadSystemSlotStore
    @ObservedObject var quickSlots: DeskpadQuickSlotStore
    let quickItems: [DeskpadQuickItem]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                switch kind {
                case .shortcuts:
                    Section("六个快捷键栏位 · 可以留空") {
                        ForEach(0..<6, id: \.self) { index in
                            Picker("栏位 \(index + 1)", selection: Binding(
                                get: { shortcutSlots.keys[index] },
                                set: { shortcutSlots.keys[index] = $0 }
                            )) {
                                Text("未设置").tag("")
                                ForEach(DeskpadShortcutPreset.all) { preset in
                                    Text(preset.title).tag(preset.keys)
                                }
                            }
                        }
                    }
                case .system:
                    Section("六个系统栏位 · 可以留空") {
                        ForEach(0..<6, id: \.self) { index in
                            Picker("栏位 \(index + 1)", selection: Binding(
                                get: { systemSlots.ids[index] },
                                set: { systemSlots.ids[index] = $0 }
                            )) {
                                Text("未设置").tag("")
                                ForEach(DeskpadSystemAction.all) { action in
                                    Label(action.title, systemImage: action.symbol).tag(action.id)
                                }
                            }
                        }
                    }
                case .quick:
                    Section("六个快捷方式栏位 · 可以留空") {
                        ForEach(0..<6, id: \.self) { index in
                            Picker("栏位 \(index + 1)", selection: Binding(
                                get: { quickSlots.ids[index] },
                                set: { quickSlots.ids[index] = $0 }
                            )) {
                                Text("未设置").tag("")
                                ForEach(quickItems) { item in
                                    Text(item.title).tag(item.id)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("栏位设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } } }
        }
    }
}
