import Foundation
import Security

// MARK: - AI settings / optional cloud gateway

struct AIEntryDTO: Decodable {
    let kind: String
    let title: String
    let courseName: String?
    let date: String?
    let minute: Int?
    let notes: String?
}

final class AIService: ObservableObject {
    static let shared = AIService()

    /// The only account allowed to see the developer validation entrance.
    static let developerUserID = "2127411672170631168"
    static let cloudStatus = "云端AI识别正在构建"

    @Published var cloudAIEnabled = false

    private let defaults = UserDefaults.standard
    private let keychainService = "com.cnzhou.lumen.ai"
    private let keychainAccount = "provider-key"

    var baseURL: String {
        get { defaults.string(forKey: "lumen.ai.baseURL") ?? "" }
        set { defaults.set(newValue, forKey: "lumen.ai.baseURL") }
    }

    var model: String {
        get { defaults.string(forKey: "lumen.ai.model") ?? "" }
        set { defaults.set(newValue, forKey: "lumen.ai.model") }
    }

    var apiKey: String {
        get { Self.readKey(service: keychainService, account: keychainAccount) ?? "" }
        set { Self.saveKey(newValue, service: keychainService, account: keychainAccount) }
    }

    var isConfigured: Bool {
        !baseURL.trimmingCharacters(in: .whitespaces).isEmpty
            && !model.trimmingCharacters(in: .whitespaces).isEmpty
            && !apiKey.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func save(baseURL: String, model: String, key: String) {
        self.baseURL = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        self.model = model.trimmingCharacters(in: .whitespacesAndNewlines)
        apiKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func processEntries(text: String, knownCourses: [String]) async throws -> [EntryDraft] {
        guard isConfigured else {
            if cloudAIEnabled {
                throw AIError.message("\(Self.cloudStatus)，当前不可调用；请先在 AI 功能设置里配置自己的模型和 API Key。")
            }
            throw AIError.message("请先在 AI 功能设置中配置自己的模型和 API Key。")
        }
        guard let url = endpointURL() else {
            throw AIError.message("Base URL 无效，请填写完整的 OpenAI 兼容地址。")
        }

        let prompt = """
        你是校园日程抽取器。根据下面的 OCR 文本，抽取作业、考试、通知。
        只返回 JSON 数组，不要解释。每项字段：
        kind: "assignment" | "exam" | "notice"
        title: 标题
        courseName: 课程名，未知则为空
        date: yyyy-MM-dd
        minute: 当天的分钟数（0-1439）
        notes: 备注
        OCR 文本：
        \(text)
        """

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "model": model,
            "temperature": 0.1,
            "messages": [
                ["role": "system", "content": "你只输出严格 JSON。"],
                ["role": "user", "content": prompt]
            ]
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8)?.prefix(200) ?? ""
            throw AIError.message("模型请求失败：HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0) \(body)")
        }

        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIError.message("模型返回格式无法解析。")
        }

        let jsonText = extractJSONArray(from: content)
        guard let jsonData = jsonText.data(using: .utf8) else {
            throw AIError.message("模型没有返回可解析的 JSON。")
        }
        let dtos = try JSONDecoder().decode([AIEntryDTO].self, from: jsonData)
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = .autoupdatingCurrent
        formatter.dateFormat = "yyyy-MM-dd"

        return dtos.compactMap { dto in
            let kind: EntryDraftKind
            switch dto.kind.lowercased() {
            case "exam": kind = .exam
            case "notice": kind = .notice
            default: kind = .assignment
            }
            let date = dto.date.flatMap { formatter.date(from: $0) } ?? Calendar.current.startOfDay(for: .now)
            return EntryDraft(
                kind: kind,
                title: dto.title,
                courseName: dto.courseName ?? "",
                dueDate: date,
                dueMinute: min(max(dto.minute ?? 9 * 60, 0), 1439),
                notes: dto.notes ?? "",
                sourcePlatform: "AI"
            )
        }
    }

    private func endpointURL() -> URL? {
        let trimmed = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard var url = URL(string: trimmed) else { return nil }
        if !url.path.hasSuffix("/chat/completions") {
            url.appendPathComponent("chat")
            url.appendPathComponent("completions")
        }
        return url
    }

    private func extractJSONArray(from text: String) -> String {
        if let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]") {
            return String(text[start...end])
        }
        return text
    }

    private static func readKey(service: String, account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        guard SecItemCopyMatching(query as CFDictionary, &result) == errSecSuccess,
              let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }

    private static func saveKey(_ value: String, service: String, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        guard !value.isEmpty else {
            SecItemDelete(query as CFDictionary)
            return
        }
        SecItemDelete(query as CFDictionary)
        var item = query
        item[kSecValueData as String] = Data(value.utf8)
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        SecItemAdd(item as CFDictionary, nil)
    }
}

enum AIError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}
