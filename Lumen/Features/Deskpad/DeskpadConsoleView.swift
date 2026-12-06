import SwiftUI
import UIKit
import SwiftData

struct DeskpadConsoleView: View {
    @ObservedObject var client: DeskpadClient

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    @StateObject private var layout = DeskpadLayoutStore.shared
    @StateObject private var quick = DeskpadQuickStore.shared
    @StateObject private var presets = DeskpadPresetStore.shared
    @StateObject private var macros = DeskpadMacroStore.shared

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
    @State private var dragStart: [String: (Int, Int)] = [:]
    @State private var resizeOffsets: [String: CGSize] = [:]

    private var isPad: Bool { horizontalSizeClass == .regular }
    private var columnCount: Int { 6 }
    private var rowHeight: CGFloat { isPad ? 104 : 86 }
    private var gridGap: CGFloat { 8 }

    private var visibleModules: [DeskpadModuleConfig] {
        layout.visible.filter { config in
            config.kind != .presentation || client.presentationAvailable || config.variant == "force"
        }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            LumenBackground().ignoresSafeArea()
            VStack(spacing: 0) {
                header
                grid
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
            DeskpadAddModuleSheet(layout: layout)
                .presentationDetents([.medium, .large])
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

            Spacer()

            HStack(spacing: 7) {
                headerButton("plus", label: "添加模块") { showAddModule = true }
                headerButton("slider.horizontal.3", label: "编辑布局") { showLayoutEditor = true }
                headerButton("rectangle.portrait.and.arrow.right", label: "断开") {
                    client.disconnect()
                    dismiss()
                }
            }
        }
        .padding(.horizontal, LumenSpacing.md)
        .padding(.vertical, 8)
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
                    Text("预设方案")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenInkTertiary)
                        .textCase(.uppercase)
                        .tracking(1.2)

                    Button {
                        haptic()
                        presets.apply(DeskpadPreset(name: "当前布局", modules: layout.modules), to: layout)
                        showSidebar = false
                    } label: {
                        sidebarRow("当前布局", symbol: "square.grid.2x2", detail: "\(layout.visible.count) 个模块")
                    }
                    .buttonStyle(.plain)

