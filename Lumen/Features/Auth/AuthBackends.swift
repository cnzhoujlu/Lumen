import Foundation

// MARK: - Auth domain
//
// Production uses CloudBase Auth over its HTTP API (native apps have no
// CloudBase iOS SDK). The deterministic mock stays available for UI tests and
// for builds without a CloudBase environment.

enum AuthProvider: String, Codable, Sendable {
    case phone
    case apple
    case username

    var label: String {
        switch self {
        case .phone: return "手机号"
        case .apple: return "Apple"
        case .username: return "账号密码"
        }
    }
}

struct AuthSession: Codable, Equatable, Sendable {
    var userID: String
    var phone: String
    var provider: AuthProvider
    var displayName: String?
    var createdAt: Date
    var isNewUser: Bool
    /// Server-reported primary provider label; never inferred on the client.
    var loginMethod: String? = nil

    var maskedPhone: String {
        guard phone.count >= 7 else { return phone }
        let prefix = phone.prefix(3)
        let suffix = phone.suffix(4)
        return "\(prefix) **** \(suffix)"
    }
}

enum AuthError: LocalizedError {
    case invalidPhone
    case invalidCode
    case invalidCredentials
    case notConfigured
    case network
    case server(String)
    case appleCancelled
    case appleFailed(String)

    var errorDescription: String? {
        switch self {
        case .invalidPhone: return "请输入 11 位手机号"
        case .invalidCode: return "验证码不正确"
        case .invalidCredentials: return "账号或密码不正确"
        case .notConfigured: return "账号服务尚未配置"
        case .network: return "网络不可用，请稍后重试"
        case .server(let message): return message
        case .appleCancelled: return "已取消 Apple 登录"
        case .appleFailed(let message): return message
        }
    }
}

// MARK: - Backend

protocol AuthBackend: Sendable {
    /// Mock returns the demo code; CloudBase returns nil and sends a real SMS.
    func requestCode(phone: String) async throws -> String?
    func verifyCode(phone: String, code: String) async throws -> AuthSession
    func signInWithApple(identityToken: String, displayName: String?) async throws -> AuthSession
    func signIn(username: String, password: String) async throws -> AuthSession
}

// MARK: - Mock backend

actor MockAuthBackend: AuthBackend {
    static let demoCode = "123456"

    private static let knownPhonesKey = "lumen.auth.mock.knownPhones"
    private let latency: UInt64 = 260_000_000

    func requestCode(phone: String) async throws -> String? {
        guard Self.isValidPhone(phone) else { throw AuthError.invalidPhone }
        try? await Task.sleep(nanoseconds: latency)
        return Self.demoCode
    }

    func verifyCode(phone: String, code: String) async throws -> AuthSession {
        guard Self.isValidPhone(phone) else { throw AuthError.invalidPhone }
        try? await Task.sleep(nanoseconds: latency)
        guard code == Self.demoCode else { throw AuthError.invalidCode }
        return makeSession(phone: phone, provider: .phone, displayName: nil)
    }

    func signInWithApple(identityToken: String, displayName: String?) async throws -> AuthSession {
        try? await Task.sleep(nanoseconds: latency)
        return AuthSession(
            userID: "apple-demo-0001",
            phone: "",
            provider: .apple,
            displayName: displayName ?? "Apple 用户",
            createdAt: .now,
            isNewUser: true
        )
    }

    func signIn(username: String, password: String) async throws -> AuthSession {
        try? await Task.sleep(nanoseconds: latency)
        guard !username.isEmpty, !password.isEmpty else { throw AuthError.invalidCredentials }
        return AuthSession(
            userID: "review-\(username)",
            phone: "",
            provider: .username,
            displayName: "TestFlight Reviewer",
            createdAt: .now,
            isNewUser: false
        )
    }

    static func isValidPhone(_ phone: String) -> Bool {
        phone.count == 11 && phone.allSatisfy(\.isNumber) && phone.hasPrefix("1")
    }

    static func resetDemoState(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: knownPhonesKey)
    }

    private func makeSession(phone: String, provider: AuthProvider, displayName: String?) -> AuthSession {
        let defaults = UserDefaults.standard
        var known = Set(defaults.stringArray(forKey: Self.knownPhonesKey) ?? [])
        let isNew = !known.contains(phone)
        known.insert(phone)
        defaults.set(Array(known), forKey: Self.knownPhonesKey)

        return AuthSession(
            userID: "mock-\(phone.suffix(4))-\(provider.rawValue)",
            phone: phone,
            provider: provider,
            displayName: displayName,
            createdAt: .now,
            isNewUser: isNew
        )
    }
}

