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

struct TripSearchRegion: Equatable, Hashable {
    var name: String
    var subtitle: String
    var latitude: Double
    var longitude: Double

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var label: String {
        if subtitle.isEmpty || subtitle == name { return name }
        return "\(name) · \(subtitle)"
    }
}

enum TripSearchScope: Equatable {
    case nearby(Double)
    case region(TripSearchRegion)

    var id: String {
        switch self {
        case .nearby(let radius): return "nearby-\(Int(radius))"
        case .region(let region):
            return "region-\(region.name)-\(region.latitude)-\(region.longitude)"
        }
    }

    var label: String {
        switch self {
        case .nearby(let radius):
            return "附近 \(Int(radius / 1_000)) 公里"
        case .region(let region):
            return region.name
        }
    }
}

// MARK: - Place picker

struct TripPlacePickerView: View {
    let title: String
    let kindInfo: TripEventKindInfo
    let initialCoordinate: CLLocationCoordinate2D?
    var defaultRadiusMeters: Double = 10_000
    var onSelect: (TripPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @StateObject private var locator = TripLocationProvider()

    @State private var query = ""
    @State private var scope: TripSearchScope = .nearby(10_000)
    @State private var results: [TripPlace] = []
    @State private var isSearching = false
    @State private var hasCompletedSearch = false
    @State private var errorMessage = ""
    @State private var showScopeSheet = false
    @State private var showMapPicker = false
    @State private var searchGeneration = 0

    private let fallbackCoordinate = CLLocationCoordinate2D(latitude: 31.2304, longitude: 121.4737)

    private var center: CLLocationCoordinate2D {
        if case .region(let region) = scope {
            return region.coordinate
        }
        return initialCoordinate ?? locator.coordinate ?? fallbackCoordinate
    }

    private var usesFallbackLocation: Bool {
        if case .region = scope { return false }
        return locator.coordinate == nil && initialCoordinate == nil
    }

    /// Query and scope only. Location updates refresh search without rebuilding
    /// the text field, which is what made the page flash on every keystroke.
    private var searchKey: String {
        "\(query)|\(scope.id)"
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
                if isSearching {
                    ProgressView()
                        .controlSize(.small)
                }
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

            if results.isEmpty {
                VStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "magnifyingglass")
                        .font(.title2)
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(emptyStateTitle)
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
            if case .nearby = scope {
                scope = .nearby(defaultRadiusMeters)
            }
        }
        .task(id: searchKey) {
            await performSearch()
        }
        .onChange(of: locator.coordinate?.latitude) { _, _ in
            Task { await performSearch() }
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

    private var emptyStateTitle: String {
        if isSearching && !hasCompletedSearch { return "正在搜索地点…" }
        if !errorMessage.isEmpty { return errorMessage }
        return "没有找到匹配的地点"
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
        searchGeneration += 1
        let generation = searchGeneration
        isSearching = true
        errorMessage = ""
        try? await Task.sleep(nanoseconds: 320_000_000)
        guard generation == searchGeneration, !Task.isCancelled else { return }

        let request = MKLocalSearch.Request()
        let fallback = kindInfo.poiCategory == .airport ? "机场" : kindInfo.title
        var naturalQuery = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if naturalQuery.isEmpty { naturalQuery = fallback }
        if case .region(let region) = scope {
            naturalQuery += " \(region.name)"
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
            guard generation == searchGeneration, !Task.isCancelled else { return }
            results = response.mapItems.map { TripPlaceSearchService.place(from: $0) }
            hasCompletedSearch = true
            isSearching = false
        } catch {
            guard generation == searchGeneration, !Task.isCancelled else { return }
            if results.isEmpty {
                errorMessage = "暂时无法搜索附近地点，请稍后重试。"
            }
            hasCompletedSearch = true
            isSearching = false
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
                latitudinalMeters: 80_000,
                longitudinalMeters: 80_000
            )
        }
    }
}

// MARK: - Scope sheet

private struct TripSearchScopeSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Binding var scope: TripSearchScope
    @State private var regionQuery = ""
    @State private var regionResults: [TripSearchRegion] = []
    @State private var isSearchingRegions = false
    @State private var regionError = ""
    @State private var regionSearchGeneration = 0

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
                TextField("搜索城市、区县、省份或国家", text: $regionQuery)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                if isSearchingRegions {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在查找地区…")
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                } else if !regionError.isEmpty {
                    Text(regionError)
                        .font(.caption)
                        .foregroundStyle(Color.lumenInkSecondary)
                }
                ForEach(regionResults, id: \.self) { region in
                    Button {
                        scope = .region(region)
                        dismiss()
                    } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: "building.2")
                                .foregroundStyle(Color.lumenAccent)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(region.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                if !region.subtitle.isEmpty {
                                    Text(region.subtitle)
                                        .font(.caption)
                                        .foregroundStyle(Color.lumenInkSecondary)
                                }
                            }
                            Spacer(minLength: 0)
                            if case .region(let current) = scope, current == region {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(Color.lumenAccent)
                            }
                        }
                    }
                }
            } header: {
                Text("其他地区")
            } footer: {
                Text("请从搜索结果中点选城市、区县、省份或国家。输入的文字本身不会当作搜索中心。")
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
        .task(id: regionQuery) {
            await searchRegions()
        }
        .onAppear {
            if case .region(let region) = scope {
                regionQuery = region.name
            }
        }
    }

    @MainActor
    private func searchRegions() async {
        regionSearchGeneration += 1
        let generation = regionSearchGeneration
        let trimmed = regionQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            regionResults = []
            regionError = ""
            isSearchingRegions = false
            return
        }
        isSearchingRegions = true
        regionError = ""
        try? await Task.sleep(nanoseconds: 280_000_000)
        guard generation == regionSearchGeneration, !Task.isCancelled else { return }
        let found = await TripPlaceSearchService.searchRegions(trimmed)
        guard generation == regionSearchGeneration, !Task.isCancelled else { return }
        regionResults = found
        isSearchingRegions = false
        if found.isEmpty {
            regionError = "没有找到匹配的城市、区县或更大范围的地区，请换个关键词后再点选。"
        }
    }
}

