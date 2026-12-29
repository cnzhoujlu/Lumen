import Foundation
import SwiftData
import MapKit
import CoreLocation

// MARK: - Trip lifecycle

enum TripStatus: String {
    case upcoming
    case active
    case completed

    var label: String {
        switch self {
        case .upcoming: return "即将出发"
        case .active: return "旅程中"
        case .completed: return "已结束"
        }
    }
}

// MARK: - Event catalog

enum TripCategory: String, CaseIterable, Identifiable {
    case transport
    case stay
    case food
    case arts
    case outdoor
    case work
    case services
    case health
    case shopping
    case lists
    case other

    var id: String { rawValue }

    var title: String {
        switch self {
        case .transport: return "交通"
        case .stay: return "住宿"
        case .food: return "美食与饮品"
        case .arts: return "艺术与娱乐"
        case .outdoor: return "户外与休闲"
        case .work: return "工作与学习"
        case .services: return "服务"
        case .health: return "健康"
        case .shopping: return "购物"
        case .lists: return "清单"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .transport: return "airplane"
        case .stay: return "bed.double"
        case .food: return "fork.knife"
        case .arts: return "mask"
        case .outdoor: return "leaf"
        case .work: return "book"
        case .services: return "wrench.and.screwdriver"
        case .health: return "cross.case"
        case .shopping: return "bag"
        case .lists: return "checklist"
        case .other: return "square.grid.2x2"
        }
    }

    var accentKey: String {
        switch self {
        case .transport: return "blue"
        case .stay: return "violet"
        case .food: return "amber"
        case .arts: return "coral"
        case .outdoor: return "mint"
        case .work: return "blue"
        case .services: return "blue"
        case .health: return "coral"
        case .shopping: return "amber"
        case .lists: return "violet"
        case .other: return "blue"
        }
    }
}

struct TripEventKind: Hashable, Identifiable {
    let rawValue: String
    var id: String { rawValue }
}

struct TripEventKindInfo: Identifiable {
    let rawValue: String
    let title: String
    let symbol: String
    let accentKey: String
    let category: TripCategory
    let poiCategory: MKPointOfInterestCategory?

    var id: String { rawValue }
    var kind: TripEventKind { TripEventKind(rawValue: rawValue) }
    var isList: Bool { category == .lists }
}

