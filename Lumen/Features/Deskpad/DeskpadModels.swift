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
    case overview
    case volume
    case media
    case clipboard
    case launch
    case shortcuts
    case shortcut
    case input
    case inputKey
    case inputStats
    case gametime
    case system
    case presentation
    case clock
    case timer
    case agenda
    case assignments
    case exams
    case macros
    case empty

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connection: return "连接"
        case .overview: return "连接与媒体"
        case .volume: return "音量"
        case .media: return "播放"
        case .clipboard: return "剪切板"
        case .launch: return "快捷方式"
        case .shortcuts: return "快捷键"
        case .shortcut: return "单快捷键"
        case .input: return "输入监测"
        case .inputKey: return "单键统计"
        case .inputStats: return "输入统计"
        case .gametime: return "游戏时间"
        case .system: return "系统与窗口"
        case .presentation: return "演示"
        case .clock: return "时钟"
        case .timer: return "计时器"
        case .agenda: return "日程"
        case .assignments: return "作业"
        case .exams: return "考试"
        case .macros: return "宏与自动化"
        case .empty: return "空"
        }
    }

    var subtitle: String {
        switch self {
        case .connection: return "电脑、端口与时间"
        case .overview: return "连接信息、媒体与进度"
        case .volume: return "全局与应用音量"
        case .media: return "当前播放内容"
        case .clipboard: return "双向复制与片段"
        case .launch: return "独立快捷方式"
        case .shortcuts: return "当前应用快捷键"
        case .shortcut: return "一个按键，一个模块"
        case .input: return "键盘与鼠标活动"
        case .inputKey: return "指定按键/鼠标按钮"
        case .inputStats: return "总数与日均"
        case .gametime: return "自动记录游戏时长"
        case .system: return "窗口、电源与截图"
        case .presentation: return "PPT 翻页"
        case .clock: return "当前时间"
        case .timer: return "专注倒计时"
        case .agenda: return "今天与接下来"
        case .assignments: return "未完成作业"
        case .exams: return "即将到来的考试"
        case .macros: return "一串操作，一键执行"
        case .empty: return "留空的位置"
        }
    }

    var symbol: String {
        switch self {
        case .connection: return "antenna.radiowaves.left.and.right"
        case .overview: return "rectangle.inset.filled.and.person.filled"
        case .volume: return "speaker.wave.2.fill"
        case .media: return "playpause.fill"
        case .clipboard: return "doc.on.clipboard"
        case .launch: return "square.grid.2x2.fill"
        case .shortcuts: return "keyboard"
        case .shortcut: return "command"
        case .input: return "keyboard.badge.ellipsis"
        case .inputKey: return "hand.tap.fill"
        case .inputStats: return "chart.bar.fill"
        case .gametime: return "gamecontroller.fill"
        case .system: return "desktopcomputer"
        case .presentation: return "play.rectangle.fill"
        case .clock: return "clock.fill"
        case .timer: return "timer"
        case .agenda: return "calendar"
        case .assignments: return "checklist"
        case .exams: return "graduationcap.fill"
        case .macros: return "bolt.fill"
        case .empty: return "plus"
        }
    }

    var tint: Color {
        switch self {
        case .connection: return .lumenMint
        case .overview: return .lumenAccent
        case .volume: return .lumenViolet
        case .media: return .lumenAccent
        case .clipboard: return .lumenAmber
        case .launch: return .lumenMint
        case .shortcuts: return .lumenAccent
        case .shortcut: return .lumenAccent
        case .input: return .lumenAmber
        case .inputKey: return .lumenCoral
        case .inputStats: return .lumenMint
        case .gametime: return .lumenCoral
        case .system: return .lumenCoral
        case .presentation: return .lumenAmber
        case .clock: return .lumenViolet
        case .timer: return .lumenCoral
        case .agenda: return .lumenAccent
        case .assignments: return .lumenAmber
        case .exams: return .lumenMint
        case .macros: return .lumenViolet
        case .empty: return .lumenInkTertiary
        }
    }

    var supportsVolumeSizes: Bool { self == .volume }
}