// MARK: - Map point picker

private struct TripMapPointPicker: View {
    let initialCoordinate: CLLocationCoordinate2D
    var onUse: (TripPlace) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var center: CLLocationCoordinate2D
    @State private var jumpCoordinate: CLLocationCoordinate2D?
    @State private var jumpGeneration = 0
    @State private var name = ""
    @State private var isResolving = false
    @State private var isDragging = false
    @State private var mapQuery = ""
    @State private var mapResults: [TripPlace] = []
    @State private var isSearchingMap = false
    @State private var mapSearchGeneration = 0
    @FocusState private var searchFocused: Bool

    init(initialCoordinate: CLLocationCoordinate2D, onUse: @escaping (TripPlace) -> Void) {
        self.initialCoordinate = initialCoordinate
        self.onUse = onUse
        _center = State(initialValue: initialCoordinate)
    }

    var body: some View {
        VStack(spacing: 0) {
            mapSearchBar
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.vertical, LumenSpacing.sm)

            if searchFocused || !mapQuery.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                mapSearchResults
            }

            ZStack {
                TripMapPickerRepresentable(
                    initialCoordinate: initialCoordinate,
                    center: $center,
                    jumpCoordinate: jumpCoordinate,
                    jumpGeneration: jumpGeneration,
                    isDragging: $isDragging
                )

                TripMapPinMarker(isLifted: isDragging)
                    .allowsHitTesting(false)
            }

            VStack(alignment: .leading, spacing: LumenSpacing.md) {
                Text("拖动地图，让大头针对准目的地。也可以先搜索附近地点，快速跳到目标附近。")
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
        .task(id: mapQuery) {
            await searchMapPlaces()
        }
    }

