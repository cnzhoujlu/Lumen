import Foundation
import SwiftUI

// MARK: - Pairing

struct DeskpadPairing: Codable, Equatable {
    let host: String
    let port: Int
    let token: String
    let version: Int

    var wsURL: URL? {
        var components = URLComponents()
        components.scheme = "ws"
        components.host = host
        components.port = port
        components.path = "/ws"
        components.queryItems = [URLQueryItem(name: "token", value: token)]
        return components.url
    }

    var healthURL: URL? {
        var components = URLComponents()
        components.scheme = "http"
        components.host = host
        components.port = port
        components.path = "/health"
        return components.url
    }

    var displayHost: String { "\(host):\(port)" }

    static func parse(_ raw: String) -> DeskpadPairing? {
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let components = URLComponents(string: text),
              components.scheme == "lumen-deskpad",
              components.host == "pair" else { return nil }
        let items = Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).compactMap { item in
            item.value.map { (item.name, $0) }
        })
        guard let host = items["host"], !host.isEmpty,
              let portString = items["port"], let port = Int(portString), (1...65535).contains(port),
              let token = items["token"], !token.isEmpty else { return nil }
        return DeskpadPairing(host: host, port: port, token: token, version: Int(items["v"] ?? "1") ?? 1)
    }
}

// MARK: - Modules and layout

enum DeskpadModule: String, CaseIterable, Codable, Identifiable {
    case connection
    case volume
    case media
    case clipboard
    case launch
    case shortcuts
    case system
    case presentation
    case clock
    case timer
    case agenda
    case assignments
    case exams
    case macros

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connection: return "连接"
        case .volume: return "音量"
        case .media: return "播放"
        case .clipboard: return "剪切板"
        case .launch: return "快速打开"
        case .shortcuts: return "快捷键"
        case .system: return "系统与窗口"
        case .presentation: return "演示"
        case .clock: return "时钟"
        case .timer: return "计时器"
        case .agenda: return "日程"
        case .assignments: return "作业"
        case .exams: return "考试"
        case .macros: return "宏与自动化"
        }
    }

    var subtitle: String {
        switch self {
        case .connection: return "电脑、端口与时间"
        case .volume: return "全局与应用音量"
        case .media: return "当前播放内容"
        case .clipboard: return "双向复制与片段"
        case .launch: return "自定义方块"
        case .shortcuts: return "当前应用快捷键"
        case .system: return "窗口、电源与截图"
        case .presentation: return "PPT 翻页"
        case .clock: return "当前时间"
        case .timer: return "专注倒计时"
        case .agenda: return "今天与接下来"
        case .assignments: return "未完成作业"
        case .exams: return "即将到来的考试"
        case .macros: return "一串操作，一键执行"
        }
    }

    var symbol: String {
        switch self {
        case .connection: return "antenna.radiowaves.left.and.right"
        case .volume: return "speaker.wave.2.fill"
        case .media: return "playpause.fill"
        case .clipboard: return "doc.on.clipboard"
        case .launch: return "square.grid.2x2.fill"
        case .shortcuts: return "keyboard"
        case .system: return "desktopcomputer"
        case .presentation: return "play.rectangle.fill"
        case .clock: return "clock.fill"
        case .timer: return "timer"
        case .agenda: return "calendar"
        case .assignments: return "checklist"
        case .exams: return "graduationcap.fill"
        case .macros: return "bolt.fill"
        }
    }

    var tint: Color {
        switch self {
        case .connection: return .lumenMint
        case .volume: return .lumenViolet
        case .media: return .lumenAccent
        case .clipboard: return .lumenAmber
        case .launch: return .lumenMint
        case .shortcuts: return .lumenAccent
        case .system: return .lumenCoral
        case .presentation: return .lumenAmber
        case .clock: return .lumenViolet
        case .timer: return .lumenCoral
        case .agenda: return .lumenAccent
        case .assignments: return .lumenAmber
        case .exams: return .lumenMint
        case .macros: return .lumenViolet
        }
    }

    var supportsVolumeSizes: Bool { self == .volume }
}

