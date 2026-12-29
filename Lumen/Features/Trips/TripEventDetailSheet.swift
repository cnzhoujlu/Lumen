import SwiftUI
import SwiftData
import UIKit
import CoreLocation
import Foundation

struct TripEventDetailSheet: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    let event: TripEvent

    @State private var showEdit = false
    @State private var showDeleteConfirm = false
    @State private var previewURL: URL?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                header
                timingCard
                if !event.place.isEmpty {
                    locationCard
                }
                if !typeRows.isEmpty {
                    detailCard(title: "详细信息", rows: typeRows)
                }
                flightLegsCard
                if !event.priceItems.isEmpty {
                    priceCard
                }
                if !event.photoFileNames.isEmpty {
                    photosCard
                }
                if !event.attachmentNames.isEmpty {
                    attachmentsCard
                }
                if !event.linkURL.isEmpty {
                    linkCard
                }
                if !event.notes.isEmpty {
                    notesCard
                }
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 30)
        }
        .background(LumenBackground())
        .navigationTitle(event.title.isEmpty ? event.kindInfo.title : event.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                Button(role: .destructive) {
                    showDeleteConfirm = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("删除事件")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button("编辑") {
                    showEdit = true
                }
            }
        }
        .alert("删除这个事件？", isPresented: $showDeleteConfirm) {
            Button("删除", role: .destructive) {
                deleteEvent()
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("删除后无法恢复，关联的照片和文件也会一并移除。")
        }
        .sheet(isPresented: $showEdit) {
            if let trip = event.trip {
                NavigationStack {
                    TripEventEditorView(
                        trip: trip,
                        kindInfo: event.kindInfo,
                        editing: event,
                        onFinish: { showEdit = false }
                    )
                }
            }
        }
        .sheet(isPresented: Binding(
            get: { previewURL != nil },
            set: { if !$0 { previewURL = nil } }
        )) {
            if let url = previewURL {
                QuickLookView(url: url)
                    .ignoresSafeArea()
            }
        }
    }

    private var header: some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: event.kindInfo.symbol)
                .font(.system(size: 24, weight: .semibold))
                .foregroundStyle(Color.lumenAccentDeep(event.kindInfo.accentKey))
                .frame(width: 52, height: 52)
                .background(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color.lumenAccentSoft(event.kindInfo.accentKey))
                )
            VStack(alignment: .leading, spacing: 3) {
                Text(event.kindInfo.category.title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAccentDeep(event.kindInfo.accentKey))
                Text(event.title.isEmpty ? event.kindInfo.title : event.title)
                    .font(.title3.weight(.bold))
                    .foregroundStyle(Color.lumenInk)
                Text(event.countdownText())
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenAmber)
            }
            Spacer(minLength: 0)
        }
    }

    private var timingCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            DetailRow(label: "时间", value: event.timeText, systemImage: "clock")
            if event.isList {
                DetailRow(label: "清单进度", value: "\(event.listProgress.done)/\(event.listProgress.total) · \(event.listStatusTitle)", systemImage: "checklist")
            }
            if let trip = event.trip {
                DetailRow(label: "所属旅程", value: trip.title, systemImage: "airplane.departure")
            }
        }
        .lumenCard()
    }

    private var locationCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            HStack(spacing: 8) {
                Image(systemName: event.kindInfo.symbol)
                    .foregroundStyle(Color.lumenAccent)
                Text(event.place.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
            }
            if !event.place.displayAddress.isEmpty {
                Text(event.place.displayAddress)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if !event.place.phone.isEmpty {
                Link(destination: URL(string: "tel:\(event.place.phone.filter { $0.isNumber || $0 == "+" || $0 == "-" })") ?? URL(string: "tel:")!) {
                    Label(event.place.phone, systemImage: "phone")
                }
                .font(.caption)
            }
            if let webpage = URL(string: event.place.website), !event.place.website.isEmpty {
                Link(destination: webpage) {
                    Label(event.place.website, systemImage: "globe")
                        .lineLimit(1)
                }
                .font(.caption)
            }
            if let coordinate = event.place.coordinate {
                Link(destination: mapsURL(for: coordinate)) {
                    Label("在 Apple 地图中打开", systemImage: "map")
                }
                .font(.caption.weight(.semibold))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private var typeRows: [(String, String, String)] {
        let d = event.details
        switch event.kindInfo.rawValue {
        case "flight":
            var rows: [(String, String, String)] = []
            if !d.airlineName.isEmpty || !d.flightNumber.isEmpty {
                rows.append(("航班", [d.airlineName, d.flightNumber].filter { !$0.isEmpty }.joined(separator: " "), "airplane"))
            }
            if !d.origin.name.isEmpty || !d.destination.name.isEmpty {
                rows.append(("航线", "\(d.origin.name.isEmpty ? "—" : d.origin.name) → \(d.destination.name.isEmpty ? "—" : d.destination.name)", "arrow.right"))
            }
            if let distance = AirportDirectory.distanceKm(from: d.origin, to: d.destination) {
                rows.append(("航程距离", String(format: "%.0f km", distance), "ruler"))
            }
            if !d.gate.isEmpty { rows.append(("登机口", d.gate, "door.left.hand.open")) }
            if !d.checkInCounter.isEmpty { rows.append(("值机柜台", d.checkInCounter, "counter")) }
            if !d.seat.isEmpty { rows.append(("座位", d.seat, "chair")) }
            if d.stopMode == "stopover", !d.stopover.name.isEmpty {
                rows.append(("经停", d.stopover.name, "arrow.triangle.branch"))
            }
            return rows
        case "train":
            var rows: [(String, String, String)] = []
            if !d.trainNumber.isEmpty { rows.append(("车次", d.trainNumber, "tram")) }
            if !d.coach.isEmpty { rows.append(("车厢", d.coach, "chair")) }
            if !d.platform.isEmpty { rows.append(("站台", d.platform, "signpost.right")) }
            if !d.origin.name.isEmpty { rows.append(("出发", d.origin.name, "arrow.up.right")) }
            if !d.destination.name.isEmpty { rows.append(("到达", d.destination.name, "arrow.down.left")) }
            if let distance = AirportDirectory.distanceKm(from: d.origin, to: d.destination) {
                rows.append(("距离", String(format: "%.0f km", distance), "ruler"))
            }
            return rows
        case "ferry":
            var rows: [(String, String, String)] = []
            if !d.company.isEmpty { rows.append(("船公司", d.company, "building.2")) }
            if !d.vessel.isEmpty { rows.append(("船名", d.vessel, "ferry")) }
            if !d.cabin.isEmpty { rows.append(("舱位", d.cabin, "bed.double")) }
            if !d.origin.name.isEmpty { rows.append(("出发", d.origin.name, "arrow.up.right")) }
            if !d.destination.name.isEmpty { rows.append(("到达", d.destination.name, "arrow.down.left")) }
            if let distance = AirportDirectory.distanceKm(from: d.origin, to: d.destination) {
                rows.append(("距离", String(format: "%.0f km", distance), "ruler"))
            }
            return rows
        case "car", "rentalCar", "pickup":
            var rows: [(String, String, String)] = []
            if !d.company.isEmpty { rows.append(("公司", d.company, "building.2")) }
            if !d.carModel.isEmpty { rows.append(("车型", d.carModel, "car")) }
            if !d.origin.name.isEmpty { rows.append(("出发", d.origin.name, "arrow.up.right")) }
            if !d.destination.name.isEmpty { rows.append(("到达", d.destination.name, "arrow.down.left")) }
            if let distance = AirportDirectory.distanceKm(from: d.origin, to: d.destination) {
                rows.append(("距离", String(format: "%.0f km", distance), "ruler"))
            }
            return rows
        default:
            var rows: [(String, String, String)] = []
            if !d.roomType.isEmpty { rows.append(("房型", d.roomType, "bed.double")) }
            if !d.cuisine.isEmpty { rows.append(("菜系/特色", d.cuisine, "fork.knife")) }
            if d.partySize > 1 { rows.append(("人数", "\(d.partySize) 人", "person.2")) }
            if !d.reservationName.isEmpty { rows.append(("预订人", d.reservationName, "person")) }
            if !d.ticketType.isEmpty { rows.append(("票种", d.ticketType, "ticket")) }
            if !d.confirmation.isEmpty { rows.append(("确认号", d.confirmation, "number")) }
            return rows
        }
    }

    @ViewBuilder
    private var flightLegsCard: some View {
        let legs = event.details.flightLegs
        if !legs.isEmpty {
            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("中转航段").font(.headline)
                ForEach(legs) { leg in
                    VStack(alignment: .leading, spacing: 3) {
                        Text([leg.airlineName, leg.flightNumber].filter { !$0.isEmpty }.joined(separator: " "))
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        Text("\(leg.origin.name) → \(leg.destination.name)")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                        if let departure = leg.departureAt, let arrival = leg.arrivalAt {
                            Text("\(departure.formatted(.dateTime.month().day().hour().minute())) – \(arrival.formatted(.dateTime.month().day().hour().minute()))")
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                        }
                    }
                    .padding(.vertical, 4)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .lumenCard()
        }
    }

    private var priceCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text("费用").font(.headline)
            ForEach(event.priceItems) { item in
                DetailRow(
                    label: item.title.isEmpty ? "费用项目" : item.title,
                    value: "\(event.currencyCode) \(String(format: "%.2f", item.amount))",
                    systemImage: "yensign.circle"
                )
            }
            Divider()
            DetailRow(
                label: "合计",
                value: "\(event.currencyCode) \(String(format: "%.2f", event.totalPrice))",
                systemImage: "sum"
            )
        }
        .lumenCard()
    }

    private var photosCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("照片").font(.headline)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LumenSpacing.sm) {
                    ForEach(event.photoFileNames, id: \.self) { name in
                        Button {
                            previewURL = LumenFiles.tripPhotoURL(name)
                        } label: {
                            TripEventPhotoView(fileName: name)
                                .frame(width: 86, height: 86)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
        .lumenCard()
    }

    private var attachmentsCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("文件").font(.headline)
            ForEach(event.attachmentNames, id: \.self) { name in
                HStack(spacing: LumenSpacing.sm) {
                    Button {
                        previewURL = LumenFiles.resourceURL(name)
                    } label: {
                        Label(name, systemImage: "paperclip")
                            .font(.caption)
                            .lineLimit(1)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .buttonStyle(.plain)
                    ShareLink(item: LumenFiles.resourceURL(name)) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.caption)
                    }
                }
                .padding(.vertical, 3)
            }
        }
        .lumenCard()
    }

    private var linkCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("链接").font(.headline)
            if let url = URL(string: event.linkURL), !event.linkURL.isEmpty {
                Link(destination: url) {
                    Label(event.linkURL, systemImage: "link")
                        .font(.caption)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                }
            } else {
                Text(event.linkURL)
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private var notesCard: some View {
        VStack(alignment: .leading, spacing: LumenSpacing.sm) {
            Text("备注").font(.headline)
            Text(event.notes)
                .font(.subheadline)
                .foregroundStyle(Color.lumenInkSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .lumenCard()
    }

    private func detailCard(title: String, rows: [(String, String, String)]) -> some View {
        VStack(alignment: .leading, spacing: LumenSpacing.md) {
            Text(title).font(.headline)
            ForEach(rows.indices, id: \.self) { index in
                DetailRow(
                    label: rows[index].0,
                    value: rows[index].1,
                    systemImage: rows[index].2
                )
            }
        }
        .lumenCard()
    }

    private func mapsURL(for coordinate: CLLocationCoordinate2D) -> URL {
        URL(string: "http://maps.apple.com/?ll=\(coordinate.latitude),\(coordinate.longitude)") ?? URL(string: "http://maps.apple.com/")!
    }

    private func deleteEvent() {
        for name in event.photoFileNames {
            LumenFiles.deleteTripPhoto(named: name)
        }
        if !event.badgeFileName.isEmpty {
            LumenFiles.deleteTripPhoto(named: event.badgeFileName)
        }
        for name in event.attachmentNames {
            LumenFiles.deleteResource(named: name)
        }
        context.delete(event)
        try? context.save()
        toast.show("事件已删除")
        dismiss()
    }
}