enum TripEventCatalog {
    static let infos: [TripEventKindInfo] = [
        // Transport
        TripEventKindInfo(rawValue: "flight", title: "飞机", symbol: "airplane", accentKey: "blue", category: .transport, poiCategory: .airport),
        TripEventKindInfo(rawValue: "train", title: "火车", symbol: "tram.fill", accentKey: "blue", category: .transport, poiCategory: .publicTransport),
        TripEventKindInfo(rawValue: "ferry", title: "轮渡", symbol: "ferry.fill", accentKey: "blue", category: .transport, poiCategory: .marina),
        TripEventKindInfo(rawValue: "car", title: "汽车", symbol: "car.fill", accentKey: "blue", category: .transport, poiCategory: nil),
        TripEventKindInfo(rawValue: "rentalCar", title: "租车", symbol: "car.2.fill", accentKey: "blue", category: .transport, poiCategory: .carRental),
        TripEventKindInfo(rawValue: "pickup", title: "接送", symbol: "figure.seated.seatbelt", accentKey: "blue", category: .transport, poiCategory: .airport),
        TripEventKindInfo(rawValue: "metro", title: "地铁", symbol: "tram", accentKey: "blue", category: .transport, poiCategory: .publicTransport),
        TripEventKindInfo(rawValue: "bus", title: "巴士", symbol: "bus.fill", accentKey: "blue", category: .transport, poiCategory: .publicTransport),
        TripEventKindInfo(rawValue: "route", title: "路线", symbol: "point.topleft.down.to.point.bottomright.curvepath", accentKey: "blue", category: .transport, poiCategory: nil),

        // Stay
        TripEventKindInfo(rawValue: "hotel", title: "住宿", symbol: "bed.double.fill", accentKey: "violet", category: .stay, poiCategory: .hotel),
        TripEventKindInfo(rawValue: "homestay", title: "民宿", symbol: "house.fill", accentKey: "violet", category: .stay, poiCategory: .hotel),
        TripEventKindInfo(rawValue: "camping", title: "露营地", symbol: "tent.fill", accentKey: "violet", category: .stay, poiCategory: .campground),
        TripEventKindInfo(rawValue: "hostel", title: "青旅", symbol: "bunk.bed.fill", accentKey: "violet", category: .stay, poiCategory: .hotel),

        // Food & drink
        TripEventKindInfo(rawValue: "restaurant", title: "餐厅", symbol: "fork.knife", accentKey: "amber", category: .food, poiCategory: .restaurant),
        TripEventKindInfo(rawValue: "cafe", title: "咖啡馆", symbol: "cup.and.saucer.fill", accentKey: "amber", category: .food, poiCategory: .cafe),
        TripEventKindInfo(rawValue: "bar", title: "酒吧与派对", symbol: "wineglass.fill", accentKey: "amber", category: .food, poiCategory: .nightlife),
        TripEventKindInfo(rawValue: "brewery", title: "啤酒厂", symbol: "mug.fill", accentKey: "amber", category: .food, poiCategory: .brewery),
        TripEventKindInfo(rawValue: "pizza", title: "披萨", symbol: "fork.knife.circle.fill", accentKey: "amber", category: .food, poiCategory: .restaurant),
        TripEventKindInfo(rawValue: "bakery", title: "面包店", symbol: "birthday.cake.fill", accentKey: "amber", category: .food, poiCategory: .bakery),
        TripEventKindInfo(rawValue: "winery", title: "酒庄", symbol: "wineglass", accentKey: "amber", category: .food, poiCategory: nil),
        TripEventKindInfo(rawValue: "foodMarket", title: "美食市集", symbol: "takeoutbag.and.cup.and.straw.fill", accentKey: "amber", category: .food, poiCategory: .foodMarket),

        // Arts & entertainment
        TripEventKindInfo(rawValue: "theater", title: "剧院", symbol: "theatermasks.fill", accentKey: "coral", category: .arts, poiCategory: .theater),
        TripEventKindInfo(rawValue: "museum", title: "博物馆", symbol: "building.columns.fill", accentKey: "coral", category: .arts, poiCategory: .museum),
        TripEventKindInfo(rawValue: "cinema", title: "电影院", symbol: "film.fill", accentKey: "coral", category: .arts, poiCategory: .movieTheater),
        TripEventKindInfo(rawValue: "concert", title: "音乐会", symbol: "music.note", accentKey: "coral", category: .arts, poiCategory: nil),
        TripEventKindInfo(rawValue: "nightlife", title: "夜生活", symbol: "moon.stars.fill", accentKey: "coral", category: .arts, poiCategory: .nightlife),
        TripEventKindInfo(rawValue: "themePark", title: "游乐园", symbol: "ferris.wheel", accentKey: "coral", category: .arts, poiCategory: .amusementPark),
        TripEventKindInfo(rawValue: "activity", title: "活动", symbol: "ticket.fill", accentKey: "coral", category: .arts, poiCategory: nil),
        TripEventKindInfo(rawValue: "tourism", title: "旅游", symbol: "map.fill", accentKey: "coral", category: .arts, poiCategory: nil),

        // Outdoor
        TripEventKindInfo(rawValue: "leisure", title: "休闲", symbol: "sparkles", accentKey: "mint", category: .outdoor, poiCategory: nil),
        TripEventKindInfo(rawValue: "park", title: "公园", symbol: "tree.fill", accentKey: "mint", category: .outdoor, poiCategory: .park),
        TripEventKindInfo(rawValue: "nationalPark", title: "国家公园", symbol: "tree.circle.fill", accentKey: "mint", category: .outdoor, poiCategory: .nationalPark),
        TripEventKindInfo(rawValue: "beach", title: "海滩", symbol: "beach.umbrella.fill", accentKey: "mint", category: .outdoor, poiCategory: .beach),
        TripEventKindInfo(rawValue: "hiking", title: "徒步", symbol: "figure.hiking", accentKey: "mint", category: .outdoor, poiCategory: nil),
        TripEventKindInfo(rawValue: "skiing", title: "滑雪", symbol: "figure.skiing.downhill", accentKey: "mint", category: .outdoor, poiCategory: nil),
        TripEventKindInfo(rawValue: "sports", title: "体育场与健身", symbol: "dumbbell.fill", accentKey: "mint", category: .outdoor, poiCategory: .fitnessCenter),

        // Work & study
        TripEventKindInfo(rawValue: "meeting", title: "会议", symbol: "person.3.fill", accentKey: "blue", category: .work, poiCategory: nil),
        TripEventKindInfo(rawValue: "library", title: "图书馆", symbol: "books.vertical.fill", accentKey: "blue", category: .work, poiCategory: .library),
        TripEventKindInfo(rawValue: "university", title: "大学", symbol: "graduationcap.fill", accentKey: "blue", category: .work, poiCategory: .university),
        TripEventKindInfo(rawValue: "school", title: "学校", symbol: "building.2.fill", accentKey: "blue", category: .work, poiCategory: .school),

        // Services
        TripEventKindInfo(rawValue: "atm", title: "ATM", symbol: "banknote.fill", accentKey: "blue", category: .services, poiCategory: .atm),
        TripEventKindInfo(rawValue: "parking", title: "停车场", symbol: "parkingsign.circle.fill", accentKey: "blue", category: .services, poiCategory: .parking),
        TripEventKindInfo(rawValue: "publicTransport", title: "公共交通", symbol: "bubble.left.and.bubble.right.fill", accentKey: "blue", category: .services, poiCategory: .publicTransport),
        TripEventKindInfo(rawValue: "gasStation", title: "加油站", symbol: "fuelpump.fill", accentKey: "blue", category: .services, poiCategory: .gasStation),
        TripEventKindInfo(rawValue: "carRepair", title: "汽车维修", symbol: "wrench.fill", accentKey: "blue", category: .services, poiCategory: nil),
        TripEventKindInfo(rawValue: "laundry", title: "洗衣店", symbol: "washer.fill", accentKey: "blue", category: .services, poiCategory: .laundry),
        TripEventKindInfo(rawValue: "fireStation", title: "消防站", symbol: "flame.fill", accentKey: "blue", category: .services, poiCategory: .fireStation),
        TripEventKindInfo(rawValue: "evCharging", title: "电动汽车充电站", symbol: "bolt.car.fill", accentKey: "blue", category: .services, poiCategory: .evCharger),
        TripEventKindInfo(rawValue: "marina", title: "码头", symbol: "ferry.fill", accentKey: "blue", category: .services, poiCategory: .marina),
        TripEventKindInfo(rawValue: "police", title: "警察局", symbol: "shield.fill", accentKey: "blue", category: .services, poiCategory: .police),
        TripEventKindInfo(rawValue: "postOffice", title: "邮局", symbol: "envelope.fill", accentKey: "blue", category: .services, poiCategory: .postOffice),
        TripEventKindInfo(rawValue: "bank", title: "银行", symbol: "building.columns.fill", accentKey: "blue", category: .services, poiCategory: .bank),

        // Health
        TripEventKindInfo(rawValue: "hospital", title: "医院", symbol: "cross.case.fill", accentKey: "coral", category: .health, poiCategory: .hospital),
        TripEventKindInfo(rawValue: "pharmacy", title: "药店", symbol: "pills.fill", accentKey: "coral", category: .health, poiCategory: .pharmacy),

        // Shopping
        TripEventKindInfo(rawValue: "shopping", title: "购物", symbol: "bag.fill", accentKey: "amber", category: .shopping, poiCategory: .store),
        TripEventKindInfo(rawValue: "market", title: "市场", symbol: "cart.fill", accentKey: "amber", category: .shopping, poiCategory: .foodMarket),
        TripEventKindInfo(rawValue: "souvenir", title: "纪念品", symbol: "gift.fill", accentKey: "amber", category: .shopping, poiCategory: .store),

        // Lists
        TripEventKindInfo(rawValue: "luggageList", title: "行李清单", symbol: "suitcase.fill", accentKey: "violet", category: .lists, poiCategory: nil),
        TripEventKindInfo(rawValue: "shoppingList", title: "购物清单", symbol: "cart.badge.plus", accentKey: "amber", category: .lists, poiCategory: nil),
        TripEventKindInfo(rawValue: "customList", title: "自定义清单", symbol: "checklist", accentKey: "blue", category: .lists, poiCategory: nil),

        // Other
        TripEventKindInfo(rawValue: "custom", title: "自定义", symbol: "square.grid.2x2", accentKey: "blue", category: .other, poiCategory: nil)
    ]

