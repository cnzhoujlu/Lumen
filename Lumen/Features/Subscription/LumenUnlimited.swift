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
    case trips
    case multiDevice
    case cloudHistory
    case accountUpgrade

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cloudSync: return "多端云同步"
        case .cloudOCR: return "截图与照片识别"
        case .premiumTools: return "高级工具箱"
        case .trips: return "旅程规划"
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
        case .trips: return "旅程规划是 Lumen Unlimited 功能。已有旅程数据仍会保存在本机。"
        case .multiDevice: return "免费版同时支持 1 台设备，Lumen Unlimited 最多支持 6 台设备同时在线。"
        case .cloudHistory: return "无限期云端历史数据是 Lumen Unlimited 功能。"
        case .accountUpgrade: return "解锁 Lumen Unlimited，获得完整的多端与云端能力。"
        }
    }
}

enum LumenBillingPeriod: String, CaseIterable, Identifiable, Codable {
    case monthly
    case yearly

    var id: String { rawValue }

    var title: String {
        switch self {
        case .monthly: return "月订阅"
        case .yearly: return "年订阅"
        }
    }

    var price: String {
        switch self {
        case .monthly: return "¥12"
        case .yearly: return "¥98"
        }
    }

    var period: String {
        switch self {
        case .monthly: return "/ 月"
        case .yearly: return "/ 年"
        }
    }

    var note: String {
        switch self {
        case .monthly: return "随时取消"
        case .yearly: return "约 ¥8.2 / 月，省 ¥46"
        }
    }

    var productID: String {
        "com.cnzhou.lumen.unlimited.\(rawValue)"
    }

    func expiration(from base: Date, calendar: Calendar = .current) -> Date {
        switch self {
        case .monthly:
            return calendar.date(byAdding: .month, value: 1, to: base) ?? base.addingTimeInterval(30 * 86_400)
        case .yearly:
            return calendar.date(byAdding: .year, value: 1, to: base) ?? base.addingTimeInterval(365 * 86_400)
        }
    }
}

/// A local record of the subscription. The shape mirrors what a StoreKit or
/// server receipt would produce so a real payment provider can be swapped in
/// later without changing any screen.
struct LumenSubscription: Codable, Equatable {
    var period: LumenBillingPeriod
    var startedAt: Date
    var expiresAt: Date
    var autoRenewEnabled: Bool
    var isLocalPreview: Bool
    var transactionID: String
    var lastRenewedAt: Date?
    var productID: String

    func isActive(at date: Date) -> Bool {
        expiresAt > date
    }
}

struct LumenPurchaseReceipt: Equatable {
    var subscription: LumenSubscription
    var productID: String
    var transactionID: String
    var purchasedAt: Date
}

protocol LumenPaymentProviding {
    func purchase(period: LumenBillingPeriod, existing: LumenSubscription?) throws -> LumenPurchaseReceipt
    func restore() throws -> LumenPurchaseReceipt?
}

/// The app does not have a real payment backend yet. This provider still runs
/// the same extension, expiry and transaction flow a real provider will use:
/// renewing an active membership extends the current expiry instead of
/// restarting it from today.
struct LocalPreviewPaymentProvider: LumenPaymentProviding {
    func purchase(period: LumenBillingPeriod, existing: LumenSubscription?) throws -> LumenPurchaseReceipt {
        let now = Date()
        let renewalBase = max(existing?.expiresAt ?? now, now)
        let expiresAt = period.expiration(from: renewalBase)
        let transactionID = "local-\(period.rawValue)-\(UUID().uuidString)"
        let subscription = LumenSubscription(
            period: period,
            startedAt: existing?.isActive(at: now) == true ? existing!.startedAt : now,
            expiresAt: expiresAt,
            autoRenewEnabled: true,
            isLocalPreview: true,
            transactionID: transactionID,
            lastRenewedAt: now,
            productID: period.productID
        )
        return LumenPurchaseReceipt(
            subscription: subscription,
            productID: period.productID,
            transactionID: transactionID,
            purchasedAt: now
        )
    }

    func restore() throws -> LumenPurchaseReceipt? {
        // Local preview subscriptions are already loaded from UserDefaults by
        // EntitlementStore; there is no remote receipt to restore yet.
        nil
    }
}

/// Local entitlement state. Payment is intentionally abstracted behind
/// `LumenPaymentProviding`; the local preview provider records a transaction
/// and expiry so membership, renewal and expiry UI can be exercised now.
final class EntitlementStore: ObservableObject {
    static let shared = EntitlementStore()

