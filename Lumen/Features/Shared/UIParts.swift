import SwiftUI
import UIKit

// MARK: - Appearance

enum AppAppearance: String, CaseIterable, Identifiable {
    case system
    case light
    case dark

    var id: String { rawValue }

    var label: String {
        switch self {
        case .system: return "跟随系统"
        case .light: return "浅色"
        case .dark: return "深色"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

// MARK: - Hex colours

extension Color {
    init(hex: String) {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "#", with: "")
        if value.count == 3 {
            value = value.map { "\($0)\($0)" }.joined()
        }
        guard value.count == 6, let number = UInt64(value, radix: 16) else {
            self = .blue
            return
        }
        self.init(
            .sRGB,
            red: Double((number >> 16) & 0xFF) / 255,
            green: Double((number >> 8) & 0xFF) / 255,
            blue: Double(number & 0xFF) / 255,
            opacity: 1
        )
    }
}

enum LumenPalette {
    /// Curated timeline block colours. Users pick one per course/schedule.
    static let blocks: [String] = [
        "3B82F6", "6366F1", "8B5CF6", "EC4899",
        "EF4444", "F59E0B", "10B981", "14B8A6",
        "06B6D4", "64748B"
    ]
}

// MARK: - Tag pills (screenshot style)

enum TagStyle {
    static func symbol(for tag: String) -> String {
        let map: [(String, String)] = [
            ("会议", "person.3.fill"),
            ("作业", "checkmark.seal.fill"),
            ("考试", "graduationcap.fill"),
            ("学习", "book.fill"),
            ("运动", "figure.run"),
            ("生活", "cart.fill"),
            ("购物", "cart.fill"),
            ("阅读", "text.book.closed.fill"),
            ("实验", "flask.fill"),
            ("社团", "person.2.fill"),
            ("讲座", "mic.fill"),
            ("缴费", "creditcard.fill")
        ]
        for (key, symbol) in map where tag.contains(key) {
            return symbol
        }
        return "tag.fill"
    }
}

/// Selected pill = blue with icon + label. Unselected = dark pill with icon
/// only, matching the reference screenshot.
struct TagPillBar: View {
    let tags: [String]
    @Binding var selection: String?

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 10) {
                pill(title: "全部", symbol: "square.grid.2x2.fill", isSelected: selection == nil) {
                    selection = nil
                }
                ForEach(tags, id: \.self) { tag in
                    pill(title: tag, symbol: TagStyle.symbol(for: tag), isSelected: selection == tag) {
                        selection = (selection == tag) ? nil : tag
                    }
                }
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }

    private func pill(title: String, symbol: String, isSelected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: symbol)
                    .font(.system(size: 15, weight: .semibold))
                if isSelected {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .lineLimit(1)
                }
            }
            .foregroundStyle(isSelected ? Color.white : Color.lumenInkSecondary)
            .padding(.horizontal, isSelected ? 18 : 17)
            .frame(height: 46)
            .background(
                Capsule().fill(isSelected ? Color(hex: "0A84FF") : Color.lumenSurfaceAlt)
            )
            .overlay(
                Capsule().strokeBorder(Color.white.opacity(isSelected ? 0 : 0.06), lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
    }
}

// MARK: - Inline search

struct InlineSearchField: View {
    @Binding var text: String
    var placeholder: String = "搜索"

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Color.lumenInkTertiary)
            TextField(placeholder, text: $text)
                .textFieldStyle(.plain)
                .font(.subheadline)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .font(.system(size: 12))
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 10)
        .frame(height: 32)
        .background(Capsule().fill(Color.lumenSurfaceAlt))
        .frame(minWidth: 110, maxWidth: 190)
        .accessibilityIdentifier("list.search")
    }
}

// MARK: - Sorting

enum EntrySortKey: String, CaseIterable, Identifiable {
    case deadline
    case course

    var id: String { rawValue }

    var label: String {
        switch self {
        case .deadline: return "按截止时间"
        case .course: return "按课程"
        }
    }
}

struct EntrySortMenu: View {
    @Binding var key: EntrySortKey
    @Binding var ascending: Bool

    var body: some View {
        Menu {
            Picker("排序方式", selection: $key) {
                ForEach(EntrySortKey.allCases) { item in
                    Text(item.label).tag(item)
                }
            }
            Divider()
            Button {
                ascending.toggle()
            } label: {
                Label(ascending ? "正序" : "倒序", systemImage: ascending ? "arrow.up" : "arrow.down")
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Color.lumenInkSecondary)
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.lumenSurfaceAlt))
        }
        .accessibilityLabel("排序")
        .accessibilityIdentifier("list.sort")
    }
}

// MARK: - Colour picker

struct BlockColorPicker: View {
    @Binding var hex: String

    private var customBinding: Binding<Color> {
        Binding(
            get: { hex.isEmpty ? Color.lumenAccent : Color(hex: hex) },
            set: { hex = $0.hexString }
        )
    }

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 12) {
                ForEach(LumenPalette.blocks, id: \.self) { value in
                    Button {
                        hex = (hex == value) ? "" : value
                    } label: {
                        Circle()
                            .fill(Color(hex: value))
                            .frame(width: 30, height: 30)
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.white, lineWidth: 2)
                                    .opacity(hex == value ? 1 : 0)
                            )
                            .overlay(
                                Circle()
                                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("颜色 \(value)")
                }

                ColorPicker("自定义颜色", selection: customBinding, supportsOpacity: false)
                    .labelsHidden()
                    .frame(width: 30, height: 30)
                    .accessibilityLabel("自定义颜色")
            }
            .padding(.vertical, 2)
        }
        .scrollIndicators(.hidden)
    }
}

extension Color {
    /// Hex string used by the synced `color_hex` column.
    var hexString: String {
        let color = UIColor(self)
        var red: CGFloat = 0
        var green: CGFloat = 0
        var blue: CGFloat = 0
        var alpha: CGFloat = 0
        guard color.getRed(&red, green: &green, blue: &blue, alpha: &alpha) else {
            return "3B82F6"
        }
        return String(
            format: "%02X%02X%02X",
            Int(round(red * 255)),
            Int(round(green * 255)),
            Int(round(blue * 255))
        )
    }
}

// MARK: - Countdown wrapper for list rows

struct ListCountdown: View {
    let target: Date

    var body: some View {
        RelativeDeadlineText(target: target, prefix: "剩余")
            .accessibilityIdentifier("row.countdown")
    }
}
