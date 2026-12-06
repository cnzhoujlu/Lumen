import Foundation
import Combine

@MainActor
final class DeskpadClient: ObservableObject {
    enum Status: Equatable {
        case idle
        case connecting
        case connected
        case failed(String)

        var isConnected: Bool {
            if case .connected = self { return true }
            return false
        }
    }

    @Published private(set) var status: Status = .idle
    @Published private(set) var serverName = "Lumen Deskpad Connect"
    @Published private(set) var latency: Int?
    @Published private(set) var volume: Double = 50
    @Published private(set) var muted = false
    @Published private(set) var isPlaying = false
    @Published private(set) var clipboardText = ""
    @Published private(set) var clipboardSensitive = false
    @Published private(set) var capabilities: [String] = []
    @Published private(set) var lastError: String?
    @Published private(set) var computerName = ""
    @Published private(set) var computerModel = ""
    @Published private(set) var bootTimeLabel = "—"
    @Published private(set) var currentTimeLabel = "—"
    @Published private(set) var audioDevices: [DeskpadAudioDevice] = [DeskpadAudioDevice(id: "default", name: "系统默认输出")]
    @Published private(set) var outputDevice = "系统默认输出"
    @Published private(set) var audioSessions: [DeskpadAudioSession] = []
    @Published private(set) var nowPlayingTitle = ""
    @Published private(set) var nowPlayingArtist = ""
    @Published private(set) var mediaProgress = 0.0
    @Published private(set) var mediaDuration = 0.0
    @Published private(set) var focusedApp = ""
    @Published private(set) var presentationAvailable = false
    @Published private(set) var inputStats = DeskpadInputStats()
    @Published private(set) var gameRunning = false
    @Published private(set) var spectrum: [Double] = []
    @Published private(set) var steamGames: [DeskpadSteamGame] = []

    private(set) var pairing: DeskpadPairing?
    private var socket: URLSessionWebSocketTask?
    private var session: URLSession?
    private var receiveTask: Task<Void, Never>?
    private var pingTask: Task<Void, Never>?
    private var pending: [String: CheckedContinuation<[String: Any], Error>] = [:]

    func connect(_ pairing: DeskpadPairing) async {
        disconnect()
        self.pairing = pairing
        status = .connecting
        lastError = nil

        guard let healthURL = pairing.healthURL else {
            status = .failed("无效的连接地址")
            return
        }

        do {
            var request = URLRequest(url: healthURL)
            request.timeoutInterval = 3
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200,
                  let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  object["ok"] as? Bool == true else {
                throw DeskpadError.message("电脑端没有响应")
            }
            if let name = object["name"] as? String, !name.isEmpty {
                serverName = name
            }
        } catch {
            status = .failed((error as? LocalizedError)?.errorDescription ?? "无法连接电脑，请确认在同一局域网")
            return
        }

        guard let wsURL = pairing.wsURL else {
            status = .failed("无效的 WebSocket 地址")
            return
        }
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 8
        let session = URLSession(configuration: configuration)
        self.session = session
        let socket = session.webSocketTask(with: wsURL)
        self.socket = socket
        socket.resume()
        status = .connected
        receiveLoop()
        startPing()
        send(command: "volume.get")
    }

    func disconnect() {
        receiveTask?.cancel()
        pingTask?.cancel()
        receiveTask = nil
        pingTask = nil
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        session?.invalidateAndCancel()
        session = nil
        for continuation in pending.values {
            continuation.resume(throwing: DeskpadError.message("连接已断开"))
        }
        pending.removeAll()
        status = .idle
    }

    func reconnect() async {
        guard let pairing else { return }
        await connect(pairing)
    }

    // MARK: Commands

    func refreshVolume() {
        send(command: "volume.get")
    }

    func refreshAudio() {
        Task {
            do {
                let result = try await request(command: "audio.sessions")
                if let rows = result["sessions"] as? [[String: Any]] {
                    audioSessions = rows.compactMap { row in
                        guard let id = row["id"] as? String,
                              let name = row["name"] as? String else { return nil }
                        return DeskpadAudioSession(id: id, name: name, volume: (row["volume"] as? Double) ?? 50)
                    }
                }
                if let devices = result["devices"] as? [[String: Any]] {
                    let parsed = devices.compactMap { row -> DeskpadAudioDevice? in
                        guard let id = row["id"] as? String, let name = row["name"] as? String else { return nil }
                        return DeskpadAudioDevice(id: id, name: name)
                    }
                    if !parsed.isEmpty { audioDevices = parsed }
                }
            } catch {
                lastError = (error as? LocalizedError)?.errorDescription ?? "读取音频设备失败"
            }
        }
    }

