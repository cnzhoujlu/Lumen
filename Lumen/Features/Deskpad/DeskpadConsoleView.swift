import SwiftUI
import UIKit

struct DeskpadConsoleView: View {
    @ObservedObject var client: DeskpadClient

    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @StateObject private var layout = DeskpadLayoutStore.shared
    @StateObject private var quick = DeskpadQuickStore.shared

    @State private var showLayoutEditor = false
    @State private var showQuickEditor = false
    @State private var clipboardDraft = ""
    @State private var snippets: [String] = []
    @State private var toast: String?
    @State private var toastTask: Task<Void, Never>?

    private var isPad: Bool { horizontalSizeClass == .regular }

    private var columns: [GridItem] {
        let count = isPad ? 3 : 2
        return Array(repeating: GridItem(.flexible(), spacing: LumenSpacing.md), count: count)
    }

    var body: some View {
        ZStack {
            LumenBackground()
                .ignoresSafeArea()
            VStack(spacing: 0) {
                header
                if isPad {
                    HStack(spacing: LumenSpacing.lg) {
                        sidebar
                        grid
                    }
                    .padding(.horizontal, LumenSpacing.lg)
                } else {
                    grid
                        .padding(.horizontal, LumenSpacing.md)
                }
            }
        }
        .statusBarHidden()
        .onAppear {
            UIDevice.current.setValue(UIInterfaceOrientation.landscapeRight.rawValue, forKey: "orientation")
            client.refreshVolume()
            loadSnippets()
        }
        .onDisappear {
            UIDevice.current.setValue(UIInterfaceOrientation.portrait.rawValue, forKey: "orientation")
        }
        .sheet(isPresented: $showLayoutEditor) {
            DeskpadLayoutEditor(layout: layout)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showQuickEditor) {
            DeskpadQuickEditor(store: quick)
                .presentationDetents([.medium, .large])
        }
        .overlay(alignment: .bottom) {
            if let toast {
                Text(toast)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Capsule().fill(Color.lumenInk.opacity(0.86)))
                    .padding(.bottom, 18)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
    }

    private var header: some View {
        HStack(spacing: LumenSpacing.md) {
            Button {
                haptic()
                dismiss()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.system(size: 16, weight: .bold))
                    .frame(width: 38, height: 38)
                    .background(Circle().fill(Color.lumenSurface))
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

            Spacer()

            HStack(spacing: 8) {
                Button {
                    haptic()
                    showLayoutEditor = true
                } label: {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.lumenSurface))
                }
                .buttonStyle(DeskpadPressStyle())

                Button {
                    haptic()
                    client.disconnect()
                    dismiss()
                } label: {
                    Image(systemName: "rectangle.portrait.and.arrow.right")
                        .font(.system(size: 15, weight: .semibold))
                        .frame(width: 36, height: 36)
                        .background(Circle().fill(Color.lumenSurface))
                }
                .buttonStyle(DeskpadPressStyle())
            }
            .foregroundStyle(Color.lumenInkSecondary)
        }
        .padding(.horizontal, LumenSpacing.lg)
        .padding(.vertical, LumenSpacing.sm)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("场景")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
                .textCase(.uppercase)
                .tracking(1.2)
            sceneButton("全部模块", symbol: "square.grid.2x2.fill", selected: true)
            sceneButton("演示模式", symbol: "play.rectangle.fill", selected: false) {
                showToast("演示场景即将可用")
            }
            sceneButton("剪辑模式", symbol: "scissors", selected: false) {
                showToast("剪辑场景即将可用")
            }

            Divider().opacity(0.4)

            Text("当前设备")
                .font(.caption.weight(.bold))
                .foregroundStyle(Color.lumenInkTertiary)
                .textCase(.uppercase)
                .tracking(1.2)
            VStack(alignment: .leading, spacing: 4) {
                Text(client.pairing?.displayHost ?? "—")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Text(client.capabilities.isEmpty ? "正在读取能力…" : "\(client.capabilities.count) 项桌面能力")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }

