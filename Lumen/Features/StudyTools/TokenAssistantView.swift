import SwiftUI
import UserNotifications

// MARK: - Token assistant

struct TokenAssistantView: View {
    @AppStorage("lumen.tokens.agreed") private var agreed = false
    @StateObject private var store = TokenStore.shared
    @State private var editingProvider: TokenProvider?
    @State private var showAgreement = false

    var body: some View {
        Group {
            if agreed {
                dashboard
            } else {
                TokenAgreementView {
                    agreed = true
                }
            }
        }
        .navigationTitle("Token 助手")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editingProvider) { provider in
            TokenKeyEditor(provider: provider)
                .presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $showAgreement) {
            NavigationStack {
                TokenAgreementView { agreed = true }
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) {
                            Button("关闭") { showAgreement = false }
                        }
                    }
            }
        }
    }

    private var dashboard: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                alertPolicyCard
                ForEach(TokenProviders.all) { provider in
                    providerCard(provider)
                }
                Text("以上接口路径来自各服务商公开文档；字段可能随版本调整。Token 助手只做本机 GET 请求，不保存或上传返回内容。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .refreshable { await store.refreshAll() }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("本地聚合用量")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text(aggregateText)
                        .font(.system(size: 34, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenInk)
                }
                Spacer()
                Button {
                    Task { await store.refreshAll() }
                } label: {
                    Label("刷新", systemImage: "arrow.clockwise")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                .disabled(store.refreshing)
            }

            HStack(spacing: 6) {
                Image(systemName: "lock.shield")
                Text("仅本机 · Keychain · 不上传云端")
            }
            .font(.caption2)
            .foregroundStyle(Color.lumenMint)

            Button("查看使用协议") { showAgreement = true }
                .font(.caption2)
                .foregroundStyle(Color.lumenAccent)
        }
        .lumenCard()
    }

    private var aggregateText: String {
        let values = TokenProviders.all.compactMap { provider -> (Double, String)? in
            guard let result = store.results[provider.id], let balance = result.balance else { return nil }
            return (balance, result.currency)
        }
        guard !values.isEmpty else { return "—" }
        let currencies = Set(values.map { $0.1 }.filter { !$0.isEmpty })
        guard currencies.count == 1, let unit = currencies.first else { return "多币种" }
        if unit == "%" {
            let average = values.map { $0.0 }.reduce(0, +) / Double(values.count)
            return "\(String(format: "%.0f", average))%"
        }
        let displayUnit = unit == "CNY" ? "¥" : unit
        return "\(String(format: "%.2f", values.map { $0.0 }.reduce(0, +))) \(displayUnit)"
    }

    private func providerCard(_ provider: TokenProvider) -> some View {
        let keyExists = store.hasKey(provider)
        let result = store.results[provider.id]
        return VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(provider.name)
                        .font(.headline)
                    Text(provider.note)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                Spacer()
                Button(keyExists ? "更换 Key" : "填入 Key") {
                    editingProvider = provider
                }
                .font(.caption.weight(.semibold))
            }

            if !provider.supportsDirectCheck {
                Text("该服务需要火山引擎签名，当前版本不直接请求；可先记录 Key，等待后续支持。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            } else if let result {
                HStack(alignment: .firstTextBaseline) {
                    if let balance = result.balance {
                        Text(String(format: "%.2f", balance))
                            .font(.title3.weight(.bold).monospacedDigit())
                            .foregroundStyle(Color.lumenInk)
                        Text(result.currency)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    } else {
                        Text("未能解析")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenCoral)
                    }
                    Spacer()
                    Text(result.updatedAt.formatted(date: .omitted, time: .shortened))
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                if let error = result.error {
                    Text(error)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenCoral)
                        .lineLimit(3)
                } else {
                    Text(result.summary)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(4)
                }
            } else if keyExists {
                Text("尚未查询")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            } else {
                Text("未填入 API Key")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .lumenCard()
    }

    private var alertPolicyCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("低余额提醒")
                .font(.headline)
            Toggle("余额低于阈值时发本地通知", isOn: Binding(
                get: { store.alertPolicy.enabled },
                set: {
                    store.alertPolicy.enabled = $0
                    store.savePolicy()
                    if $0 {
                        Task { _ = await store.requestNotificationPermission() }
                    }
                }
            ))
            HStack {
                Text("阈值")
                Spacer()
                TextField("5", value: Binding(
                    get: { store.alertPolicy.threshold },
                    set: {
                        store.alertPolicy.threshold = $0
                        store.savePolicy()
                    }
                ), format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
            }
            Toggle("同一服务每天只提醒一次", isOn: Binding(
                get: { store.alertPolicy.notifyOncePerDay },
                set: {
                    store.alertPolicy.notifyOncePerDay = $0
                    store.savePolicy()
                }
            ))
            Toggle("查询失败时也提醒", isOn: Binding(
                get: { store.alertPolicy.notifyOnError },
                set: {
                    store.alertPolicy.notifyOnError = $0
                    store.savePolicy()
                }
            ))
        }
        .font(.subheadline)
        .lumenCard()
    }
}

