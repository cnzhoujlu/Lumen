import Foundation
import SwiftUI
import SwiftData

enum ToolCardID: String, CaseIterable, Identifiable {
    case mistakes, resources, gpa, ledger, focus, pomodoro, cinelife, skill, calorie, studySync

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mistakes: return "错题本"
        case .resources: return "资料库"
        case .gpa: return "GPA 计算器"
        case .ledger: return "Lumen 账本"
        case .focus: return "专注模式"
        case .pomodoro: return "番茄钟"
        case .cinelife: return "Cinelife"
        case .skill: return "Skill 助手"
        case .calorie: return "热量监控"
        case .studySync: return "课程同步"
        }
    }

    var detail: String {
        switch self {
        case .mistakes: return "错题整理与重做"
        case .resources: return "课程资料与笔记"
        case .gpa: return "学分加权与成绩管理"
        case .ledger: return "生活费规划与记账"
        case .focus: return "横屏待机 · 失焦统计"
        case .pomodoro: return "25 分钟专注 · 休息循环"
        case .cinelife: return "影视记录 · 评分 · 统计"
        case .skill: return "发现、复制与管理 AI Skill"
        case .calorie: return "拍照识别营养标签 · 控制热量上限"
        case .studySync: return "扫码连接电脑端，双端同步学期与课程"
        }
    }

    var symbol: String {
        switch self {
        case .mistakes: return "exclamationmark.bubble"
        case .resources: return "folder"
        case .gpa: return "graduationcap.fill"
        case .ledger: return "yensign.circle"
        case .focus: return "moon.stars.fill"
        case .pomodoro: return "timer"
        case .cinelife: return "film.stack"
        case .skill: return "sparkles"
        case .calorie: return "flame.fill"
        case .studySync: return "qrcode.viewfinder"
        }
    }

    var accentKey: String {
        switch self {
        case .mistakes: return "coral"
        case .resources: return "blue"
        case .gpa: return "violet"
        case .ledger: return "amber"
        case .focus: return "blue"
        case .pomodoro: return "coral"
        case .cinelife: return "amber"
        case .skill: return "mint"
        case .calorie: return "coral"
        case .studySync: return "blue"
        }
    }

    var route: Route {
        switch self {
        case .mistakes: return .mistakeBook
        case .resources: return .resourceLibrary
        case .gpa: return .gpaCalculator
        case .ledger: return .ledger
        case .focus: return .focusSetup
        case .pomodoro: return .pomodoro
        case .cinelife: return .cinelife
        case .skill: return .skillAssistant
        case .calorie: return .calorieHome
        case .studySync: return .studySync
        }
    }

    var premium: Bool {
        switch self {
        case .gpa, .ledger, .cinelife, .skill, .calorie: return true
        default: return false
        }
    }
}

@MainActor
final class ToolOrderStore: ObservableObject {
    static let shared = ToolOrderStore()
    @Published var order: [ToolCardID] {
        didSet { save() }
    }
    private let key = "lumen.tools.order.v1"

    init() {
        if let raw = UserDefaults.standard.stringArray(forKey: key) {
            let decoded = raw.compactMap(ToolCardID.init(rawValue:))
            order = decoded + ToolCardID.allCases.filter { !decoded.contains($0) }
        } else {
            order = ToolCardID.allCases
        }
    }

    func reset() { order = ToolCardID.allCases }

    private func save() {
        UserDefaults.standard.set(order.map(\.rawValue), forKey: key)
    }
}

