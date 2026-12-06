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

// MARK: - Modules & layout

enum DeskpadModule: String, CaseIterable, Codable, Identifiable {
    case connection
    case volume
    case media
    case clipboard
    case launch
    case shortcuts
    case window
    case presentation
    case system

    var id: String { rawValue }

    var title: String {
        switch self {
        case .connection: return "连接"
        case .volume: return "音量"
        case .media: return "播放"
        case .clipboard: return "剪切板"
        case .launch: return "快速打开"
        case .shortcuts: return "快捷键"
        case .window: return "窗口"
        case .presentation: return "演示"
        case .system: return "系统"
        }
    }

    var subtitle: String {
        switch self {
        case .connection: return "状态与延迟"
        case .volume: return "桌面输出音量"
        case .media: return "播放与切歌"
        case .clipboard: return "双向复制"
        case .launch: return "应用与网址"
        case .shortcuts: return "常用组合键"
        case .window: return "切换与最小化"
        case .presentation: return "翻页与黑屏"
        case .system: return "锁屏与截图"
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
        case .window: return "macwindow.on.rectangle"
        case .presentation: return "play.rectangle.fill"
        case .system: return "desktopcomputer"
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
        case .window: return .lumenViolet
        case .presentation: return .lumenAmber
        case .system: return .lumenCoral
        }
    }
}

struct DeskpadModuleConfig: Codable, Identifiable, Equatable {
    var id: DeskpadModule
    var enabled: Bool
    var wide: Bool

    var module: DeskpadModule { id }
}

@MainActor
final class DeskpadLayoutStore: ObservableObject {
    static let shared = DeskpadLayoutStore()
    @Published var modules: [DeskpadModuleConfig] {
        didSet { save() }
    }

    private let key = "lumen.deskpad.layout.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadModuleConfig].self, from: data),
           !decoded.isEmpty {
            var merged = decoded
            let existing = Set(decoded.map(\.id))
            for module in DeskpadModule.allCases where !existing.contains(module) {
                merged.append(DeskpadModuleConfig(id: module, enabled: true, wide: module == .clipboard || module == .launch || module == .window))
            }
            modules = merged
        } else {
            modules = DeskpadModule.allCases.map {
                DeskpadModuleConfig(id: $0, enabled: true, wide: $0 == .clipboard || $0 == .launch || $0 == .window)
            }
        }
    }

    var visible: [DeskpadModuleConfig] {
        modules.filter(\.enabled)
    }

    func reset() {
        modules = DeskpadModule.allCases.map {
            DeskpadModuleConfig(id: $0, enabled: true, wide: $0 == .clipboard || $0 == .launch)
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(modules) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}

// MARK: - Quick launch & snippets

struct DeskpadQuickItem: Codable, Identifiable, Equatable {
    var id = UUID().uuidString
    var title: String
    var target: String
    var symbol: String = "arrow.up.forward.app"
}

@MainActor
final class DeskpadQuickStore: ObservableObject {
    static let shared = DeskpadQuickStore()
    @Published var items: [DeskpadQuickItem] {
        didSet { save() }
    }
    private let key = "lumen.deskpad.quick.v1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let decoded = try? JSONDecoder().decode([DeskpadQuickItem].self, from: data) {
            items = decoded
        } else {
            items = [
                DeskpadQuickItem(title: "浏览器", target: "https://www.bing.com", symbol: "safari"),
                DeskpadQuickItem(title: "文件", target: "C:\\Users", symbol: "folder"),
                DeskpadQuickItem(title: "微信", target: "C:\\Program Files\\Tencent\\WeChat\\WeChat.exe", symbol: "message.fill"),
                DeskpadQuickItem(title: "计算器", target: "calc.exe", symbol: "plus.forwardslash.minus")
            ]
        }
    }

    private func save() {
        guard let data = try? JSONEncoder().encode(items) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }
}