enum DeskpadModuleScale: String, CaseIterable {
    case small
    case large

    var label: String { self == .small ? "S" : "L" }
}

extension DeskpadModule {
    var supportedScales: Set<DeskpadModuleScale> {
        switch self {
        case .overview, .volume, .launch, .shortcuts, .system, .input, .gametime, .macros:
            return [.large]
        case .shortcut, .clock, .timer, .inputKey, .inputStats:
            return [.small]
        case .empty:
            return [.small, .large]
        default:
            return [.small, .large]
        }
    }

    var scaleLabel: String {
        let scales = supportedScales
        if scales.count == 2 { return "S/L" }
        return scales.contains(.small) ? "S" : "L"
    }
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
    var id: String
    var kind: DeskpadModule
    var enabled: Bool
    var width: Int
    var height: Int
    var column: Int
    var row: Int
    var page: Int
    var shortcutID: String?
    var variant: String
    var customTitle: String
    var customSymbol: String
    var customColor: String
    var shortcutKeys: String
    var inputKey: String
    var gameExe: String

    init(
        id: String = UUID().uuidString,
        kind: DeskpadModule,
        enabled: Bool = true,
        width: Int? = nil,
        height: Int? = nil,
        column: Int = 0,
        row: Int = 0,
        page: Int = 0,
        shortcutID: String? = nil,
        variant: String = "",
        customTitle: String = "",
        customSymbol: String = "",
        customColor: String = "violet",
        shortcutKeys: String = "ctrl+c",
        inputKey: String = "",
        gameExe: String = ""
    ) {
        self.id = id
        self.kind = kind
        self.enabled = enabled
        self.width = width ?? Self.defaultSize(for: kind).0
        self.height = height ?? Self.defaultSize(for: kind).1
        self.column = column
        self.row = row
        self.page = page
        self.shortcutID = shortcutID
        self.variant = variant
        self.customTitle = customTitle
        self.customSymbol = customSymbol
        self.customColor = customColor
        self.shortcutKeys = shortcutKeys
        self.inputKey = inputKey
        self.gameExe = gameExe
    }

    static func defaultSize(for kind: DeskpadModule) -> (Int, Int) {
        switch kind {
        case .connection: return (6, 2)
        case .overview: return (6, 4)
        case .volume: return (6, 3)
        case .media: return (6, 2)
        case .clipboard: return (6, 3)
        case .launch: return (3, 2)
        case .shortcuts: return (6, 2)
        case .shortcut: return (3, 2)
        case .input: return (8, 3)
        case .inputKey: return (3, 2)
        case .inputStats: return (6, 2)
        case .gametime: return (8, 3)
        case .system: return (12, 3)
        case .presentation: return (6, 2)
        case .clock: return (3, 2)
        case .timer: return (3, 2)
        case .agenda: return (6, 2)
        case .assignments: return (6, 2)
        case .exams: return (6, 2)
        case .macros: return (8, 2)
        case .empty: return (6, 3)
        }
    }

    var forcePresentation: Bool {
        get { variant == "force" }
        set { variant = newValue ? "force" : "" }
    }

