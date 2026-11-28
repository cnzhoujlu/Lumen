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
    @State private var bindPhone = ""
    @State private var bindCode = ""

    var body: some View {
        ZStack {
            LumenBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.xxl) {
                    topBar
                    brand

                    if auth.needsAppleBinding {
                        appleBinding
                    } else {
                        signInOptions
                    }

                    legalFooter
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
        .onChange(of: bindCode) { _, value in
            if value.count >= 6 { hideKeyboard() }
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

            Text(auth.needsAppleBinding ? "最后一步，绑定手机号" : "把大学生活收进一个屏幕")
                .font(.title2.weight(.bold))
                .foregroundStyle(Color.lumenInk)

            Text(
                auth.needsAppleBinding
                    ? "Apple 登录成功。绑定手机号后，新账号会自动完成注册。"
                    : "课表、作业、考试与错题，登录后跨设备同步。"
            )
            .font(.subheadline)
            .foregroundStyle(Color.lumenInkSecondary)
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: Phone sign-in

    private var signInOptions: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            Button {
                Task { await auth.continueWithApple() }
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
            .disabled(auth.isBusy)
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
                    .disabled(auth.isBusy || phone.count != 11)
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
                .disabled(!canSubmitPhone || auth.isBusy)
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

    // MARK: Apple → bind phone

    private var appleBinding: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            Button {
                auth.cancelAppleBinding()
            } label: {
                Label("返回", systemImage: "chevron.left")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("login.back")

            VStack(spacing: LumenSpacing.md) {
                LoginField(
                    text: $bindPhone,
                    placeholder: "手机号",
                    keyboard: .numberPad,
                    identifier: "login.bind.phone"
                )

                HStack(spacing: LumenSpacing.sm) {
                    LoginField(
                        text: $bindCode,
                        placeholder: "6 位验证码",
                        keyboard: .numberPad,
                        identifier: "login.bind.code"
                    )

                    Button {
                        Task { await auth.requestCode(phone: bindPhone) }
                    } label: {
                        Text("获取验证码")
                            .font(.footnote.weight(.semibold))
                            .foregroundStyle(Color.lumenAccent)
                            .frame(width: 96, height: 48)
                            .background(Capsule().fill(Color.lumenAccentSoft))
                    }
                    .buttonStyle(.plain)
                    .disabled(auth.isBusy || bindPhone.count != 11)
                    .accessibilityIdentifier("login.bind.send")
                }

                if let message = auth.errorMessage {
                    Text(message)
                        .font(.caption)
                        .foregroundStyle(Color.lumenCoral)
                }

                if let debugCode = auth.debugCode {
                    Text("演示验证码：\(debugCode)")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }

                Button {
                    Task {
                        _ = await auth.completeAppleBinding(phone: bindPhone, code: bindCode)
                    }
                } label: {
                    Group {
                        if auth.isBusy {
                            ProgressView().tint(.white)
                        } else {
                            Text("完成绑定")
                                .font(.headline)
                        }
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(Capsule().fill(canSubmitBinding ? Color.lumenAccent : Color.lumenInkTertiary))
                }
                .buttonStyle(.plain)
                .disabled(!canSubmitBinding || auth.isBusy)
                .accessibilityIdentifier("login.bind.submit")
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
        }
    }

    private var canSubmitBinding: Bool {
        MockAuthBackend.isValidPhone(bindPhone) && bindCode.count >= 4
    }

    private var legalFooter: some View {
        Text("继续即表示同意《用户协议》与《隐私政策》。演示环境仅保存本地模拟账号。")
            .font(.caption2)
            .foregroundStyle(Color.lumenInkTertiary)
            .fixedSize(horizontal: false, vertical: true)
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
