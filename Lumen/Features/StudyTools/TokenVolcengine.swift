import Foundation
import CryptoKit

// Volcengine Ark quota via the control-plane OpenAPI. Requires an IAM
// AccessKey/SecretKey pair, not an Ark inference API key. The key field stores
// "AK:SK" locally (Keychain), and every request is signed with the Volcengine
// HMAC-SHA256 variant.
enum VolcengineQuota {
    struct Value {
        var balance: Double?
        var currency: String
        var summary: String
    }

    private static let host = "open.volcengineapi.com"
    private static let region = "cn-beijing"
    private static let service = "ark"
    private static let version = "2024-01-01"

    private static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 20
        return URLSession(configuration: config)
    }()

    static func fetch(credentials: String) async throws -> Value {
        let parts = credentials.split(whereSeparator: { $0 == ":" || $0 == "|" }).map(String.init)
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty else {
            throw TokenError.message("火山方舟需要 AccessKey ID 与 Secret AccessKey，请按 AK:SK 填入。")
        }
        let ak = parts[0]
        let sk = parts[1]

        do {
            let coding = try await call(action: "GetCodingPlanUsage", ak: ak, sk: sk)
            if let value = parseCoding(coding) { return value }
        } catch {
            // Fall through to Agent Plan; keep the coding error only if both fail.
        }
        let agent = try await call(action: "GetAFPUsage", ak: ak, sk: sk)
        if let value = parseAgent(agent) { return value }
        throw TokenError.message("方舟返回了数据，但没有找到配额字段。")
    }

    private static func call(action: String, ak: String, sk: String) async throws -> [String: Any] {
        let body = "{}"
        let now = Date()
        let xDate = utcDate(now)
        let shortDate = String(xDate.prefix(8))
        let contentSHA = sha256Hex(body)
        let query = [("Action", action), ("Version", version)]
        let canonicalQuery = query
            .sorted { $0.0 < $1.0 }
            .map { "\(percentEncode($0.0))=\(percentEncode($0.1))" }
            .joined(separator: "&")

        let signedHeaders = "content-type;host;x-content-sha256;x-date"
        let canonicalHeaders = [
            "content-type:application/json",
            "host:\(host)",
            "x-content-sha256:\(contentSHA)",
            "x-date:\(xDate)"
        ].joined(separator: "\n")
        let canonicalRequest = [
            "POST",
            "/",
            canonicalQuery,
            canonicalHeaders,
            "",
            signedHeaders,
            contentSHA
        ].joined(separator: "\n")

        let scope = "\(shortDate)/\(region)/\(service)/request"
        let stringToSign = [
            "HMAC-SHA256",
            xDate,
            scope,
            sha256Hex(canonicalRequest)
        ].joined(separator: "\n")

        let kDate = hmac(key: Data(sk.utf8), message: shortDate)
        let kRegion = hmac(key: kDate, message: region)
        let kService = hmac(key: kRegion, message: service)
        let kSigning = hmac(key: kService, message: "request")
        let signature = hmac(key: kSigning, message: stringToSign).map { String(format: "%02x", $0) }.joined()

        let authorization = "HMAC-SHA256 Credential=\(ak)/\(scope), SignedHeaders=\(signedHeaders), Signature=\(signature)"
        var components = URLComponents()
        components.scheme = "https"
        components.host = host
        components.path = "/"
        components.queryItems = query.map { URLQueryItem(name: $0.0, value: $0.1) }
        guard let url = components.url else { throw TokenError.message("无效的方舟地址") }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.httpBody = Data(body.utf8)
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(contentSHA, forHTTPHeaderField: "X-Content-Sha256")
        request.setValue(xDate, forHTTPHeaderField: "X-Date")
        request.setValue(authorization, forHTTPHeaderField: "Authorization")

        let (data, response) = try await session.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw TokenError.message("方舟没有返回有效响应")
        }
        guard let raw = try? JSONSerialization.jsonObject(with: data),
              let object = raw as? [String: Any] else {
            throw TokenError.message("方舟返回了无法解析的数据")
        }
        if let meta = object["ResponseMetadata"] as? [String: Any],
           let error = meta["Error"] as? [String: Any] {
            let code = error["Code"] ?? ""
            let message = error["Message"] ?? ""
            throw TokenError.message("方舟 \(code): \(message)")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw TokenError.message("方舟 HTTP \(http.statusCode)")
        }
        return object
    }

    private static func parseCoding(_ object: [String: Any]) -> Value? {
        guard let result = object["Result"] as? [String: Any],
              let rows = result["QuotaUsage"] as? [[String: Any]] else { return nil }
        let parsed = rows.compactMap { row -> (String, Double, Double?, Double?)? in
            let level = String(describing: row["Level"] ?? row["Type"] ?? "").lowercased()
            guard !level.isEmpty else { return nil }
            let percent = number(row["Percent"] ?? row["UsedPercent"] ?? row["UsagePercent"]) ?? 0
            return (level, percent, number(row["Used"]), number(row["Total"]))
        }
        guard let monthly = parsed.first(where: { $0.0.contains("month") }) ?? parsed.first else { return nil }
        let remaining = max(100 - monthly.1, 0)
        let detail = parsed.map { "\($0.0): 已用 \(String(format: "%.1f%%", $0.1))" }.joined(separator: "\n")
        return Value(balance: remaining, currency: "%", summary: "月额度剩余 \(String(format: "%.0f%%", remaining))\n\(detail)")
    }

    private static func parseAgent(_ object: [String: Any]) -> Value? {
        guard let result = object["Result"] as? [String: Any] else { return nil }
        for (key, label) in [("AFPMonthly", "月"), ("AFPWeekly", "周"), ("AFPFiveHour", "5 小时")] {
            guard let window = result[key] as? [String: Any],
                  let total = number(window["Quota"]), total > 0 else { continue }
            let used = number(window["Used"]) ?? 0
            let remaining = max(100 - used / total * 100, 0)
            return Value(balance: remaining, currency: "%", summary: "\(label)额度剩余 \(String(format: "%.0f%%", remaining))\nused: \(used)/\(total)")
        }
        return nil
    }

    private static func number(_ value: Any?) -> Double? {
        if let value = value as? NSNumber { return value.doubleValue }
        if let value = value as? String { return Double(value) }
        return nil
    }

    private static func sha256Hex(_ text: String) -> String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    private static func hmac(key: Data, message: String) -> Data {
        let mac = HMAC<SHA256>.authenticationCode(for: Data(message.utf8), using: SymmetricKey(data: key))
        return Data(mac)
    }

    private static func utcDate(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        return formatter.string(from: date)
    }

    private static func percentEncode(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .init(charactersIn: "-_.~").union(.alphanumerics)) ?? value
    }
}
