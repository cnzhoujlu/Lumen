import SwiftUI

// MARK: - Built-in avatars
//
// Only these presets are available. There is deliberately no photo picker for
// profile pictures.

enum AvatarCatalog {
    struct Item: Identifiable, Equatable {
        let id: String
        let title: String
        let symbol: String
        let colors: [String]
    }

    static let items: [Item] = [
        Item(id: "avatar-1", title: "晨光", symbol: "sun.max.fill", colors: ["F59E0B", "EF4444"]),
        Item(id: "avatar-2", title: "海风", symbol: "drop.fill", colors: ["06B6D4", "3B82F6"]),
        Item(id: "avatar-3", title: "森林", symbol: "leaf.fill", colors: ["10B981", "14B8A6"]),
        Item(id: "avatar-4", title: "夜色", symbol: "moon.stars.fill", colors: ["6366F1", "8B5CF6"]),
        Item(id: "avatar-5", title: "暖阳", symbol: "flame.fill", colors: ["F97316", "EC4899"]),
        Item(id: "avatar-6", title: "留白", symbol: "person.fill", colors: ["64748B", "334155"])
    ]

    static func item(_ id: String) -> Item {
        items.first { $0.id == id } ?? items[0]
    }
}

struct AvatarView: View {
    let key: String
    var size: CGFloat = 76

    private var item: AvatarCatalog.Item { AvatarCatalog.item(key) }

    var body: some View {
        ZStack {
            Circle()
                .fill(
                    LinearGradient(
                        colors: item.colors.map { Color(hex: $0) },
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
            Image(systemName: item.symbol)
                .font(.system(size: size * 0.38, weight: .semibold))
                .foregroundStyle(.white)
        }
        .frame(width: size, height: size)
        .overlay(
            Circle().strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
        )
        .accessibilityLabel("头像：\(item.title)")
    }
}

// MARK: - Username policy (client-side pre-check; server is authoritative)

enum UsernamePolicy {
    static func basicError(_ raw: String) -> String? {
        let name = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if name.count < 2 || name.count > 20 {
            return "用户名需要 2–20 个字符"
        }
        if name.contains(where: \.isWhitespace) {
            return "用户名不能包含空格"
        }
        let allowedASCII = CharacterSet(charactersIn: "abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789_")
        for scalar in name.unicodeScalars {
            let isChinese = (0x4E00...0x9FFF).contains(scalar.value)
            if !allowedASCII.contains(scalar) && !isChinese {
                return "用户名只能包含中文、字母、数字和下划线"
            }
        }
        return nil
    }

    /// Offline fallback only. CloudBase SQL remains the primary validator.
    static func localSensitiveError(_ raw: String) -> String? {
        SensitiveWords.containsBannedWord(raw) ? "这个用户名不可用，请换一个" : nil
    }
}
