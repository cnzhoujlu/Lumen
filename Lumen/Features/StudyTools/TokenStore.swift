import Foundation
import SwiftUI
import UserNotifications

// MARK: - Providers

struct TokenProvider: Identifiable, Hashable {
    enum Auth: Hashable {
        case bearer
        case xaiCLI
        case volcengine
    }

    let id: String
    let name: String
    let url: String
    let note: String
    let supportsDirectCheck: Bool
    var auth: Auth = .bearer
    var extraHeaders: [String: String] = [:]

    var host: String {
        URL(string: url)?.host ?? url
    }
}

enum TokenProviders {
    static let all: [TokenProvider] = [
        TokenProvider(id: "deepseek", name: "DeepSeek", url: "https://api.deepseek.com/user/balance", note: "官方 GET /user/balance · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "kimi", name: "Kimi / Moonshot", url: "https://api.moonshot.cn/v1/users/me/balance", note: "GET /v1/users/me/balance · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "stepfun", name: "StepFun", url: "https://api.stepfun.com/v1/accounts", note: "GET /v1/accounts · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "openrouter", name: "OpenRouter", url: "https://openrouter.ai/api/v1/credits", note: "GET /api/v1/credits · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "minimax-intl", name: "MiniMax 国际", url: "https://api.minimax.io/v1/token_plan/remains", note: "GET /v1/token_plan/remains · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "minimax-cn", name: "MiniMax 中国", url: "https://api.minimaxi.com/v1/token_plan/remains", note: "GET /v1/token_plan/remains · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "xai", name: "xAI / Grok", url: "https://cli-chat-proxy.grok.com/v1/billing?format=credits", note: "需要 Grok CLI/OAuth Token；xAI API Key 不能查余额", supportsDirectCheck: true, auth: .xaiCLI, extraHeaders: ["x-xai-token-auth": "xai-grok-cli"]),
        TokenProvider(id: "glm", name: "智谱 GLM", url: "https://open.bigmodel.cn/api/biz/account/query-customer-account-report", note: "账户报告 read availableBalance · Bearer API Key", supportsDirectCheck: true),
        TokenProvider(id: "volcengine", name: "火山引擎方舟", url: "https://open.volcengineapi.com", note: "GetCodingPlanUsage/GetAFPUsage · AK:SK 签名", supportsDirectCheck: true, auth: .volcengine)
    ]
}

struct TokenResult: Identifiable, Equatable {
    var id: String
    var balance: Double?
    var currency: String
    var summary: String
    var updatedAt: Date
    var error: String?
}

struct TokenAlertPolicy {
    var enabled: Bool
    var threshold: Double
    var notifyOncePerDay: Bool
    var notifyOnError: Bool

    static func load() -> TokenAlertPolicy {
        let defaults = UserDefaults.standard
        return TokenAlertPolicy(
            enabled: defaults.bool(forKey: "lumen.tokens.alert.enabled"),
            threshold: defaults.object(forKey: "lumen.tokens.alert.threshold") as? Double ?? 5,
            notifyOncePerDay: defaults.object(forKey: "lumen.tokens.alert.daily") as? Bool ?? true,
            notifyOnError: defaults.object(forKey: "lumen.tokens.alert.error") as? Bool ?? true
        )
    }

    func save() {
        let defaults = UserDefaults.standard
        defaults.set(enabled, forKey: "lumen.tokens.alert.enabled")
        defaults.set(threshold, forKey: "lumen.tokens.alert.threshold")
        defaults.set(notifyOncePerDay, forKey: "lumen.tokens.alert.daily")
        defaults.set(notifyOnError, forKey: "lumen.tokens.alert.error")
    }
}

final class TokenStore: ObservableObject {
    static let shared = TokenStore()

    @Published var results: [String: TokenResult] = [:]
    @Published var refreshing = false
    @Published var alertPolicy = TokenAlertPolicy.load()

    private let session: URLSession
    private let lastNotificationKey = "lumen.tokens.lastNotification"

    private init() {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        config.timeoutIntervalForResource = 20
        session = URLSession(configuration: config)
    }

    func key(for provider: TokenProvider) -> String? {
        TokenKeychain.read(provider.id)
    }

    func hasKey(_ provider: TokenProvider) -> Bool {
        !(key(for: provider) ?? "").isEmpty
    }

    func saveKey(_ key: String, for provider: TokenProvider) {
        _ = TokenKeychain.save(key.trimmingCharacters(in: .whitespacesAndNewlines), for: provider.id)
        results[provider.id] = nil
    }

    func removeKey(_ provider: TokenProvider) {
        TokenKeychain.delete(provider.id)
        results[provider.id] = nil
    }

