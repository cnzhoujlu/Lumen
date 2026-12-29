import SwiftUI
import MapKit
import CoreLocation
import Combine
import Foundation

// MARK: - Location

final class TripLocationProvider: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var coordinate: CLLocationCoordinate2D?
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined

    private let manager = CLLocationManager()

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
        authorizationStatus = manager.authorizationStatus
    }

    func request() {
        switch manager.authorizationStatus {
        case .notDetermined:
            manager.requestWhenInUseAuthorization()
        case .authorizedWhenInUse, .authorizedAlways:
            manager.startUpdatingLocation()
        default:
            break
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        DispatchQueue.main.async {
            self.authorizationStatus = manager.authorizationStatus
        }
        if manager.authorizationStatus == .authorizedWhenInUse || manager.authorizationStatus == .authorizedAlways {
            manager.startUpdatingLocation()
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let coordinate = locations.last?.coordinate else { return }
        manager.stopUpdatingLocation()
        DispatchQueue.main.async {
            self.coordinate = coordinate
        }
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {}
}

// MARK: - Search scope

enum TripSearchScope: Equatable {
    case nearby(Double)
    case region(String)

    var id: String {
        switch self {
        case .nearby(let radius): return "nearby-\(Int(radius))"
        case .region(let text): return "region-\(text)"
        }
    }

    var label: String {
        switch self {
        case .nearby(let radius):
            return "附近 \(Int(radius / 1_000)) 公里"
        case .region(let text):
            return text.isEmpty ? "其他地区" : text
        }
    }
}

// MARK: - Place picker

struct TripPlacePickerView: View {
    let title: String
    let kindInfo: TripEventKindInfo
    let initialCoordinate: CLLocationCoordinate2D?
    var onSelect: (TripPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var locator = TripLocationProvider()

    @State private var query = ""
    @State private var scope: TripSearchScope = .nearby(10_000)
    @State private var results: [TripPlace] = []
    @State private var isSearching = false
    @State private var errorMessage = ""
    @State private var showScopeSheet = false
    @State private var showMapPicker = false

    private let fallbackCoordinate = CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)

    private var center: CLLocationCoordinate2D {
        initialCoordinate ?? locator.coordinate ?? fallbackCoordinate
    }

    private var usesFallbackLocation: Bool {
        locator.coordinate == nil && initialCoordinate == nil
    }

    private var searchKey: String {
        "\(query)|\(scope.id)|\(center.latitude)|\(center.longitude)"
    }

    var body: some View {
        VStack(spacing: 0) {
            searchBar
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.top, LumenSpacing.sm)

            HStack(spacing: LumenSpacing.sm) {
                Button {
                    showScopeSheet = true
                } label: {
                    Label(scope.label, systemImage: "scope")
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                .buttonStyle(.bordered)

                Button {
                    showMapPicker = true
                } label: {
                    Label("在地图上选点", systemImage: "mappin.and.ellipse")
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.bordered)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, LumenSpacing.lg)
            .padding(.vertical, LumenSpacing.sm)

            if usesFallbackLocation {
                HStack(spacing: 6) {
                    Image(systemName: "location.slash")
                    Text("未取得定位，暂从默认地点附近搜索；可在地图上手动选点。")
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.bottom, LumenSpacing.xs)
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            if isSearching {
                ProgressView()
                    .padding(.top, LumenSpacing.xl)
            } else if results.isEmpty {
                VStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(errorMessage.isEmpty ? "没有找到匹配的地点" : errorMessage)
                        .font(.subheadline)
                        .foregroundStyle(Color.lumenInkSecondary)
                    Text("可以搜索地点名称，或直接在地图上选点。")
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .padding(.top, 42)
                Spacer(minLength: 0)
            } else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(results.enumerated()), id: \.offset) { index, place in
                            Button {
                                onSelect(place)
                                dismiss()
                            } label: {
                                placeRow(place)
                            }
                            .buttonStyle(LumenPressStyle())
                            if index < results.count - 1 {
                                LumenHairline(leading: 46)
                            }
                        }
                    }
                    .padding(.horizontal, LumenSpacing.lg)
                    .padding(.bottom, 30)
                }
            }
        }
        .background(LumenBackground())
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .task {
            locator.request()
        }
        .task(id: searchKey) {
            await performSearch()
        }
        .sheet(isPresented: $showScopeSheet) {
            NavigationStack {
                TripSearchScopeSheet(scope: $scope)
            }
        }
        .sheet(isPresented: $showMapPicker) {
            NavigationStack {
                TripMapPointPicker(initialCoordinate: center) { place in
                    onSelect(place)
                    showMapPicker = false
                    dismiss()
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索\(kindInfo.title)名称或地址", text: $query)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            if !query.isEmpty {
                Button {
                    query = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("清除搜索")
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(Color.lumenSurface))
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
        )
    }

    private func placeRow(_ place: TripPlace) -> some View {
        HStack(alignment: .top, spacing: LumenSpacing.md) {
            Image(systemName: kindInfo.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.lumenAccentDeep(kindInfo.accentKey))
                .frame(width: 32, height: 32)
                .background(Circle().fill(Color.lumenAccentSoft(kindInfo.accentKey)))
            VStack(alignment: .leading, spacing: 3) {
                Text(place.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Color.lumenInk)
                if !place.address.isEmpty {
                    Text(place.address)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                        .lineLimit(2)
                }
                HStack(spacing: LumenSpacing.sm) {
                    if !place.phone.isEmpty {
                        Label(place.phone, systemImage: "phone")
                    }
                    if !place.website.isEmpty {
                        Label("网站", systemImage: "globe")
                    }
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenInkTertiary)
                .lineLimit(1)
            }
            Spacer(minLength: 0)
            Image(systemName: "chevron.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Color.lumenInkTertiary)
        }
        .padding(.vertical, 10)
        .contentShape(Rectangle())
    }

    @MainActor
    private func performSearch() async {
        if Task.isCancelled { return }
        isSearching = true
        errorMessage = ""
        defer { isSearching = false }
        try? await Task.sleep(nanoseconds: 320_000_000)
        if Task.isCancelled { return }

        let request = MKLocalSearch.Request()
        let fallback = kindInfo.poiCategory == .airport ? "机场" : kindInfo.title
        var naturalQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if naturalQuery.isEmpty { naturalQuery = fallback }
        if case .region(let regionText) = scope, !regionText.isEmpty {
            naturalQuery += " \(regionText)"
        }
        request.naturalLanguageQuery = naturalQuery
        request.region = searchRegion()
        if let poi = kindInfo.poiCategory {
            request.pointOfInterestFilter = MKPointOfInterestFilter(including: [poi])
            request.resultTypes = .pointOfInterest
        } else {
            request.resultTypes = [.pointOfInterest, .address]
        }

        do {
            let response = try await MKLocalSearch(request: request).start()
            if Task.isCancelled { return }
            results = response.mapItems.map { TripPlaceSearchService.place(from: $0) }
        } catch {
            if !Task.isCancelled {
                results = []
                errorMessage = "暂时无法搜索附近地点，请稍后重试。"
            }
        }
    }

    private func searchRegion() -> MKCoordinateRegion {
        switch scope {
        case .nearby(let radius):
            return MKCoordinateRegion(
                center: center,
                latitudinalMeters: max(radius * 2, 2_000),
                longitudinalMeters: max(radius * 2, 2_000)
            )
        case .region:
            return MKCoordinateRegion(
                center: center,
                latitudinalMeters: 4_000_000,
                longitudinalMeters: 4_000_000
            )
        }
    }
}

// MARK: - Scope sheet

private struct TripSearchScopeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var scope: TripSearchScope
    @State private var regionText = ""

    private let radii: [Double] = [5_000, 10_000, 25_000, 50_000]

    var body: some View {
        Form {
            Section("在当前地点附近搜索") {
                ForEach(radii, id: \.self) { radius in
                    Button {
                        scope = .nearby(radius)
                        dismiss()
                    } label: {
                        HStack {
                            Text("附近 \(Int(radius / 1_000)) 公里")
                            Spacer()
                            if case .nearby(let current) = scope, current == radius {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.lumenAccent)
                            }
                        }
                    }
                }
            }

            Section {
                TextField("城市、地区或国家", text: $regionText)
                    .textInputAutocapitalization(.never)
                Button("按此范围搜索") {
                    let text = regionText.trimmingCharacters(in: .whitespacesAndNewlines)
                    guard !text.isEmpty else { return }
                    scope = .region(text)
                    dismiss()
                }
                .disabled(regionText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            } header: {
                Text("其他地区")
            } footer: {
                Text("搜索其他城市或国家时会返回更广范围的地点；选择后会继续保留当前事件的类别过滤。")
            }
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle("搜索范围")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
        .onAppear {
            if case .region(let text) = scope {
                regionText = text
            }
        }
    }
}

// MARK: - Map point picker

private struct TripMapPointPicker: View {
    let initialCoordinate: CLLocationCoordinate2D
    var onUse: (TripPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var center: CLLocationCoordinate2D
    @State private var name = ""
    @State private var isResolving = false

    init(initialCoordinate: CLLocationCoordinate2D, onUse: @escaping (TripPlace) -> Void) {
        self.initialCoordinate = initialCoordinate
        self.onUse = onUse
        _center = State(initialValue: initialCoordinate)
    }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                TripMapPickerRepresentable(
                    initialCoordinate: initialCoordinate,
                    center: $center
                )

                VStack(spacing: 6) {
                    Image(systemName: "plus")
                        .font(.system(size: 22, weight: .bold))
                        .foregroundStyle(Color.lumenAccent)
                    Circle()
                        .strokeBorder(Color.lumenAccent, lineWidth: 2)
                        .frame(width: 26, height: 26)
                    Image(systemName: "minus")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(Color.lumenInk)
                }
                .padding(8)
                .background(.thinMaterial, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .shadow(color: .black.opacity(0.16), radius: 8, y: 3)
                .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("将地图中心对准目的地，也可以给这个位置起个名字。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                TextField("自定义位置名称（可选）", text: $name)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 44)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.lumenSurface))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.lumenHairline, lineWidth: 0.5)
                    )
                Button {
                    useCurrentCenter()
                } label: {
                    HStack(spacing: 8) {
                        if isResolving { ProgressView().tint(.white) }
                        Text(isResolving ? "正在解析位置…" : "使用此位置")
                            .font(.headline)
                    }
                    .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(Color.lumenAccent)
                .disabled(isResolving)
            }
            .padding(LumenSpacing.lg)
            .background(LumenBackground())
        }
        .navigationTitle("在地图上选点")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
        }
    }

    private func useCurrentCenter() {
        guard !isResolving else { return }
        isResolving = true
        let customName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let coordinate = center
        Task {
            let place = await TripPlaceSearchService.reverseGeocode(
                coordinate,
                preferredName: customName
            )
            await MainActor.run {
                isResolving = false
                onUse(place)
            }
        }
    }
}

// MARK: - UIKit map

private struct TripMapPickerRepresentable: UIViewRepresentable {
    let initialCoordinate: CLLocationCoordinate2D
    @Binding var center: CLLocationCoordinate2D

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView(frame: .zero)
        map.delegate = context.coordinator
        map.setRegion(
            MKCoordinateRegion(
                center: initialCoordinate,
                span: MKCoordinateSpan(latitudeDelta: 0.025, longitudeDelta: 0.025)
            ),
            animated: false
        )
        return map
    }

    func updateUIView(_ uiView: MKMapView, context: Context) {}

    func makeCoordinator() -> Coordinator {
        Coordinator(center: $center)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var center: Binding<CLLocationCoordinate2D>

        init(center: Binding<CLLocationCoordinate2D>) {
            self.center = center
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            center.wrappedValue = mapView.centerCoordinate
        }
    }
}

