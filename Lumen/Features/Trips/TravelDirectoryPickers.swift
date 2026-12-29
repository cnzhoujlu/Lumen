import SwiftUI
import Foundation

struct AirportPickerView: View {
    var onSelect: (AirportRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var loaded = false

    private var results: [AirportRecord] {
        guard loaded else { return [] }
        return AirportDirectory.search(query)
    }

    var body: some View {
        let matches = results
        List {
            if !loaded {
                HStack(spacing: LumenSpacing.md) {
                    ProgressView()
                    Text("正在加载完整机场库…")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                .padding(.vertical, 24)
            } else {
                Section {
                    if matches.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("没有找到匹配的机场")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            Text("可以尝试输入城市、国家、机场名称、IATA 三字码或 ICAO 四字码。")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        .padding(.vertical, 16)
                    } else {
                        ForEach(matches) { airport in
                            Button {
                                onSelect(airport)
                                dismiss()
                            } label: {
                                airportRow(airport)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } footer: {
                    Text("机场数据来自 OurAirports（公有领域），已内置 \(AirportDirectory.all.count) 条机场记录。")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .searchable(text: $query, prompt: "搜索机场名称、城市、国家或 IATA/ICAO")
        .navigationTitle("选择机场")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
        .task {
            guard !loaded else { return }
            await AirportDirectory.preload()
            loaded = true
        }
    }

    private func airportRow(_ airport: AirportRecord) -> some View {
        HStack(spacing: LumenSpacing.md) {
            VStack(spacing: 2) {
                Text(airport.primaryCode.isEmpty ? "—" : airport.primaryCode)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !airport.secondaryCode.isEmpty {
                    Text(airport.secondaryCode)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: 52)

            VStack(alignment: .leading, spacing: 2) {
                Text(airport.displayName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(2)
                Text(airportDetail(airport))
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .lineLimit(2)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func airportDetail(_ airport: AirportRecord) -> String {
        var parts: [String] = []
        if !airport.localizedCity.isEmpty {
            parts.append(airport.localizedCity)
        }
        if !airport.countryCN.isEmpty {
            parts.append(airport.countryCN)
        }
        var type = airport.typeLabelText
        if airport.scheduledService {
            type += " · 定期航班"
        }
        parts.append(type)
        return parts.joined(separator: " · ")
    }
}

struct AirlinePickerView: View {
    var onSelect: (AirlineRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var loaded = false

    private var results: [AirlineRecord] {
        guard loaded else { return [] }
        return AirlineDirectory.search(query)
    }

    var body: some View {
        let matches = results
        List {
            if !loaded {
                HStack(spacing: LumenSpacing.md) {
                    ProgressView()
                    Text("正在加载完整航司目录…")
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                .padding(.vertical, 24)
            } else {
                Section {
                    if matches.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("没有找到匹配的航空公司")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(Color.lumenInk)
                            Text("可以尝试输入中文名、英文名、别名或 IATA/ICAO 代码。")
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        .padding(.vertical, 16)
                    } else {
                        ForEach(matches) { airline in
                            Button {
                                onSelect(airline)
                                dismiss()
                            } label: {
                                airlineRow(airline)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                } footer: {
                    Text("航司数据来自 OpenFlights（openflights.org/data.php），按 Open Database License (ODbL) 1.0 使用；已内置 \(AirlineDirectory.all.count) 条记录。")
                }
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .searchable(text: $query, prompt: "搜索航空公司名称、中文名或代码")
        .navigationTitle("选择航空公司")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
        .task {
            guard !loaded else { return }
            await AirlineDirectory.preload()
            loaded = true
        }
    }

    private func airlineRow(_ airline: AirlineRecord) -> some View {
        HStack(spacing: LumenSpacing.md) {
            VStack(spacing: 2) {
                Text(airline.primaryCode.isEmpty ? "—" : airline.primaryCode)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !airline.secondaryCode.isEmpty {
                    Text(airline.secondaryCode)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .frame(width: 46)

            VStack(alignment: .leading, spacing: 2) {
                Text(airline.localizedName)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(airline.isActive ? Color.lumenInk : Color.lumenInkTertiary)
                    .lineLimit(2)
                let detail = airlineDetail(airline)
                if !detail.isEmpty {
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }

    private func airlineDetail(_ airline: AirlineRecord) -> String {
        var parts: [String] = []
        if !airline.nameCN.isEmpty {
            parts.append(airline.name)
        }
        if !airline.alias.isEmpty {
            parts.append(airline.alias)
        }
        if !airline.countryCN.isEmpty {
            parts.append(airline.countryCN)
        }
        if !airline.isActive {
            parts.append("已停运")
        }
        return parts.joined(separator: " · ")
    }
}
