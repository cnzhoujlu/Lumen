import SwiftUI
import UIKit

// MARK: - Login
//
// Two entry points reuse this screen: the launch gate (onboarding) and the
// profile sheet inside the app. Both flows are mocked end-to-end; the only
// network-shaped calls go through AuthBackend, so swapping in CloudBase does not
// touch this file.

struct LoginView: View {
    enum Context: Equatable {
        case onboarding
        case inApp
    }

    let context: Context

    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var phone = ""
    @State private var code = ""
    @State private var showCredentialLogin = false
    @State private var agreedToTerms = false
    @State private var legalKind: LegalKind?

    var body: some View {
        ZStack {
            LumenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.xxl) {
                    topBar
                    brand

                    signInOptions

                    legalFooter

                    Button {
                        showCredentialLogin = true
                    } label: {
                        Text("开发者 / 审核登录")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                            .frame(maxWidth: .infinity, minHeight: 36)
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("login.reviewer")
                }
                .padding(.horizontal, LumenSpacing.xxl)
                .padding(.top, LumenSpacing.md)
                .padding(.bottom, 48)
            }
            .scrollDismissesKeyboard(.interactively)
            .scrollIndicators(.hidden)
        }
        .onChange(of: auth.isSignedIn) { _, signedIn in
            if signedIn, context == .inApp {
                dismiss()
            }
        }
        .onChange(of: code) { _, value in
            if value.count >= 6 { hideKeyboard() }
        }
        .sheet(isPresented: $showCredentialLogin) {
            ReviewerLoginView()
                .presentationDetents([.medium, .large])
        }
        .sheet(item: $legalKind) { kind in
            NavigationStack {
                LegalDocumentView(kind: kind)
            }
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(
            #selector(UIResponder.resignFirstResponder),
            to: nil,
            from: nil,
            for: nil
        )
    }

    // MARK: Chrome

    private var topBar: some View {
        HStack {
            Spacer()
            if context == .inApp {
                Button("关闭") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .accessibilityIdentifier("login.close")
            }
        }
    }

    private var brand: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(alignment: .firstTextBaseline, spacing: 5) {
                Text("Lumen")
                    .font(.system(size: 40, weight: .bold))
                    .foregroundStyle(Color.lumenInk)
                Circle()
                    .fill(Color.lumenAccent)
                    .frame(width: 8, height: 8)
                    .offset(y: -3)
            }

