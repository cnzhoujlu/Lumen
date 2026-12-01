import SwiftUI
import UIKit

// MARK: - Colour tokens
//
// The Android palette is re-expressed as semantic, dynamic colours so dark mode
// and Increase Contrast are handled by the system rather than by per-view
// conditionals. Accent hues are only ever used to carry meaning (a course, an
// urgency level), never as page backgrounds.

extension Color {
    init(hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    static func dynamic(light: UInt32, dark: UInt32) -> Color {
        Color(uiColor: UIColor { traits in
            let hex = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(
                red: CGFloat((hex >> 16) & 0xFF) / 255,
                green: CGFloat((hex >> 8) & 0xFF) / 255,
                blue: CGFloat(hex & 0xFF) / 255,
                alpha: 1
            )
        })
    }

    // Neutrals
    static let lumenBackground = Color.dynamic(light: 0xF6F7FA, dark: 0x0A0C11)
    static let lumenSurface = Color.dynamic(light: 0xFFFFFF, dark: 0x15181F)
    static let lumenSurfaceAlt = Color.dynamic(light: 0xF7F9FC, dark: 0x1B1F27)
    static let lumenInk = Color.dynamic(light: 0x1A1A1A, dark: 0xF2F3F5)
    static let lumenInkSecondary = Color.dynamic(light: 0x6E737C, dark: 0xA7AEBA)
    static let lumenInkTertiary = Color.dynamic(light: 0x9AA0AA, dark: 0x7E8794)
    static let lumenHairline = Color.dynamic(light: 0xE8EBF0, dark: 0x2A2F38)
    static let lumenDivider = Color.dynamic(light: 0xF0F2F6, dark: 0x22262E)

    // Accents
    static let lumenAccent = Color.dynamic(light: 0x2F6BFF, dark: 0x6E9BFF)
    static let lumenAccentDeep = Color.dynamic(light: 0x1D4ED8, dark: 0x9CBCFF)
    static let lumenAccentSoft = Color.dynamic(light: 0xEDF3FF, dark: 0x16233D)
    static let lumenMint = Color.dynamic(light: 0x14A88D, dark: 0x35D0B0)
    static let lumenMintSoft = Color.dynamic(light: 0xE8F8F4, dark: 0x102A26)
    static let lumenCoral = Color.dynamic(light: 0xD94848, dark: 0xFF8A85)
    static let lumenCoralSoft = Color.dynamic(light: 0xFFEEEE, dark: 0x331B1B)
    static let lumenAmber = Color.dynamic(light: 0xA96500, dark: 0xF5B54B)
    static let lumenAmberSoft = Color.dynamic(light: 0xFFF5E4, dark: 0x2E2311)
    static let lumenViolet = Color.dynamic(light: 0x6A57E0, dark: 0xA596FF)
    static let lumenVioletSoft = Color.dynamic(light: 0xF0EEFF, dark: 0x1F1B33)

    /// Course / category accent by key. Unknown keys fall back to blue, exactly
    /// like `courseAccent()` on Android.
    static func lumenAccent(_ key: String) -> Color {
        switch key {
        case "mint": return .lumenMint
        case "amber": return .lumenAmber
        case "violet": return .lumenViolet
        case "coral": return .lumenCoral
        case "teal": return .lumenMint
        case "indigo": return .lumenViolet
        default: return .lumenAccent
        }
    }

    static func lumenAccentSoft(_ key: String) -> Color {
        switch key {
        case "mint", "teal": return .lumenMintSoft
        case "amber": return .lumenAmberSoft
        case "violet", "indigo": return .lumenVioletSoft
        case "coral": return .lumenCoralSoft
        default: return .lumenAccentSoft
        }
    }

    static func lumenAccentDeep(_ key: String) -> Color {
        switch key {
        case "mint", "teal": return .lumenMint
        case "amber": return .lumenAmber
        case "violet", "indigo": return .lumenViolet
        case "coral": return .lumenCoral
        default: return .lumenAccentDeep
        }
    }
}

// MARK: - Rhythm
//
// Everything sits on an 8 pt grid with 4 pt for the tight pairs that would
// otherwise drift (icon + label, pill padding).

enum LumenSpacing {
    static let xxs: CGFloat = 2
    static let xs: CGFloat = 4
    static let sm: CGFloat = 8
    static let md: CGFloat = 12
    static let lg: CGFloat = 16
    static let xl: CGFloat = 20
    static let xxl: CGFloat = 24
    static let xxxl: CGFloat = 32
    static let huge: CGFloat = 48

    /// Screen margins: 16 pt on iPhone, 20 on regular-width layouts.
    static func margin(for width: CGFloat) -> CGFloat {
        width >= 600 ? 20 : 16
    }
}

enum LumenRadius {
    static let control: CGFloat = 12
    static let card: CGFloat = 20
    static let panel: CGFloat = 28
    static let sheet: CGFloat = 34
}

// MARK: - Background
//
// One continuous surface for the whole app. It is nearly white in light mode
// and nearly black in dark mode; the faint tint at the bottom keeps large empty
// areas from reading as a dead rectangle without turning into decoration.

struct LumenBackground: View {
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        LinearGradient(
            colors: scheme == .dark
                ? [Color(hex: 0x0A0C11), Color(hex: 0x0D1118)]
                : [Color(hex: 0xF7F8FB), Color(hex: 0xF3F5FA)],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay(alignment: .topTrailing) {
            RadialGradient(
                colors: [
                    Color.lumenAccent.opacity(scheme == .dark ? 0.16 : 0.10),
                    .clear
                ],
                center: .topTrailing,
                startRadius: 8,
                endRadius: 320
            )
            .frame(height: 340)
            .allowsHitTesting(false)
        }
        .ignoresSafeArea()
    }
}

// MARK: - View helpers

extension View {
    /// Standard card: solid surface, hairline, generous radius. Deliberately
    /// **not** glass — glass belongs to the functional layer only.
    func lumenCard(padding: CGFloat = LumenSpacing.lg, radius: CGFloat = LumenRadius.card) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(Color.lumenSurface)
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
    }

    func lumenScreenPadding(_ width: CGFloat) -> some View {
        padding(.horizontal, LumenSpacing.margin(for: width))
    }

    /// Minimum 44 × 44 hit area without changing the visual size.
    func lumenHitTarget() -> some View {
        contentShape(Rectangle()).frame(minWidth: 44, minHeight: 44)
    }

    /// On iPad, keep long reading/forms lines from stretching edge to edge.
    /// iPhones are unaffected because the max width is larger than the screen.
    func lumenAdaptivePage(maxWidth: CGFloat = 1180) -> some View {
        modifier(LumenAdaptivePage(maxWidth: maxWidth))
    }
}

private struct LumenAdaptivePage: ViewModifier {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    let maxWidth: CGFloat

    func body(content: Content) -> some View {
        content
            .frame(maxWidth: horizontalSizeClass == .regular ? maxWidth : .infinity)
            .frame(maxWidth: .infinity)
    }
}

/// Hairline divider inset to the text column, used between rows of one group.
struct LumenHairline: View {
    var leading: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(Color.lumenHairline)
            .frame(height: 0.5)
            .padding(.leading, leading)
            .accessibilityHidden(true)
    }
}