            Spacer(minLength: 0)
            Button {
                haptic()
                showLayoutEditor = true
            } label: {
                Label("自定义模块", systemImage: "square.grid.2x2")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity, minHeight: 38)
            }
            .buttonStyle(.bordered)
            .tint(Color.lumenAccent)
        }
        .frame(width: 190, alignment: .leading)
        .padding(.top, 8)
    }

    private func sceneButton(_ title: String, symbol: String, selected: Bool, action: @escaping () -> Void = {}) -> some View {
        Button {
            haptic()
            action()
        } label: {
            HStack(spacing: 9) {
                Image(systemName: symbol).font(.caption)
                Text(title).font(.caption.weight(.semibold))
                Spacer()
                if selected { Image(systemName: "checkmark").font(.caption2) }
            }
            .foregroundStyle(selected ? Color.lumenAccent : Color.lumenInkSecondary)
            .padding(.horizontal, 10)
            .frame(minHeight: 34)
            .background(
                RoundedRectangle(cornerRadius: 9)
                    .fill(selected ? Color.lumenAccentSoft : Color.clear)
            )
        }
        .buttonStyle(.plain)
    }

    private var grid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                ForEach(layout.visible) { config in
                    moduleCard(config)
                        .gridCellColumns(config.wide && isPad ? 2 : 1)
                }
            }
            .padding(.vertical, LumenSpacing.sm)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    private func moduleCard(_ config: DeskpadModuleConfig) -> some View {
        let module = config.module
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: module.symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(module.tint)
                Text(module.title)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(Color.lumenInkSecondary)
                Spacer()
                if client.status.isConnected {
                    Circle().fill(Color.lumenMint).frame(width: 4, height: 4)
                }
            }
            moduleContent(module)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(Color.lumenSurface)
                .shadow(color: .black.opacity(0.04), radius: 10, y: 4)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    @ViewBuilder
    private func moduleContent(_ module: DeskpadModule) -> some View {
        switch module {
        case .connection:
            VStack(alignment: .leading, spacing: 6) {
                Text(client.pairing?.displayHost ?? "—")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                Text(client.status.isConnected ? "局域网连接正常" : "请重新连接电脑")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                Button {
                    haptic()
                    Task { await client.reconnect() }
                } label: {
                    Text("重新检查")
                        .font(.caption.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: 30)
                }
                .buttonStyle(.bordered)
                .tint(Color.lumenAccent)
            }

        case .volume:
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: client.muted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .font(.caption)
                        .foregroundStyle(Color.lumenViolet)
                    Slider(value: Binding(
                        get: { client.volume },
                        set: { client.setVolume($0) }
                    ), in: 0...100)
                    .tint(Color.lumenViolet)
                    Text("\(Int(client.volume))")
                        .font(.caption.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Color.lumenInkSecondary)
                        .frame(width: 28)
                }
                Button {
                    haptic()
                    client.toggleMute()
                } label: {
                    Label(client.muted ? "取消静音" : "静音", systemImage: client.muted ? "speaker.wave.2" : "speaker.slash")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenViolet)
            }

        case .media:
            HStack(spacing: 10) {
                mediaButton("backward.fill") { client.media("previous") }
                mediaButton(client.isPlaying ? "pause.fill" : "play.fill", prominent: true) { client.media("playPause") }
                mediaButton("forward.fill") { client.media("next") }
            }
            .frame(maxWidth: .infinity)

        case .clipboard:
            VStack(alignment: .leading, spacing: 8) {
                TextEditor(text: $clipboardDraft)
                    .font(.caption)
                    .frame(minHeight: 62, maxHeight: 90)
                    .scrollContentBackground(.hidden)
                    .padding(6)
                    .background(RoundedRectangle(cornerRadius: 10).fill(Color.lumenSurfaceAlt))
                HStack(spacing: 7) {
                    smallAction("读取电脑", symbol: "arrow.down.to.line") {
                        Task {
                            if let text = await client.requestClipboard() {
                                clipboardDraft = text
                                showToast("已读取电脑剪切板")
                            }
                        }
                    }
                    smallAction("发送到电脑", symbol: "arrow.up.to.line") {
                        client.setClipboard(clipboardDraft)
                        showToast("已发送到电脑")
                    }
                    smallAction("保存", symbol: "pin") { saveSnippet() }
                }
                if !snippets.isEmpty {
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(snippets.prefix(8), id: \.self) { snippet in
                                Button {
                                    haptic()
                                    clipboardDraft = snippet
                                    client.setClipboard(snippet)
                                } label: {
                                    Text(snippet)
                                        .font(.caption2)
                                        .lineLimit(1)
                                        .padding(.horizontal, 8)
                                        .frame(height: 26)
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

        case .launch:
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                    ForEach(quick.items.prefix(6)) { item in
                        Button {
                            haptic()
                            client.launch(item.target)
                        } label: {
                            VStack(spacing: 4) {
                                Image(systemName: item.symbol).font(.system(size: 15, weight: .semibold))
                                Text(item.title).font(.caption2).lineLimit(1)
                            }
                            .foregroundStyle(Color.lumenInk)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(RoundedRectangle(cornerRadius: 10).fill(Color.lumenSurfaceAlt))
                        }
                        .buttonStyle(DeskpadPressStyle())
                    }
                }
                Button {
                    haptic()
                    showQuickEditor = true
                } label: {
                    Label("编辑快捷启动", systemImage: "plus")
                        .font(.caption2.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundStyle(Color.lumenAccent)
            }

        case .shortcuts:
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 7) {
                shortcutButton("复制", keys: "ctrl+c")
                shortcutButton("粘贴", keys: "ctrl+v")
                shortcutButton("撤销", keys: "ctrl+z")
                shortcutButton("保存", keys: "ctrl+s")
                shortcutButton("切换", keys: "alt+tab")
                shortcutButton("Esc", keys: "escape")
            }

        case .window:
            HStack(spacing: 7) {
                commandButton("切换窗口", symbol: "arrow.left.arrow.right") {
                    client.shortcut("alt+tab")
                }
                commandButton("最小化", symbol: "minus.square") {
                    client.window("minimize")
                }
                commandButton("显示桌面", symbol: "rectangle.on.rectangle") {
                    client.system("showDesktop")
                }
            }

        case .presentation:
            HStack(spacing: 7) {
                commandButton("上一页", symbol: "chevron.left") {
                    client.shortcut("pageup")
                }
                commandButton("下一页", symbol: "chevron.right") {
                    client.shortcut("pagedown")
                }
                commandButton("黑屏", symbol: "rectangle.slash") {
                    client.shortcut("b")
                }
            }

        case .system:
            HStack(spacing: 7) {
                systemButton("锁屏", symbol: "lock.fill", action: "lock")
                systemButton("截图", symbol: "camera.fill", action: "screenshot")
                systemButton("桌面", symbol: "rectangle.on.rectangle", action: "showDesktop")
            }
        }
    }

    private func mediaButton(_ symbol: String, prominent: Bool = false, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: prominent ? 17 : 14, weight: .bold))
                .foregroundStyle(prominent ? .white : Color.lumenInk)
                .frame(width: prominent ? 46 : 38, height: prominent ? 46 : 38)
                .background(
                    Circle().fill(prominent ? Color.lumenAccent : Color.lumenSurfaceAlt)
                )
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func smallAction(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            Label(title, systemImage: symbol)
                .font(.caption2.weight(.semibold))
                .frame(maxWidth: .infinity, minHeight: 28)
        }
        .buttonStyle(.bordered)
        .tint(Color.lumenAccent)
    }

    private func shortcutButton(_ title: String, keys: String) -> some View {
        Button {
            haptic()
            client.shortcut(keys)
        } label: {
            Text(title)
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
                .frame(maxWidth: .infinity, minHeight: 32)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
    }

    private func systemButton(_ title: String, symbol: String, action: String) -> some View {
        commandButton(title, symbol: symbol) {
            client.system(action)
            showToast("\(title)指令已发送")
        }
    }

    private func commandButton(_ title: String, symbol: String, action: @escaping () -> Void) -> some View {
        Button {
            haptic()
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.caption.weight(.semibold))
                Text(title).font(.caption2)
            }
            .foregroundStyle(Color.lumenInk)
            .frame(maxWidth: .infinity, minHeight: 42)
            .background(RoundedRectangle(cornerRadius: 9).fill(Color.lumenSurfaceAlt))
        }
        .buttonStyle(DeskpadPressStyle())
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