    private enum CodingKeys: String, CodingKey {
        case id, kind, enabled, width, height, column, row, page, shortcutID, variant,
             customTitle, customSymbol, customColor, shortcutKeys, inputKey, gameExe
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let resolvedKind: DeskpadModule
        // v2 stored the module enum in `id`; migrate it into an instance id.
        if let kind = try container.decodeIfPresent(DeskpadModule.self, forKey: .kind) {
            resolvedKind = kind
            self.id = try container.decodeIfPresent(String.self, forKey: .id) ?? UUID().uuidString
        } else {
            resolvedKind = try container.decode(DeskpadModule.self, forKey: .id)
            self.id = UUID().uuidString
        }
        self.kind = resolvedKind
        enabled = try container.decodeIfPresent(Bool.self, forKey: .enabled) ?? true
        width = try container.decodeIfPresent(Int.self, forKey: .width) ?? Self.defaultSize(for: resolvedKind).0
        height = try container.decodeIfPresent(Int.self, forKey: .height) ?? Self.defaultSize(for: resolvedKind).1
        column = try container.decodeIfPresent(Int.self, forKey: .column) ?? 0
        row = try container.decodeIfPresent(Int.self, forKey: .row) ?? 0
        page = try container.decodeIfPresent(Int.self, forKey: .page) ?? 0
        shortcutID = try container.decodeIfPresent(String.self, forKey: .shortcutID)
        variant = try container.decodeIfPresent(String.self, forKey: .variant) ?? ""
        customTitle = try container.decodeIfPresent(String.self, forKey: .customTitle) ?? ""
        customSymbol = try container.decodeIfPresent(String.self, forKey: .customSymbol) ?? ""
        customColor = try container.decodeIfPresent(String.self, forKey: .customColor) ?? "violet"
        shortcutKeys = try container.decodeIfPresent(String.self, forKey: .shortcutKeys) ?? "ctrl+c"
        inputKey = try container.decodeIfPresent(String.self, forKey: .inputKey) ?? ""
        gameExe = try container.decodeIfPresent(String.self, forKey: .gameExe) ?? ""
    }
}

@MainActor
final class DeskpadLayoutStore: ObservableObject {
    static let shared = DeskpadLayoutStore()
    @Published var modules: [DeskpadModuleConfig] {
        didSet { save() }
    }