struct ToolsScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]
    @Query private var courses: [Course]
    @Query private var magicCards: [MagicCard]

    @StateObject private var toolOrder = ToolOrderStore.shared
    @State private var showOrderEditor = false

    private var isPad: Bool { horizontalSizeClass == .regular }

    private var columns: [GridItem] {
        Array(
            repeating: GridItem(.flexible(), spacing: LumenSpacing.md),
            count: isPad ? 4 : 2
        )
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                HStack {
                    Text("工具箱")
                        .font(.system(size: isPad ? 42 : 34, weight: .bold))
                        .foregroundStyle(Color.lumenInk)
                    Spacer()
                    Button {
                        showOrderEditor = true
                    } label: {
                        Image(systemName: "arrow.up.arrow.down")
                            .font(.system(size: 14, weight: .semibold))
                            .frame(width: 34, height: 34)
                            .background(Circle().fill(Color.lumenSurface))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("设置卡片顺序")
                    GlobalSearchButton()
                }
                .padding(.top, LumenSpacing.xs)

                Text("把课程资料、错题与识图导入收在一处。")
                    .font(.subheadline)
                    .foregroundStyle(Color.lumenInkSecondary)

                NavigationLink(value: Route.magicCards) {
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: "rectangle.stack.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 58, height: 58)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [Color.lumenViolet, Color.lumenAccent], startPoint: .topLeading, endPoint: .bottomTrailing))
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("MagicCards")
                                    .font(.title3.weight(.bold))
                                    .foregroundStyle(Color.lumenInk)
                            }
                            Text("把知识点做成卡片，记得住，也看得见进步")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                            Text("\(magicCards.count) 张卡片")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .padding(LumenSpacing.lg)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [Color.lumenViolet.opacity(0.16), Color.lumenAccent.opacity(0.08)],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .strokeBorder(Color.lumenViolet.opacity(0.24), lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.deskpad) {
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: "desktopcomputer")
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(LinearGradient(colors: [Color.lumenMint, Color.lumenAccent], startPoint: .topLeading, endPoint: .bottomTrailing))
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("Deskpad")
                                    .font(.headline)
                                    .foregroundStyle(Color.lumenInk)
                                Text("Beta")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.lumenMint.opacity(0.15)))
                                    .foregroundStyle(Color.lumenMint)
                            }
                            Text("扫码把手机变成电脑横屏控制台")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .padding(LumenSpacing.lg)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.studySync) {
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: "qrcode.viewfinder")
                            .font(.system(size: 23, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 54, height: 54)
                            .background(
                                RoundedRectangle(cornerRadius: 15, style: .continuous)
                                    .fill(
                                        LinearGradient(
                                            colors: [Color.lumenAccent, Color.lumenMint],
                                            startPoint: .topLeading,
                                            endPoint: .bottomTrailing
                                        )
                                    )
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(spacing: 6) {
                                Text("课程同步")
                                    .font(.headline)
                                    .foregroundStyle(Color.lumenInk)
                                Text("局域网")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.lumenAccent.opacity(0.13)))
                                    .foregroundStyle(Color.lumenAccent)
                            }
                            Text("扫码连接电脑端，双端同步学期与课程")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .padding(LumenSpacing.lg)
                    .background(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .fill(Color.lumenSurface)
                    )
                    .overlay(
                        RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                            .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                    )
                }
                .buttonStyle(.plain)

                NavigationLink(value: Route.vocabHome) {
                    HStack(spacing: LumenSpacing.md) {
                        Image(systemName: "character.book.closed.fill")
                            .font(.system(size: 24, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 56, height: 56)
                            .background(
                                RoundedRectangle(cornerRadius: 16, style: .continuous)
                                    .fill(LinearGradient(colors: [Color.lumenAmber, Color.lumenCoral], startPoint: .topLeading, endPoint: .bottomTrailing))
                            )
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LumenVocab")
                                .font(.title3.weight(.bold))
                                .foregroundStyle(Color.lumenInk)
                            Text("单元制背单词 · 生词本 · 自定义题库")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .foregroundStyle(Color.lumenInkTertiary)
                    }
                    .padding(LumenSpacing.lg)
                    .background(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).fill(Color.lumenSurface))
                    .overlay(RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous).strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                }
                .buttonStyle(.plain)

                LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                    ForEach(toolOrder.order) { id in
                        ToolTile(
                            title: id.title,
                            detail: id == .mistakes ? "\(mistakes.count) 道题" : (id == .resources ? "\(resources.count) 份资料" : id.detail),
                            symbol: id.symbol,
                            accentKey: id.accentKey,
                            route: id.route,
                            premium: id.premium
                        )
                    }
                }
                .sheet(isPresented: $showOrderEditor) {
                    ToolOrderEditor(store: toolOrder)
                        .presentationDetents([.medium, .large])
                }

                SectionHeader(title: "最近使用的资料")
                if resources.isEmpty {
                    LumenEmptyState(
                        title: "资料库还是空的",
                        message: "从“文件”导入 PDF、课件或图片，进度与笔记会一起保存。",
                        systemImage: "folder.badge.plus"
                    )
                    .lumenCard()
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(resources.sorted { $0.lastOpenedAt > $1.lastOpenedAt }.prefix(4).enumerated()), id: \.element.id) { index, resource in
                            NavigationLink(value: Route.resourceDetail(resource.id)) {
                                ResourceRow(resource: resource)
                            }
                            .buttonStyle(.plain)
                            if index < min(resources.count, 4) - 1 {
                                LumenHairline()
                            }
                        }
                    }
                    .lumenCard(padding: LumenSpacing.md)
                }
            }
            .padding(.horizontal, isPad ? 28 : LumenSpacing.lg)
            .padding(.bottom, 168)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct ToolOrderEditor: View {
    @ObservedObject var store: ToolOrderStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(store.order) { id in
                        HStack(spacing: 10) {
                            Image(systemName: "line.3.horizontal")
                                .foregroundStyle(Color.lumenInkTertiary)
                            Image(systemName: id.symbol)
                                .foregroundStyle(Color.lumenAccentDeep(id.accentKey))
                                .frame(width: 24)
                            Text(id.title)
                            Spacer()
                            if id.premium {
                                Text("Premium").font(.caption2).foregroundStyle(Color.lumenAmber)
                            }
                        }
                    }
                    .onMove { from, to in
                        store.order.move(fromOffsets: from, toOffset: to)
                    }
                } footer: {
                    Text("拖动排序，工具箱和设置中会立即同步。")
                }
                Section {
                    Button("恢复默认顺序") { store.reset() }
                }
            }
            .navigationTitle("工具箱卡片顺序")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("完成") { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { EditButton() }
            }
        }
    }
}

