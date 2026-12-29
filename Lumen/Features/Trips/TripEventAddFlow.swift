import SwiftUI
import Foundation

struct TripEventAddFlow: View {
    let trip: Trip

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var filteredInfos: [TripEventKindInfo] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return TripEventCatalog.infos }
        return TripEventCatalog.infos.filter { info in
            info.title.localizedCaseInsensitiveContains(trimmed)
                || info.category.title.localizedCaseInsensitiveContains(trimmed)
                || info.rawValue.localizedCaseInsensitiveContains(trimmed)
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: LumenSpacing.xl) {
                    if filteredInfos.isEmpty {
                        LumenEmptyState(
                            title: "没有找到这个类别",
                            message: "换一个关键词，或者从下面的分类中选择。",
                            systemImage: "magnifyingglass"
                        )
                        .lumenCard()
                    } else {
                        ForEach(TripCategory.allCases) { category in
                            let infos = filteredInfos.filter { $0.category == category }
                            if !infos.isEmpty {
                                categorySection(category, infos: infos)
                            }
                        }
                    }
                }
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.top, LumenSpacing.xs)
                .padding(.bottom, 40)
            }
            .background(LumenBackground())
            .searchable(text: $query, prompt: "搜索活动类别")
            .navigationTitle("添加旅程事件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .navigationDestination(for: TripEventKind.self) { kind in
                let info = TripEventCatalog.info(for: kind)
                if info.isList {
                    TripListEditorView(trip: trip, kindInfo: info, onFinish: { dismiss() })
                } else {
                    TripEventEditorView(trip: trip, kindInfo: info, onFinish: { dismiss() })
                }
            }
        }
    }

    private func categorySection(_ category: TripCategory, infos: [TripEventKindInfo]) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: 8) {
                Image(systemName: category.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccentDeep(category.accentKey))
                Text(category.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Spacer()
                Text("\(infos.count)")
                    .font(.caption2)
                    .foregroundStyle(Color.lumenInkTertiary)
            }
            .padding(.horizontal, LumenSpacing.sm)

            VStack(spacing: 0) {
                ForEach(Array(infos.enumerated()), id: \.element.id) { index, info in
                    NavigationLink(value: info.kind) {
                        HStack(spacing: LumenSpacing.md) {
                            Image(systemName: info.symbol)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(Color.lumenAccentDeep(info.accentKey))
                                .frame(width: 38, height: 38)
                                .background(
                                    RoundedRectangle(cornerRadius: 11, style: .continuous)
                                        .fill(Color.lumenAccentSoft(info.accentKey))
                                )
                            VStack(alignment: .leading, spacing: 2) {
                                Text(info.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                Text(info.isList ? "可勾选的清单" : info.category.title)
                                    .font(.caption2)
                                    .foregroundStyle(Color.lumenInkSecondary)
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "chevron.right")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .padding(.horizontal, LumenSpacing.md)
                        .padding(.vertical, 9)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(LumenPressStyle())
                    if index < infos.count - 1 {
                        LumenHairline(leading: 58)
                    }
                }
            }
            .lumenCard(padding: 0)
        }
    }
}
