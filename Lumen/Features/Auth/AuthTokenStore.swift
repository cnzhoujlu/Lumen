import Foundation
import Security

/// Access/refresh tokens live in the Keychain, never in UserDefaults. The
/// `AuthSession` stored in UserDefaults only carries display data.
enum AuthTokenStore {
    private static let service = "com.cnzhou.lumen.auth"
    private static let accessAccount = "access_token"
    private static let refreshAccount = "refresh_token"

    static func save(accessToken: String, refreshToken: String?) {
        set(accessToken, account: accessAccount)
        if let refreshToken, !refreshToken.isEmpty {
            set(refreshToken, account: refreshAccount)
        }
    }

    static func accessToken() -> String? {
        value(for: accessAccount)
    }

    static func refreshToken() -> String? {
        value(for: refreshAccount)
    }

    static func clear() {
        set(nil, account: accessAccount)
        set(nil, account: refreshAccount)
    }

    private static func set(_ value: String?, account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        SecItemDelete(query as CFDictionary)

        guard let value, let data = value.data(using: .utf8) else { return }
        var item = query
        item[kSecValueData as String] = data
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(item as CFDictionary, nil)
    }

    private static func value(for account: String) -> String? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne
        ]
        var result: AnyObject?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        guard status == errSecSuccess, let data = result as? Data else { return nil }
        return String(data: data, encoding: .utf8)
    }
}