    static let custom = infos.first { $0.rawValue == "custom" } ?? infos.last!
    static let endpoint = TripEventKindInfo(
        rawValue: "endpoint",
        title: "地点",
        symbol: "mappin.and.ellipse",
        accentKey: "blue",
        category: .transport,
        poiCategory: nil
    )

    static func info(for kind: TripEventKind) -> TripEventKindInfo {
        infos.first { $0.rawValue == kind.rawValue } ?? custom
    }

    static func infos(in category: TripCategory) -> [TripEventKindInfo] {
        infos.filter { $0.category == category }
    }
}

enum TripEventKindAliases {
    static let flight = TripEventKind(rawValue: "flight")
    static let train = TripEventKind(rawValue: "train")
    static let ferry = TripEventKind(rawValue: "ferry")
    static let car = TripEventKind(rawValue: "car")
    static let rentalCar = TripEventKind(rawValue: "rentalCar")
    static let custom = TripEventKind(rawValue: "custom")
}

// MARK: - Codable value types

struct TripPlace: Codable, Hashable {
    var name: String = ""
    var address: String = ""
    var latitude: Double?
    var longitude: Double?
    var phone: String = ""
    var website: String = ""
    var category: String = ""
    var code: String = ""
    var city: String = ""

    var isEmpty: Bool {
        name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var coordinate: CLLocationCoordinate2D? {
        guard let latitude, let longitude else { return nil }
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var displayAddress: String {
        if !address.isEmpty { return address }
        return [city, name].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

struct TripFlightLeg: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var airlineCode: String = ""
    var airlineName: String = ""
    var flightNumber: String = ""
    var origin: TripPlace = TripPlace()
    var destination: TripPlace = TripPlace()
    var departureAt: Date?
    var arrivalAt: Date?
}

struct TripPriceItem: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var title: String = "费用"
    var amount: Double = 0
}

enum TripListFieldKind: String, CaseIterable, Identifiable, Codable {
    case text
    case link
    case location
    case image
    case file

    var id: String { rawValue }

    var title: String {
        switch self {
        case .text: return "文本"
        case .link: return "链接"
        case .location: return "位置"
        case .image: return "图片"
        case .file: return "文件"
        }
    }

    var symbol: String {
        switch self {
        case .text: return "text.alignleft"
        case .link: return "link"
        case .location: return "mappin.and.ellipse"
        case .image: return "photo"
        case .file: return "paperclip"
        }
    }
}

struct TripListField: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var kind: TripListFieldKind = .text
    var label: String = ""
    var value: String = ""
    var fileName: String = ""
}

struct TripListItem: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var name: String = ""
    var quantity: Int = 1
    var note: String = ""
    var imageFileName: String = ""
    var done: Bool = false
    var fields: [TripListField] = []
}

