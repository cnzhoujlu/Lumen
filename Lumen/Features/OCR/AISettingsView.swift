import SwiftUI

struct AISettingsView: View {
    @Environment(AuthStore.self) private var auth
    @StateObject private var ai = AIService.shared

    @State private var baseURL = ""
    @State private var model = ""
    @State private var apiKey = ""
    @State private var saved = false
    @State private var developerUnlocked = false
    @State private var showDeveloperValidation = false

    private var isDeveloper: Bool {
        auth.session?.userID == AIService.developerUserID
    }

    var body: some View {
        Form {
            Section {
                TextField("Base URL", text: $baseURL, prompt: Text("https://api.deepseek.com/v1"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                TextField("模型", text: $model, prompt: Text("例如 deepseek-chat / glm-4-flash"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                SecureField("API Key", text: $apiKey)
                Button("保存") {
                    ai.save(baseURL: baseURL, model: model, key: apiKey)
                    saved = true
                }
                .disabled(baseURL.isEmpty || model.isEmpty || apiKey.isEmpty)
            } header: {
                Text("自有模型")
            } footer: {
                Text("必须使用你自己的模型与 API Key；Lumen 不提供统一 Key。Key 只保存在本机 Keychain，不会同步到 CloudBase。")
            }

            Section {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("云端 AI 识别")
                            .font(.headline)
                        Text(AIService.cloudStatus)
                            .font(.caption)
                            .foregroundStyle(Color.lumenAmber)
                    }
                    Spacer()
                    Image(systemName: "cloud.slash")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                Text("当前版本普通用户不能调用 CloudBase 云端 AI 接口。识图 AI 按钮只在你配置自有模型后可用。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkSecondary)
            } header: {
                Text("云端能力")
            }

            if isDeveloper {
                Section {
                    Button("开发者功能校验") {
                        showDeveloperValidation = true
                    }
                    if developerUnlocked {
                        Toggle("启用云端 AI 识别（仅本次运行）", isOn: $ai.cloudAIEnabled)
                    }
                } header: {
                    Text("开发者功能")
                } footer: {
                    Text("仅用户 ID \(AIService.developerUserID) 可见；开关不会持久化，应用关闭后自动回到关闭状态。")
                }
            }

            if saved {
                Section {
                    Label("已保存到本机", systemImage: "checkmark.circle.fill")
                        .foregroundStyle(Color.lumenMint)
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("AI 功能设置")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            baseURL = ai.baseURL
            model = ai.model
            apiKey = ai.apiKey
            ai.cloudAIEnabled = false
        }
        .alert("开发者功能校验", isPresented: $showDeveloperValidation) {
            Button("通过") {
                developerUnlocked = true
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("当前账号 \(auth.session?.userID ?? "未登录") 具备开发者预览资格。")
        }
    }
}