enum DeskpadModuleSize: String, Codable, CaseIterable, Identifiable {
    case small
    case medium
    case wide
    case large

    var id: String { rawValue }

    var title: String {
        switch self {
        case .small: return "小"
        case .medium: return "中"
        case .wide: return "宽"
        case .large: return "大"
        }
    }

    var columns: Int {
        switch self {
        case .small: return 2
        case .medium: return 3
        case .wide: return 4
        case .large: return 6
        }
    }
}

struct DeskpadModuleConfig: Codable, Identifiable, Equatable {
    var id: DeskpadModule
    var enabled: Bool
    var sizeRaw: String
    var variant: String

    init(id: DeskpadModule, enabled: Bool = true, size: DeskpadModuleSize = .medium, variant: String = "") {
        self.id = id
        self.enabled = enabled
        self.sizeRaw = size.rawValue
        self.variant = variant
    }

    var size: DeskpadModuleSize {
        get { DeskpadModuleSize(rawValue: sizeRaw) ?? .medium }
        set { sizeRaw = newValue.rawValue }
    }

    var forcePresentation: Bool {
        get { variant == "force" }
        set { variant = newValue ? "force" : "" }
    }

    private enum CodingKeys: String, CodingKey {
        case id, enabled, sizeRaw, variant
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(DeskpadModule.self, forKey: .id)
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        sizeRaw = try container.decodeIfPresent(String.self, forKey: .sizeRaw) ?? "medium"
        variant = try container.decodeIfPresent(String.self, forKey: .variant) ?? ""
    }
}

@MainActor
final class DeskpadLayoutStore: ObservableObject {
    static let shared = DeskpadLayoutStore()
    @Published var modules: [DeskpadModuleConfig] {
        didSet { save() }
    }

    private let key = "lumen.deskpad.layout.v2"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadModuleConfig].self, from: data),
           !decoded.isEmpty {
            var merged = decoded
            let existing = Set(decoded.map(\.id))
            for module in DeskpadModule.allCases where !existing.contains(module) {
                merged.append(DeskpadModuleConfig(id: module))
            }
            modules = merged
        } else {
            modules = DeskpadModule.allCases.map { module in
                DeskpadModuleConfig(
                    id: module,
                    size: module == .volume ? .medium : (module == .clock || module == .timer ? .small : .medium)
                )
            }
        }
    }

    var visible: [DeskpadModuleConfig] {
        modules.filter(\.enabled)
    }

    func add(_ module: DeskpadModule) {
        guard !modules.contains(where: { $0.id == module }) else { return }
        modules.append(DeskpadModuleConfig(id: module))
    }

    func remove(_ module: DeskpadModule) {
        modules.removeAll { $0.id == module }
    }

    func reset() {
        modules = DeskpadModule.allCases.map { DeskpadModuleConfig(id: $0) }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(modules) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Audio metadata

struct DeskpadAudioDevice: Identifiable, Codable, Equatable {
    let id: String
    var name: String
}

struct DeskpadAudioSession: Identifiable, Equatable {
    let id: String
    var name: String
    var volume: Double

    var color: Color {
        let palette: [Color] = [.lumenViolet, .lumenMint, .lumenAmber, .lumenCoral, .lumenAccent]
        let index = abs(id.hashValue) % palette.count
        return palette[index]
    }
}

struct DeskpadAudioGroup: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var members: [String]
}