enum TripListStatus {
    case notStarted
    case inProgress
    case completed

    var title: String {
        switch self {
        case .notStarted: return "未开始"
        case .inProgress: return "进行中"
        case .completed: return "已完成"
        }
    }
}

struct TripListProgress {
    let total: Int
    let done: Int

    var fraction: Double {
        total > 0 ? Double(done) / Double(total) : 0
    }

    var status: TripListStatus {
        if total == 0 || done == 0 { return .notStarted }
        if done >= total { return .completed }
        return .inProgress
    }
}

struct TripDetails: Codable, Equatable {
    var origin: TripPlace = TripPlace()
    var destination: TripPlace = TripPlace()

    var airlineCode: String = ""
    var airlineName: String = ""
    var flightNumber: String = ""
    var stopMode: String = "none"
    var stopover: TripPlace = TripPlace()
    var stopoverDepartureAt: Date?
    var stopoverArrivalAt: Date?
    var flightLegs: [TripFlightLeg] = []
    var gate: String = ""
    var checkInCounter: String = ""
    var seat: String = ""

    var trainNumber: String = ""
    var coach: String = ""
    var platform: String = ""
    var vessel: String = ""
    var cabin: String = ""
    var company: String = ""
    var carModel: String = ""
    var confirmation: String = ""
    var roomType: String = ""
    var checkInAt: Date?
    var checkOutAt: Date?
    var partySize: Int = 1
    var cuisine: String = ""
    var reservationName: String = ""
    var ticketType: String = ""
    var bookingURL: String = ""
}

