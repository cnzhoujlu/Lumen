import Foundation
import SwiftUI
import SwiftData

struct ToolsScreen: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Query private var mistakes: [Mistake]
    @Query private var resources: [StudyResource]
    @Query private var courses: [Course]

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
                        title: "识图导入",
                        detail: "从截图识别作业与考试",
                        symbol: "text.viewfinder",
                        accentKey: "violet",
                        route: .ocrImport
                    )
                    ToolTile(
                        title: "课程表",
                        detail: "\(courses.count) 门课程",
                        symbol: "calendar.badge.clock",
                        accentKey: "mint",
                        route: .courseSettings
                    )
                    ToolTile(
                        title: "GPA 计算器",
                        detail: "学分加权与成绩管理",
                        symbol: "graduationcap.fill",
                        accentKey: "violet",
                        route: .gpaCalculator
                    )
                    ToolTile(
                        title: "Lumen 账本",
                        detail: "生活费规划与记账",
                        symbol: "yensign.circle",
                        accentKey: "amber",
                        route: .ledger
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
                        title: "Token 助手",
                        detail: "本地 API 余额聚合",
                        symbol: "gauge.with.dots.needle.50percent",
                        accentKey: "violet",
                        route: .tokenAssistant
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

    var body: some View {
        NavigationLink(value: route) {
            VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                Image(systemName: symbol)
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.lumenAccentDeep(accentKey))
                    .frame(width: 44, height: 44)
                    .background(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(Color.lumenAccentSoft(accentKey))
                    )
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
                    .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
            )
        }
        .buttonStyle(.plain)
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