    func refreshAll() async {
        refreshing = true
        for provider in TokenProviders.all where provider.supportsDirectCheck && hasKey(provider) {
            await refresh(provider)
        }
        refreshing = false
        evaluateAlerts()

        let tokens = TokenProviders.all.compactMap { provider -> WidgetToken? in
            guard let result = results[provider.id], let balance = result.balance else { return nil }
            return WidgetToken(id: provider.id, name: provider.name, balance: balance, currency: result.currency)
        }
        WidgetFeedStore.writeTokens(tokens)
    }

    func refresh(_ provider: TokenProvider) async {
        guard provider.supportsDirectCheck,
              let key = key(for: provider),
              !key.isEmpty else { return }

        do {
            if provider.auth == .volcengine {
                let value = try await VolcengineQuota.fetch(credentials: key)
                results[provider.id] = TokenResult(
                    id: provider.id,
                    balance: value.balance,
                    currency: Self.normalizeCurrency(value.currency),
                    summary: value.summary,
                    updatedAt: .now,
                    error: value.balance == nil ? "未识别到方舟配额字段" : nil
                )
                return
            }

            if provider.auth == .xaiCLI, key.lowercased().hasPrefix("xai-") {
                throw TokenError.message("xAI 的 xai- 管理 Key 不能查询余额；请使用 Grok CLI 的 OAuth Token（~/.grok/auth.json）。")
            }

            guard let url = URL(string: provider.url) else { return }
            var request = URLRequest(url: url)
            request.httpMethod = "GET"
            request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
            request.setValue("application/json", forHTTPHeaderField: "Accept")
            for (header, value) in provider.extraHeaders {
                request.setValue(value, forHTTPHeaderField: header)
            }

            let (data, response) = try await session.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                throw TokenError.message("没有收到有效响应")
            }
            guard (200..<300).contains(http.statusCode) else {
                let body = String(data: data, encoding: .utf8)?.prefix(160) ?? ""
                throw TokenError.message("HTTP \(http.statusCode) \(body)")
            }

            let parsed = Self.parse(data, providerID: provider.id)
            results[provider.id] = TokenResult(
                id: provider.id,
                balance: parsed.balance,
                currency: Self.normalizeCurrency(parsed.currency),
                summary: parsed.summary,
                updatedAt: .now,
                error: parsed.error ?? (parsed.balance == nil ? "未识别到余额字段，请查看原始返回" : nil)
            )
        } catch {
            results[provider.id] = TokenResult(
                id: provider.id,
                balance: nil,
                currency: "",
                summary: "",
                updatedAt: .now,
                error: (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            )
        }
    }

