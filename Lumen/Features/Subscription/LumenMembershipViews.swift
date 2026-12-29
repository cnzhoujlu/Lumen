import SwiftUI
import Foundation
import Combine

enum LumenUnlimitedCatalog {
    static let features: [(title: String, symbol: String)] = [
        ("最高 6 台设备同时在线", "laptopcomputer.and.iphone"),
        ("多端云同步和云备份", "arrow.triangle.2.circlepath.icloud"),
        ("从截图和照片识别信息", "text.viewfinder"),
        ("无限期的云端历史数据保存", "externaldrive.badge.icloud"),
        ("旅程规划与行程管理", "airplane.departure"),
        ("解锁高级版工具箱工具", "wand.and.stars"),
        ("接收后续所有更新版本的高级版工具", "sparkles.rectangle.stack")
    ]
}

struct LumenUnlimitedView: View {
    let feature: LumenPremiumFeature

    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var selectedPlan: LumenBillingPeriod = .yearly
    @State private var showPurchase = false
    @State private var justPurchased = false

    var body: some View {
        NavigationStack {
            Group {
                if entitlements.isUnlimited {
                    LumenMembershipOverview(
                        justPurchased: justPurchased,
                        onRenew: {
                            selectedPlan = entitlements.currentPeriod ?? .yearly
                            showPurchase = true
                        },
                        onClose: { dismiss() }
                    )
                    .navigationTitle("Lumen Unlimited")
                    .navigationBarTitleDisplayMode(.inline)
                } else {
                    LumenPurchasePage(
                        feature: feature,
                        selectedPlan: $selectedPlan,
                        showsClose: true,
                        onClose: { dismiss() },
                        onPurchased: handlePurchased
                    )
                    .navigationTitle("Lumen Unlimited")
                    .navigationBarTitleDisplayMode(.inline)
                }
            }
            .navigationDestination(isPresented: $showPurchase) {
                LumenPurchasePage(
                    feature: feature,
                    selectedPlan: $selectedPlan,
                    showsClose: false,
                    onClose: { dismiss() },
                    onPurchased: handlePurchased
                )
                .navigationTitle("续费 Lumen Unlimited")
                .navigationBarTitleDisplayMode(.inline)
            }
        }
        .onAppear {
            selectedPlan = entitlements.currentPeriod ?? .yearly
            entitlements.refreshEntitlement()
        }
    }

    private func handlePurchased() {
        justPurchased = true
        if showPurchase { showPurchase = false }
    }
}

// MARK: - Membership overview

private struct LumenMembershipOverview: View {
    let justPurchased: Bool
    let onRenew: () -> Void
    let onClose: () -> Void

    @EnvironmentObject private var entitlements: EntitlementStore

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                if justPurchased {
                    HStack(spacing: 8) {
                        Image(systemName: "checkmark.seal.fill")
                            .foregroundStyle(Color.lumenMint)
                        Text("Lumen Unlimited 已生效")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.lumenMint.opacity(0.14))
                    )
                }

                hero
                statusCard
                unlockedCard
                noteCard
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 100)
        }
        .background(LumenBackground())
        .safeAreaInset(edge: .bottom) {
            Button(action: onRenew) {
                Label("续费 Lumen Unlimited", systemImage: "arrow.clockwise.crown")
                    .font(.headline)
                    .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.vertical, LumenSpacing.sm)
            .background(.thinMaterial)
        }
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("关闭", action: onClose)
            }
        }
        .onReceive(Timer.publish(every: 60, on: .main, in: .common).autoconnect()) { _ in
            entitlements.refreshEntitlement()
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Image(systemName: "crown.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.lumenAmber)
                Spacer()
                Text("会员有效中")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.22)))
                    .foregroundStyle(.white)
            }

            Text("Lumen Unlimited")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text("剩余 \(entitlements.remainingTimeText)")
                .font(.title3.weight(.bold))
                .foregroundStyle(.white)
            Text("已解锁全部高级能力，会员有效期至 \(entitlements.expiryDateText)")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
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

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("会员信息").font(.headline)
            LabeledContent("订阅方案") {
                Text(entitlements.currentPeriod?.title ?? "—")
                    .font(.subheadline.weight(.semibold))
            }
            LabeledContent("到期时间") {
                Text(entitlements.expiryDateText)
                    .font(.subheadline.weight(.medium))
                    .monospacedDigit()
            }
            LabeledContent("会员状态") {
                Text(entitlements.isUnlimited ? "有效" : "已到期")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(entitlements.isUnlimited ? Color.lumenMint : Color.lumenCoral)
            }
            Toggle(
                "自动续费",
                isOn: Binding(
                    get: { entitlements.autoRenewEnabled },
                    set: { entitlements.setAutoRenew($0) }
                )
            )
            Text("当前为本地预览：开启后会在到期时自动延长会员时间；接入真实支付后会改为由 App Store 自动续订。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .lumenCard()
    }

    private var unlockedCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Text("已解锁功能").font(.headline)
                Spacer()
                Text("\(LumenUnlimitedCatalog.features.count) 项")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenMint)
            }
            ForEach(Array(LumenUnlimitedCatalog.features.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 12) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.lumenAccentSoft))
                    Text(item.title)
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

    private var noteCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Label("续费说明", systemImage: "info.circle")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Color.lumenInk)
            Text("续费会从当前到期时间之后继续延长，不会浪费剩余时长。你可以在下方查看月订阅和年订阅，再选择适合自己的方案。")
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .lumenCard()
    }
}