@MainActor
final class DeskpadAudioGroupStore: ObservableObject {
    static let shared = DeskpadAudioGroupStore()
    @Published var groups: [DeskpadAudioGroup] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.audioGroups.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadAudioGroup].self, from: data) {
            groups = decoded
        } else {
            groups = []
        }
    }

    func saveGroup(name: String, members: [String]) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty, !members.isEmpty else { return }
        groups.append(DeskpadAudioGroup(name: trimmed, members: members))
    }

    func delete(_ group: DeskpadAudioGroup) {
        groups.removeAll { $0.id == group.id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(groups) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Presets

struct DeskpadPreset: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var modules: [DeskpadModuleConfig]
    var createdAt = Date()
}

@MainActor
final class DeskpadPresetStore: ObservableObject {
    static let shared = DeskpadPresetStore()
    @Published var presets: [DeskpadPreset] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.presets.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadPreset].self, from: data) {
            presets = decoded
        } else {
            presets = []
        }
    }

    func save(name: String, modules: [DeskpadModuleConfig]) {
        let trimmed = name.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return }
        presets.insert(DeskpadPreset(name: trimmed, modules: modules), at: 0)
        presets = Array(presets.prefix(20))
    }

    func apply(_ preset: DeskpadPreset, to layout: DeskpadLayoutStore) {
        layout.modules = preset.modules
    }

    func delete(_ preset: DeskpadPreset) {
        presets.removeAll { $0.id == preset.id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(presets) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Quick launch

enum DeskpadMacroStepKind: String, Codable, CaseIterable, Identifiable {
    case shortcut
    case launch
    case media
    case delay
    case system
    case clipboard

    var id: String { rawValue }

    var title: String {
        switch self {
        case .shortcut: return "快捷键"
        case .launch: return "打开"
        case .media: return "播放"
        case .delay: return "等待"
        case .system: return "系统"
        case .clipboard: return "写入剪切板"
        }
    }
}

struct DeskpadMacroStep: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var kind: DeskpadMacroStepKind
    var value: String
    var delay: Double
}

struct DeskpadMacro: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var name: String
    var steps: [DeskpadMacroStep]
    var autoRun: Bool = false
}

@MainActor
final class DeskpadMacroStore: ObservableObject {
    static let shared = DeskpadMacroStore()
    @Published var macros: [DeskpadMacro] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.macros.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadMacro].self, from: data) {
            macros = decoded
        } else {
            macros = []
        }
    }

    func save() {
        guard let data = try? JSONEncoder().encode(macros) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Quick launch

struct DeskpadQuickItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title: String
    var target: String
    var symbol: String = "arrow.up.forward.app"
    var colorKey: String = "violet"
    var isLarge: Bool = false

    private enum CodingKeys: String, CodingKey {
        case id, title, target, symbol, colorKey, isLarge
    }

    init(id: String = UUID().uuidString, title: String, target: String, symbol: String = "arrow.up.forward.app", colorKey: String = "violet", isLarge: Bool = false) {
        self.id = id
        self.title = title
        self.target = target
        self.symbol = symbol
        self.colorKey = colorKey
        self.isLarge = isLarge
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        title = try container.decode(String.self, forKey: .title)
        target = try container.decode(String.self, forKey: .target)
        symbol = try container.decodeIfPresent(String.self, forKey: .symbol) ?? "arrow.up.forward.app"
        colorKey = try container.decodeIfPresent(String.self, forKey: .colorKey) ?? "violet"
        isLarge = try container.decodeIfPresent(Bool.self, forKey: .isLarge) ?? false
    }
}

@MainActor
final class DeskpadQuickStore: ObservableObject {
    static let shared = DeskpadQuickStore()
    @Published var items: [DeskpadQuickItem] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.quick.v2"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadQuickItem].self, from: data) {
            items = decoded
        } else {
            items = [
                DeskpadQuickItem(title: "浏览器", target: "https://www.bing.com", symbol: "safari", colorKey: "blue"),
                DeskpadQuickItem(title: "文件", target: "C:\\Users", symbol: "folder", colorKey: "amber"),
                DeskpadQuickItem(title: "微信", target: "C:\\Program Files\\Tencent\\WeChat\\WeChat.exe", symbol: "message.fill", colorKey: "mint"),
                DeskpadQuickItem(title: "计算器", target: "calc.exe", symbol: "plus.forwardslash.minus", colorKey: "violet")
            ]
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
