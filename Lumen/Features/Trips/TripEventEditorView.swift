import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import UIKit
import CoreLocation
import Foundation

struct TripEventEditorView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(ToastCenter.self) private var toast

    let trip: Trip
    let kindInfo: TripEventKindInfo
    let editing: TripEvent?
    var onFinish: (() -> Void)?

    @State private var title: String
    @State private var startDate: Date
    @State private var startMinute: Int
    @State private var endDate: Date
    @State private var endMinute: Int
    @State private var isAllDay: Bool
    @State private var location: TripPlace
    @State private var details: TripDetails
    @State private var priceItems: [TripPriceItem]
    @State private var currencyCode: String
    @State private var photoFileNames: [String]
    @State private var badgeFileName: String
    @State private var badgeItem: PhotosPickerItem?
    @State private var attachmentNames: [String]
    @State private var linkURL: String
    @State private var notes: String
    @State private var placeTarget: PlaceTarget?
    @State private var directoryTarget: DirectoryPickerTarget?
    @State private var photoItems: [PhotosPickerItem] = []
    @State private var showFileImporter = false
    @State private var importError = ""
    @State private var tripCenterCoordinate: CLLocationCoordinate2D?

    private let originalPhotoFileNames: [String]
    private let originalBadgeFileName: String
    private let originalAttachmentNames: [String]

    private enum PlaceTarget: String, Identifiable {
        case location
        case origin
        case destination

        var id: String { rawValue }
    }

    private enum DirectoryPickerTarget: Identifiable {
        case airline
        case flightOrigin
        case flightDestination
        case stopover
        case legOrigin(String)
        case legDestination(String)

        var id: String {
            switch self {
            case .airline: return "airline"
            case .flightOrigin: return "flight-origin"
            case .flightDestination: return "flight-destination"
            case .stopover: return "stopover"
            case .legOrigin(let id): return "leg-origin-\(id)"
            case .legDestination(let id): return "leg-destination-\(id)"
            }
        }
    }

    init(trip: Trip, kindInfo: TripEventKindInfo, editing: TripEvent? = nil, onFinish: (() -> Void)? = nil) {
        self.trip = trip
        self.kindInfo = kindInfo
        self.editing = editing
        self.onFinish = onFinish
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        let inTrip = editing?.startDate
            ?? min(max(today, calendar.startOfDay(for: trip.startDate)), calendar.startOfDay(for: trip.endDate))
        _title = State(initialValue: editing?.title ?? "")
        _startDate = State(initialValue: inTrip)
        _startMinute = State(initialValue: editing?.startMinute ?? 9 * 60)
        _endDate = State(initialValue: editing?.endDate ?? inTrip)
        _endMinute = State(initialValue: editing?.endMinute ?? 10 * 60)
        _isAllDay = State(initialValue: editing?.isAllDay ?? false)
        _location = State(initialValue: editing?.place ?? TripPlace())
        _details = State(initialValue: editing?.details ?? TripDetails())
        _priceItems = State(initialValue: editing?.priceItems ?? [])
        _currencyCode = State(initialValue: editing?.currencyCode ?? "CNY")
        _photoFileNames = State(initialValue: editing?.photoFileNames ?? [])
        _badgeFileName = State(initialValue: editing?.badgeFileName ?? "")
        _attachmentNames = State(initialValue: editing?.attachmentNames ?? [])
        _linkURL = State(initialValue: editing?.linkURL ?? "")
        _notes = State(initialValue: editing?.notes ?? "")
        originalPhotoFileNames = editing?.photoFileNames ?? []
        originalBadgeFileName = editing?.badgeFileName ?? ""
        originalAttachmentNames = editing?.attachmentNames ?? []
    }

    private var isFlight: Bool { kindInfo.rawValue == "flight" }
    private var isTrain: Bool { kindInfo.rawValue == "train" }
    private var isFerry: Bool { kindInfo.rawValue == "ferry" }
    private var isCar: Bool { kindInfo.rawValue == "car" || kindInfo.rawValue == "rentalCar" || kindInfo.rawValue == "pickup" }
    private var isStay: Bool { kindInfo.category == .stay }
    private var isFood: Bool { kindInfo.category == .food }
    private var usesEndpoints: Bool { isTrain || isFerry || isCar }

    private var calendar: Calendar { Calendar.current }

    private var defaultSearchRadiusMeters: Double {
        let prefs = (try? context.fetch(FetchDescriptor<AppPreferences>()))?.first
        return prefs?.tripDefaultSearchRadiusMeters ?? 10_000
    }

    private var startDateTime: Date {
        calendar.date(
            byAdding: .minute,
            value: isAllDay ? 0 : startMinute,
            to: calendar.startOfDay(for: startDate)
        ) ?? startDate
    }

    private var endDateTime: Date {
        calendar.date(
            byAdding: .minute,
            value: isAllDay ? 24 * 60 : endMinute,
            to: calendar.startOfDay(for: endDate)
        ) ?? endDate
    }

    private var durationMinutes: Int {
        max(Int(endDateTime.timeIntervalSince(startDateTime) / 60), 0)
    }

    private var durationLabel: String {
        if isAllDay {
            let days = max(
                (calendar.dateComponents(
                    [.day],
                    from: calendar.startOfDay(for: startDate),
                    to: calendar.startOfDay(for: endDate)
                ).day ?? 0) + 1,
                1
            )
            return "共 \(days) 天"
        }
        let hours = durationMinutes / 60
        let minutes = durationMinutes % 60
        if hours > 0 { return minutes > 0 ? "\(hours) 小时 \(minutes) 分" : "\(hours) 小时" }
        return "\(minutes) 分钟"
    }

    private var canSave: Bool {
        if isAllDay {
            return calendar.startOfDay(for: endDate) >= calendar.startOfDay(for: startDate)
        }
        return endDateTime > startDateTime
    }

    private var priceTotalText: String {
        let total = priceItems.reduce(0) { $0 + max($1.amount, 0) }
        return "\(currencyCode) \(String(format: "%.2f", total))"
    }

    private var startLabel: String {
        if isFlight { return details.stopMode == "stopover" ? "第一段起飞" : "起飞" }
        if isStay { return "入住" }
        if isTrain { return "发车" }
        if isFerry { return "开航" }
        if isCar { return "出发" }
        return "开始"
    }

    private var endLabel: String {
        if isFlight { return details.stopMode == "stopover" ? "第一段到达" : "到达" }
        if isStay { return "退房" }
        if isTrain { return "到达" }
        if isFerry { return "到港" }
        if isCar { return "到达" }
        return "结束"
    }

    var body: some View {
        Form {
            basicSection
            locationSection
            endpointLocationSection
            badgeSection
            timeSection
            typeSpecificSections
            priceSection
            mediaSection
            linkAndNotesSection
        }
        .scrollContentBackground(.hidden)
        .background(LumenBackground())
        .navigationTitle(editing == nil ? "添加\(kindInfo.title)" : "编辑\(kindInfo.title)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("取消") { dismiss() }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("保存", action: save)
                    .disabled(!canSave)
            }
        }
        .onChange(of: isAllDay) { _, newValue in
            if newValue {
                startMinute = 0
                endMinute = 24 * 60
                if endDate < startDate { endDate = startDate }
            } else {
                startMinute = min(startMinute, 23 * 60 + 59)
                endMinute = min(startMinute + 60, 23 * 60 + 59)
                if endDate < startDate { endDate = startDate }
            }
        }
        .onChange(of: startDate) { oldValue, _ in
            guard !isAllDay else {
                if endDate < startDate { endDate = startDate }
                return
            }
            let oldStart = calendar.date(byAdding: .minute, value: startMinute, to: calendar.startOfDay(for: oldValue)) ?? oldValue
            preserveDuration(from: oldStart)
        }
        .onChange(of: startMinute) { oldValue, _ in
            guard !isAllDay else { return }
            let oldStart = calendar.date(byAdding: .minute, value: oldValue, to: calendar.startOfDay(for: startDate)) ?? startDate
            preserveDuration(from: oldStart)
        }
        .onChange(of: details.stopMode) { _, newValue in
            if newValue == "transfer", details.flightLegs.isEmpty {
                details.flightLegs.append(TripFlightLeg())
            }
            if newValue != "stopover" {
                details.stopover = TripPlace()
            }
        }
        .sheet(item: $placeTarget) { target in
            NavigationStack {
                TripPlacePickerView(
                    title: placeSheetTitle(target),
                    kindInfo: target == .location ? kindInfo : TripEventCatalog.endpoint,
                    initialCoordinate: placeSheetInitialCoordinate(target),
                    defaultRadiusMeters: defaultSearchRadiusMeters
                ) { place in
                    applyPlace(place, to: target)
                }
            }
        }
        .sheet(item: $directoryTarget) { target in
            directoryPicker(for: target)
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            handleImport(result)
        }
        .onChange(of: photoItems) { _, items in
            loadPhotos(items)
        }
        .onChange(of: badgeItem) { _, item in
            loadBadge(item)
        }
        .alert("无法添加文件", isPresented: Binding(
            get: { !importError.isEmpty },
            set: { if !$0 { importError = "" } }
        )) {
            Button("好", role: .cancel) { importError = "" }
        } message: {
            Text(importError)
        }
        .task {
            guard tripCenterCoordinate == nil else { return }
            let destination = trip.destinationName.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !destination.isEmpty else { return }
            if let coordinate = await TripPlaceSearchService.geocode(destination) {
                await MainActor.run { tripCenterCoordinate = coordinate }
            }
        }
    }

    // MARK: Basic

    private var basicSection: some View {
        Section("基本信息") {
            TextField("标题", text: $title, prompt: Text(kindInfo.title))
            if isStay {
                Text("入住至退房之间的日期会自动作为本次住宿的起止时间。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
            }
        }
    }

    // MARK: Time

    private var timeSection: some View {
        Section {
            Toggle("全天", isOn: $isAllDay)
            DatePicker("开始日期", selection: $startDate, displayedComponents: .date)
            if !isAllDay {
                DatePicker(
                    startLabel,
                    selection: Binding(
                        get: { TimeFields.date(forMinute: startMinute) },
                        set: { startMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
            }
            DatePicker("结束日期", selection: $endDate, displayedComponents: .date)
            if !isAllDay {
                DatePicker(
                    endLabel,
                    selection: Binding(
                        get: { TimeFields.date(forMinute: min(endMinute, 23 * 60 + 59)) },
                        set: { endMinute = TimeFields.minute(from: $0) }
                    ),
                    displayedComponents: .hourAndMinute
                )
                Menu {
                    ForEach([30, 60, 120, 180, 240, 480, 1_440], id: \.self) { minutes in
                        Button(minutes >= 1_440 ? "1 天" : "\(minutes) 分钟") {
                            setDuration(minutes)
                        }
                    }
                } label: {
                    LabeledContent("持续时间", value: durationLabel)
                }
            } else {
                LabeledContent("持续时间", value: durationLabel)
            }
            if !canSave {
                Label("结束时间需要晚于开始时间", systemImage: "exclamationmark.triangle")
                    .font(.caption)
                    .foregroundStyle(Color.lumenCoral)
            }
        } header: {
            Text("时间")
        } footer: {
            Text("修改开始时间时会自动顺延结束时间，保持当前时长；也可以从“持续时间”菜单快速设置。")
        }
    }

    // MARK: Type-specific sections

    @ViewBuilder
    private var typeSpecificSections: some View {
        if isFlight {
            flightSection
        } else if isTrain || isFerry || isCar {
            transportSection
        } else if isStay {
            staySection
        } else if isFood {
            foodSection
        } else {
            genericBookingSection
        }
    }

    private var flightSection: some View {
        Section {
            HStack(spacing: LumenSpacing.sm) {
                Button {
                    directoryTarget = .airline
                } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("航空公司")
                            .font(.caption2)
                            .foregroundStyle(Color.lumenInkTertiary)
                        Text(details.airlineName.isEmpty ? "选择" : details.airlineName)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(details.airlineName.isEmpty ? Color.lumenAccent : Color.lumenInk)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(.plain)
                Divider()
                TextField("航班号", text: $details.flightNumber)
                    .textInputAutocapitalization(.characters)
                    .frame(maxWidth: .infinity)
            }

            Toggle("经停或中转", isOn: Binding(
                get: { details.stopMode != "none" },
                set: { enabled in
                    details.stopMode = enabled ? (details.stopMode == "none" ? "stopover" : details.stopMode) : "none"
                    if !enabled {
                        details.stopover = TripPlace()
                        details.flightLegs = []
                    }
                }
            ))
            if details.stopMode != "none" {
                Picker("方式", selection: $details.stopMode) {
                    Text("经停").tag("stopover")
                    Text("中转").tag("transfer")
                }
                .pickerStyle(.segmented)
            }

            if details.stopMode == "stopover" {
                airportButton(title: "经停机场", place: details.stopover, target: .stopover)
                DatePicker(
                    "第二段起飞",
                    selection: optionalDateBinding(\.stopoverDepartureAt, fallback: endDateTime),
                    displayedComponents: [.date, .hourAndMinute]
                )
                DatePicker(
                    "第二段到达",
                    selection: optionalDateBinding(\.stopoverArrivalAt, fallback: endDateTime),
                    displayedComponents: [.date, .hourAndMinute]
                )
            }

            if details.stopMode == "transfer" {
                ForEach($details.flightLegs) { $leg in
                    VStack(alignment: .leading, spacing: LumenSpacing.sm) {
                        HStack {
                            TextField("航班号", text: $leg.flightNumber)
                            TextField("航空公司", text: $leg.airlineName)
                                .frame(maxWidth: .infinity)
                        }
                        airportButton(title: "起飞机场", place: leg.origin, target: .legOrigin(leg.id))
                        airportButton(title: "到达机场", place: leg.destination, target: .legDestination(leg.id))
                        DatePicker(
                            "起飞",
                            selection: legDateBinding(id: leg.id, keyPath: \.departureAt, fallback: startDateTime),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        DatePicker(
                            "到达",
                            selection: legDateBinding(id: leg.id, keyPath: \.arrivalAt, fallback: endDateTime),
                            displayedComponents: [.date, .hourAndMinute]
                        )
                        Button(role: .destructive) {
                            details.flightLegs.removeAll { $0.id == leg.id }
                        } label: {
                            Label("删除航段", systemImage: "trash")
                                .font(.caption)
                        }
                    }
                    .padding(.vertical, 4)
                }
                Button {
                    details.flightLegs.append(TripFlightLeg())
                } label: {
                    Label("添加航段", systemImage: "plus.circle")
                }
            }

            TextField("登机口（可选）", text: $details.gate)
            TextField("值机柜台（可选）", text: $details.checkInCounter)
            TextField("座位（可选）", text: $details.seat)
        } header: {
            Text("航班信息")
        } footer: {
            Text("机场来自内置 OurAirports 数据，含经纬度；选择起降机场后可自动计算航程距离。")
        }
    }

    @ViewBuilder
    private var endpointLocationSection: some View {
        if isFlight {
            Section {
                airportButton(title: "起飞机场", place: details.origin, target: .flightOrigin)
                airportButton(title: "到达机场", place: details.destination, target: .flightDestination)
                if let distance = AirportDirectory.distanceKm(from: details.origin, to: details.destination) {
                    LabeledContent("航程距离") {
                        Text(String(format: "%.0f km", distance))
                            .monospacedDigit()
                    }
                }
            } header: {
                Text("机场")
            }
        } else if usesEndpoints {
            endpointSection
        }
    }

    @ViewBuilder
    private var endpointSection: some View {
        Section("路线") {
            placeButton(title: "出发站/地点", place: details.origin, target: .origin)
            placeButton(title: "到达站/地点", place: details.destination, target: .destination)
            if let distance = AirportDirectory.distanceKm(from: details.origin, to: details.destination) {
                LabeledContent("距离") {
                    Text(String(format: "%.0f km", distance))
                        .monospacedDigit()
                }
            }
        }
    }

    @ViewBuilder
    private var transportSection: some View {
        Section("交通信息") {
            if isTrain {
                TextField("车次", text: $details.trainNumber)
                TextField("车厢", text: $details.coach)
                TextField("站台", text: $details.platform)
            } else if isFerry {
                TextField("船公司", text: $details.company)
                TextField("船名", text: $details.vessel)
                TextField("舱位", text: $details.cabin)
            } else {
                TextField("租车/接送公司", text: $details.company)
                TextField("车型", text: $details.carModel)
            }
        }
    }

    private var staySection: some View {
        Section("住宿信息") {
            TextField("房型", text: $details.roomType)
            TextField("确认号", text: $details.confirmation)
            LabeledContent("住宿晚数", value: "\(max(durationMinutes / 1_440, 1)) 晚")
        }
    }

    private var foodSection: some View {
        Section("用餐信息") {
            TextField("菜系/特色", text: $details.cuisine)
            Stepper(value: $details.partySize, in: 1...50) {
                LabeledContent("人数", value: "\(details.partySize) 人")
            }
            TextField("预订人", text: $details.reservationName)
            TextField("确认号", text: $details.confirmation)
        }
    }

    private var genericBookingSection: some View {
        Section("预订信息") {
            TextField("票种/参与方式", text: $details.ticketType)
            TextField("确认号", text: $details.confirmation)
            TextField("预订链接", text: $details.bookingURL)
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
        }
    }

    // MARK: Badge

    private var badgeSection: some View {
        Section {
            HStack(spacing: LumenSpacing.md) {
                eventTypeIconPreview
                if !badgeFileName.isEmpty {
                    TripEventPhotoView(fileName: badgeFileName)
                        .frame(width: 36, height: 36)
                        .clipShape(Circle())
                        .overlay(Circle().strokeBorder(Color.lumenHairline, lineWidth: 0.5))
                }
                Spacer(minLength: 0)
                PhotosPicker(selection: $badgeItem, matching: .images) {
                    Text(badgeFileName.isEmpty ? "添加圆形图片" : "更换圆形图片")
                }
            }
            if !badgeFileName.isEmpty {
                Button("移除圆形图片", role: .destructive) {
                    badgeFileName = ""
                    badgeItem = nil
                }
                .font(.caption)
            }
        } header: {
            Text("事件标识")
        } footer: {
            Text("圆形图片会和事件类型图标并列显示。不添加时，规划页只显示圆角矩形图标。")
        }
    }

    private var eventTypeIconPreview: some View {
        Image(systemName: kindInfo.symbol)
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Color.lumenAccentDeep(kindInfo.accentKey))
            .frame(width: 36, height: 36)
            .background(
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .fill(Color.lumenAccentSoft(kindInfo.accentKey))
            )
    }

    // MARK: Location

    private var locationSection: some View {
        Section("地点") {
            Button {
                placeTarget = .location
            } label: {
                HStack(alignment: .top, spacing: LumenSpacing.md) {
                    Image(systemName: "mappin.and.ellipse")
                        .foregroundStyle(Color.lumenAccent)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(location.isEmpty ? "选择地点" : location.name)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Color.lumenInk)
                        if !location.displayAddress.isEmpty {
                            Text(location.displayAddress)
                                .font(.caption)
                                .foregroundStyle(Color.lumenInkSecondary)
                                .multilineTextAlignment(.leading)
                        }
                        if !location.phone.isEmpty || !location.website.isEmpty {
                            Text([location.phone, location.website].filter { !$0.isEmpty }.joined(separator: " · "))
                                .font(.caption2)
                                .foregroundStyle(Color.lumenInkTertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Color.lumenInkTertiary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if !location.isEmpty {
                Button("清除地点", role: .destructive) {
                    location = TripPlace()
                }
                .font(.caption)
            }
        }
    }

    // MARK: Price

    private var priceSection: some View {
        Section("费用") {
            ForEach($priceItems) { $item in
                HStack(spacing: LumenSpacing.sm) {
                    TextField("费用项目", text: $item.title)
                    TextField("金额", value: $item.amount, format: .number)
                        .keyboardType(.decimalPad)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 90)
                    Button(role: .destructive) {
                        priceItems.removeAll { $0.id == item.id }
                    } label: {
                        Image(systemName: "minus.circle")
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                priceItems.append(TripPriceItem())
            } label: {
                Label("添加费用项目", systemImage: "plus.circle")
            }
            Picker("币种", selection: $currencyCode) {
                ForEach(["CNY", "USD", "EUR", "JPY", "GBP", "HKD", "AUD", "CAD", "SGD", "THB", "KRW"], id: \.self) { code in
                    Text(code).tag(code)
                }
            }
            LabeledContent("合计") {
                Text(priceTotalText)
                    .font(.subheadline.weight(.semibold))
                    .monospacedDigit()
            }
        }
    }

    // MARK: Media

    private var mediaSection: some View {
        Section {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: LumenSpacing.sm) {
                    ForEach(photoFileNames, id: \.self) { name in
                        ZStack(alignment: .topTrailing) {
                            TripEventPhotoView(fileName: name)
                                .frame(width: 76, height: 76)
                                .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                            Button {
                                photoFileNames.removeAll { $0 == name }
                            } label: {
                                Image(systemName: "xmark.circle.fill")
                                    .font(.system(size: 18))
                                    .foregroundStyle(.white, Color.lumenCoral)
                            }
                            .buttonStyle(.plain)
                            .offset(x: 5, y: -5)
                        }
                    }
                }
                .padding(.vertical, 6)
            }
            PhotosPicker(selection: $photoItems, maxSelectionCount: 6, matching: .images) {
                Label("添加照片", systemImage: "photo.on.rectangle")
            }

            ForEach(attachmentNames, id: \.self) { name in
                HStack(spacing: LumenSpacing.sm) {
                    Image(systemName: "paperclip")
                        .foregroundStyle(Color.lumenAccent)
                    Text(name)
                        .font(.caption)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button(role: .destructive) {
                        attachmentNames.removeAll { $0 == name }
                    } label: {
                        Image(systemName: "trash")
                            .font(.caption)
                    }
                    .buttonStyle(.plain)
                }
            }
            Button {
                showFileImporter = true
            } label: {
                Label("添加文件", systemImage: "folder.badge.plus")
            }
        } header: {
            Text("照片与文件")
        } footer: {
            Text("照片和文件都保存在本机，不参与云同步。")
        }
    }

    private var linkAndNotesSection: some View {
        Section("链接与备注") {
            TextField("链接", text: $linkURL, prompt: Text("https://"))
                .textInputAutocapitalization(.never)
                .keyboardType(.URL)
            TextField("备注", text: $notes, axis: .vertical)
                .lineLimit(3...6)
        }
    }

    // MARK: Rows / pickers

    private func airportButton(title: String, place: TripPlace, target: DirectoryPickerTarget) -> some View {
        Button {
            directoryTarget = target
        } label: {
            HStack(spacing: LumenSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(place.isEmpty ? "选择机场" : place.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(place.isEmpty ? Color.lumenAccent : Color.lumenInk)
                        .lineLimit(1)
                    if !place.code.isEmpty {
                        Text(place.code)
                            .font(.caption2.weight(.bold))
                            .foregroundStyle(Color.lumenInkSecondary)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .buttonStyle(.plain)
    }

    private func placeButton(title: String, place: TripPlace, target: PlaceTarget) -> some View {
        Button {
            placeTarget = target
        } label: {
            HStack(spacing: LumenSpacing.md) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.caption2)
                        .foregroundStyle(Color.lumenInkTertiary)
                    Text(place.isEmpty ? "选择地点" : place.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(place.isEmpty ? Color.lumenAccent : Color.lumenInk)
                        .lineLimit(1)
                    if !place.displayAddress.isEmpty {
                        Text(place.displayAddress)
                            .font(.caption)
                            .foregroundStyle(Color.lumenInkSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Color.lumenInkTertiary)
            }
        }
        .buttonStyle(.plain)
    }

    @ViewBuilder
    private func directoryPicker(for target: DirectoryPickerTarget) -> some View {
        switch target {
        case .airline:
            NavigationStack {
                AirlinePickerView { airline in
                    details.airlineCode = airline.code
                    details.airlineName = airline.localizedName
                }
            }
        case .flightOrigin:
            NavigationStack {
                AirportPickerView { airport in
                    details.origin = airport.place
                    if location.isEmpty { location = airport.place }
                }
            }
        case .flightDestination:
            NavigationStack {
                AirportPickerView { airport in
                    details.destination = airport.place
                }
            }
        case .stopover:
            NavigationStack {
                AirportPickerView { airport in
                    details.stopover = airport.place
                }
            }
        case .legOrigin(let id):
            NavigationStack {
                AirportPickerView { airport in
                    if let index = details.flightLegs.firstIndex(where: { $0.id == id }) {
                        details.flightLegs[index].origin = airport.place
                    }
                }
            }
        case .legDestination(let id):
            NavigationStack {
                AirportPickerView { airport in
                    if let index = details.flightLegs.firstIndex(where: { $0.id == id }) {
                        details.flightLegs[index].destination = airport.place
                    }
                }
            }
        }
    }

    private func placeSheetTitle(_ target: PlaceTarget) -> String {
        switch target {
        case .location: return "选择地点"
        case .origin: return "选择出发地点"
        case .destination: return "选择到达地点"
        }
    }

    private func placeSheetInitialCoordinate(_ target: PlaceTarget) -> CLLocationCoordinate2D? {
        switch target {
        case .location: return location.coordinate ?? tripCenterCoordinate
        case .origin: return details.origin.coordinate ?? tripCenterCoordinate
        case .destination: return details.destination.coordinate ?? tripCenterCoordinate
        }
    }

    private func applyPlace(_ place: TripPlace, to target: PlaceTarget) {
        switch target {
        case .location:
            location = place
            fillTitleFromMapPlaceIfNeeded(place)
        case .origin:
            details.origin = place
            fillTitleFromMapPlaceIfNeeded(place)
        case .destination:
            details.destination = place
            fillTitleFromMapPlaceIfNeeded(place)
        }
    }

    private func fillTitleFromMapPlaceIfNeeded(_ place: TripPlace) {
        guard place.category == "地图选点" else { return }
        let typed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard typed.isEmpty else { return }
        let placeName = place.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !placeName.isEmpty else { return }
        title = placeName
    }

    // MARK: Bindings / time

    private func optionalDateBinding(
        _ keyPath: WritableKeyPath<TripDetails, Date?>,
        fallback: Date
    ) -> Binding<Date> {
        Binding(
            get: { details[keyPath: keyPath] ?? fallback },
            set: { details[keyPath: keyPath] = $0 }
        )
    }

    private func legDateBinding(
        id: String,
        keyPath: WritableKeyPath<TripFlightLeg, Date?>,
        fallback: Date
    ) -> Binding<Date> {
        Binding(
            get: {
                if let leg = details.flightLegs.first(where: { $0.id == id }) {
                    return leg[keyPath: keyPath] ?? fallback
                }
                return fallback
            },
            set: { newValue in
                guard let index = details.flightLegs.firstIndex(where: { $0.id == id }) else { return }
                details.flightLegs[index][keyPath: keyPath] = newValue
            }
        )
    }

    private func preserveDuration(from oldStart: Date) {
        let duration = max(endDateTime.timeIntervalSince(oldStart), 60)
        applyEndDate(startDateTime.addingTimeInterval(duration))
    }

    private func setDuration(_ minutes: Int) {
        applyEndDate(startDateTime.addingTimeInterval(Double(minutes) * 60))
    }

    private func applyEndDate(_ date: Date) {
        endDate = calendar.startOfDay(for: date)
        endMinute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
    }

    // MARK: Save

    private func save() {
        guard canSave else { return }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalTitle = cleanTitle.isEmpty ? kindInfo.title : cleanTitle
        var finalStartDate = calendar.startOfDay(for: startDate)
        var finalEndDate = calendar.startOfDay(for: endDate)
        var finalStartMinute = startMinute
        var finalEndMinute = endMinute
        if isAllDay {
            finalStartMinute = 0
            finalEndMinute = 24 * 60
            if finalEndDate < finalStartDate { finalEndDate = finalStartDate }
        } else if finalEndDate < finalStartDate {
            finalEndDate = finalStartDate
            finalEndMinute = min(finalStartMinute + 60, 24 * 60)
        }

        let target: TripEvent
        if let editing {
            target = editing
        } else {
            target = TripEvent(
                title: finalTitle,
                kind: kindInfo.kind,
                startDate: finalStartDate,
                startMinute: finalStartMinute,
                endDate: finalEndDate,
                endMinute: finalEndMinute,
                isAllDay: isAllDay,
                location: location,
                details: details,
                priceItems: priceItems,
                currencyCode: currencyCode,
                photoFileNames: photoFileNames,
                badgeFileName: badgeFileName,
                attachmentNames: attachmentNames,
                linkURL: linkURL.trimmingCharacters(in: .whitespacesAndNewlines),
                notes: notes.trimmingCharacters(in: .whitespacesAndNewlines),
                trip: trip
            )
            context.insert(target)
        }

        if editing != nil {
            target.title = finalTitle
            target.kind = kindInfo.kind
            target.startDate = finalStartDate
            target.startMinute = finalStartMinute
            target.endDate = finalEndDate
            target.endMinute = finalEndMinute
            target.isAllDay = isAllDay
            target.place = location
            target.details = details
            target.priceItems = priceItems
            target.currencyCode = currencyCode
            target.photoFileNames = photoFileNames
            target.badgeFileName = badgeFileName
            target.attachmentNames = attachmentNames
            target.linkURL = linkURL.trimmingCharacters(in: .whitespacesAndNewlines)
            target.notes = notes.trimmingCharacters(in: .whitespacesAndNewlines)
            target.updatedAt = .now
            for name in originalPhotoFileNames where !photoFileNames.contains(name) {
                LumenFiles.deleteTripPhoto(named: name)
            }
            if !originalBadgeFileName.isEmpty, originalBadgeFileName != badgeFileName {
                LumenFiles.deleteTripPhoto(named: originalBadgeFileName)
            }
            for name in originalAttachmentNames where !attachmentNames.contains(name) {
                LumenFiles.deleteResource(named: name)
            }
        }

        try? context.save()
        toast.show(editing == nil ? "已添加\(kindInfo.title)" : "已更新\(kindInfo.title)")
        if let onFinish {
            onFinish()
        } else {
            dismiss()
        }
    }

    // MARK: Photos / files

    private func loadBadge(_ item: PhotosPickerItem?) {
        guard let item else { return }
        Task {
            if let data = try? await item.loadTransferable(type: Data.self),
               let image = UIImage(data: data),
               let name = LumenFiles.saveTripPhoto(image) {
                await MainActor.run {
                    badgeFileName = name
                    badgeItem = nil
                }
            }
        }
    }

    private func loadPhotos(_ items: [PhotosPickerItem]) {
        guard !items.isEmpty else { return }
        Task {
            var newNames: [String] = []
            for item in items {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let image = UIImage(data: data),
                   let name = LumenFiles.saveTripPhoto(image) {
                    newNames.append(name)
                }
            }
            await MainActor.run {
                photoFileNames.append(contentsOf: newNames)
                photoItems = []
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            var failures = 0
            for url in urls {
                do {
                    let imported = try LumenFiles.importFile(from: url)
                    attachmentNames.append(imported.fileName)
                } catch {
                    failures += 1
                }
            }
            if failures > 0 {
                importError = "有 \(failures) 个文件未能添加，请确认文件可访问后重试。"
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }
}

struct TripEventPhotoView: View {
    let fileName: String

    var body: some View {
        Group {
            if let image = UIImage(contentsOfFile: LumenFiles.tripPhotoURL(fileName).path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.lumenSurface
                    Image(systemName: "photo")
                        .foregroundStyle(Color.lumenInkTertiary)
                }
            }
        }
    }
}
