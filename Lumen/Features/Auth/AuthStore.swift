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
    private(set) var pendingApple: AppleIdentity?
    private(set) var isBusy = false
    private(set) var debugCode: String?
    private(set) var hasSkippedLogin: Bool
    var errorMessage: String?

    private let backend: AuthBackend
    private let defaults: UserDefaults
    private let sessionKey = "lumen.auth.session"
    private let skippedKey = "lumen.auth.skipped"

    init(backend: AuthBackend = AuthBackendFactory.make(), defaults: UserDefaults = .standard) {
        self.backend = backend
        self.defaults = defaults

        // UI tests must always start signed out, even on a reused simulator.
        if ProcessInfo.processInfo.arguments.contains("-UITestResetAuth") {
            defaults.removeObject(forKey: sessionKey)
            defaults.set(false, forKey: skippedKey)
            MockAuthBackend.resetDemoState(defaults: defaults)
        }

        self.hasSkippedLogin = defaults.bool(forKey: skippedKey)

        if let data = defaults.data(forKey: sessionKey) {
            self.session = try? JSONDecoder().decode(AuthSession.self, from: data)
        }
    }

    var isSignedIn: Bool { session != nil }

    /// Apple sign-in only produces an identity; an account exists once a phone
    /// number is bound.
    var needsAppleBinding: Bool { pendingApple != nil }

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
        guard code.count >= 4 else {
            errorMessage = AuthError.invalidCode.errorDescription
            return false
        }

        isBusy = true
        defer { isBusy = false }
        do {
            let session = try await backend.verifyCode(phone: phone, code: code)
            persist(session)
            return true
        } catch {
            errorMessage = message(for: error)
            return false
        }
    }

    // MARK: Apple flow

    func continueWithApple() async {
        guard !isBusy else { return }
        errorMessage = nil
        isBusy = true
        defer { isBusy = false }
        do {
            pendingApple = try await backend.signInWithApple()
        } catch {
            errorMessage = message(for: error)
        }
    }

    @discardableResult
    func completeAppleBinding(phone: String, code: String) async -> Bool {
        guard let pendingApple, !isBusy else { return false }
        errorMessage = nil
        guard MockAuthBackend.isValidPhone(phone) else {
            errorMessage = AuthError.invalidPhone.errorDescription
            return false
        }

        isBusy = true
        defer { isBusy = false }
        do {
            let session = try await backend.bindPhone(
                appleUserID: pendingApple.userID,
                phone: phone,
                code: code
            )
            self.pendingApple = nil
            persist(session)
            return true
        } catch {
            errorMessage = message(for: error)
            return false
        }
    }

    func cancelAppleBinding() {
        pendingApple = nil
        errorMessage = nil
    }

    // MARK: Guest / sign out

    func skipLogin() {
        hasSkippedLogin = true
        defaults.set(true, forKey: skippedKey)
    }

    func signOut() {
        session = nil
        pendingApple = nil
        hasSkippedLogin = false
        debugCode = nil
        defaults.removeObject(forKey: sessionKey)
        defaults.set(false, forKey: skippedKey)
    }

    func clearError() {
        errorMessage = nil
    }

    // MARK: Private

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
