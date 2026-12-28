import Foundation
import SwiftUI

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: LumenSpacing.sm) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.headline)
                    .foregroundStyle(Color.lumenInk)
                if let subtitle {
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
            }
            Spacer(minLength: LumenSpacing.sm)
            if let trailing {
                Text(trailing)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .monospacedDigit()
            }
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenAccent)
                    .buttonStyle(LumenPressStyle())
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

// MARK: - Pills

struct UrgencyPill: View {
    let level: Int

    private var tint: Color {
        switch min(max(level, 1), 3) {
        case 1: return .lumenInkSecondary
        case 2: return .lumenAmber
        default: return .lumenCoral
        }
    }

    private var background: Color {
        switch min(max(level, 1), 3) {
        case 1: return Color.lumenSurfaceAlt
        case 2: return .lumenAmberSoft
        default: return .lumenCoralSoft
        }
    }

    var body: some View {
        Text(label)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(tint)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(background))
            .accessibilityLabel("紧急程度 \(label)")
    }

    private var label: String {
        switch min(max(level, 1), 3) {
        case 1: return "普通"
        case 2: return "重要"
        default: return "紧急"
        }
    }
}

struct SourcePill: View {
    let source: EntrySource

    var body: some View {
        Text(source.label)
            .font(.caption2.weight(.medium))
            .foregroundStyle(source == .xuexitong ? Color.lumenViolet : Color.lumenInkSecondary)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(
                Capsule().fill(source == .xuexitong ? Color.lumenVioletSoft : Color.lumenSurfaceAlt)
            )
    }
}

struct AccentPill: View {
    let text: String
    var accentKey: String = "blue"

    var body: some View {
        Text(text)
            .font(.caption2.weight(.semibold))
            .foregroundStyle(Color.lumenAccentDeep(accentKey))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(Color.lumenAccentSoft(accentKey)))
    }
}

struct MetaLabel: View {
    let systemImage: String
    let text: String
    var tint: Color = .lumenInkSecondary

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: systemImage)
                .font(.caption2.weight(.semibold))
            Text(text)
                .font(.caption)
                .lineLimit(1)
        }
        .foregroundStyle(tint)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Countdown

/// Ticks once a second while visible. Uses `TimelineView` so the whole screen
/// does not re-evaluate, only this leaf.
struct CountdownText: View {
    let target: Date
    var showSecondsForLong: Bool? = nil
    var useChineseUnits: Bool? = nil
    var font: Font = .system(size: 28, weight: .semibold, design: .rounded)
    var tint: Color = .lumenInk

    @Environment(\.lumenShowSecondsForLongCountdowns) private var envShowSeconds
    @Environment(\.lumenUseChineseCountdownUnits) private var envChineseUnits

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let value = ScheduleEngine.countdown(
                to: target,
                now: context.date,
                showSecondsForLong: showSecondsForLong ?? envShowSeconds,
                useChineseUnits: useChineseUnits ?? envChineseUnits
            )
            VStack(alignment: .leading, spacing: 2) {
                Text(value.value)
                    .font(font)
                    .monospacedDigit()
                    .foregroundStyle(tint)
                    .contentTransition(.numericText())
                if !value.unitLabel.isEmpty {
                    Text(value.unitLabel)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
        }
        .accessibilityLabel("剩余时间")
    }
}

/// Compact "3 小时后" style label used inside rows.
struct RelativeDeadlineText: View {
    let target: Date
    var prefix: String = "剩余"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            let remaining = target.timeIntervalSince(context.date)
            Text(remaining <= 0 ? "已逾期" : "\(prefix) \(ReminderText.durationShort(Int(remaining / 60)))")
                .font(.caption.weight(.medium))
                .foregroundStyle(remaining <= 0 ? Color.lumenCoral : Color.lumenInkSecondary)
        }
    }
}

/// The countdown that trails every home row.
///
/// This is the Android layout's signature element: a small "剩余" caption over a
/// large monospaced number, pinned to the trailing edge so the eye can scan the
/// column vertically. Digits tick once a second without invalidating the row.
struct TrailingCountdown: View {
    let target: Date
    var tint: Color = .lumenAccent
    var caption: String = "剩余"
    var size: CGFloat = 20

    @Environment(\.lumenShowSecondsForLongCountdowns) private var showSecondsForLong
    @Environment(\.lumenUseChineseCountdownUnits) private var useChineseUnits

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let overdue = target <= context.date
            let countdown = ScheduleEngine.countdown(
                to: target,
                now: context.date,
                showSecondsForLong: showSecondsForLong,
                useChineseUnits: useChineseUnits
            )
            let elapsed = ScheduleEngine.countdown(
                to: context.date,
                now: target,
                showSecondsForLong: showSecondsForLong,
                useChineseUnits: useChineseUnits
            )

            VStack(alignment: .trailing, spacing: 3) {
                Text(overdue ? "已逾期" : caption)
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)

                Text(overdue ? elapsed.value : countdown.value)
                    .font(.system(size: size, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(overdue ? Color.lumenCoral : tint)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.65)
            }
            .frame(minWidth: 86, alignment: .trailing)
            .layoutPriority(1)
            .accessibilityElement(children: .combine)
            .accessibilityLabel(overdue ? "已逾期" : "剩余 \(countdown.value)")
        }
    }
}

// MARK: - Rows

struct DetailRow: View {
    let label: String
    let value: String
    var systemImage: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: LumenSpacing.md) {
            if let systemImage {
                Image(systemName: systemImage)
                    .font(.footnote)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .frame(width: 18)
            }
            Text(label)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
            Spacer(minLength: LumenSpacing.md)
            Text(value)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInk)
                .multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Empty state

struct LumenEmptyState: View {
    let title: String
    let message: String
    var systemImage: String = "sparkles"
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            HStack(spacing: LumenSpacing.md) {
                Image(systemName: systemImage)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.lumenAccent)
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.lumenAccentSoft)
                    )
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Color.lumenInk)
                    Text(message)
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if let actionTitle, let action {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color.lumenAccent)
                        .padding(.horizontal, LumenSpacing.md)
                        .frame(minHeight: 36)
                        .background(Capsule().fill(Color.lumenAccentSoft))
                }
                .buttonStyle(LumenPressStyle())
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Progress

struct LumenProgressBar: View {
    let value: Double
    var tint: Color = .lumenAccent
    var height: CGFloat = 6

    var body: some View {
        GeometryReader { geometry in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.lumenDivider)
                Capsule()
                    .fill(tint)
                    .frame(width: max(geometry.size.width * min(max(value, 0), 1), 0))
            }
        }
        .frame(height: height)
        .accessibilityValue("\(Int(value * 100))%")
    }
}

// MARK: - Filters

struct FilterChip: View {
    let title: String
    let isSelected: Bool
    var action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        Button {
            LumenHaptic.selection()
            action()
        } label: {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(isSelected ? Color.white : Color.lumenInk)
                .padding(.horizontal, LumenSpacing.md)
                .frame(minHeight: 36)
                .background(
                    Capsule().fill(isSelected ? Color.lumenAccent : Color.lumenSurfaceAlt)
                )
                .overlay(
                    Capsule().strokeBorder(
                        isSelected ? Color.clear : Color.lumenHairline,
                        lineWidth: 0.5
                    )
                )
        }
        .buttonStyle(LumenPressStyle())
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: isSelected)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: - Screen scaffolding

/// Standard scroll screen: background, content margins, and room for the
/// floating add button so the last card is never covered.
struct LumenScrollScreen<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                content
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.top, LumenSpacing.sm)
            .padding(.bottom, 120)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
    }
}