    @Published private(set) var plan: LumenEntitlementPlan = .free
    @Published private(set) var subscription: LumenSubscription?
    @Published private(set) var isSimulatingFree = false
    @Published private(set) var lastCheckedAt = Date()

    private let defaults: UserDefaults
    private let paymentProvider: any LumenPaymentProviding
    private let planKey = "lumen.entitlement.plan"
    private let migratedKey = "lumen.entitlement.migrated"
    private let simulateKey = "lumen.dev.simulateFree"
    private let subscriptionKey = "lumen.entitlement.subscription"

    init(
        defaults: UserDefaults = .standard,
        paymentProvider: any LumenPaymentProviding = LocalPreviewPaymentProvider()
    ) {
        self.defaults = defaults
        self.paymentProvider = paymentProvider
        migrateIfNeeded()
        isSimulatingFree = defaults.bool(forKey: simulateKey)
        loadSubscription()
        if plan == .unlimited, subscription == nil {
            subscription = Self.legacyPreviewSubscription()
            persistSubscription()
        }
        autoRenewIfNeeded(now: Date())
    }

    var isUnlimited: Bool {
        guard plan == .unlimited, !isSimulatingFree else { return false }
        guard let subscription else { return false }
        return subscription.isActive(at: Date())
    }

    var effectivePlan: LumenEntitlementPlan {
        isUnlimited ? .unlimited : .free
    }

    var hasExpiredSubscription: Bool {
        guard let subscription else { return false }
        return !subscription.isActive(at: Date())
    }

    var badgeTitle: String {
        effectivePlan.title
    }

    var badgeDetail: String {
        if isSimulatingFree { return "开发者预览：正在模拟免费版" }
        if isUnlimited { return "剩余 \(remainingTimeText)" }
        if hasExpiredSubscription { return "会员已到期，点击续费" }
        return "基础功能永久可用"
    }