private struct ToolTile: View {
    let title: String
    let detail: String
    let symbol: String
    let accentKey: String
    let route: Route
    var premium: Bool = false

    @EnvironmentObject private var entitlements: EntitlementStore

    private var locked: Bool { premium && !entitlements.isUnlimited }

    var body: some View {
        Group {
            if locked {
                Button {
                    PaywallCenter.shared.present(.premiumTools)
                } label: {
                    tileContent
                }
                .buttonStyle(.plain)
            } else {
                NavigationLink(value: route) {
                    tileContent
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var tileContent: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(accentKey))
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.lumenAccentSoft(accentKey))
                    )
                Spacer()
                if locked {
                    Image(systemName: "lock.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(Color.lumenAmber)
                }
            }
            Text(title)
                .font(.headline)
                .foregroundStyle(Color.lumenInk)
            Text(detail)
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(LumenSpacing.lg)
        .background(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .fill(Color.lumenSurface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: LumenRadius.card, style: .continuous)
                .strokeBorder(locked ? Color.lumenAmber.opacity(0.35) : Color.lumenHairline, lineWidth: 0.5)
        )
    }
}

struct ResourceRow: View {
    let resource: StudyResource

    var body: some View {
        HStack(spacing: LumenSpacing.md) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.lumenAccent)
                .frame(width: 36, height: 36)
                .background(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(Color.lumenAccentSoft)
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(resource.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                HStack(spacing: LumenSpacing.sm) {
                    if !resource.effectiveCourseName.isEmpty {
                        Text(resource.effectiveCourseName)
                    }
                    if resource.sizeBytes > 0 {
                        Text(ByteCountFormatter.string(fromByteCount: resource.sizeBytes, countStyle: .file))
                    }
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkSecondary)
                if resource.progressPercent > 0 {
                    LumenProgressBar(value: Double(resource.progressPercent) / 100, height: 3)
                        .frame(width: 120)
                }
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(.vertical, 6)
        .contentShape(Rectangle())
    }

    private var symbol: String {
        let type = resource.mimeType.lowercased()
        if type.contains("pdf") { return "doc.richtext" }
        if type.contains("image") { return "photo" }
        if type.contains("video") { return "play.rectangle" }
        if type.contains("audio") { return "waveform" }
        return "doc"
    }
}