// MARK: - CloudBase configuration

struct CloudbaseConfig: Sendable {
    var envId: String

    static let defaultEnvId = "kronoszhou-mobile-d1dfj9f083db8d"

    var baseURL: URL {
        URL(string: "https://\(envId).api.tcloudbasegateway.com")!
    }

    static var live: CloudbaseConfig {
        var config = CloudbaseConfig(envId: defaultEnvId)
        if let env = Bundle.main.object(forInfoDictionaryKey: "CloudbaseEnvId") as? String,
           !env.isEmpty,
           !env.hasPrefix("$(") {
            config.envId = env
        }
        return config
    }
}

// MARK: - CloudBase HTTP backend

actor CloudbaseAuthBackend: AuthBackend {
    private struct VerificationResponse: Decodable {
        let verification_id: String
        let is_user: Bool?
    }

    private struct VerifyResponse: Decodable {
        let verification_token: String
    }

    private struct TokenResponse: Decodable {
        let access_token: String
        let refresh_token: String?
        let sub: String?
    }

    private struct ProviderTokenResponse: Decodable {
        struct Profile: Decodable {
            let name: String?
            let sub: String?
        }
        let provider_token: String
        let provider_profile: Profile?
    }

    private struct UserProfile: Decodable {
        struct Provider: Decodable {
            let id: String
        }
        let sub: String?
        let name: String?
        let phone_number: String?
        let providers: [Provider]?
    }

    private struct ServerErrorBody: Decodable {
        let error: String?
        let error_description: String?
        let message: String?
        let code: String?
    }

    private let config: CloudbaseConfig
    private let deviceID: String
    private let urlSession: URLSession

    private var pendingVerificationID: String?
    private var pendingVerificationPhone: String?
    private var pendingUserExists: Bool = false

    init(config: CloudbaseConfig) {
        self.config = config
        self.deviceID = Self.stableDeviceID()
        let sessionConfig = URLSessionConfiguration.ephemeral
        sessionConfig.timeoutIntervalForRequest = 20
        sessionConfig.timeoutIntervalForResource = 30
        self.urlSession = URLSession(configuration: sessionConfig)
    }

    // MARK: SMS

    func requestCode(phone: String) async throws -> String? {
        guard MockAuthBackend.isValidPhone(phone) else { throw AuthError.invalidPhone }

        let body: [String: Any] = [
            "phone_number": "+86 \(phone)",
            "target": "ANY"
        ]
        let response: VerificationResponse = try await post("/auth/v1/verification", body: body)

        pendingVerificationID = response.verification_id
        pendingVerificationPhone = phone
        pendingUserExists = response.is_user ?? false
        return nil
    }

    func verifyCode(phone: String, code: String) async throws -> AuthSession {
        guard MockAuthBackend.isValidPhone(phone) else { throw AuthError.invalidPhone }
        guard code.count == 6 else { throw AuthError.invalidCode }
        guard let verificationID = pendingVerificationID,
              pendingVerificationPhone == phone else {
            throw AuthError.server("验证码已过期，请重新获取")
        }

        let verify: VerifyResponse = try await post(
            "/auth/v1/verification/verify",
            body: [
                "verification_id": verificationID,
                "verification_code": code
            ]
        )

        let tokens: TokenResponse = try await post(
            "/auth/v1/signin",
            body: ["verification_token": verify.verification_token]
        )

        AuthTokenStore.save(accessToken: tokens.access_token, refreshToken: tokens.refresh_token)

        let profile: UserProfile? = try? await get("/auth/v1/user/me", bearer: tokens.access_token)
        let phoneNumber = Self.normalizedPhone(profile?.phone_number ?? "+86 \(phone)")

        pendingVerificationID = nil
        pendingVerificationPhone = nil

        return AuthSession(
            userID: tokens.sub ?? profile?.sub ?? phoneNumber,
            phone: phoneNumber,
            provider: .phone,
            displayName: profile?.name,
            createdAt: .now,
            isNewUser: !pendingUserExists,
            loginMethod: Self.loginMethodLabel(profile?.providers?.first?.id)
        )
    }

    // MARK: Apple

    func signInWithApple(identityToken: String, displayName: String?) async throws -> AuthSession {
        guard !identityToken.isEmpty else { throw AuthError.appleFailed("没有拿到 Apple 身份令牌") }

        let providerBody: [String: Any] = [
            "provider_id": "apple",
            "provider_id_token": identityToken
        ]

        let provider: ProviderTokenResponse = try await post("/auth/v1/provider/token", body: providerBody)

        let tokens: TokenResponse = try await post(
            "/auth/v1/signin/with/provider",
            body: [
                "provider_token": provider.provider_token,
                "sync_profile": true
            ]
        )

        AuthTokenStore.save(accessToken: tokens.access_token, refreshToken: tokens.refresh_token)

        let profile: UserProfile? = try? await get("/auth/v1/user/me", bearer: tokens.access_token)
        let name = profile?.name ?? provider.provider_profile?.name ?? displayName
        let phone = Self.normalizedPhone(profile?.phone_number ?? "")

        return AuthSession(
            userID: tokens.sub ?? profile?.sub ?? provider.provider_profile?.sub ?? "apple-user",
            phone: phone,
            provider: .apple,
            displayName: name,
            createdAt: .now,
            isNewUser: false,
            loginMethod: Self.loginMethodLabel(profile?.providers?.first?.id)
        )
    }

    // MARK: Username / password (review account)

    func signIn(username: String, password: String) async throws -> AuthSession {
        let cleanUsername = username.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanUsername.isEmpty, !password.isEmpty else {
            throw AuthError.invalidCredentials
        }

        let tokens: TokenResponse = try await post(
            "/auth/v1/signin",
            body: [
                "username": cleanUsername,
                "password": password
            ]
        )

        AuthTokenStore.save(accessToken: tokens.access_token, refreshToken: tokens.refresh_token)

        let profile: UserProfile? = try? await get("/auth/v1/user/me", bearer: tokens.access_token)
        let phone = Self.normalizedPhone(profile?.phone_number ?? "")

        return AuthSession(
            userID: tokens.sub ?? profile?.sub ?? cleanUsername,
            phone: phone,
            provider: .username,
            displayName: profile?.name ?? cleanUsername,
            createdAt: .now,
            isNewUser: false,
            loginMethod: Self.loginMethodLabel(profile?.providers?.first?.id)
        )
    }

    // MARK: HTTP

    private func post<T: Decodable>(_ path: String, body: [String: Any]) async throws -> T {
        try await request(path: path, method: "POST", body: body, bearer: nil)
    }

    private func get<T: Decodable>(_ path: String, bearer: String?) async throws -> T {
        try await request(path: path, method: "GET", body: nil, bearer: bearer)
    }

    private func request<T: Decodable>(
        path: String,
        method: String,
        body: [String: Any]?,
        bearer: String?
    ) async throws -> T {
        var request = URLRequest(url: URL(string: path, relativeTo: config.baseURL)!)
        request.httpMethod = method
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(deviceID, forHTTPHeaderField: "x-device-id")
        if let bearer {
            request.setValue("Bearer \(bearer)", forHTTPHeaderField: "Authorization")
        }
        if let body {
            request.httpBody = try JSONSerialization.data(withJSONObject: body)
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await urlSession.data(for: request)
        } catch {
            throw AuthError.network
        }

        guard let http = response as? HTTPURLResponse else {
            throw AuthError.network
        }

        guard (200..<300).contains(http.statusCode) else {
            let message = Self.errorMessage(from: data)
            throw AuthError.server(message)
        }

        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw AuthError.server("账号服务返回了无法识别的数据")
        }
    }

    private static func errorMessage(from data: Data) -> String {
        if let body = try? JSONDecoder().decode(ServerErrorBody.self, from: data) {
            if let description = body.error_description, !description.isEmpty {
                return description
            }
            if let message = body.message, !message.isEmpty {
                return message
            }
            if let error = body.error, !error.isEmpty {
                return error
            }
        }
        return "账号服务请求失败，请稍后重试"
    }

    private static func normalizedPhone(_ raw: String) -> String {
        raw.replacingOccurrences(of: "+86 ", with: "")
            .replacingOccurrences(of: "+86", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func loginMethodLabel(_ id: String?) -> String? {
        guard let id, !id.isEmpty else { return nil }
        switch id.lowercased() {
        case "phone": return "手机号"
        case "apple": return "Apple"
        case "username": return "账号密码"
        default: return id
        }
    }

    private static func stableDeviceID() -> String {
        let key = "lumen.auth.deviceId"
        if let value = UserDefaults.standard.string(forKey: key), !value.isEmpty {
            return value
        }
        let value = UUID().uuidString
        UserDefaults.standard.set(value, forKey: key)
        return value
    }
}

// MARK: - Factory

enum AuthBackendFactory {
    /// UI tests always use the deterministic mock; production builds use
    /// CloudBase. Set `-UITestResetAuth` to force the mock.
    static func make() -> AuthBackend {
        if ProcessInfo.processInfo.arguments.contains("-UITestResetAuth") {
            return MockAuthBackend()
        }
        return CloudbaseAuthBackend(config: .live)
    }
}