enum TripJSON {
    static func decode<T: Decodable>(_ type: T.Type, from string: String, fallback: T) -> T {
        guard !string.isEmpty,
              let data = string.data(using: .utf8),
              let value = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }
        return value
    }

    static func encode<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let string = String(data: data, encoding: .utf8) else {
            return ""
        }
        return string
    }
}

// MARK: - Time helpers

enum TripTimeText {
    static func remaining(_ seconds: Int) -> String {
        let total = max(seconds, 0)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 {
            return hours > 0 ? "\(days)天\(hours)时" : "\(days)天"
        }
        if hours > 0 {
            return minutes > 0 ? "\(hours)时\(minutes)分" : "\(hours)时"
        }
        return "\(minutes)分"
    }

    static func remainingWithSeconds(_ seconds: Int) -> String {
        let total = max(seconds, 0)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        let secs = total % 60
        if days > 0 {
            return "\(days)天\(LumenText.two(hours))时\(LumenText.two(minutes))分"
        }
        return "\(LumenText.two(hours))时\(LumenText.two(minutes))分\(LumenText.two(secs))秒"
    }
}

// MARK: - Trip

@Model
final class Trip {
    @Attribute(.unique) var id: String = UUID().uuidString
    var title: String = ""
    var summary: String = ""
    var destinationName: String = ""
    var startDate: Date
    var endDate: Date
    var coverFileName: String = ""
    var accentHex: String = ""
    var createdAt: Date
    var updatedAt: Date = Date.now

    @Relationship(deleteRule: .cascade, inverse: \TripEvent.trip)
    var events: [TripEvent] = []

    init(
        id: String = UUID().uuidString,
        title: String = "",
        summary: String = "",
        destinationName: String = "",
        startDate: Date = Date(),
        endDate: Date = Date(),
        coverFileName: String = "",
        accentHex: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.destinationName = destinationName
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.endDate = Calendar.current.startOfDay(for: max(startDate, endDate))
        self.coverFileName = coverFileName
        self.accentHex = accentHex
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var startDateTime: Date {
        Calendar.current.startOfDay(for: startDate)
    }

    var endDateTime: Date {
        let calendar = Calendar.current
        let endDay = calendar.startOfDay(for: max(startDate, endDate))
        return calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
    }

    var dayCount: Int {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: min(startDate, endDate))
        let end = calendar.startOfDay(for: max(startDate, endDate))
        return max((calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1, 1)
    }

    var dateRangeLabel: String {
        "\(LumenText.shortDate(startDate)) – \(LumenText.shortDate(endDate))"
    }

    func status(now: Date = Date()) -> TripStatus {
        if now < startDateTime { return .upcoming }
        if now < endDateTime { return .active }
        return .completed
    }

    func currentDay(now: Date = Date()) -> Int? {
        guard status(now: now) == .active else { return nil }
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: startDate)
        let today = calendar.startOfDay(for: now)
        let day = (calendar.dateComponents([.day], from: start, to: today).day ?? 0) + 1
        return min(max(day, 1), dayCount)
    }