    /// Human-readable remaining time. Keeps full days for a calm membership
    /// readout, then drops to hours and minutes as the expiry gets closer.
    var remainingTimeText: String {
        guard let subscription else { return "未订阅" }
        let total = Int(subscription.expiresAt.timeIntervalSince(Date()))
        guard total > 0 else { return "0 分钟" }
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 {
            return hours > 0 ? "\(days) 天 \(hours) 小时" : "\(days) 天"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours) 小时 \(minutes) 分" : "\(hours) 小时"
        }
        return "\(max(minutes, 1)) 分钟"
    }

    var expiryDateText: String {
        guard let subscription else { return "—" }
        return subscription.expiresAt.formatted(
            .dateTime.year().month().day().hour().minute()
        )
    }

    var autoRenewEnabled: Bool {
        subscription?.autoRenewEnabled ?? false
    }

    var currentPeriod: LumenBillingPeriod? {
        subscription?.period
    }

    func canUse(_ feature: LumenPremiumFeature) -> Bool {
        switch feature {
        case .cloudSync, .cloudOCR, .premiumTools, .trips, .multiDevice, .cloudHistory, .accountUpgrade:
            return isUnlimited
        }
    }

    func setSimulatingFree(_ enabled: Bool) {
        isSimulatingFree = enabled
        defaults.set(enabled, forKey: simulateKey)
        objectWillChange.send()
    }

    /// Updates membership state on launch, foreground or while the membership
    /// page is visible. Keeping this separate from `isUnlimited` means an
    /// expired subscription can be shown as expired instead of disappearing.
    func refreshEntitlement(now: Date = Date()) {
        lastCheckedAt = now
        autoRenewIfNeeded(now: now)
        guard let subscription else { return }
        if subscription.isActive(at: now), plan == .free {
            plan = .unlimited
            persistPlan()
        }
        objectWillChange.send()
    }

    @MainActor
    func purchase(period: LumenBillingPeriod) async throws {
        // Keep the async boundary here so a future StoreKit provider can await
        // a transaction without changing call sites.
        try await Task.sleep(nanoseconds: 350_000_000)
        let receipt = try paymentProvider.purchase(period: period, existing: subscription)
        plan = .unlimited
        subscription = receipt.subscription
        persistPlan()
        persistSubscription()
        objectWillChange.send()
    }

    @MainActor
    func renewSubscription() async throws {
        let period = subscription?.period ?? .yearly
        try await purchase(period: period)
    }

    func setAutoRenew(_ enabled: Bool) {
        guard var subscription else { return }
        subscription.autoRenewEnabled = enabled
        self.subscription = subscription
        persistSubscription()
    }

    @MainActor
    func restorePurchases() async -> Bool {
        do {
            if let receipt = try paymentProvider.restore() {
                plan = .unlimited
                subscription = receipt.subscription
                persistPlan()
                persistSubscription()
                objectWillChange.send()
                return true
            }
        } catch {
            // A real provider will report a restore failure here; the local
            // preview provider currently returns nil.
        }
        if let subscription, subscription.isActive(at: Date()) {
            plan = .unlimited
            persistPlan()
            objectWillChange.send()
            return true
        }
        return false
    }

    private static func legacyPreviewSubscription() -> LumenSubscription {
        let now = Date()
        return LumenSubscription(
            period: .yearly,
            startedAt: now,
            expiresAt: LumenBillingPeriod.yearly.expiration(from: now),
            autoRenewEnabled: true,
            isLocalPreview: true,
            transactionID: "legacy-preview-\(UUID().uuidString)",
            lastRenewedAt: now,
            productID: LumenBillingPeriod.yearly.productID
        )
    }

    private func loadSubscription() {
        guard let data = defaults.data(forKey: subscriptionKey),
              let stored = try? JSONDecoder().decode(LumenSubscription.self, from: data) else {
            return
        }
        subscription = stored
        if stored.isActive(at: Date()) {
            plan = .unlimited
            persistPlan()
        }
    }

    private func persistPlan() {
        defaults.set(plan.rawValue, forKey: planKey)
    }

    private func persistSubscription() {
        guard let subscription, let data = try? JSONEncoder().encode(subscription) else { return }
        defaults.set(data, forKey: subscriptionKey)
    }

    /// A real StoreKit/server provider charges and extends before expiry. The
    /// local preview mirrors that behavior so auto-renew can be exercised
    /// without a payment backend: when enabled, an expired record is extended
    /// period by period until it is active again.
    private func autoRenewIfNeeded(now: Date) {
        guard var current = subscription,
              current.autoRenewEnabled,
              !current.isActive(at: now) else { return }

        var expiresAt = current.expiresAt
        var periods = 0
        while expiresAt <= now, periods < 120 {
            let next = current.period.expiration(from: expiresAt)
            guard next > expiresAt else { break }
            expiresAt = next
            periods += 1
        }
        guard periods > 0 else { return }

        current.expiresAt = expiresAt
        current.lastRenewedAt = now
        current.transactionID = "local-auto-\(current.period.rawValue)-\(UUID().uuidString)"
        subscription = current
        plan = .unlimited
        persistPlan()
        persistSubscription()
    }

    private func migrateIfNeeded() {
        if let raw = defaults.string(forKey: planKey), let stored = LumenEntitlementPlan(rawValue: raw) {
            plan = stored
        } else {
            // TestFlight and debug builds are pre-release builds. Every account
            // created there receives the Unlimited entitlement, including the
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

enum TripAccess {
    static var isAllowed: Bool {
        EntitlementStore.shared.canUse(.trips)
    }

    /// Returns `true` when the current account may use the trip planner.
    /// Free users see the existing membership paywall instead.
    @discardableResult
    static func require() -> Bool {
        if isAllowed { return true }
        PaywallCenter.shared.present(.trips)
        return false
    }
}

/// Replaces a trip `NavigationLink` with the membership paywall for free users,
/// matching the locked-tile pattern used by premium tools.
struct TripGatedLink<Label: View>: View {
    let destination: Route
    @ViewBuilder var label: () -> Label
    @EnvironmentObject private var entitlements: EntitlementStore

    var body: some View {
        if entitlements.canUse(.trips) {
            NavigationLink(value: destination, label: label)
        } else {
            Button {
                LumenHaptic.light()
                PaywallCenter.shared.present(.trips)
            } label: {
                label()
            }
        }
    }
}

/// Safety net for trip screens reached by route, sheet, or restored navigation.
struct TripPremiumGate<Content: View>: View {
    @EnvironmentObject private var entitlements: EntitlementStore
    @ViewBuilder var content: () -> Content

    var body: some View {
        if entitlements.canUse(.trips) {
            content()
        } else {
            LumenEmptyState(
                title: "旅程是会员功能",
                message: "升级 Lumen Unlimited 后即可规划旅程。已有旅程数据仍会保存在本机。",
                systemImage: "airplane.departure",
                actionTitle: "查看会员",
                action: { PaywallCenter.shared.present(.trips) }
            )
            .lumenCard()
            .padding(LumenSpacing.lg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .background(LumenBackground())
            .onAppear {
                PaywallCenter.shared.present(.trips)
            }
        }
    }
}