    func requestNotificationPermission() async -> Bool {
        do {
            return try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound])
        } catch {
            return false
        }
    }

    func savePolicy() {
        alertPolicy.save()
    }

    private func evaluateAlerts() {
        guard alertPolicy.enabled else { return }
        for provider in TokenProviders.all {
            guard let result = results[provider.id] else { continue }

            if let error = result.error, alertPolicy.notifyOnError {
                notify(
                    provider: provider,
                    title: "\(provider.name) 查询失败",
                    body: error,
                    key: "error"
                )
                continue
            }

            guard let balance = result.balance,
                  balance <= alertPolicy.threshold else { continue }
            notify(
                provider: provider,
                title: "\(provider.name) 余额偏低",
                body: "当前余额 \(String(format: "%.2f", balance)) \(result.currency)，低于你设置的 \(String(format: "%.2f", alertPolicy.threshold))。",
                key: "balance"
            )
        }
    }

    private func notify(provider: TokenProvider, title: String, body: String, key: String) {
        if alertPolicy.notifyOncePerDay,
           let last = UserDefaults.standard.object(forKey: "\(lastNotificationKey).\(provider.id).\(key)") as? Date,
           Calendar.current.isDateInToday(last) {
            return
        }
        UserDefaults.standard.set(Date.now, forKey: "\(lastNotificationKey).\(provider.id).\(key)")

        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .default
        let request = UNNotificationRequest(
            identifier: "lumen.tokens.\(provider.id).\(key).\(UUID().uuidString)",
            content: content,
            trigger: nil
        )
        UNUserNotificationCenter.current().add(request) { _ in }
    }

    private static func normalizeCurrency(_ raw: String) -> String {
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        if value.isEmpty { return "" }
        if value == "%" { return "%" }
        if ["CNY", "RMB", "¥", "￥", "CNH", "YUAN"].contains(value) { return "CNY" }
        if ["USD", "$", "US$", "US DOLLAR"].contains(value) { return "USD" }
        return value
    }

    private struct Parsed {
        var balance: Double?
        var currency: String
        var summary: String
        var error: String? = nil
    }

    private static func parse(_ data: Data, providerID: String) -> Parsed {
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else {
            return Parsed(balance: nil, currency: "", summary: "无法解析 JSON")
        }

        func number(_ value: Any?) -> Double? {
            if let value = value as? NSNumber { return value.doubleValue }
            if let value = value as? String { return Double(value) }
            return nil
        }

        func dict(_ value: Any?) -> [String: Any]? { value as? [String: Any] }

        // Provider-specific shapes documented by the vendors / community tools.
        switch providerID {
        case "glm":
            if let data = dict(object["data"]), let available = number(data["availableBalance"]) {
                return Parsed(balance: available, currency: "¥", summary: "availableBalance: \(String(format: "%.2f", available))")
            }
            if let code = object["code"], let msg = object["msg"] as? String {
                return Parsed(balance: nil, currency: "¥", summary: "GLM code \(code): \(msg)", error: "GLM code \(code): \(msg)")
            }

        case "openrouter":
            if let data = dict(object["data"]),
               let total = number(data["total_credits"]),
               let used = number(data["total_usage"]) {
                let remaining = max(total - used, 0)
                return Parsed(balance: remaining, currency: "USD", summary: "total_credits: \(total)\ntotal_usage: \(used)")
            }

        case "minimax-intl", "minimax-cn":
            if let base = dict(object["base_resp"]), let code = number(base["status_code"]), code != 0 {
                return Parsed(
                    balance: nil,
                    currency: "%",
                    summary: "MiniMax code \(Int(code)): \(base["status_msg"] ?? "")",
                    error: "MiniMax code \(Int(code)): \(base["status_msg"] ?? "")"
                )
            }
            if let buckets = object["model_remains"] as? [[String: Any]], let first = buckets.first {
                let weekly = number(first["current_weekly_remaining_percent"])
                let interval = number(first["current_interval_remaining_percent"])
                let value = weekly ?? interval
                return Parsed(
                    balance: value,
                    currency: "%",
                    summary: "model: \(first["model_name"] ?? "general")\nweekly remaining: \(weekly.map { String(format: "%.0f%%", $0) } ?? "—")\ninterval remaining: \(interval.map { String(format: "%.0f%%", $0) } ?? "—")"
                )
            }

        case "xai":
            if let config = dict(object["config"]) {
                if let prepaid = dict(config["prepaidBalance"]), let cents = number(prepaid["val"]) {
                    return Parsed(balance: cents / 100, currency: "USD", summary: "prepaidBalance: \(String(format: "%.2f", cents / 100)) USD")
                }
                if let usedPercent = number(config["creditUsagePercent"]) {
                    return Parsed(balance: max(100 - usedPercent, 0), currency: "%", summary: "creditUsagePercent: \(String(format: "%.0f%%", usedPercent))")
                }
            }

        case "deepseek":
            if let infos = object["balance_infos"] as? [[String: Any]], let first = infos.first {
                let value = number(first["total_balance"])
                return Parsed(balance: value, currency: first["currency"] as? String ?? "¥", summary: "total_balance: \(value.map { String(format: "%.2f", $0) } ?? "—")")
            }

        case "kimi":
            if let data = dict(object["data"]), let value = number(data["available_balance"]) {
                return Parsed(balance: value, currency: "¥", summary: "available_balance: \(String(format: "%.2f", value))")
            }

        default:
            break
        }

        var candidates: [(String, Double)] = []
        var currency = ""

        func walk(_ value: Any, path: String) {
            if let dict = value as? [String: Any] {
                for (key, child) in dict {
                    let lower = key.lowercased()
                    if currency.isEmpty, lower.contains("currency"), let text = child as? String {
                        currency = text
                    }
                    if let number = child as? NSNumber,
                       lower.contains("balance") || lower.contains("remain") || lower.contains("quota")
                        || lower.contains("credit") || lower.contains("available") || lower.contains("amount") {
                        candidates.append((path.isEmpty ? key : "\(path).\(key)", number.doubleValue))
                    }
                    walk(child, path: path.isEmpty ? key : "\(path).\(key)")
                }
            } else if let array = value as? [Any] {
                for (index, child) in array.enumerated() {
                    walk(child, path: "\(path)[\(index)]")
                }
            }
        }
        walk(object, path: "")

        let preferred = ["availablebalance", "total_balance", "available_balance", "balance", "total_available", "remaining", "remain", "credit", "quota"]
        var chosen: (String, Double)?
        for key in preferred {
            if let found = candidates.first(where: { $0.0.lowercased().contains(key) }) {
                chosen = found
                break
            }
        }
        if chosen == nil { chosen = candidates.first }

        let summary = candidates.prefix(4)
            .map { "\($0.0): \(String(format: "%.2f", $0.1))" }
            .joined(separator: "\n")

        return Parsed(balance: chosen?.1, currency: currency, summary: summary.isEmpty ? "没有可显示的数值字段" : summary)
    }
}

enum TokenError: LocalizedError {
    case message(String)

    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}