    private let key = "lumen.deskpad.layout.v4"
    private let columns = 12

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadModuleConfig].self, from: data),
           !decoded.isEmpty {
            modules = decoded
        } else {
            modules = Self.defaultModules()
        }
        normalize()
    }

    var visible: [DeskpadModuleConfig] {
        modules.filter(\.enabled)
    }

    var rowCount: Int {
        max(4, (modules.map { $0.row + $0.height }.max() ?? 4))
    }

    func rowCount(for page: Int) -> Int {
        max(4, (modules.filter { $0.page == page }.map { $0.row + $0.height }.max() ?? 4))
    }

    static func defaultModules() -> [DeskpadModuleConfig] {
        let kinds: [DeskpadModule] = [.connection, .volume, .media, .clipboard, .launch, .shortcuts, .system, .clock, .timer, .agenda, .assignments, .exams, .macros, .input]
        var result: [DeskpadModuleConfig] = []
        var occupied = Set<Int>()
        for kind in kinds {
            let size = DeskpadModuleConfig.defaultSize(for: kind)
            let slot = findSlot(width: size.0, height: size.1, occupied: occupied)
            occupied.formUnion(keys(column: slot.0, row: slot.1, width: size.0, height: size.1))
            result.append(DeskpadModuleConfig(kind: kind, width: size.0, height: size.1, column: slot.0, row: slot.1))
        }
        return result
    }

    func add(_ kind: DeskpadModule, page: Int = 0, shortcutID: String? = nil) {
        let size = DeskpadModuleConfig.defaultSize(for: kind)
        let occupied = occupiedKeys(excluding: nil)
        let slot = Self.findSlot(width: size.0, height: size.1, occupied: occupied)
        modules.append(DeskpadModuleConfig(kind: kind, width: size.0, height: size.1, column: slot.0, row: slot.1, page: page, shortcutID: shortcutID))
    }

    func addShortcut(_ preset: DeskpadShortcutPreset, page: Int = 0) {
        let size = DeskpadModuleConfig.defaultSize(for: .shortcut)
        let occupied = occupiedKeys(excluding: nil)
        let slot = Self.findSlot(width: size.0, height: size.1, occupied: occupied)
        modules.append(DeskpadModuleConfig(
            kind: .shortcut,
            width: size.0,
            height: size.1,
            column: slot.0,
            row: slot.1,
            page: page,
            customTitle: preset.title,
            customSymbol: preset.symbol,
            customColor: preset.color,
            shortcutKeys: preset.keys
        ))
    }

    func remove(_ id: String) {
        modules.removeAll { $0.id == id }
    }

    func move(_ id: String, toColumn column: Int, row: Int) {
        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        let config = modules[index]
        let desiredColumn = min(max(column, 0), max(columns - config.width, 0))
        let desiredRow = max(row, 0)
        let occupied = occupiedKeys(excluding: id)
        var targetColumn = desiredColumn
        var targetRow = desiredRow
        for _ in 0..<200 {
            if fits(column: targetColumn, row: targetRow, width: config.width, height: config.height, occupied: occupied) { break }
            targetColumn += 1
            if targetColumn + config.width > columns {
                targetColumn = 0
                targetRow += 1
            }
        }
        modules[index].column = targetColumn
        modules[index].row = targetRow
    }

    func setGame(_ id: String, name: String, exe: String) {
        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        modules[index].customTitle = name
        modules[index].gameExe = exe
    }

    func resize(_ id: String, width: Int, height: Int) {        guard let index = modules.firstIndex(where: { $0.id == id }) else { return }
        let newWidth = min(max(width, 1), columns)
        let newHeight = min(max(height, 1), 4)
        modules[index].width = newWidth
        modules[index].height = newHeight
        if modules[index].column + newWidth > columns {
            modules[index].column = max(0, columns - newWidth)
        }
        let occupied = occupiedKeys(excluding: id)
        if !fits(column: modules[index].column, row: modules[index].row, width: newWidth, height: newHeight, occupied: occupied) {
            let slot = Self.findSlot(width: newWidth, height: newHeight, occupied: occupied)
            modules[index].column = slot.0
            modules[index].row = slot.1
        }
    }

    func normalize() {
        var occupied = Set<Int>()
        for index in modules.indices {
            let width = min(max(modules[index].width, 1), columns)
            let height = min(max(modules[index].height, 1), 4)
            var column = min(max(modules[index].column, 0), max(columns - width, 0))
            var row = max(modules[index].row, 0)
            if !fits(column: column, row: row, width: width, height: height, occupied: occupied) {
                let slot = Self.findSlot(width: width, height: height, occupied: occupied)
                column = slot.0
                row = slot.1
            }
            modules[index].width = width
            modules[index].height = height
            modules[index].column = column
            modules[index].row = row
            occupied.formUnion(Self.keys(column: column, row: row, width: width, height: height))
        }
    }

    private func occupiedKeys(excluding id: String?) -> Set<Int> {
        var result = Set<Int>()
        for config in modules where config.id != id {
            result.formUnion(Self.keys(column: config.column, row: config.row, width: config.width, height: config.height))
        }
        return result
    }

    private func fits(column: Int, row: Int, width: Int, height: Int, occupied: Set<Int>) -> Bool {
        guard column >= 0, column + width <= columns else { return false }
        for r in row..<(row + height) {
            for c in column..<(column + width) where occupied.contains(r * columns + c) {
                return false
            }
        }
        return true
    }

    private static func keys(column: Int, row: Int, width: Int, height: Int) -> Set<Int> {
        var result = Set<Int>()
        for r in row..<(row + height) {
            for c in column..<(column + width) { result.insert(r * 12 + c) }
        }
        return result
    }

    private static func findSlot(width: Int, height: Int, occupied: Set<Int>) -> (Int, Int) {
        for row in 0..<200 {
            for column in 0...(12 - width) {
                let keys = keys(column: column, row: row, width: width, height: height)
                if keys.isDisjoint(with: occupied) { return (column, row) }
            }
        }
        return (0, 0)
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(modules) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Input stats

struct DeskpadShortcutPreset: Identifiable, Equatable {
    var id: String { keys }
    let title: String
    let keys: String
    let symbol: String
    let color: String

    static let all: [DeskpadShortcutPreset] = [
        .init(title: "复制", keys: "ctrl+c", symbol: "doc.on.doc", color: "violet"),
        .init(title: "粘贴", keys: "ctrl+v", symbol: "doc.on.clipboard", color: "blue"),
        .init(title: "剪切", keys: "ctrl+x", symbol: "scissors", color: "amber"),
        .init(title: "撤销", keys: "ctrl+z", symbol: "arrow.uturn.backward", color: "coral"),
        .init(title: "重做", keys: "ctrl+y", symbol: "arrow.uturn.forward", color: "mint"),
        .init(title: "保存", keys: "ctrl+s", symbol: "square.and.arrow.down", color: "violet"),
        .init(title: "全选", keys: "ctrl+a", symbol: "selection.pin.in.out", color: "blue"),
        .init(title: "查找", keys: "ctrl+f", symbol: "magnifyingglass", color: "amber"),
        .init(title: "切换应用", keys: "alt+tab", symbol: "arrow.left.arrow.right", color: "coral"),
        .init(title: "关闭窗口", keys: "alt+f4", symbol: "xmark.rectangle", color: "coral"),
        .init(title: "任务管理器", keys: "ctrl+shift+escape", symbol: "gauge", color: "mint"),
        .init(title: "锁屏", keys: "win+l", symbol: "lock", color: "violet")
    ]
}

struct DeskpadInputDay: Codable, Identifiable, Equatable {
    var id: String { date }
    let date: String
    var keys: Int
    var clicks: Int
}

struct DeskpadInputStats: Equatable {
    var keys = 0
    var clicks = 0
    var perKey: [String: Int] = [:]
    var daily: [String: DeskpadInputDay] = [:]
    var buttons = ["left": 0, "right": 0, "middle": 0]

    var averageKeys: Int {
        daily.isEmpty ? 0 : daily.values.map(\.keys).reduce(0, +) / daily.count
    }

    var averageClicks: Int {
        daily.isEmpty ? 0 : daily.values.map(\.clicks).reduce(0, +) / daily.count
    }
}

// MARK: - Steam / game time

struct DeskpadSteamGame: Codable, Identifiable, Equatable {
    let id: String
    let name: String
    let exe: String
    let path: String
}

struct DeskpadGameSession: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var gameID: String
    var gameName: String
    var start: Date
    var end: Date
    var duration: Double
    var manual: Bool = false
}