            Text("把大学生活收进一个屏幕")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.lumenInk)

            Text("课表、作业、考试与错题，登录后跨设备同步。")
            .font(.subheadline)
            .foregroundStyle(Color.lumenInkSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Phone sign-in

    private var signInOptions: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            Button {
                Task { await performAppleSignIn() }
            } label: {
                HStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "apple.logo")
                        .font(.system(size: 18, weight: .medium))
                    Text("通过 Apple 继续")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, minHeight: 52)
                .background(Capsule().fill(Color.black))
            }
            .buttonStyle(.plain)
            .disabled(auth.isBusy || !agreedToTerms)
            .accessibilityIdentifier("login.apple")

            HStack(spacing: LumenSpacing.md) {
                Rectangle()
                    .fill(Color.lumenHairline)
                    .frame(height: 0.5)
                Text("或使用手机号")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize()
                Rectangle()
                    .fill(Color.lumenHairline)
                    .frame(height: 0.5)
            }

            VStack(spacing: LumenSpacing.md) {
                LoginField(
                    text: $phone,
                    placeholder: "手机号",
                    keyboard: .numberPad,
                    identifier: "login.phone"
                )

                HStack(spacing: LumenSpacing.sm) {
                    LoginField(
                        text: $code,
                        placeholder: "6 位验证码",
                        keyboard: .numberPad,
                        identifier: "login.code"
                    )

                    Button {
                        Task { await auth.requestCode(phone: phone) }
                    } label: {
                        Text(auth.debugCode == nil ? "获取验证码" : "重新发送")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.lumenAccent)
                            .frame(width: 96, height: 48)
                            .background(Capsule().fill(Color.lumenAccentSoft))
                    }
                    .buttonStyle(.plain)
                    .disabled(auth.isBusy || phone.count != 11 || !agreedToTerms)
                    .accessibilityIdentifier("login.send")
                }

                if let message = auth.errorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                        .accessibilityIdentifier("login.error")
                }

                if let debugCode = auth.debugCode {
                    Text("演示验证码：\(debugCode)（未接入短信服务）")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                Button {
                    Task {
                        _ = await auth.signIn(phone: phone, code: code)
                    }
                } label: {
                    Group {
                        if auth.isBusy {
                            ProgressView().tint(.white)
                        } else {
                            Text("登录 / 注册")
                                .font(.headline)
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(canSubmitPhone ? Color.lumenAccent : Color.lumenInkTertiary))
                }
                .buttonStyle(.plain)
                .disabled(!canSubmitPhone || auth.isBusy || !agreedToTerms)
                .accessibilityIdentifier("login.submit")
            }
            .padding(LumenSpacing.lg)
            .background(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .fill(Color.lumenSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )

            Text("未注册的手机号验证通过后会自动创建账号。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkTertiary)

            if context == .onboarding {
                Button("先随便看看") { auth.skipLogin() }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .accessibilityIdentifier("login.skip")
            }
        }
    }

    private var canSubmitPhone: Bool {
        MockAuthBackend.isValidPhone(phone) && code.count >= 4
    }

    /// Real Apple authorization in production; UI tests use the mock backend
    /// directly because the system sheet cannot be scripted.
    private func performAppleSignIn() async {
        if ProcessInfo.processInfo.arguments.contains("-UITestResetAuth") {
            _ = await auth.signInWithApple(identityToken: "ui-test-token", displayName: "Apple 用户")
            return
        }

        do {
            let credential = try await AppleSignInService.shared.requestCredential()
            _ = await auth.signInWithApple(
                identityToken: credential.identityToken,
                displayName: credential.displayName
            )
        } catch {
            auth.errorMessage = (error as? LocalizedError)?.errorDescription ?? "Apple 登录失败"
        }
    }

    private var legalFooter: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Button {
                agreedToTerms.toggle()
            } label: {
                HStack(alignment: .top, spacing: 8) {
                    Image(systemName: agreedToTerms ? "checkmark.square.fill" : "square")
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(agreedToTerms ? Color.lumenAccent : Color.lumenInkSecondary)
                    Text("我已阅读并同意以下条款，并确认已年满 14 周岁、在中国大陆地区使用 Lumen。")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("login.consent")

            HStack(spacing: LumenSpacing.md) {
                Button("《用户协议》") { legalKind = .agreement }
                Button("《隐私政策》") { legalKind = .privacy }
            }
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.lumenAccent)

            Text("Lumen 不调用定位、通讯录、麦克风权限；正式版本不接入广告、第三方统计或 AI 接口。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - Reviewer credential login

/// Hidden behind the small footer link on the sign-in screen. Only the review
/// account uses it; the product itself is phone-code or Apple only.
private struct ReviewerLoginView: View {
    @Environment(AuthStore.self) private var auth
    @Environment(\.dismiss) private var dismiss

    @State private var username = ""
    @State private var password = ""
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("账号", text: $username)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("review.username")

                    SecureField("密码", text: $password)
                        .accessibilityIdentifier("review.password")
                } header: {
                    Text("开发者 / 审核登录")
                } footer: {
                    Text("仅用于开发调试与 App 审核；普通用户请使用手机号验证码登录。")
                }

                if let errorMessage {
                    Section {
                        Text(errorMessage)
                            .font(.caption)
                            .foregroundStyle(Color.lumenCoral)
                    }
                }

                Section {
                    Button {
                        submit()
                    } label: {
                        HStack(spacing: LumenSpacing.sm) {
                            if auth.isBusy {
                                ProgressView()
                            }
                            Text("登录")
                                .font(.headline)
                        }
                        .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .disabled(!canSubmit || auth.isBusy)
                    .accessibilityIdentifier("review.submit")
                }
            }
            .navigationTitle("开发者 / 审核登录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onChange(of: auth.isSignedIn) { _, signedIn in
                if signedIn { dismiss() }
            }
        }
    }

    private var canSubmit: Bool {
        !username.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && password.count >= 6
    }

    private func submit() {
        errorMessage = nil
        Task {
            let ok = await auth.signIn(username: username, password: password)
            if ok {
                dismiss()
            } else {
                errorMessage = auth.errorMessage
            }
        }
    }
}

// MARK: - Field

private struct LoginField: View {
    @Binding var text: String
    let placeholder: String
    let keyboard: UIKeyboardType
    let identifier: String

    var body: some View {
        TextField(placeholder, text: $text)
            .keyboardType(keyboard)
            .font(.body)
            .padding(.horizontal, LumenSpacing.md)
            .frame(height: 48)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.lumenSurfaceAlt)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
            .accessibilityIdentifier(identifier)
    }
}
