import SwiftUI
import Foundation

struct AirportPickerView: View {
    var onSelect: (AirportRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [AirportRecord] {
        AirportDirectory.search(query)
    }

    var body: some View {
        List {
            ForEach(results) { airport in
                Button {
                    onSelect(airport)
                    dismiss()
                } label: {
                    HStack(spacing: LumenSpacing.md) {
                        VStack(spacing: 2) {
                            Text(airport.iata)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Color.lumenInk)
                            Text(airport.icao)
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                        .frame(width: 46)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(airport.name)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color.lumenInk)
                            Text([airport.city, airport.country].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .searchable(text: $query, prompt: "搜索机场名称、城市或三字码")
        .navigationTitle("选择机场")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
    }
}

struct AirlinePickerView: View {
    var onSelect: (AirlineRecord) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [AirlineRecord] {
        AirlineDirectory.search(query)
    }

    var body: some View {
        List {
            ForEach(results) { airline in
                Button {
                    onSelect(airline)
                    dismiss()
                } label: {
                    HStack(spacing: LumenSpacing.md) {
                        Text(airline.code)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Color.lumenInk)
                            .frame(width: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(airline.localizedName)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(Color.lumenInk)
                            Text(airlineDetail(airline))
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 4)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .searchable(text: $query, prompt: "搜索航空公司名称或代码")
        .navigationTitle("选择航空公司")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
    }

    private func airlineDetail(_ airline: AirlineRecord) -> String {
        var parts: [String] = []
        if !airline.nameCN.isEmpty {
            parts.append(airline.name)
        }
        if !airline.country.isEmpty {
            parts.append(airline.country)
        }
        return parts.joined(separator: " · ")
    }
}