@MainActor
final class DeskpadGameStore: ObservableObject {
    static let shared = DeskpadGameStore()
    @Published var sessions: [DeskpadGameSession] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.game.sessions.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadGameSession].self, from: data) {
            sessions = decoded
        } else {
            sessions = []
        }
    }

    func add(gameID: String, gameName: String, start: Date, end: Date, manual: Bool = false) {
        let duration = max(0, end.timeIntervalSince(start))
        guard duration >= 1 else { return }
        sessions.append(DeskpadGameSession(gameID: gameID, gameName: gameName, start: start, end: end, duration: duration, manual: manual))
    }

    func importTime(gameID: String, gameName: String, hours: Double) {
        guard hours > 0 else { return }
        let end = Date()
        sessions.append(DeskpadGameSession(gameID: gameID, gameName: gameName, start: end.addingTimeInterval(-hours * 3600), end: end, duration: hours * 3600, manual: true))
    }

    func total(for gameID: String) -> Double {
        sessions.filter { $0.gameID == gameID }.map(\.duration).reduce(0, +)
    }

    func today(for gameID: String) -> Double {
        let calendar = Calendar.current
        return sessions.filter { $0.gameID == gameID && calendar.isDateInToday($0.start) }.map(\.duration).reduce(0, +)
    }

    func delete(_ session: DeskpadGameSession) {
        sessions.removeAll { $0.id == session.id }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(sessions) else { return }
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

// MARK: - Fixed dashboard zones

enum DeskpadZoneID: String, CaseIterable, Codable, Identifiable {
    case topLeft
    case topRight
    case middleLeft
    case middleRight
    case bottomLeft
    case bottomRight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topLeft: return "左上"
        case .topRight: return "右上"
        case .middleLeft: return "中左"
        case .middleRight: return "中右"
        case .bottomLeft: return "下左"
        case .bottomRight: return "下右"
        }
    }
}