// MARK: - Purchase page

private struct LumenPurchasePage: View {
    let feature: LumenPremiumFeature
    @Binding var selectedPlan: LumenBillingPeriod
    let showsClose: Bool
    let onClose: () -> Void
    let onPurchased: () -> Void

    @EnvironmentObject private var entitlements: EntitlementStore
    @State private var purchasing = false
    @State private var errorMessage = ""
    @State private var showError = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                hero
                if entitlements.isUnlimited {
                    renewalCard
                } else {
                    featureCard
                    freeCard
                }
                pricingCard
                purchaseButton
                Text("当前为本地预览，尚未接入真实支付。购买或续费只会更新本机会员状态，不会产生扣款。")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
                    .frame(maxWidth: .infinity)
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 30)
        }
        .background(LumenBackground())
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                if showsClose {
                    Button("关闭", action: onClose)
                }
            }
        }
        .alert("无法完成操作", isPresented: $showError) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorMessage)
        }
    }

    private var hero: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack {
                Image(systemName: "crown.fill")
                    .font(.system(size: 22, weight: .bold))
                    .foregroundStyle(Color.lumenAmber)
                Spacer()
                Text(entitlements.isUnlimited ? "会员有效中" : "Lumen Unlimited")
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Capsule().fill(.white.opacity(0.22)))
                    .foregroundStyle(.white)
            }

            Text(entitlements.isUnlimited ? "续费 Lumen Unlimited" : "Lumen Unlimited")
                .font(.system(size: 34, weight: .heavy, design: .rounded))
                .foregroundStyle(.white)
            Text(entitlements.isUnlimited
                 ? "在现有有效期之后继续延长会员时间。"
                 : "让每一台设备、每一份资料都连在一起")
                .font(.subheadline.weight(.medium))
                .foregroundStyle(.white.opacity(0.88))
            if !entitlements.isUnlimited {
                Text(feature.message)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
                    .padding(.top, 2)
            }
            if entitlements.hasExpiredSubscription {
                Text("你的会员已于 \(entitlements.expiryDateText) 到期，续费后将重新生效。")
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.82))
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

    private var renewalCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("续费会比新订阅更划算").font(.headline)
            bullet("当前有效期至 \(entitlements.expiryDateText)")
            bullet("续费后从现有到期时间继续延长")
            bullet("随时可以关闭自动续费")
        }
        .lumenCard()
    }

    private var featureCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("高级版包含").font(.headline)
            ForEach(Array(LumenUnlimitedCatalog.features.enumerated()), id: \.offset) { _, item in
                HStack(spacing: 12) {
                    Image(systemName: item.symbol)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .frame(width: 34, height: 34)
                        .background(Circle().fill(Color.lumenAccentSoft))
                    Text(item.title)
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
            ForEach(LumenBillingPeriod.allCases) { plan in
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
                Task { await purchase() }
            } label: {
                HStack(spacing: 8) {
                    if purchasing {
                        ProgressView()
                            .tint(.white)
                    }
                    Text(purchaseButtonTitle)
                        .font(.headline)
                }
                .frame(maxWidth: .infinity, minHeight: 50)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.lumenAccent)
            .disabled(purchasing)

            Button {
                Task { await restore() }
            } label: {
                Text("恢复购买")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(Color.lumenInkSecondary)
            .disabled(purchasing)

            Text("演示模式：不会产生真实扣款。")
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
        }
    }

    private var purchaseButtonTitle: String {
        if purchasing { return "处理中…" }
        if entitlements.isUnlimited {
            return "续费 \(selectedPlan.title) · \(selectedPlan.price)"
        }
        return "选择\(selectedPlan.title) · \(selectedPlan.price)"
    }

    @MainActor
    private func purchase() async {
        guard !purchasing else { return }
        purchasing = true
        defer { purchasing = false }
        do {
            try await entitlements.purchase(period: selectedPlan)
            onPurchased()
        } catch {
            errorMessage = error.localizedDescription
            showError = true
        }
    }

    @MainActor
    private func restore() async {
        guard !purchasing else { return }
        purchasing = true
        defer { purchasing = false }
        if await entitlements.restorePurchases() {
            onPurchased()
        } else {
            errorMessage = "没有找到可恢复的有效订阅。"
            showError = true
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