    func setAppVolume(_ id: String, volume: Double) {
        if let index = audioSessions.firstIndex(where: { $0.id == id }) {
            audioSessions[index].volume = volume
        }
        send(command: "audio.setApp", payload: ["id": id, "volume": Int(volume)])
    }

    func selectAudioDevice(_ id: String) {
        if let device = audioDevices.first(where: { $0.id == id }) {
            outputDevice = device.name
        }
        send(command: "audio.setDevice", payload: ["id": id])
    }

    func setAudioGroup(_ id: String, volume: Double) {
        send(command: "audio.group", payload: ["id": id, "volume": Int(volume)])
    }

    func refreshMedia() {
        Task {
            do {
                let result = try await request(command: "media.info")
                nowPlayingTitle = result["title"] as? String ?? ""
                nowPlayingArtist = result["artist"] as? String ?? ""
                mediaProgress = (result["progress"] as? Double) ?? 0
                mediaDuration = (result["duration"] as? Double) ?? 0
                if let playing = result["playing"] as? Bool { isPlaying = playing }
            } catch {
                lastError = (error as? LocalizedError)?.errorDescription ?? "读取播放信息失败"
            }
        }
    }

    func refreshFocusedApp() {
        Task {
            do {
                let result = try await request(command: "window.focused")
                focusedApp = result["title"] as? String ?? ""
                let lower = focusedApp.lowercased()
                presentationAvailable = lower.contains("powerpoint") || lower.contains("keynote") || lower.contains("wps") || lower.contains("演示")
            } catch {}
        }
    }

    func refreshInput() {
        Task {
            do {
                let result = try await request(command: "input.stats")
                var stats = DeskpadInputStats()
                stats.keys = (result["keys"] as? Int) ?? 0
                stats.clicks = (result["clicks"] as? Int) ?? 0
                if let perKey = result["perKey"] as? [String: Int] { stats.perKey = perKey }
                if let buttons = result["buttons"] as? [String: Int] { stats.buttons = buttons }
                if let daily = result["daily"] as? [String: [String: Any]] {
                    for (date, row) in daily {
                        stats.daily[date] = DeskpadInputDay(
                            date: date,
                            keys: (row["keys"] as? Int) ?? 0,
                            clicks: (row["clicks"] as? Int) ?? 0
                        )
                    }
                }
                inputStats = stats
            } catch {}
        }
    }

    func refreshGameStatus(exe: String) {
        guard !exe.isEmpty else { return }
        Task {
            do {
                let result = try await request(command: "games.status", payload: ["exe": exe])
                gameRunning = result["running"] as? Bool ?? false
            } catch {}
        }
    }

    func refreshSpectrum() {
        Task {
            do {
                let result = try await request(command: "audio.spectrum")
                if let values = result["values"] as? [NSNumber] {
                    spectrum = values.map { $0.doubleValue }
                } else if let values = result["values"] as? [Double] {
                    spectrum = values
                }
            } catch {}
        }
    }

    func refreshSteamGames() {
        Task {
            do {
                let result = try await request(command: "games.steam")
                guard let rows = result["games"] as? [[String: Any]] else { return }
                steamGames = rows.compactMap { row in
                    guard let id = row["id"] as? String,
                          let name = row["name"] as? String,
                          let exe = row["exe"] as? String else { return nil }
                    return DeskpadSteamGame(id: id, name: name, exe: exe, path: row["path"] as? String ?? exe)
                }
            } catch {}
        }
    }

    func setVolume(_ value: Double) {
        volume = min(100, max(0, value))
        send(command: "volume.set", payload: ["value": Int(volume)])
    }

    func toggleMute() {
        send(command: "volume.mute")
    }

    func media(_ action: String) {
        send(command: "media", payload: ["action": action])
    }

    func shortcut(_ keys: String) {
        send(command: "shortcut", payload: ["keys": keys])
    }

    func launch(_ target: String) {
        send(command: "launch", payload: ["target": target])
    }

    func system(_ action: String) {
        send(command: "system", payload: ["action": action])
    }

    func window(_ action: String) {
        send(command: "window", payload: ["action": action])
    }

    func sendText(_ text: String) {
        send(command: "text.type", payload: ["text": text])
    }

    func setClipboard(_ text: String) {
        send(command: "clipboard.write", payload: ["text": text])
    }

