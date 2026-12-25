import SwiftUI

extension Color {
    init(watchHex hex: UInt32) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: 1
        )
    }

    static func watchDynamic(light: UInt32, dark: UInt32, scheme: ColorScheme) -> Color {
        Color(watchHex: scheme == .dark ? dark : light)
    }
}

enum WatchPalette {
    static func background(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0xF6F7FA, dark: 0x0A0C11, scheme: scheme)
    }

    static func surface(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0xFFFFFF, dark: 0x15181F, scheme: scheme)
    }

    static func ink(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x1A1A1A, dark: 0xF2F3F5, scheme: scheme)
    }

    static func inkSecondary(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x6E737C, dark: 0xA7AEBA, scheme: scheme)
    }

    static func inkTertiary(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x9AA0AA, dark: 0x7E8794, scheme: scheme)
    }

    static func hairline(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0xE8EBF0, dark: 0x2A2F38, scheme: scheme)
    }

    static func accent(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x2F6BFF, dark: 0x6E9BFF, scheme: scheme)
    }

    static func mint(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x14A88D, dark: 0x35D0B0, scheme: scheme)
    }

    static func coral(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0xD94848, dark: 0xFF8A85, scheme: scheme)
    }

    static func amber(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0xA96500, dark: 0xF5B54B, scheme: scheme)
    }

    static func violet(_ scheme: ColorScheme) -> Color {
        .watchDynamic(light: 0x6A57E0, dark: 0xA596FF, scheme: scheme)
    }

    static func accent(_ key: String, scheme: ColorScheme) -> Color {
        switch key {
        case "mint", "teal": return mint(scheme)
        case "amber": return amber(scheme)
        case "violet", "indigo": return violet(scheme)
        case "coral": return coral(scheme)
        default: return accent(scheme)
        }
    }
}

struct WatchCard<Content: View>: View {
    @Environment(\.colorScheme) private var scheme
    let content: Content

    init(@ViewBuilder content: () -> Content) {
        self.content = content()
    }

    var body: some View {
        content
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(WatchPalette.surface(scheme))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .strokeBorder(WatchPalette.hairline(scheme), lineWidth: 0.5)
            )
    }
}
