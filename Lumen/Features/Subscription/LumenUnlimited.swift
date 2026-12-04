import SwiftUI
import Foundation

// MARK: - Plans & features

enum LumenEntitlementPlan: String {
    case free
    case unlimited

    var title: String {
        switch self {
        case .free: return "免费版"
        case .unlimited: return "Lumen Unlimited"
        }
    }
}

enum LumenPremiumFeature: String, Identifiable {
    case cloudSync
    case cloudOCR
    case premiumTools
    case multiDevice
    case cloudHistory
    case accountUpgrade

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cloudSync: return "多端云同步"
        case .cloudOCR: return "截图与照片识别"
        case .premiumTools: return "高级工具箱"
        case .multiDevice: return "多设备在线"
        case .cloudHistory: return "云端历史数据"
        case .accountUpgrade: return "Lumen Unlimited"
        }
    }

    var message: String {
        switch self {
        case .cloudSync: return "云同步与云备份是 Lumen Unlimited 功能。免费版仍会把数据自动保存在本机。"
        case .cloudOCR: return "从截图、照片识别信息属于 Lumen Unlimited 功能。"
        case .premiumTools: return "这个工具属于 Lumen Unlimited 高级工具箱。"
        case .multiDevice: return "免费版同时支持 1 台设备，Lumen Unlimited 最多支持 6 台设备同时在线。"
        case .cloudHistory: return "无限期云端历史数据是 Lumen Unlimited 功能。"
        case .accountUpgrade: return "解锁 Lumen Unlimited，获得完整的多端与云端能力。"
        }
    }
}

/// Local entitlement state. This is intentionally client-side for now; the
/// payment provider will replace `bootstrap` later without changing callers.
final class EntitlementStore: ObservableObject {
    static let shared = EntitlementStore()

    @Published private(set) var plan: LumenEntitlementPlan = .free
    @Published private(set) var isSimulatingFree = false

    private let defaults: UserDefaults
    private let planKey = "lumen.entitlement.plan"
    private let migratedKey = "lumen.entitlement.migrated"
    private let simulateKey = "lumen.dev.simulateFree"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        migrateIfNeeded()
        isSimulatingFree = defaults.bool(forKey: simulateKey)
    }

    var isUnlimited: Bool {
        plan == .unlimited && !isSimulatingFree
    }

    var effectivePlan: LumenEntitlementPlan {
        isUnlimited ? .unlimited : .free
    }

    var badgeTitle: String {
        effectivePlan.title
    }

    var badgeDetail: String {
        if isSimulatingFree { return "开发者预览：正在模拟免费版" }
        return plan == .unlimited ? "已解锁全部高级能力" : "基础功能永久可用"
    }

    func canUse(_ feature: LumenPremiumFeature) -> Bool {
        switch feature {
        case .cloudSync, .cloudOCR, .premiumTools, .multiDevice, .cloudHistory, .accountUpgrade:
            return isUnlimited
        }
    }

    func setSimulatingFree(_ enabled: Bool) {
        isSimulatingFree = enabled
        defaults.set(enabled, forKey: simulateKey)
        objectWillChange.send()
    }

    private func migrateIfNeeded() {
        if let raw = defaults.string(forKey: planKey), let stored = LumenEntitlementPlan(rawValue: raw) {
            plan = stored
        } else {
            // TestFlight and debug builds are pre-release builds. Every account
            // created there receives the lifetime entitlement, including the
            // existing install base that upgrades into this build.
            let legacy = defaults.dictionaryRepresentation().keys.contains {
                $0.hasPrefix("lumen.") && $0 != planKey && $0 != migratedKey
            }
            plan = (Self.isPrereleaseBuild || legacy) ? .unlimited : .free
            defaults.set(plan.rawValue, forKey: planKey)
        }
        defaults.set(true, forKey: migratedKey)
    }

    private static var isPrereleaseBuild: Bool {
        #if DEBUG
        return true
        #else
        // TestFlight installs receive a sandbox receipt. App Store builds do not.
        return Bundle.main.appStoreReceiptURL?.lastPathComponent == "sandboxReceipt"
        #endif
    }
}

/// Single presentation point for the paywall. Any locked entry point can call
/// `PaywallCenter.shared.present(.cloudSync)` without owning sheet state.
final class PaywallCenter: ObservableObject {
    static let shared = PaywallCenter()

    @Published var isPresented = false
    @Published private(set) var feature: LumenPremiumFeature = .accountUpgrade

    func present(_ feature: LumenPremiumFeature = .accountUpgrade) {
        self.feature = feature
        isPresented = true
    }
}

// MARK: - Paywall

struct LumenUnlimitedView: View {
    let feature: LumenPremiumFeature

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var selectedPlan: PurchasePlan = .yearly

    private enum PurchasePlan: String, CaseIterable {
        case monthly
        case yearly
        case lifetime

        var title: String {
            switch self {
            case .monthly: return "月订阅"
            case .yearly: return "年订阅"
            case .lifetime: return "买断"
            }
        }

