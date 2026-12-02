import SwiftUI

/// Informational only. The model credential is never configured here and is
/// never stored on the device.
struct AISettingsView: View {
    var body: some View {
        Form {
            Section {
                HStack(spacing: 12) {
                    Image(systemName: "lock.shield.fill")
                        .font(.title3)
                        .foregroundStyle(Color.lumenMint)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("AI 由管理员配置")
                            .font(.headline)
                        Text(AIService.statusText)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                Text("模型凭据只保存在受控的 CloudBase 云函数环境变量中，不进入客户端、代码仓库、前端页面或截图。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            } header: {
                Text("云端 AI")
            }

            Section {
                Label("识图与文字分析统一走后端代理", systemImage: "server.rack")
                Label("客户端不保存任何模型 API Key", systemImage: "key.slash")
                Label("仅授权账号可调用", systemImage: "person.badge.shield.checkmark")
            } footer: {
                Text("如需调整模型或额度，请由管理员在 CloudBase 控制台修改云函数环境变量，不要在 App 内填写密钥。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("AI 功能设置")
        .navigationBarTitleDisplayMode(.inline)
    }
}