                    ForEach(presets.presets) { preset in
                        HStack {
                            Button {
                                haptic()
                                presets.apply(preset, to: layout)
                                showSidebar = false
                                showToast("已加载 \(preset.name)")
                            } label: {
                                sidebarRow(preset.name, symbol: "square.stack.3d.up", detail: "\(preset.modules.filter(\.enabled).count) 个模块")
                            }
                            .buttonStyle(.plain)
                            Button {
                                presets.delete(preset)
                            } label: {
                                Image(systemName: "trash")
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkTertiary)
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Button {
                        haptic()
                        presetName = ""
                        showSavePreset = true
                    } label: {
                        Label("保存当前为预设", systemImage: "plus.circle")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.lumenAccent)

                    Button {
                        haptic()
                        layout.modules = []
                        showSidebar = false
                        showToast("已新建空白布局")
                    } label: {
                        Label("新建空白布局", systemImage: "square.dashed")
                            .font(.caption.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(Color.lumenInkSecondary)

                    Divider().opacity(0.4)

                    Text("布局")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenInkTertiary)
                        .textCase(.uppercase)
                        .tracking(1.2)
                    Button { haptic(); showAddModule = true } label: {
                        sidebarRow("添加模块", symbol: "plus.square.dashed", detail: "\(DeskpadModule.allCases.count) 个可用")
                    }
                    .buttonStyle(.plain)
                    Button { haptic(); showLayoutEditor = true } label: {
                        sidebarRow("排序与尺寸", symbol: "arrow.up.arrow.down", detail: "自由拖动")
                    }
                    .buttonStyle(.plain)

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
            let cell = (proxy.size.width - gridGap * 5) / 6
            let totalHeight = CGFloat(layout.rowCount) * (rowHeight + gridGap) + 40
            ScrollView {
                ZStack(alignment: .topLeading) {
                    ForEach(visibleModules) { config in
                        let drag = dragOffsets[config.id] ?? .zero
                        let resize = resizeOffsets[config.id] ?? .zero
                        let width = max(cell * CGFloat(config.width) + gridGap * CGFloat(config.width - 1) + resize.width, 80)
                        let height = max(rowHeight * CGFloat(config.height) + gridGap * CGFloat(config.height - 1) + resize.height, 64)
                        moduleCard(config)
                            .frame(width: width, height: height, alignment: .topLeading)
                            .offset(
                                x: CGFloat(config.column) * (cell + gridGap) + drag.width,
                                y: CGFloat(config.row) * (rowHeight + gridGap) + drag.height
                            )
                            .zIndex(drag == .zero ? 1 : 10)
                            .overlay(alignment: .topTrailing) {
                                dragHandle(config: config, cell: cell)
                            }
                            .overlay(alignment: .bottomTrailing) {
                                resizeHandle(config: config, cell: cell)
                            }
                    }
                }
                .frame(height: totalHeight, alignment: .topLeading)
                .padding(.horizontal, LumenSpacing.md)
            }
            .scrollIndicators(.hidden)
        }
        .frame(height: CGFloat(layout.rowCount) * (rowHeight + gridGap) + 40)
    }

    private func dragHandle(config: DeskpadModuleConfig, cell: CGFloat) -> some View {
        Image(systemName: "line.3.horizontal")
            .font(.system(size: 11, weight: .bold))
            .foregroundStyle(Color.lumenInkTertiary)
            .frame(width: 30, height: 30)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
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
    }

    private func resizeHandle(config: DeskpadModuleConfig, cell: CGFloat) -> some View {
        Image(systemName: "arrow.down.right")
            .font(.system(size: 9, weight: .bold))
            .foregroundStyle(Color.lumenInkTertiary)
            .frame(width: 26, height: 26)
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 2)
                    .onChanged { value in
                        resizeOffsets[config.id] = value.translation
                    }
                    .onEnded { value in
                        let stepX = cell + gridGap
                        let stepY = rowHeight + gridGap
                        let newWidth = config.width + Int((value.translation.width / stepX).rounded())
                        let newHeight = config.height + Int((value.translation.height / stepY).rounded())
                        withAnimation(.snappy) {
                            layout.resize(config.id, width: newWidth, height: newHeight)
                            resizeOffsets[config.id] = .zero
                        }
                        haptic()
                    }
            )
    }

    @ViewBuilder
    private func moduleCard(_ config: DeskpadModuleConfig) -> some View {
        let module = config.kind
        VStack(alignment: .leading, spacing: 8) {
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
            moduleContent(module, config: config)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
        .padding(12)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.lumenSurface)
                .shadow(color: .black.opacity(0.035), radius: 8, y: 3)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .dynamicTypeSize(.large)
    }

    @ViewBuilder
    private func moduleContent(_ module: DeskpadModule, config: DeskpadModuleConfig) -> some View {
        switch module {
        case .connection: connectionContent
        case .volume: volumeContent(width: config.width)
        case .media: mediaContent
        case .clipboard: clipboardContent
        case .launch: shortcutContent(config: config)
        case .shortcuts: shortcutsContent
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
        TimelineView(.periodic(from: .now, by: 1)) { context in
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
                Text(context.date.formatted(date: .abbreviated, time: .standard))
                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                    .foregroundStyle(Color.lumenAccent)
            }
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
                .frame(minHeight: 52, maxHeight: 90)
                .scrollContentBackground(.hidden)
                .padding(5)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.lumenSurfaceAlt))
            HStack(spacing: 5) {
                smallAction("读取", symbol: "arrow.down.to.line") {
                    Task {
                        if let text = await client.requestClipboard() {
                            clipboardDraft = text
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
                                final class Box { var value = "" }
                                let box = Box(); box.value = snippet
                                clipboardDraft = box.value
                                client.setClipboard(box.value)
                            } label: {
                                Text(snippet).font(.caption2).lineLimit(1)
                                    .padding(.horizontal, 7).frame(height: 24)
                                    .background(Capsule().fill(Color.lumenAmber.opacity(0.12)))
                                    .foregroundStyle(Color.lumenAmber)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .scrollIndicators(.hidden)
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
            Button { haptic(); showQuickEditor = true } label: {
                Label("编辑快捷方式", systemImage: "plus")
                    .font(.caption2.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenAccent)
        }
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
        let text = clipboardDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        snippets.removeAll { $0 == text }
        snippets.insert(text, at: 0)
        snippets = Array(snippets.prefix(12))
        UserDefaults.standard.set(snippets, forKey: "lumen.deskpad.snippets")
        showToast("片段已保存")
    }

    private func loadSnippets() {
        snippets = UserDefaults.standard.stringArray(forKey: "lumen.deskpad.snippets") ?? []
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
    @StateObject private var quick = DeskpadQuickStore.shared
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("模块") {
                    ForEach(DeskpadModule.allCases.filter { $0 != .launch }) { module in
                        let existing = layout.modules.first(where: { $0.kind == module })
                        Button {
                            if let existing { layout.remove(existing.id) } else { layout.add(module) }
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
                            layout.add(.launch, shortcutID: item.id)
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
                            HStack {
                                Stepper("宽度 \(config.width)", value: $config.width, in: 1...6)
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