// MARK: - Search support

enum TripPlaceSearchService {
    static func place(from item: MKMapItem) -> TripPlace {
        let placemark = item.placemark
        let addressParts = [
            placemark.subLocality,
            placemark.thoroughfare,
            placemark.locality,
            placemark.subAdministrativeArea,
            placemark.administrativeArea,
            placemark.country
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty }
        let uniqueParts = addressParts.reduce(into: [String]()) { result, part in
            if !result.contains(part) { result.append(part) }
        }
        return TripPlace(
            name: item.name ?? placemark.name ?? "地点",
            address: uniqueParts.joined(separator: ", "),
            latitude: placemark.coordinate.latitude,
            longitude: placemark.coordinate.longitude,
            phone: item.phoneNumber ?? "",
            website: item.url?.absoluteString ?? "",
            category: item.pointOfInterestCategory?.rawValue ?? "",
            city: placemark.locality ?? ""
        )
    }

    static func reverseGeocode(
        _ coordinate: CLLocationCoordinate2D,
        preferredName: String
    ) async -> TripPlace {
        let location = CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
        let fallback = TripPlace(
            name: preferredName.isEmpty ? "自定义位置" : preferredName,
            address: String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude),
            latitude: coordinate.latitude,
            longitude: coordinate.longitude,
            category: "地图选点"
        )
        return await withCheckedContinuation { (continuation: CheckedContinuation<TripPlace, Never>) in
            CLGeocoder().reverseGeocodeLocation(location) { placemarks, _ in
                guard let placemark = placemarks?.first else {
                    continuation.resume(returning: fallback)
                    return
                }
                let parts = [
                    placemark.subLocality,
                    placemark.thoroughfare,
                    placemark.locality,
                    placemark.subAdministrativeArea,
                    placemark.administrativeArea,
                    placemark.country
                ]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                let address = parts.reduce(into: [String]()) { result, part in
                    if !result.contains(part) { result.append(part) }
                }.joined(separator: ", ")
                let resolvedName = preferredName.isEmpty
                    ? (placemark.name ?? placemark.thoroughfare ?? "自定义位置")
                    : preferredName
                continuation.resume(
                    returning: TripPlace(
                        name: resolvedName,
                        address: address.isEmpty
                            ? String(format: "%.5f, %.5f", coordinate.latitude, coordinate.longitude)
                            : address,
                        latitude: coordinate.latitude,
                        longitude: coordinate.longitude,
                        category: "地图选点",
                        city: placemark.locality ?? ""
                    )
                )
            }
        }
    }

    static func geocode(_ query: String) async -> CLLocationCoordinate2D? {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return await withCheckedContinuation { (continuation: CheckedContinuation<CLLocationCoordinate2D?, Never>) in
            CLGeocoder().geocodeAddressString(trimmed) { placemarks, _ in
                continuation.resume(returning: placemarks?.first?.location?.coordinate)
            }
        }
    }
}
