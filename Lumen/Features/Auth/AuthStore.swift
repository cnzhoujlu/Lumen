import Foundation
import Observation

// MARK: - AuthStore
//
// Single source of truth for the signed-in user. Sessions are persisted so a
// relaunch stays signed in; the "skip" flag lets a guest look around without an
// account and is what makes the in-app login sheet reachable.

@MainActor
@Observable
final class AuthStore {
    private(set) var session: AuthSession?
    private(set) var isBusy = false
    private(set) var debugCode: String?
    private(set) var hasSkippedLogin: Bool
    var errorMessage: String?

    private let backend: AuthBackend
    private let defaults: UserDefaults
    private let sessionKey = "lumen.auth.session"
    private let skippedKey = "lumen.auth.skipped"
    private let backendEnvKey = "lumen.auth.backendEnv"

    init(backend: AuthBackend = AuthBackendFactory.make(), defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults

        // UI tests must always start signed out, even on a reused simulator.
        if ProcessInfo.processInfo.arguments.contains("-UITestResetAuth") {
            defaults.removeObject(forKey: sessionKey)
            defaults.set(false, forKey: skippedKey)
            MockAuthBackend.resetDemoState(defaults: defaults)
        }

        // Tokens are environment-scoped. Clear the old environment's session
        // once so the user can sign in against the migrated backend.
        let currentEnv = CloudbaseConfig.live.envId
        if defaults.string(forKey: backendEnvKey) != currentEnv {
            AuthTokenStore.clear()
            defaults.removeObject(forKey: sessionKey)
            defaults.set(false, forKey: skippedKey)
            defaults.set(currentEnv, forKey: backendEnvKey)
        }

        self.hasSkippedLogin = defaults.bool(forKey: skippedKey)

        if let data = defaults.data(forKey: sessionKey) {
            self.session = try? JSONDecoder().decode(AuthSession.self, from: data)
        }
    }

    var isSignedIn: Bool { session != nil }

    // MARK: Phone flow

    func requestCode(phone: String) async {
        guard !isBusy else { return }
        errorMessage = nil
        guard MockAuthBackend.isValidPhone(phone) else {
            errorMessage = AuthError.invalidPhone.errorDescription
            return
        }

        isBusy = true
        defer { isBusy = false }
        do {
            debugCode = try await backend.requestCode(phone: phone)
        } catch {
            errorMessage = message(for: error)
        }
    }

    @discardableResult
    func signIn(phone: String, code: String) async -> Bool {
        guard !isBusy else { return false }
        errorMessage = nil
        guard MockAuthBackend.isValidPhone(phone) else {
            errorMessage = AuthError.invalidPhone.errorDescription
            return false
        }
        guard code.count >= 6 else {
            errorMessage = AuthError.invalidCode.errorDescription
            return false
        }

        isBusy = true
        defer { isBusy = false }
        do {
            let session = try await backend.verifyCode(phone: phone, code: code)
            return await finalize(session)
        } catch {
            errorMessage = message(for: error)
            return false
        }
    }

    // MARK: Username / password

    @discardableResult
    func signIn(username: String, password: String) async -> Bool {
        guard !isBusy else { return false }
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let session = try await backend.signIn(username: username, password: password)
            return await finalize(session)
        } catch {
            errorMessage = message(for: error)
            return false
        }
    }

    // MARK: Apple flow

    @discardableResult
    func signInWithApple(identityToken: String, displayName: String?) async -> Bool {
        guard !isBusy else { return false }
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            let session = try await backend.signInWithApple(
                identityToken: identityToken,
                displayName: displayName
            )
            return await finalize(session)
        } catch {
            errorMessage = message(for: error)
            return false
        }
    }

    // MARK: Guest / sign out

    func skipLogin() {
        hasSkippedLogin = true
        defaults.set(true, forKey: skippedKey)
    }

    func updateDisplayName(_ name: String) {
        guard var session else { return }
        session.displayName = name
        persist(session)
    }

    func signOut() {
        session = nil
        hasSkippedLogin = false
        debugCode = nil
        AuthTokenStore.clear()
        defaults.removeObject(forKey: sessionKey)
        defaults.set(false, forKey: skippedKey)
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: Private

    private func finalize(_ session: AuthSession) async -> Bool {
        let allowed = await CloudSyncService.shared.canUseAccount(
            userID: session.userID,
            provider: session.provider.rawValue
        )
        guard allowed else {
            AuthTokenStore.clear()
            errorMessage = CloudSyncService.shared.lastError
                ?? "该账号最多绑定 3 台设备，请先在已登录设备上移除旧设备"
            return false
        }
        persist(session)
        return true
    }

    private func persist(_ session: AuthSession) {
        self.session = session
        hasSkippedLogin = false
        defaults.set(false, forKey: skippedKey)
        if let data = try? JSONEncoder().encode(session) {
            defaults.set(data, forKey: sessionKey)
        }
    }

    private func message(for error: Error) -> String {
        (error as? LocalizedError)?.errorDescription ?? "操作失败，请稍后重试"
    }
}
