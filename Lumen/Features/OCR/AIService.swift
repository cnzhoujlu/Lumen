import Foundation

// MARK: - AI proxy client
//
// There is no provider key in the app. The only server endpoint allowed to
// read the model credential is the CloudBase `lumenAI` function, whose
// DEEPSEEK_API_KEY environment variable is managed outside this repository.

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

    static let statusText = "AI 服务由管理员在云端配置"
    private let endpoint = URL(string: "https://kronoszhou-mobile-d1dfj9f083db8d.api.tcloudbasegateway.com/v1/functions/lumenAI")!

    private init() {}

    var isAvailable: Bool {
        AuthTokenStore.accessToken()?.isEmpty == false
    }

    func processEntries(text: String) async throws -> [EntryDraft] {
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
        let content = try await request(messages: [["role": "user", "content": prompt]])
        return try parseEntries(content)
    }

    func processImage(imageData: Data) async throws -> [EntryDraft] {
        let prompt = """
        你是校园信息识别器。直接读取这张图片，抽取作业、考试、通知。
        只返回 JSON 数组，不要解释。每项字段：
        kind: "assignment" | "exam" | "notice"
        title: 标题
        courseName: 课程名，未知则为空
        date: yyyy-MM-dd
        minute: 当天的分钟数（0-1439）
        notes: 备注
        """
        let content = try await request(messages: [[
            "role": "user",
            "content": [
                ["type": "text", "text": prompt],
                ["type": "image_url", "image_url": ["url": "data:image/jpeg;base64,\(imageData.base64EncodedString())"]]
            ]
        ]])
        return try parseEntries(content)
    }

    private func request(messages: [[String: Any]]) async throws -> String {
        guard let token = AuthTokenStore.accessToken(), !token.isEmpty else {
            throw AIError.message("登录已过期，请重新登录。")
        }
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: [
            "messages": messages,
            "temperature": 0.1,
            "accessToken": token
        ])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
            let body = String(data: data, encoding: .utf8)?.prefix(300) ?? ""
            throw AIError.message("AI 请求失败：HTTP \((response as? HTTPURLResponse)?.statusCode ?? 0) \(body)")
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else {
            throw AIError.message("AI 返回格式无法解析。")
        }
        if let error = object["error"] as? String {
            let message = object["message"] as? String ?? error
            throw AIError.message(message)
        }
        guard let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String else {
            throw AIError.message("AI 返回格式无法解析。")
        }
        return content
    }

    private func parseEntries(_ content: String) throws -> [EntryDraft] {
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

    private func extractJSONArray(from text: String) -> String {
        if let start = text.firstIndex(of: "["), let end = text.lastIndex(of: "]") {
            return String(text[start...end])
        }
        return text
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
