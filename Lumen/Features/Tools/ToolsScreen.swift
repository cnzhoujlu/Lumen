import Foundation
import SwiftUI
import SwiftData

struct ToolsScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]
    @Query private var courses: [Course]
    @Query private var magicCards: [MagicCard]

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
                                Text("主推")
                                    .font(.caption2.weight(.bold))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Capsule().fill(Color.lumenMint.opacity(0.16)))
                                    .foregroundStyle(Color.lumenMint)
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
                                Text("Windows")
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

                LazyVGrid(columns: columns, spacing: LumenSpacing.md) {
                    ToolTile(
                        title: "错题本",
                        detail: "\(mistakes.count) 道题",
                        symbol: "exclamationmark.bubble",
                        accentKey: "coral",
                        route: .mistakeBook
                    )
                    ToolTile(
                        title: "资料库",
                        detail: "\(resources.count) 份资料",
                        symbol: "folder",
                        accentKey: "blue",
                        route: .resourceLibrary
                    )
                    ToolTile(
                        title: "GPA 计算器",
                        detail: "学分加权与成绩管理",
                        symbol: "graduationcap.fill",
                        accentKey: "violet",
                        route: .gpaCalculator,
                        premium: true
                    )
                    ToolTile(
                        title: "Lumen 账本",
                        detail: "生活费规划与记账",
                        symbol: "yensign.circle",
                        accentKey: "amber",
                        route: .ledger,
                        premium: true
                    )
                    ToolTile(
                        title: "专注模式",
                        detail: "横屏待机 · 失焦统计",
                        symbol: "moon.stars.fill",
                        accentKey: "blue",
                        route: .focusSetup
                    )
                    ToolTile(
                        title: "番茄钟",
                        detail: "25 分钟专注 · 休息循环",
                        symbol: "timer",
                        accentKey: "coral",
                        route: .pomodoro
                    )
                    ToolTile(
                        title: "Cinelife",
                        detail: "影视记录 · 评分 · 统计",
                        symbol: "film.stack",
                        accentKey: "amber",
                        route: .cinelife,
                        premium: true
                    )
                    ToolTile(
                        title: "Skill 助手",
                        detail: "发现、复制与管理 AI Skill",
                        symbol: "sparkles",
                        accentKey: "mint",
                        route: .skillAssistant,
                        premium: true
                    )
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
