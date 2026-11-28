import Foundation

// MARK: - Auth domain
//
// The app ships with a mock backend so CI can drive the whole sign-in flow
// without Apple credentials or an SMS provider. The real backend is expected to
// be Tencent CloudBase; `CloudbaseAuthBackend` marks the integration points and
// stays inert until an environment id is configured.

enum AuthProvider: String, Codable, Sendable {
    case phone
    case apple

    var label: String {
        switch self {
        case .phone: return "手机号"
        case .apple: return "Apple"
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
    case notConfigured
    case network

    var errorDescription: String? {
        switch self {
        case .invalidPhone: return "请输入 11 位手机号"
        case .invalidCode: return "验证码不正确"
        case .notConfigured: return "账号服务尚未配置"
        case .network: return "网络不可用，请稍后重试"
        }
    }
}

/// What a successful Apple sign-in returns. A phone number is still required
/// before an account exists, so this is only half of the flow.
struct AppleIdentity: Sendable {
    let userID: String
    let displayName: String?
}

// MARK: - Backend

protocol AuthBackend: Sendable {
    /// Returns the code that was "sent". The mock returns its fixed demo code;
    /// a real backend returns nil and delivers an SMS instead.
    func requestCode(phone: String) async throws -> String?
    func verifyCode(phone: String, code: String) async throws -> AuthSession
    func signInWithApple() async throws -> AppleIdentity
    func bindPhone(appleUserID: String, phone: String, code: String) async throws -> AuthSession
}

// MARK: - Mock backend

/// Fully local, deterministic backend used by the simulator, previews and CI.
/// The verification code is always `123456`; phones are remembered so a second
/// sign-in is not reported as a new registration.
final class MockAuthBackend: AuthBackend {
    static let demoCode = "123456"

    private static let knownPhonesKey = "lumen.auth.mock.knownPhones"
    private let latency: UInt64 = 280_000_000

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

    func signInWithApple() async throws -> AppleIdentity {
        try? await Task.sleep(nanoseconds: latency)
        return AppleIdentity(userID: "apple-demo-0001", displayName: "Apple 用户")
    }

    func bindPhone(appleUserID: String, phone: String, code: String) async throws -> AuthSession {
        guard Self.isValidPhone(phone) else { throw AuthError.invalidPhone }
        try? await Task.sleep(nanoseconds: latency)
        guard code == Self.demoCode else { throw AuthError.invalidCode }
        return makeSession(phone: phone, provider: .apple, displayName: "Apple 用户")
    }

    static func isValidPhone(_ phone: String) -> Bool {
        phone.count == 11 && phone.allSatisfy(\.isNumber) && phone.hasPrefix("1")
    }

    /// Clears the remembered phone numbers so a test run always exercises the
    /// "new account is registered automatically" branch.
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

// MARK: - CloudBase backend (scaffold)

struct CloudbaseConfig: Sendable {
    var envId: String
    var region: String = "ap-shanghai"

    static var fromBundle: CloudbaseConfig? {
        guard let env = Bundle.main.object(forInfoDictionaryKey: "CloudbaseEnvId") as? String,
              !env.isEmpty,
              !env.hasPrefix("$(") else { return nil }
        return CloudbaseConfig(envId: env)
    }
}

/// Integration points for 腾讯云开发（CloudBase）Auth.
///
/// The intended wiring is:
///   1. `requestCode` → CloudBase `auth.sendSmsCode`
///   2. `verifyCode`  → CloudBase `auth.signInWithSmsCode`, then `getUserInfo`
///   3. `signInWithApple` → exchange the Apple identity token for a CloudBase
///      custom login ticket
///   4. `bindPhone` → `auth.bindPhone` on the signed-in user
///
/// Until the SDK is added and an env id is supplied, every call fails with
/// `notConfigured`, which the UI surfaces as a readable error instead of a crash.
final class CloudbaseAuthBackend: AuthBackend {
    private let config: CloudbaseConfig

    init(config: CloudbaseConfig) {
        self.config = config
    }

    func requestCode(phone: String) async throws -> String? {
        throw AuthError.notConfigured
    }

    func verifyCode(phone: String, code: String) async throws -> AuthSession {
        throw AuthError.notConfigured
    }

    func signInWithApple() async throws -> AppleIdentity {
        throw AuthError.notConfigured
    }

    func bindPhone(appleUserID: String, phone: String, code: String) async throws -> AuthSession {
        throw AuthError.notConfigured
    }
}

enum AuthBackendFactory {
    /// CloudBase wins when configured; otherwise the deterministic mock keeps
    /// the simulator and CI green.
    static func make() -> AuthBackend {
        if let config = CloudbaseConfig.fromBundle {
            return CloudbaseAuthBackend(config: config)
        }
        return MockAuthBackend()
    }
}