// MARK: - Key editor

private struct TokenKeyEditor: View {
    let provider: TokenProvider

    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast
    @State private var key = ""
    @State private var reveal = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    if reveal {
                        TextField("API Key", text: $key)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    } else {
                        SecureField("API Key", text: $key)
                    }
                    Toggle("显示 Key", isOn: $reveal)
                } header: {
                    Text(provider.name)
                } footer: {
                    if provider.auth == .volcengine {
                        Text("火山方舟需要 IAM 访问密钥，请按 AccessKeyID:SecretAccessKey 填入。它不是方舟推理 API Key；Key 只保存在本机 Keychain，请求由本机签名。")
                    } else if provider.auth == .xaiCLI {
                        Text("xAI 的 xai- API Key 不能查询余额。请使用 Grok CLI 的 OAuth Token（~/.grok/auth.json 中的 key）。Key 只保存在本机 Keychain。")
                    } else {
                        Text("Key 只保存在本机 Keychain，不会同步到 CloudBase，也不会上传到 Lumen 服务器。查询会直接从本设备请求 \(provider.host)。")
                    }
                }

                Section {
                    Button("保存并查询") {
                        let value = key.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !value.isEmpty else { return }
                        TokenStore.shared.saveKey(value, for: provider)
                        Task {
                            await TokenStore.shared.refresh(provider)
                            dismiss()
                        }
                    }
                    .disabled(key.trimmingCharacters(in: .whitespaces).isEmpty)

                    Button("删除本地 Key", role: .destructive) {
                        TokenStore.shared.removeKey(provider)
                        toast.show("已删除本地 Key")
                        dismiss()
                    }
                }
            }
            .navigationTitle("API Key")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
            }
            .onAppear {
                key = TokenStore.shared.key(for: provider) ?? ""
            }
        }
    }
}

// MARK: - Agreement

struct TokenAgreementView: View {
    var onAccept: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("Token 助手使用协议")
                    .font(.title2.weight(.bold))
                Text("生效日期：2026年12月1日")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)

                clause("1. 本地工具", "Token 助手只在本机运行。你填入的 API Key、Grok OAuth Token 或火山 AK:SK 保存在 iOS Keychain（仅本设备、不随 iCloud 同步），不会上传到 Lumen 服务器，也不会写入 CloudBase。")
                clause("2. 直接请求", "点击查询时，Lumen 从本设备直接向对应服务商的公开 API 发起 HTTPS 请求。请求只携带该服务商所需的 Authorization 或签名头（火山使用本地 AK/SK 签名），不经过 Lumen 代理。")
                clause("3. 不存储返回内容", "余额与用量只在内存中展示，可随时刷新或关闭；Lumen 不建立云端余额历史，不进行广告、画像或第三方统计。")
                clause("4. 你的责任", "你应确保有权使用所填写的 API Key，并遵守各服务商的条款、配额与计费规则。请勿在共享设备上保存他人的 Key。")
                clause("5. 无担保", "余额字段来自服务商返回，可能延迟、变更或解析失败；Token 助手不构成账单、财务或投资建议，实际扣费以服务商账单为准。")
                clause("6. 通知", "低余额提醒使用 iOS 本地通知，由你主动开启并设置阈值；Lumen 不发送远程推送。")
                clause("7. 删除", "你可以随时在对应服务商卡片中删除本地 Key；删除后 Lumen 不再发起该服务的查询。")
                clause("8. 变更", "接口路径或本协议更新时，会在应用内提示；继续使用即表示接受更新后的本地工具条款。")

                Button {
                    onAccept()
                    dismiss()
                } label: {
                    Text("我已阅读并同意，开始使用")
                        .font(.headline)
                        .frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .padding(.top, LumenSpacing.sm)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 60)
        }
        .background(LumenBackground())
        .navigationTitle("使用协议")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clause(_ title: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