// MARK: - Layout editor

private struct DeskpadLayoutEditor: View {
    @ObservedObject var layout: DeskpadLayoutStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($layout.modules) { $config in
                        VStack(alignment: .leading, spacing: 5) {
                            Toggle(isOn: $config.enabled) {
                                Label(config.module.title, systemImage: config.module.symbol)
                            }
                            if config.enabled {
                                Toggle("宽卡片", isOn: $config.wide)
                                    .font(.caption)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                        }
                    }
                    .onMove { source, destination in
                        layout.modules.move(fromOffsets: source, toOffset: destination)
                    }
                } footer: {
                    Text("长按右侧拖动排序。宽卡片适合剪切板、快速打开等需要更多空间的模块。")
                }
            }
            .navigationTitle("自定义控制台")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
    }
}

// MARK: - Quick launch editor

private struct DeskpadQuickEditor: View {
    @ObservedObject var store: DeskpadQuickStore
    @Environment(\.dismiss) private var dismiss
    @State private var newTitle = ""
    @State private var newTarget = ""
    @State private var newSymbol = "arrow.up.forward.app"

    var body: some View {
        NavigationStack {
            List {
                Section("已添加") {
                    ForEach($store.items) { $item in
                        VStack(alignment: .leading, spacing: 5) {
                            TextField("名称", text: $item.title)
                            TextField("应用路径或网址", text: $item.target)
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                    }
                    .onDelete { store.items.remove(atOffsets: $0) }
                }
                Section("添加") {
                    TextField("名称", text: $newTitle)
                    TextField("例如 C:\\Program Files\\App\\App.exe 或 https://…", text: $newTarget)
                    TextField("SF Symbol", text: $newSymbol)
                    Button("添加到快捷启动") {
                        let title = newTitle.trimmingCharacters(in: .whitespaces)
                        let target = newTarget.trimmingCharacters(in: .whitespaces)
                        guard !title.isEmpty, !target.isEmpty else { return }
                        store.items.append(DeskpadQuickItem(title: title, target: target, symbol: newSymbol.isEmpty ? "arrow.up.forward.app" : newSymbol))
                        newTitle = ""
                        newTarget = ""
                        newSymbol = "arrow.up.forward.app"
                    }
                }
            }
            .navigationTitle("快捷启动")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