        var price: String {
            switch self {
            case .monthly: return "¥12"
            case .yearly: return "¥98"
            case .lifetime: return "¥198"
            }
        }

        var period: String {
            switch self {
            case .monthly: return "/ 月"
            case .yearly: return "/ 年"
            case .lifetime: return "一次买断"
            }
        }

        var note: String {
            switch self {
            case .monthly: return "随时取消"
            case .yearly: return "约 ¥8.2 / 月，省 ¥46"
            case .lifetime: return "永久使用，不再续费"
            }
        }
    }

    private let features: [(String, String)] = [
        ("最高 6 台设备同时在线", "laptopcomputer.and.iphone"),
        ("多端云同步和云备份", "arrow.triangle.2.circlepath.icloud"),
        ("从截图和照片识别信息", "text.viewfinder"),
        ("无限期的云端历史数据保存", "externaldrive.badge.icloud"),
        ("解锁高级版工具箱工具", "wand.and.stars"),
        ("接收后续所有更新版本的高级版工具", "sparkles.rectangle.stack")
    ]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                    hero
                    featureCard
                    freeCard
                    pricingCard
                    purchaseButton
                    Text("页面展示用，暂未接入支付。点击购买不会产生扣款。")
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .frame(maxWidth: .infinity)
                }
                .padding(LumenSpacing.lg)
                .padding(.bottom, 30)
            }
            .background(LumenBackground())
            .navigationTitle("Lumen Unlimited")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Image(systemName: "crown.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.lumenAmber)
                Spacer()
                Text(entitlements.badgeTitle)
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.22)))
            }

            Text("Lumen Unlimited")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("让每一台设备、每一份资料都连在一起")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.88))
            if !entitlements.isUnlimited {
                Text(feature.message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.top, 2)
            }
        }
        .padding(LumenSpacing.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            LinearGradient(
                colors: [Color.lumenViolet, Color.lumenAccent, Color.lumenMint],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            ),
            in: RoundedRectangle(cornerRadius: 28, style: .continuous)
        )
    }

    private var featureCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("高级版包含").font(.headline)
            ForEach(features.indices, id: \.self) { index in
                HStack(spacing: 12) {
                    Image(systemName: features[index].1)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.lumenAccentSoft))
                    Text(features[index].0)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Color.lumenInk)
                    Spacer(minLength: 0)
                    Image(systemName: "checkmark")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenMint)
                }
            }
        }
        .lumenCard()
    }

    private var freeCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Text("没有高级版，也可以安心用")
                    .font(.headline)
                Spacer()
                Text("免费版")
                    .font(.caption2.weight(.bold))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(Color.lumenAccentSoft))
                    .foregroundStyle(Color.lumenAccent)
            }
            Text("大部分基础功能都能使用，数据不会因为没订阅而丢失。")
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
            bullet("最多 1 台设备在线")
            bullet("不包含云同步功能")
            bullet("云端自动保存 7 天，防止误卸载")
            bullet("本地数据不卸载就永远在")
            bullet("卸载后仍有 7 天保存期限")
            bullet("随时可以导出数据；换设备时导出本地数据，再在另一台设备导入")
        }
        .lumenCard()
    }

    private var pricingCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("选择你的方式").font(.headline)
            ForEach(PurchasePlan.allCases, id: \.self) { plan in
                Button {
                    selectedPlan = plan
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: selectedPlan == plan ? "largecircle.fill.circle" : "circle")
                            .foregroundStyle(selectedPlan == plan ? Color.lumenAccent : Color.lumenInkTertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            HStack(spacing: 6) {
                                Text(plan.title).font(.subheadline.weight(.semibold))
                                if plan == .yearly {
                                    Text("推荐")
                                        .font(.caption2.weight(.bold))
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(Capsule().fill(Color.lumenAmber.opacity(0.18)))
                                        .foregroundStyle(Color.lumenAmber)
                                }
                            }
                            Text(plan.note).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(plan.price).font(.title3.weight(.bold)).foregroundStyle(Color.lumenInk)
                            Text(plan.period).font(.caption2).foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                    .padding(12)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(selectedPlan == plan ? Color.lumenAccentSoft.opacity(0.7) : Color.lumenSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(selectedPlan == plan ? Color.lumenAccent.opacity(0.45) : Color.lumenHairline, lineWidth: 1)
                    )
                }
                .buttonStyle(.plain)
            }
        }
        .lumenCard()
    }

    private var purchaseButton: some View {
        VStack(spacing: LumenSpacing.sm) {
            Button {
                // Payment integration intentionally omitted for this page.
            } label: {
                Text("选择\(selectedPlan.title) · \(selectedPlan.price)")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)

            Button {
                // Restore purchase intentionally omitted.
            } label: {
                Text("恢复购买")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenInkSecondary)
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "checkmark.circle.fill")
                .font(.caption)
                .foregroundStyle(Color.lumenMint)
                .padding(.top, 2)
            Text(text)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