    func requestClipboard() async -> String? {
        do {
            let result = try await request(command: "clipboard.read")
            if result["sensitive"] as? Bool == true {
                clipboardSensitive = true
                clipboardText = ""
                lastError = result["reason"] as? String ?? "检测到敏感应用，已阻止读取剪切板"
                return nil
            }
            clipboardSensitive = false
            if let text = result["text"] as? String {
                clipboardText = text
                return text
            }
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? "读取剪切板失败"
        }
        return nil
    }

    // MARK: Transport

    private func send(command: String, payload: [String: Any] = [:]) {
        guard let socket, status.isConnected else { return }
        let id = UUID().uuidString
        let message: [String: Any] = [
            "type": "command",
            "id": id,
            "command": command,
            "payload": payload
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: message),
              let text = String(data: data, encoding: .utf8) else { return }
        socket.send(.string(text)) { [weak self] error in
            if let error {
                Task { @MainActor in self?.lastError = error.localizedDescription }
            }
        }
    }

    private func request(command: String, payload: [String: Any] = [:]) async throws -> [String: Any] {
        guard let socket, status.isConnected else {
            throw DeskpadError.message("尚未连接电脑")
        }
        let id = UUID().uuidString
        let message: [String: Any] = [
            "type": "command",
            "id": id,
            "command": command,
            "payload": payload
        ]
        let data = try JSONSerialization.data(withJSONObject: message)
        guard let text = String(data: data, encoding: .utf8) else {
            throw DeskpadError.message("无法编码指令")
        }
        return try await withCheckedThrowingContinuation { continuation in
            pending[id] = continuation
            socket.send(.string(text)) { error in
                if let error {
                    Task { @MainActor in
                        self.pending.removeValue(forKey: id)?.resume(throwing: error)
                    }
                }
            }
        }
    }

    private func receiveLoop() {
        receiveTask = Task { [weak self] in
            guard let self else { return }
            while !Task.isCancelled {
                guard let socket = self.socket else { return }
                do {
                    let message = try await socket.receive()
                    switch message {
                    case .string(let text):
                        self.handle(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) { self.handle(text) }
                    @unknown default:
                        break
                    }
                } catch {
                    if !Task.isCancelled {
                        self.status = .failed("连接已断开")
                        self.lastError = "与电脑的连接已断开"
                    }
                    return
                }
            }
        }
    }

    private func startPing() {
        pingTask?.cancel()
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 4_000_000_000)
                guard let self, let socket = self.socket, self.status.isConnected else { return }
                let t = Int(Date().timeIntervalSince1970 * 1000)
                let payload = try? JSONSerialization.data(withJSONObject: ["type": "ping", "t": t])
                if let payload, let text = String(data: payload, encoding: .utf8) {
                    socket.send(.string(text)) { _ in }
                }
            }
        }
    }

    private func handle(_ text: String) {
        guard let data = text.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let type = object["type"] as? String else { return }
        switch type {
        case "hello":
            if let server = object["server"] as? [String: Any] {
                serverName = server["name"] as? String ?? serverName
                computerName = server["computerName"] as? String ?? ""
                computerModel = server["computerModel"] as? String ?? ""
                capabilities = server["capabilities"] as? [String] ?? []
                if let boot = server["bootTime"] as? Double {
                    bootTimeLabel = Date(timeIntervalSince1970: boot / 1000).formatted(date: .omitted, time: .shortened)
                }
                if let now = server["currentTime"] as? Double {
                    currentTimeLabel = Date(timeIntervalSince1970: now / 1000).formatted(date: .abbreviated, time: .shortened)
                }
            }
        case "pong":
            if let sent = object["t"] as? Int {
                latency = max(0, Int(Date().timeIntervalSince1970 * 1000) - sent)
            }
        case "result":
            guard let id = object["id"] as? String else { return }
            if let ok = object["ok"] as? Bool, ok {
                let result = object["data"] as? [String: Any] ?? [:]
                if let volume = result["volume"] as? Double {
                    self.volume = volume
                    muted = result["muted"] as? Bool ?? false
                } else if let volume = result["volume"] as? Int {
                    self.volume = Double(volume)
                    muted = result["muted"] as? Bool ?? false
                }
                if let playing = result["playing"] as? Bool { isPlaying = playing }
                if let text = result["text"] as? String { clipboardText = text }
                pending.removeValue(forKey: id)?.resume(returning: result)
            } else {
                let message = object["error"] as? String ?? "操作失败"
                lastError = message
                pending.removeValue(forKey: id)?.resume(throwing: DeskpadError.message(message))
            }
        default:
            break
        }
    }
}

enum DeskpadError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self { case .message(let text): return text }
    }
}