struct DeskpadZoneConfig: Codable, Identifiable, Equatable {
    var id: DeskpadZoneID
    var left: DeskpadModule
    var right: DeskpadModule?
}

@MainActor
final class DeskpadZoneStore: ObservableObject {
    static let shared = DeskpadZoneStore()
    @Published var zones: [DeskpadZoneConfig] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.zones.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadZoneConfig].self, from: data),
           decoded.count == DeskpadZoneID.allCases.count {
            zones = decoded
        } else {
            zones = Self.defaultZones
        }
    }

    static let defaultZones: [DeskpadZoneConfig] = [
        DeskpadZoneConfig(id: .topLeft, left: .overview, right: nil),
        DeskpadZoneConfig(id: .topRight, left: .volume, right: nil),
        DeskpadZoneConfig(id: .middleLeft, left: .shortcuts, right: nil),
        DeskpadZoneConfig(id: .middleRight, left: .system, right: nil),
        DeskpadZoneConfig(id: .bottomLeft, left: .launch, right: nil),
        DeskpadZoneConfig(id: .bottomRight, left: .clipboard, right: nil)
    ]

    func zone(_ id: DeskpadZoneID) -> DeskpadZoneConfig {
        zones.first(where: { $0.id == id }) ?? Self.defaultZones.first(where: { $0.id == id })!
    }

    func update(_ id: DeskpadZoneID, left: DeskpadModule, right: DeskpadModule?) {
        guard let index = zones.firstIndex(where: { $0.id == id }) else { return }
        zones[index].left = left
        zones[index].right = right
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(zones) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Fixed slots

struct DeskpadSystemAction: Identifiable, Equatable {
    let id: String
    let title: String
    let symbol: String
    let tint: String

    static let all: [DeskpadSystemAction] = [
        .init(id: "switch", title: "切换窗口", symbol: "arrow.left.arrow.right", tint: "violet"),
        .init(id: "minimize", title: "最小化", symbol: "minus.square", tint: "blue"),
        .init(id: "desktop", title: "显示桌面", symbol: "rectangle.on.rectangle", tint: "mint"),
        .init(id: "screenshot", title: "截屏", symbol: "camera.fill", tint: "amber"),
        .init(id: "lock", title: "锁屏", symbol: "lock.fill", tint: "coral"),
        .init(id: "sleep", title: "休眠", symbol: "moon.zzz.fill", tint: "violet")
    ]
}

@MainActor
final class DeskpadShortcutSlotStore: ObservableObject {
    static let shared = DeskpadShortcutSlotStore()
    @Published var keys: [String] { didSet { save() } }
    private let key = "lumen.deskpad.shortcutSlots.v1"

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        keys = Array((saved + Array(repeating: "", count: 6)).prefix(6))
    }

    private func save() { UserDefaults.standard.set(keys, forKey: key) }
}

@MainActor
final class DeskpadSystemSlotStore: ObservableObject {
    static let shared = DeskpadSystemSlotStore()
    @Published var ids: [String] { didSet { save() } }
    private let key = "lumen.deskpad.systemSlots.v1"

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        ids = Array((saved + Array(repeating: "", count: 6)).prefix(6))
    }

    private func save() { UserDefaults.standard.set(ids, forKey: key) }
}

@MainActor
final class DeskpadQuickSlotStore: ObservableObject {
    static let shared = DeskpadQuickSlotStore()
    @Published var ids: [String] { didSet { save() } }
    private let key = "lumen.deskpad.quickSlots.v1"

    init() {
        let saved = UserDefaults.standard.stringArray(forKey: key) ?? []
        ids = Array((saved + Array(repeating: "", count: 6)).prefix(6))
    }

    private func save() { UserDefaults.standard.set(ids, forKey: key) }
}
