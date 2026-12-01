import SwiftUI
import SwiftData

// MARK: - Privacy settings

struct PrivacySettingsView: View {
    @Environment(AuthStore.self) private var auth

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                section(
                    title: "会同步到云端的内容",
                    icon: "icloud.and.arrow.up",
                    body: "课程、课表、作业、考试、通知、日程，以及设置与偏好。云端按账号隔离，只有当前登录账号可以读取。"
                )

                section(
                    title: "只保留在设备上的内容",
                    icon: "iphone",
                    body: "错题本与资料库不会上传。导入的课件、音视频、笔记和阅读进度都留在本机。"
                )

                section(
                    title: "设备数量",
                    icon: "laptopcomputer.and.iphone",
                    body: "每个账号最多绑定 3 台设备。超过上限时新设备无法登录，可以在「我的」里移除不再使用的设备。"
                )

                section(
                    title: "账号与数据删除",
                    icon: "trash",
                    body: "退出登录不会删除本地数据；云端数据目前需要联系开发者处理。账号注销与一键删除功能正在开发中。"
                )

                if let session = auth.session {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("当前账号")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                        Text(session.userID)
                            .font(.system(.caption, design: .monospaced))
                            .foregroundStyle(Color.lumenInk)
                            .textSelection(.enabled)
                    }
                    .lumenCard()
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("隐私设置")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func section(title: String, icon: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Label(title, systemImage: icon)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Text(body)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .lumenCard()
    }
}

// MARK: - Reading settings

struct ReadingSettingsView: View {
    @Query private var preferences: [AppPreferences]
    @Environment(\.modelContext) private var context

    var body: some View {
        Form {
            if let prefs = preferences.first {
                Section {
                    Picker(
                        "打开方式",
                        selection: Binding(
                            get: { prefs.openResourcesExternally ? "external" : "inApp" },
                            set: {
                                prefs.openResourcesExternally = ($0 == "external")
                                prefs.updatedAt = .now
                                try? context.save()
                            }
                        )
                    ) {
                        Text("应用内打开").tag("inApp")
                        Text("系统默认应用打开").tag("external")
                    }
                    .pickerStyle(.inline)
                } header: {
                    Text("打开方式")
                } footer: {
                    Text("应用内使用系统预览；系统默认应用会弹出分享/打开菜单，可交给 WPS、Files 等。")
                }

                Section {
                    Text("应用内阅读支持 PDF、Office、图片、音频与视频；Markdown、代码和纯文本可以直接编辑并保存回文件。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            } else {
                ProgressView()
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("阅读设置")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            preferences.first?.updatedAt = .now
            try? context.save()
        }
    }
}