    func countdownText(now: Date = Date()) -> String {
        switch status(now: now) {
        case .upcoming:
            return "距出发 \(TripTimeText.remaining(Int(startDateTime.timeIntervalSince(now))))"
        case .active:
            let day = currentDay(now: now) ?? 1
            return "第 \(day)/\(dayCount) 天"
        case .completed:
            return "已结束"
        }
    }

    var sortedEvents: [TripEvent] {
        events.sorted { lhs, rhs in
            if lhs.startDateTime == rhs.startDateTime {
                return lhs.endDateTime < rhs.endDateTime
            }
            return lhs.startDateTime < rhs.startDateTime
        }
    }
}

// MARK: - Trip event

@Model
final class TripEvent {
    @Attribute(.unique) var id: String = UUID().uuidString
    var title: String = ""
    var kindRaw: String = "custom"
    var startDate: Date
    var startMinute: Int = 9 * 60
    var endDate: Date
    var endMinute: Int = 10 * 60
    var isAllDay: Bool = false
    var locationJSON: String = ""
    var detailsJSON: String = ""
    var priceItemsJSON: String = ""
    var listJSON: String = ""
    var currencyCode: String = "CNY"
    var photoFileNames: [String] = []
    /// Optional circular identifier image shown beside the event-type icon.
    /// Empty means the planning row shows only the rounded-rectangle icon.
    var badgeFileName: String = ""
    var attachmentNames: [String] = []
    var linkURL: String = ""
    var notes: String = ""
    var createdAt: Date
    var updatedAt: Date = Date.now
    var trip: Trip?

    init(
        id: String = UUID().uuidString,
        title: String = "",
        kind: TripEventKind = TripEventKind(rawValue: "custom"),
        startDate: Date = Date(),
        startMinute: Int = 9 * 60,
        endDate: Date? = nil,
        endMinute: Int = 10 * 60,
        isAllDay: Bool = false,
        location: TripPlace = TripPlace(),
        details: TripDetails = TripDetails(),
        priceItems: [TripPriceItem] = [],
        listItems: [TripListItem] = [],
        currencyCode: String = "CNY",
        photoFileNames: [String] = [],
        badgeFileName: String = "",
        attachmentNames: [String] = [],
        linkURL: String = "",
        notes: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        trip: Trip? = nil
    ) {
        self.id = id
        self.title = title
        self.kindRaw = kind.rawValue
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.startMinute = startMinute
        self.endDate = Calendar.current.startOfDay(for: endDate ?? startDate)
        self.endMinute = endMinute
        self.isAllDay = isAllDay
        self.locationJSON = TripJSON.encode(location)
        self.detailsJSON = TripJSON.encode(details)
        self.priceItemsJSON = TripJSON.encode(priceItems)
        self.listJSON = TripJSON.encode(listItems)
        self.currencyCode = currencyCode
        self.photoFileNames = photoFileNames
        self.badgeFileName = badgeFileName
        self.attachmentNames = attachmentNames
        self.linkURL = linkURL
        self.notes = notes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.trip = trip
    }

    var kind: TripEventKind {
        get { TripEventKind(rawValue: kindRaw) }
        set { kindRaw = newValue.rawValue }
    }

