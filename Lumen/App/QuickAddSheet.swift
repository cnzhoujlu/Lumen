import Foundation
import SwiftUI

/// Partial-height sheet for the one global creation gesture. It is glass
/// because it is a floating panel over content; the rows inside use fills, not
/// a second glass layer.
struct QuickAddSheet: View {
    var onSelect: (Route) -> Void
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var entitlements: EntitlementStore

    private struct Option: Identifiable {
        let key: String
        let title: String
        let subtitle: String
        let symbol: String
        let accent: String
        let route: Route

        var id: String { key }
    }

    private var options: [Option] {
        [
            Option(key: "assignment", title: "作业", subtitle: "记录截止时间与提醒", symbol: "checkmark.seal.fill", accent: "blue", route: .assignmentForm),
            Option(key: "exam", title: "考试", subtitle: "考场、开卷与计分方式", symbol: "graduationcap.fill", accent: "violet", route: .examForm),
            Option(key: "schedule", title: "日程", subtitle: "讲座、缴费、聚会与用餐", symbol: "calendar.badge.plus", accent: "mint", route: .scheduleForm),
            Option(key: "notice", title: "通知", subtitle: "带截止时间的提醒", symbol: "bell.badge.fill", accent: "amber", route: .noticeForm),
            Option(key: "trip", title: "旅程", subtitle: "封面、行程、地图与清单", symbol: "airplane.departure", accent: "violet", route: .tripForm),
            Option(key: "ledger", title: "记账", subtitle: "生活费、支出与收入", symbol: "yensign.circle.fill", accent: "amber", route: .ledger),
            Option(key: "ocr", title: "识图导入", subtitle: "从截图识别作业、考试与通知", symbol: "text.viewfinder", accent: "coral", route: .ocrImport)
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.lg) {
            HStack(alignment: .center) {
                Text("添加")
                    .font(.title2.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .accessibilityAddTraits(.isHeader)
                Spacer()
                Button("完成") { dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 36)
                    .background(Capsule().fill(Color.lumenAccentSoft))
                    .buttonStyle(LumenPressStyle())
            }
            .padding(.top, LumenSpacing.sm)

            VStack(spacing: 0) {
                ForEach(Array(options.enumerated()), id: \.element.id) { index, option in
                    Button {
                        LumenHaptic.selection()
                        select(option)
                    } label: {
                        HStack(spacing: LumenSpacing.md) {
                            Image(systemName: option.symbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.lumenAccentDeep(option.accent))
                                .frame(width: 40, height: 40)
                                .background(
                                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                                        .fill(Color.lumenAccentSoft(option.accent))
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(option.title)
                                    .font(.body.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                Text(option.subtitle)
                                    .font(.caption)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                            Spacer(minLength: LumenSpacing.sm)
                            Image(systemName: "chevron.right")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(LumenPressStyle())
                    .accessibilityIdentifier("quickadd.\(option.key)")
                    if index < options.count - 1 {
                        LumenHairline(leading: 52)
                    }
                }
            }
            .lumenCard(padding: LumenSpacing.md)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, LumenSpacing.lg)
        .frame(maxWidth: .infinity, alignment: .leading)
        .presentationDetents([.height(620), .large])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(LumenRadius.sheet)
        .presentationBackground(.thinMaterial)
    }

    private func select(_ option: Option) {
        guard !entitlements.isUnlimited else {
            onSelect(option.route)
            return
        }
        let feature: LumenPremiumFeature?
        switch option.key {
        case "ocr": feature = .cloudOCR
        case "ledger": feature = .premiumTools
        case "trip": feature = .trips
        default: feature = nil
        }
        if let feature {
            dismiss()
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                PaywallCenter.shared.present(feature)
            }
        } else {
            onSelect(option.route)
        }
    }
}
