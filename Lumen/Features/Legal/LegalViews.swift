import SwiftUI
import UIKit

// MARK: - Legal documents

enum LegalKind: String, Identifiable {
    case privacy
    case agreement

    var id: String { rawValue }

    var title: String {
        switch self {
        case .privacy: return LegalDocuments.privacyTitle
        case .agreement: return LegalDocuments.termsTitle
        }
    }

    var version: String {
        switch self {
        case .privacy: return LegalDocuments.privacyVersion
        case .agreement: return LegalDocuments.termsVersion
        }
    }

    var text: String {
        switch self {
        case .privacy: return LegalDocuments.privacyText
        case .agreement: return LegalDocuments.termsText
        }
    }
}

struct LegalDocumentView: View {
    let kind: LegalKind

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                Text(kind.title)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Text(kind.version)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)

                Text(kind.text)
                    .font(.footnote)
                    .foregroundStyle(Color.lumenInk)
                    .lineSpacing(5)
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle(kind.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - About

struct AboutLumenView: View {
    private var version: String {
        let short = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                VStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 44, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                    Text("Lumen")
                        .font(.title2.weight(.bold))
                        .foregroundStyle(Color.lumenInk)
                    Text("版本 \(version)")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text("为大学生设计的日程、学习与专注工具。")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .lumenCard()

                VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                    Text("我们坚持")
                        .font(.headline)
                    bullet("不调用定位、通讯录、麦克风权限。")
                    bullet("不接入广告、第三方统计或 AI 接口。")
                    bullet("OCR 由 Apple Vision 在设备端完成，图片不因识别上传。")
                    bullet("GPA、账本、图片附件默认只保存在本机，由你逐项决定是否同步。")
                }
                .lumenCard()

                VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                    Text("运营者")
                        .font(.headline)
                    Text("周楚诺 · 吉林省长春市")
                        .font(.subheadline)
                    Text("zhouchunuo0119@163.com")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenAccent)
                        .textSelection(.enabled)
                }
                .lumenCard()

                VStack(spacing: 0) {
                    NavigationLink(value: Route.privacyPolicy) {
                        aboutRow("隐私政策", systemImage: "hand.raised")
                    }
                    LumenHairline()
                    NavigationLink(value: Route.userAgreement) {
                        aboutRow("用户协议", systemImage: "doc.text")
                    }
                    LumenHairline()
                    NavigationLink(value: Route.sdkList) {
                        aboutRow("第三方 SDK 清单", systemImage: "shippingbox")
                    }
                }
                .lumenCard(padding: 0)

                Text("Lumen 使用 Apple 系统框架构建；没有第三方广告、统计或数据分析 SDK。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("关于 Lumen")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.sm) {
            Circle().fill(Color.lumenAccent).frame(width: 5, height: 5).padding(.top, 6)
            Text(text)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func aboutRow(_ title: String, systemImage: String) -> some View {
        HStack {
            Label(title, systemImage: systemImage)
                .foregroundStyle(Color.lumenInk)
            Spacer()
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(LumenSpacing.lg)
        .contentShape(Rectangle())
    }
}

struct SDKListView: View {
    private struct SDK: Identifiable {
        let id = UUID()
        let name: String
        let provider: String
        let data: String
        let purpose: String
    }

    private let sdks: [SDK] = [
        SDK(name: "CloudBase", provider: "腾讯云开发", data: "账号标识、默认同步数据、主动开启同步的 GPA/账本/图片附件、手机号（仅验证码）", purpose: "账号、云同步、云存储、短信验证码"),
        SDK(name: "Sign in with Apple", provider: "Apple", data: "Apple 登录标识符、你选择共享的姓名或中继邮箱", purpose: "注册与登录"),
        SDK(name: "APNs", provider: "Apple", data: "推送令牌、提醒时间；推送正文默认不含日程标题等具体内容", purpose: "投递提醒"),
        SDK(name: "TestFlight", provider: "Apple（仅 Beta）", data: "Beta 崩溃数据，由 Apple 依其机制收集", purpose: "测试版本崩溃分析")
    ]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                Text("Lumen 不接入广告、第三方统计、用户画像或 AI 接口。以下为提供基础服务所必需的系统/云服务。")
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)

                ForEach(sdks) { sdk in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(sdk.name).font(.headline)
                            Spacer()
                            Text(sdk.provider).font(.caption).foregroundStyle(Color.lumenInkSecondary)
                        }
                        Text("处理的信息：\(sdk.data)")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("目的：\(sdk.purpose)")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .lumenCard()
                }

                Text("以上服务均部署或由 Apple 在中国大陆可用的机制提供；个人信息存储于中国境内，不向境外提供。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 80)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("第三方 SDK 清单")
        .navigationBarTitleDisplayMode(.inline)
    }
}