    private var mapSearchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(Color.lumenInkSecondary)
            TextField("搜索国家、省市或具体地点", text: $mapQuery)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .focused($searchFocused)
            if isSearchingMap {
                ProgressView()
                    .controlSize(.small)
            } else if !mapQuery.isEmpty {
                Button {
                    mapQuery = ""
                    mapResults = []
                    searchFocused = false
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

    @ViewBuilder
    private var mapSearchResults: some View {
        if mapResults.isEmpty {
            Text(isSearchingMap ? "正在搜索…" : (mapQuery.isEmpty ? "输入地点后可快速跳到附近" : "没有找到匹配的地点"))
                .font(.caption)
                .foregroundStyle(Color.lumenInkSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, LumenSpacing.lg)
                .padding(.bottom, LumenSpacing.sm)
        } else {
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(Array(mapResults.enumerated()), id: \.offset) { index, place in
                        Button {
                            jumpTo(place)
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(place.name)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(Color.lumenInk)
                                if !place.address.isEmpty {
                                    Text(place.address)
                                        .font(.caption)
                                        .foregroundStyle(Color.lumenInkSecondary)
                                        .lineLimit(1)
                                }
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.vertical, 8)
                        }
                        .buttonStyle(.plain)
                        if index < mapResults.count - 1 {
                            LumenHairline(leading: 0)
                        }
                    }
                }
                .padding(.horizontal, LumenSpacing.lg)
            }
            .frame(maxHeight: 180)
        }
    }

    private func jumpTo(_ place: TripPlace) {
        guard let coordinate = place.coordinate else { return }
        jumpCoordinate = coordinate
        jumpGeneration += 1
        center = coordinate
        if name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            name = place.name
        }
        mapQuery = ""
        mapResults = []
        searchFocused = false
    }

    @MainActor
    private func searchMapPlaces() async {
        mapSearchGeneration += 1
        let generation = mapSearchGeneration
        let trimmed = mapQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            mapResults = []
            isSearchingMap = false
            return
        }
        isSearchingMap = true
        try? await Task.sleep(nanoseconds: 280_000_000)
        guard generation == mapSearchGeneration, !Task.isCancelled else { return }
        let found = await TripPlaceSearchService.searchAnyPlaces(trimmed, around: center)
        guard generation == mapSearchGeneration, !Task.isCancelled else { return }
        mapResults = found
        isSearchingMap = false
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

private struct TripMapPinMarker: View {
    var isLifted: Bool

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                Circle()
                    .fill(Color.lumenAccent)
                    .frame(width: 28, height: 28)
                Circle()
                    .fill(Color.white)
                    .frame(width: 10, height: 10)
            }
            TripMapPinNeedle()
                .fill(Color.lumenAccent)
                .frame(width: 12, height: 16)
            Ellipse()
                .fill(Color.black.opacity(isLifted ? 0.10 : 0.22))
                .frame(width: isLifted ? 10 : 14, height: 5)
                .offset(y: isLifted ? 8 : 1)
        }
        .offset(y: isLifted ? -28 : -18)
        .shadow(color: .black.opacity(0.22), radius: isLifted ? 8 : 4, y: 2)
        .animation(.spring(response: 0.22, dampingFraction: 0.78), value: isLifted)
        .accessibilityHidden(true)
    }
}

private struct TripMapPinNeedle: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: rect.midX, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.minX, y: rect.minY))
        path.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        path.closeSubpath()
        return path
    }
}

// MARK: - UIKit map

private struct TripMapPickerRepresentable: UIViewRepresentable {
    let initialCoordinate: CLLocationCoordinate2D
    @Binding var center: CLLocationCoordinate2D
    var jumpCoordinate: CLLocationCoordinate2D?
    var jumpGeneration: Int
    @Binding var isDragging: Bool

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

    func updateUIView(_ uiView: MKMapView, context: Context) {
        context.coordinator.center = $center
        context.coordinator.isDragging = $isDragging
        guard jumpGeneration != context.coordinator.appliedJumpGeneration else { return }
        context.coordinator.appliedJumpGeneration = jumpGeneration
        guard let jump = jumpCoordinate else { return }
        uiView.setRegion(
            MKCoordinateRegion(
                center: jump,
                span: MKCoordinateSpan(latitudeDelta: 0.02, longitudeDelta: 0.02)
            ),
            animated: true
        )
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(center: $center, isDragging: $isDragging)
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var center: Binding<CLLocationCoordinate2D>
        var isDragging: Binding<Bool>
        var appliedJumpGeneration = 0

        init(center: Binding<CLLocationCoordinate2D>, isDragging: Binding<Bool>) {
            self.center = center
            self.isDragging = isDragging
        }

        func mapViewDidChangeVisibleRegion(_ mapView: MKMapView) {
            center.wrappedValue = mapView.centerCoordinate
        }

        func mapView(_ mapView: MKMapView, regionWillChangeAnimated animated: Bool) {
            isDragging.wrappedValue = true
        }

        func mapView(_ mapView: MKMapView, regionDidChangeAnimated animated: Bool) {
            center.wrappedValue = mapView.centerCoordinate
            isDragging.wrappedValue = false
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

    static func searchRegions(_ query: String) async -> [TripSearchRegion] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var regions: [TripSearchRegion] = []
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.resultTypes = .address
        request.region = MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: 20, longitude: 0),
            span: MKCoordinateSpan(latitudeDelta: 140, longitudeDelta: 360)
        )
        if let response = try? await MKLocalSearch(request: request).start() {
            for item in response.mapItems {
                if let region = administrativeRegion(from: item) {
                    regions.append(region)
                }
            }
        }