    var kindInfo: TripEventKindInfo {
        TripEventCatalog.info(for: kind)
    }

    var category: TripCategory {
        kindInfo.category
    }

    var place: TripPlace {
        get { TripJSON.decode(TripPlace.self, from: locationJSON, fallback: TripPlace()) }
        set { locationJSON = TripJSON.encode(newValue) }
    }

    var details: TripDetails {
        get { TripJSON.decode(TripDetails.self, from: detailsJSON, fallback: TripDetails()) }
        set { detailsJSON = TripJSON.encode(newValue) }
    }

    var priceItems: [TripPriceItem] {
        get { TripJSON.decode([TripPriceItem].self, from: priceItemsJSON, fallback: []) }
        set { priceItemsJSON = TripJSON.encode(newValue) }
    }

    var listItems: [TripListItem] {
        get { TripJSON.decode([TripListItem].self, from: listJSON, fallback: []) }
        set { listJSON = TripJSON.encode(newValue) }
    }

    var isList: Bool {
        category == .lists
    }

    var totalPrice: Double {
        priceItems.reduce(0) { $0 + max($1.amount, 0) }
    }

    var startDateTime: Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: startDate)
        if isAllDay { return day }
        return calendar.date(byAdding: .minute, value: startMinute, to: day) ?? day
    }

    var endDateTime: Date {
        let calendar = Calendar.current
        let day = calendar.startOfDay(for: endDate)
        return calendar.date(byAdding: .minute, value: endMinute, to: day) ?? day
    }

    /// Returns the portion of this event that falls on `day`, clipped to that
    /// day. This lets multi-day flights and all-day items share the native
    /// timeline without one enormous block.
    func segment(on day: Date) -> (start: Int, end: Int)? {
        let calendar = Calendar.current
        let targetDay = calendar.startOfDay(for: day)
        let dayEnd = calendar.date(byAdding: .day, value: 1, to: targetDay) ?? targetDay

        if isAllDay {
            let startDay = calendar.startOfDay(for: startDate)
            let endDay = calendar.startOfDay(for: endDate)
            if targetDay >= startDay, targetDay <= endDay {
                return (0, 24 * 60)
            }
            return nil
        }

        let start = startDateTime
        let end = endDateTime
        guard end > start else { return nil }
        if end <= targetDay || start >= dayEnd { return nil }
        let clippedStart = max(start, targetDay)
        let clippedEnd = min(end, dayEnd)
        let startMinute = max(Int(clippedStart.timeIntervalSince(targetDay) / 60), 0)
        let endMinute = min(Int(clippedEnd.timeIntervalSince(targetDay) / 60), 24 * 60)
        guard endMinute > startMinute else { return nil }
        return (startMinute, endMinute)
    }

    var listProgress: TripListProgress {
        let items = listItems
        return TripListProgress(total: items.count, done: items.filter(\.done).count)
    }

    var listStatusTitle: String {
        listProgress.status.title
    }

    var timeText: String {
        if isAllDay { return "全天" }
        if Calendar.current.isDate(startDate, inSameDayAs: endDate) {
            return LumenText.timeRange(startMinute, min(endMinute, 24 * 60))
        }
        return "\(LumenText.shortDate(startDate)) \(LumenText.timeLabel(startMinute)) – \(LumenText.shortDate(endDate)) \(LumenText.timeLabel(min(endMinute, 24 * 60)))"
    }

    func countdownText(now: Date = Date()) -> String {
        if isList {
            if now >= startDateTime { return "已截止" }
            return "距截止 \(TripTimeText.remaining(Int(startDateTime.timeIntervalSince(now))))"
        }
        if now < startDateTime {
            return "距开始 \(TripTimeText.remaining(Int(startDateTime.timeIntervalSince(now))))"
        }
        if now <= endDateTime {
            return "进行中 · 还剩 \(TripTimeText.remaining(Int(endDateTime.timeIntervalSince(now))))"
        }
        return "已结束"
    }
}