        let geocoded = await geocodePlacemarks(trimmed)
        for placemark in geocoded {
            if let region = administrativeRegion(from: placemark) {
                regions.append(region)
            }
        }

        return dedupe(regions)
    }

    static func searchAnyPlaces(_ query: String, around coordinate: CLLocationCoordinate2D) async -> [TripPlace] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = trimmed
        request.resultTypes = [.pointOfInterest, .address]
        request.region = MKCoordinateRegion(
            center: coordinate,
            latitudinalMeters: 4_000_000,
            longitudinalMeters: 4_000_000
        )
        var places: [TripPlace] = []
        if let response = try? await MKLocalSearch(request: request).start() {
            places.append(contentsOf: response.mapItems.map { place(from: $0) })
        }
        if places.isEmpty {
            let geocoded = await geocodePlacemarks(trimmed)
            for placemark in geocoded {
                guard let location = placemark.location else { continue }
                let name = placemark.name
                    ?? placemark.locality
                    ?? placemark.administrativeArea
                    ?? placemark.country
                    ?? trimmed
                places.append(
                    TripPlace(
                        name: name,
                        address: [
                            placemark.locality,
                            placemark.administrativeArea,
                            placemark.country
                        ].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", "),
                        latitude: location.coordinate.latitude,
                        longitude: location.coordinate.longitude,
                        city: placemark.locality ?? ""
                    )
                )
            }
        }
        return places
    }

    private static func geocodePlacemarks(_ query: String) async -> [CLPlacemark] {
        await withCheckedContinuation { continuation in
            CLGeocoder().geocodeAddressString(query) { placemarks, _ in
                continuation.resume(returning: placemarks ?? [])
            }
        }
    }

    private static func administrativeRegion(from item: MKMapItem) -> TripSearchRegion? {
        administrativeRegion(from: item.placemark, fallbackName: item.name)
    }

    private static func administrativeRegion(from placemark: CLPlacemark, fallbackName: String? = nil) -> TripSearchRegion? {
        let street = (placemark.thoroughfare ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if !street.isEmpty { return nil }

        let name = [
            fallbackName,
            placemark.name,
            placemark.subLocality,
            placemark.locality,
            placemark.subAdministrativeArea,
            placemark.administrativeArea,
            placemark.country
        ]
        .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
        .first { !$0.isEmpty }
        guard let name, let coordinate = placemark.location?.coordinate ?? optionalCoordinate(placemark) else {
            return nil
        }

        let subtitle = [
            placemark.locality,
            placemark.subAdministrativeArea,
            placemark.administrativeArea,
            placemark.country
        ]
        .compactMap { $0 }
        .filter { !$0.isEmpty && $0 != name }
        .reduce(into: [String]()) { result, part in
            if !result.contains(part) { result.append(part) }
        }
        .joined(separator: " · ")

        return TripSearchRegion(
            name: name,
            subtitle: subtitle,
            latitude: coordinate.latitude,
            longitude: coordinate.longitude
        )
    }

    private static func optionalCoordinate(_ placemark: CLPlacemark) -> CLLocationCoordinate2D? {
        placemark.location?.coordinate
    }

    private static func dedupe(_ regions: [TripSearchRegion]) -> [TripSearchRegion] {
        var seen = Set<String>()
        var result: [TripSearchRegion] = []
        for region in regions {
            let key = "\(region.name.lowercased())|\(String(format: "%.2f", region.latitude))|\(String(format: "%.2f", region.longitude))"
            if seen.insert(key).inserted {
                result.append(region)
            }
        }
        return result
    }
}
