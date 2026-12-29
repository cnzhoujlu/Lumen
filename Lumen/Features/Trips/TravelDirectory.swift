import Foundation
import CoreLocation

struct AirportRecord: Identifiable, Hashable {
    let airportID: Int
    let iata: String
    let icao: String
    let ident: String
    let name: String
    let nameCN: String
    let city: String
    let cityCN: String
    let country: String
    let countryCN: String
    let region: String
    let type: String
    let scheduledService: Bool
    let latitude: Double
    let longitude: Double
    let homeLink: String
    let wikipediaLink: String
    let rankScore: Int
    let searchText: String

    init(
        airportID: Int = 0,
        iata: String = "",
        icao: String = "",
        ident: String = "",
        name: String,
        nameCN: String = "",
        city: String = "",
        cityCN: String = "",
        country: String = "",
        countryCN: String = "",
        region: String = "",
        type: String = "unknown",
        scheduledService: Bool = false,
        latitude: Double,
        longitude: Double,
        homeLink: String = "",
        wikipediaLink: String = "",
        keywords: String = "",
        rankScore: Int? = nil,
        searchText: String? = nil
    ) {
        self.airportID = airportID
        self.iata = iata
        self.icao = icao
        self.ident = ident
        self.name = name
        self.nameCN = nameCN
        self.city = city
        self.cityCN = cityCN
        self.country = country
        self.countryCN = countryCN
        self.region = region
        self.type = type
        self.scheduledService = scheduledService
        self.latitude = latitude
        self.longitude = longitude
        self.homeLink = homeLink
        self.wikipediaLink = wikipediaLink
        self.rankScore = rankScore ?? AirportRecord.rankScore(
            type: type,
            scheduledService: scheduledService,
            hasIATA: !iata.isEmpty,
            hasICAO: !icao.isEmpty
        )
        let typeLabel = AirportRecord.typeLabel(for: type)
        let scheduledText = scheduledService ? "定期航班 scheduled" : ""
        self.searchText = searchText ?? [
            iata, icao, ident, name, nameCN, city, cityCN,
            country, countryCN, region, keywords, typeLabel, scheduledText
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
        .lowercased()
    }

    var id: Int { airportID }

    var primaryCode: String {
        if !iata.isEmpty { return iata }
        if !icao.isEmpty { return icao }
        return ident
    }

    var secondaryCode: String {
        iata.isEmpty ? "" : icao
    }

    var localizedName: String {
        nameCN.isEmpty ? name : nameCN
    }

    var displayName: String {
        nameCN.isEmpty ? name : "\(nameCN) · \(name)"
    }

    var localizedCity: String {
        if !cityCN.isEmpty { return cityCN }
        if !city.isEmpty { return city }
        return region
    }

    var typeLabelText: String {
        AirportRecord.typeLabel(for: type)
    }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var place: TripPlace {
        TripPlace(
            name: localizedName,
            address: [localizedCity, countryCN].filter { !$0.isEmpty }.joined(separator: ", "),
            latitude: latitude,
            longitude: longitude,
            website: homeLink.isEmpty ? wikipediaLink : homeLink,
            category: typeLabelText,
            code: primaryCode,
            city: localizedCity
        )
    }

    static func typeLabel(for type: String) -> String {
        switch type {
        case "large_airport": return "大型机场"
        case "medium_airport": return "中型机场"
        case "small_airport": return "小型机场"
        case "heliport": return "直升机场"
        case "seaplane_base": return "水上机场"
        case "balloonport": return "热气球场"
        case "closed": return "已关闭"
        default: return "机场"
        }
    }

    static func rankScore(
        type: String,
        scheduledService: Bool,
        hasIATA: Bool,
        hasICAO: Bool
    ) -> Int {
        var score = 0
        if scheduledService { score += 1_000 }
        switch type {
        case "large_airport": score += 800
        case "medium_airport": score += 600
        case "small_airport": score += 400
        case "seaplane_base": score += 300
        case "heliport": score += 200
        case "balloonport": score += 100
        case "closed": score += 0
        default: score += 50
        }
        if hasIATA { score += 200 }
        if hasICAO { score += 50 }
        return score
    }
}

struct AirlineRecord: Identifiable, Hashable {
    let airlineID: Int
    let code: String
    let icao: String
    let name: String
    let nameCN: String
    let alias: String
    let callsign: String
    let country: String
    let countryCN: String
    let isActive: Bool
    let rankScore: Int
    let searchText: String

    init(
        airlineID: Int = 0,
        code: String = "",
        icao: String = "",
        name: String,
        nameCN: String = "",
        alias: String = "",
        callsign: String = "",
        country: String = "",
        countryCN: String = "",
        isActive: Bool = true,
        rankScore: Int? = nil,
        searchText: String? = nil
    ) {
        self.airlineID = airlineID
        self.code = code
        self.icao = icao
        self.name = name
        self.nameCN = nameCN
        self.alias = alias
        self.callsign = callsign
        self.country = country
        self.countryCN = countryCN
        self.isActive = isActive
        self.rankScore = rankScore ?? AirlineRecord.rankScore(
            isActive: isActive,
            hasCode: !code.isEmpty,
            hasICAO: !icao.isEmpty
        )
        self.searchText = searchText ?? [
            code, icao, name, nameCN, alias, callsign, country, countryCN
        ]
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
        .lowercased()
    }

    var id: Int { airlineID }

    var primaryCode: String {
        if !code.isEmpty { return code }
        if !icao.isEmpty { return icao }
        return ""
    }

    var secondaryCode: String {
        code.isEmpty ? "" : icao
    }

    var localizedName: String {
        nameCN.isEmpty ? name : nameCN
    }

    var displayName: String {
        primaryCode.isEmpty ? localizedName : "\(localizedName) (\(primaryCode))"
    }

    static func rankScore(isActive: Bool, hasCode: Bool, hasICAO: Bool) -> Int {
        var score = 0
        if isActive { score += 500 }
        if hasCode { score += 300 }
        if hasICAO { score += 100 }
        return score
    }
}

/// Chinese search aliases for the English fields in the bundled airport data.
/// OurAirports stores countries and most cities in English, so this small table
/// lets users search with the familiar Chinese names without inflating every
/// CSV row with duplicate translated columns.
private enum AirportSearchAliases {
    static let english: [String: String] = [
        "中国": "China", "中国大陆": "China", "内地": "China",
        "香港": "Hong Kong", "澳门": "Macau", "台湾": "Taiwan",
        "美国": "United States", "英国": "United Kingdom", "日本": "Japan",
        "韩国": "South Korea", "新加坡": "Singapore", "泰国": "Thailand",
        "马来西亚": "Malaysia", "越南": "Vietnam", "法国": "France",
        "德国": "Germany", "意大利": "Italy", "西班牙": "Spain",
        "荷兰": "Netherlands", "瑞士": "Switzerland", "土耳其": "Turkey",
        "阿联酋": "United Arab Emirates", "卡塔尔": "Qatar", "加拿大": "Canada",
        "澳大利亚": "Australia", "新西兰": "New Zealand", "俄罗斯": "Russia",
        "印度": "India", "印度尼西亚": "Indonesia", "菲律宾": "Philippines",
        "北京": "Beijing", "上海": "Shanghai", "广州": "Guangzhou",
        "深圳": "Shenzhen", "成都": "Chengdu", "杭州": "Hangzhou",
        "南京": "Nanjing", "武汉": "Wuhan", "西安": "Xi'an",
        "重庆": "Chongqing", "天津": "Tianjin", "厦门": "Xiamen",
        "青岛": "Qingdao", "大连": "Dalian", "昆明": "Kunming",
        "长沙": "Changsha", "郑州": "Zhengzhou", "济南": "Jinan",
        "福州": "Fuzhou", "沈阳": "Shenyang", "哈尔滨": "Harbin",
        "长春": "Changchun", "南宁": "Nanning", "海口": "Haikou",
        "三亚": "Sanya", "乌鲁木齐": "Urumqi", "兰州": "Lanzhou",
        "太原": "Taiyuan", "合肥": "Hefei", "南昌": "Nanchang",
        "贵阳": "Guiyang", "拉萨": "Lhasa", "呼和浩特": "Hohhot",
        "银川": "Yinchuan", "西宁": "Xining", "石家庄": "Shijiazhuang",
        "温州": "Wenzhou", "宁波": "Ningbo", "无锡": "Wuxi",
        "珠海": "Zhuhai", "桂林": "Guilin", "台北": "Taipei",
        "高雄": "Kaohsiung"
    ]

    private static let chineseByEnglish: [String: String] = {
        var result: [String: String] = [:]
        for (chinese, englishName) in english.sorted(by: { $0.key < $1.key })
            where result[englishName] == nil {
            result[englishName] = chinese
        }
        return result
    }()

    private static let englishByLowered: [String: String] = {
        Dictionary(uniqueKeysWithValues: english.map { ($0.key.lowercased(), $0.value) })
    }()

    private static let chineseByEnglishLowered: [String: String] = {
        Dictionary(uniqueKeysWithValues: chineseByEnglish.map {
            ($0.key.lowercased(), $0.value)
        })
    }()

    static func aliasTerms(for query: String) -> [String] {
        var terms = [query]
        let lookup = query.lowercased()
        if let englishName = englishByLowered[lookup], !terms.contains(englishName) {
            terms.append(englishName)
        }
        if let chinese = chineseByEnglishLowered[lookup], !terms.contains(chinese) {
            terms.append(chinese)
        }
        return terms
    }

    static func chineseAlias(forEnglish text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let exact = chineseByEnglishLowered[trimmed.lowercased()] {
            return exact
        }
        // OurAirports often stores municipalities as "City (District)".
        if let base = trimmed.components(separatedBy: "(").first?
            .trimmingCharacters(in: .whitespacesAndNewlines),
           !base.isEmpty {
            return chineseByEnglishLowered[base.lowercased()]
        }
        return nil
    }
}

private enum AirlineSearchAliases {
    static let codeByAlias: [String: String] = [
        "国航": "CA", "东航": "MU", "南航": "CZ", "海航": "HU", "川航": "3U",
        "深航": "ZH", "厦航": "MF", "春秋": "9C", "吉祥": "HO", "上航": "FM",
        "长龙": "GJ", "国泰": "CX", "港航": "HX", "香港快运": "UO",
        "长荣": "BR", "华航": "CI", "日航": "JL", "全日空": "NH",
        "大韩": "KE", "韩亚": "OZ", "新航": "SQ", "酷航": "TZ",
        "泰航": "TG", "马航": "MH", "亚航": "AK", "捷星": "JQ",
        "澳航": "QF", "纽航": "NZ", "英航": "BA", "法航": "AF",
        "荷航": "KL", "汉莎": "LH", "瑞航": "LX", "奥航": "OS",
        "伊比利亚": "IB", "ITA": "AZ", "土航": "TK", "阿联酋": "EK",
        "卡航": "QR", "阿提哈德": "EY", "达美": "DL", "美航": "AA",
        "美联航": "UA", "加航": "AC", "墨航": "AM", "LATAM": "LA",
        "印航": "AI", "靛蓝": "6E"
    ]

    private static let lowered: [String: String] = Dictionary(
        uniqueKeysWithValues: codeByAlias.map { ($0.key.lowercased(), $0.value) }
    )

    static func code(for query: String) -> String? {
        lowered[query.lowercased()]
    }
}

private struct CountryRecord: Hashable {
    let code: String
    let name: String
    let nameCN: String
    let continent: String
    let keywords: String
}

/// Full OurAirports country table, with Chinese display names supplied by the
/// system locale. The English name stays searchable in each record.
private enum CountryDirectory {
    static let all: [CountryRecord] = loadCountries()

    private static let byCode: [String: CountryRecord] = Dictionary(
        uniqueKeysWithValues: all.map { ($0.code.uppercased(), $0) }
    )

    private static let chineseByEnglish: [String: String] = {
        var result: [String: String] = [:]
        for country in all where !country.nameCN.isEmpty {
            result[country.name.lowercased()] = country.nameCN
        }
        // OpenFlights uses a few older country labels that differ from ISO 3166
        // names in the OurAirports table.
        let aliases = [
            "czech republic": "cz",
            "burma": "mm",
            "swaziland": "sz",
            "macedonia": "mk",
            "congo (brazzaville)": "cg",
            "congo (kinshasa)": "cd",
            "ivory coast": "ci",
            "cape verde": "cv",
            "east timor": "tl",
            "south korea": "kr",
            "north korea": "kp",
            "russia": "ru",
            "russian federation": "ru",
            "russia]]": "ru",
            "vietnam": "vn",
            "cote d'ivoire": "ci",
            "macao": "mo",
            "macau": "mo",
            "hong kong sar of china": "hk",
            "democratic people's republic of korea": "kp",
            "republic of korea": "kr",
            "democratic republic of congo": "cd",
            "lao peoples democratic republic": "la",
            "netherland": "nl",
            "netherlands antilles": "an",
            "reunion": "re",
            "sao tome and principe": "st",
            "somali republic": "so",
            "syrian arab republic": "sy",
            "canadian territories": "ca",
            "alaska": "us",
            "taiwan": "tw",
            "hong kong": "hk",
            "united states": "us",
            "usa": "us",
            "u.s.a.": "us",
            "united kingdom": "gb",
            "uk": "gb",
            "u.k.": "gb",
            "uae": "ae"
        ]
        for (english, code) in aliases {
            if let c = byCode[code.uppercased()], !c.nameCN.isEmpty {
                result[english] = c.nameCN
            }
        }
        return result
    }()

    static func country(for code: String) -> CountryRecord? {
        byCode[code.uppercased()]
    }

    static func name(for code: String) -> String {
        country(for: code)?.name ?? code
    }

    static func chineseName(for code: String) -> String {
        country(for: code)?.nameCN ?? code
    }

    static func chineseNameIfKnown(forEnglishName name: String) -> String? {
        chineseByEnglish[name.lowercased()]
    }

    static func chineseName(forEnglishName name: String) -> String {
        chineseNameIfKnown(forEnglishName: name) ?? name
    }

    private static func loadCountries() -> [CountryRecord] {
        guard let url = Bundle.main.url(forResource: "countries", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return fallbackCountries
        }
        let records = text
            .split(whereSeparator: { $0.isNewline })
            .dropFirst()
            .compactMap { line -> CountryRecord? in
                let fields = CSVLine.fields(from: String(line))
                guard fields.count >= 4, !fields[1].isEmpty, !fields[2].isEmpty else { return nil }
                let code = fields[1].uppercased()
                return CountryRecord(
                    code: code,
                    name: fields[2],
                    nameCN: localizedCountryName(code: code, fallback: fields[2]),
                    continent: fields[3],
                    keywords: fields.count > 5 ? fields[5] : ""
                )
            }
        return records.isEmpty ? fallbackCountries : records
    }

    private static func localizedCountryName(code: String, fallback: String) -> String {
        switch code.uppercased() {
        case "CN": return "中国"
        case "HK": return "中国香港"
        case "MO": return "中国澳门"
        case "TW": return "中国台湾"
        default:
            if let localized = Locale(identifier: "zh_CN")
                .localizedString(forRegionCode: code),
               !localized.isEmpty {
                return localized
            }
            return fallback
        }
    }

    private static let fallbackCountries: [CountryRecord] = [
        CountryRecord(code: "CN", name: "China", nameCN: "中国", continent: "AS", keywords: "Chinese airports"),
        CountryRecord(code: "HK", name: "Hong Kong", nameCN: "中国香港", continent: "AS", keywords: "Hong Kong airports"),
        CountryRecord(code: "MO", name: "Macau", nameCN: "中国澳门", continent: "AS", keywords: "Macau airports"),
        CountryRecord(code: "TW", name: "Taiwan", nameCN: "中国台湾", continent: "AS", keywords: "Taiwan airports"),
        CountryRecord(code: "US", name: "United States", nameCN: "美国", continent: "NA", keywords: "US airports"),
        CountryRecord(code: "GB", name: "United Kingdom", nameCN: "英国", continent: "EU", keywords: "UK airports"),
        CountryRecord(code: "JP", name: "Japan", nameCN: "日本", continent: "AS", keywords: "Japan airports")
    ]
}

private struct RegionRecord: Hashable {
    let code: String
    let name: String
    let countryCode: String
}

private enum RegionDirectory {
    private static let byCode: [String: RegionRecord] = loadRegions()

    static func name(for code: String) -> String {
        byCode[code.uppercased()]?.name ?? code
    }

    private static func loadRegions() -> [String: RegionRecord] {
        guard let url = Bundle.main.url(forResource: "regions", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return [:]
        }
        var result: [String: RegionRecord] = [:]
        for line in text.split(whereSeparator: { $0.isNewline }).dropFirst() {
            let fields = CSVLine.fields(from: String(line))
            guard fields.count >= 6, !fields[1].isEmpty, !fields[3].isEmpty else { continue }
            result[fields[1].uppercased()] = RegionRecord(
                code: fields[1],
                name: fields[3],
                countryCode: fields[5]
            )
        }
        return result
    }
}

private struct AirportNameOverlay {
    let nameCN: String
    let cityCN: String
}

private enum AirportNameOverlayStore {
    private static let data = loadOverlay()

    static func overlay(iata: String, icao: String) -> AirportNameOverlay? {
        if !iata.isEmpty, let item = data.iata[iata.uppercased()] {
            return item
        }
        if !icao.isEmpty, let item = data.icao[icao.uppercased()] {
            return item
        }
        return nil
    }

    private static func loadOverlay() -> (iata: [String: AirportNameOverlay], icao: [String: AirportNameOverlay]) {
        guard let url = Bundle.main.url(forResource: "airport_names_zh", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return ([:], [:])
        }
        var iataMap: [String: AirportNameOverlay] = [:]
        var icaoMap: [String: AirportNameOverlay] = [:]
        for line in text.split(whereSeparator: { $0.isNewline }).dropFirst() {
            let fields = CSVLine.fields(from: String(line))
            guard fields.count >= 4 else { continue }
            let item = AirportNameOverlay(nameCN: fields[2], cityCN: fields[3])
            if item.nameCN.isEmpty, item.cityCN.isEmpty { continue }
            if !fields[0].isEmpty { iataMap[fields[0].uppercased()] = item }
            if !fields[1].isEmpty { icaoMap[fields[1].uppercased()] = item }
        }
        return (iataMap, icaoMap)
    }
}

enum AirportDirectory {
    static let all: [AirportRecord] = loadAirports()

    static func preload() async {
        await Task.detached(priority: .userInitiated) {
            _ = AirportDirectory.all
        }.value
    }

    static func search(_ query: String, limit: Int = 1_500) -> [AirportRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let emptyLimit = min(limit, 80)
        guard !trimmed.isEmpty else { return Array(all.prefix(emptyLimit)) }

        let exact = all.filter {
            $0.iata.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.icao.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.ident.caseInsensitiveCompare(trimmed) == .orderedSame
        }
        if !exact.isEmpty { return Array(exact.prefix(limit)) }

        let tokens = trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else { return Array(all.prefix(emptyLimit)) }
        let tokenTerms = tokens.map {
            AirportSearchAliases.aliasTerms(for: $0).map { $0.lowercased() }
        }
        let matched = all.filter { airport in
            tokenTerms.allSatisfy { terms in
                terms.contains { airport.searchText.contains($0) }
            }
        }
        return Array(matched.prefix(limit))
    }

    static func airport(code: String) -> AirportRecord? {
        all.first {
            $0.iata.caseInsensitiveCompare(code) == .orderedSame
                || $0.icao.caseInsensitiveCompare(code) == .orderedSame
                || $0.ident.caseInsensitiveCompare(code) == .orderedSame
        }
    }

    static func distanceKm(from origin: TripPlace, to destination: TripPlace) -> Double? {
        guard let start = origin.coordinate, let end = destination.coordinate else { return nil }
        return distanceKm(from: start, to: end)
    }

    static func distanceKm(from start: CLLocationCoordinate2D, to end: CLLocationCoordinate2D) -> Double {
        let origin = CLLocation(latitude: start.latitude, longitude: start.longitude)
        let destination = CLLocation(latitude: end.latitude, longitude: end.longitude)
        return origin.distance(from: destination) / 1_000
    }

    private static func loadAirports() -> [AirportRecord] {
        guard let url = Bundle.main.url(forResource: "airports", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return fallbackAirports
        }
        let records = text
            .split(whereSeparator: { $0.isNewline })
            .dropFirst()
            .compactMap { line -> AirportRecord? in
                let fields = CSVLine.fields(from: String(line))
                guard fields.count >= 15,
                      let lat = Double(fields[4]),
                      let lon = Double(fields[5]) else { return nil }
                let airportID = Int(fields[0]) ?? 0
                let ident = fields[1]
                let type = fields[2]
                let name = fields[3]
                let isoCountry = fields[8]
                let isoRegion = fields[9]
                let municipality = fields[10]
                let scheduledService = fields[11].lowercased() == "yes"
                let icaoCode = fields[12]
                let iata = fields[13]
                let gpsCode = fields[14]
                let homeLink = fields.count > 16 ? fields[16] : ""
                let wikipediaLink = fields.count > 17 ? fields[17] : ""
                let keywords = fields.count > 18 ? fields[18] : ""
                let icao = !icaoCode.isEmpty ? icaoCode : (!gpsCode.isEmpty ? gpsCode : ident)

                let country = CountryDirectory.country(for: isoCountry)
                let overlay = AirportNameOverlayStore.overlay(iata: iata, icao: icao)
                let cityCN: String
                if let overlayCity = overlay?.cityCN, !overlayCity.isEmpty {
                    cityCN = overlayCity
                } else {
                    cityCN = AirportSearchAliases.chineseAlias(forEnglish: municipality) ?? ""
                }
                return AirportRecord(
                    airportID: airportID,
                    iata: iata,
                    icao: icao,
                    ident: ident,
                    name: name,
                    nameCN: overlay?.nameCN ?? "",
                    city: municipality,
                    cityCN: cityCN,
                    country: country?.name ?? isoCountry,
                    countryCN: country?.nameCN ?? isoCountry,
                    region: RegionDirectory.name(for: isoRegion),
                    type: type,
                    scheduledService: scheduledService,
                    latitude: lat,
                    longitude: lon,
                    homeLink: homeLink,
                    wikipediaLink: wikipediaLink,
                    keywords: keywords
                )
            }
        guard !records.isEmpty else { return fallbackAirports }
        return records.sorted { lhs, rhs in
            if lhs.rankScore != rhs.rankScore { return lhs.rankScore > rhs.rankScore }
            return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
        }
    }

    private static let fallbackAirports: [AirportRecord] = [
        AirportRecord(airportID: 1, iata: "PEK", icao: "ZBAA", ident: "ZBAA", name: "Beijing Capital International Airport", nameCN: "北京首都国际机场", city: "Beijing", cityCN: "北京", country: "China", countryCN: "中国", region: "Beijing", type: "large_airport", scheduledService: true, latitude: 40.0799, longitude: 116.6031),
        AirportRecord(airportID: 2, iata: "PVG", icao: "ZSPD", ident: "ZSPD", name: "Shanghai Pudong International Airport", nameCN: "上海浦东国际机场", city: "Shanghai", cityCN: "上海", country: "China", countryCN: "中国", region: "Shanghai", type: "large_airport", scheduledService: true, latitude: 31.1443, longitude: 121.8083),
        AirportRecord(airportID: 3, iata: "CAN", icao: "ZGGG", ident: "ZGGG", name: "Guangzhou Baiyun International Airport", nameCN: "广州白云国际机场", city: "Guangzhou", cityCN: "广州", country: "China", countryCN: "中国", region: "Guangdong", type: "large_airport", scheduledService: true, latitude: 23.3924, longitude: 113.2988),
        AirportRecord(airportID: 4, iata: "HKG", icao: "VHHH", ident: "VHHH", name: "Hong Kong International Airport", nameCN: "香港国际机场", city: "Hong Kong", cityCN: "香港", country: "Hong Kong", countryCN: "中国香港", region: "Hong Kong", type: "large_airport", scheduledService: true, latitude: 22.3080, longitude: 113.9185),
        AirportRecord(airportID: 5, iata: "NRT", icao: "RJAA", ident: "RJAA", name: "Narita International Airport", city: "Tokyo", cityCN: "东京", country: "Japan", countryCN: "日本", region: "Chiba", type: "large_airport", scheduledService: true, latitude: 35.7720, longitude: 140.3929),
        AirportRecord(airportID: 6, iata: "LHR", icao: "EGLL", ident: "EGLL", name: "Heathrow Airport", city: "London", cityCN: "伦敦", country: "United Kingdom", countryCN: "英国", region: "Greater London", type: "large_airport", scheduledService: true, latitude: 51.4700, longitude: -0.4543)
    ]
}

enum AirlineDirectory {
    static let all: [AirlineRecord] = loadAirlines()

    static func preload() async {
        await Task.detached(priority: .userInitiated) {
            _ = AirlineDirectory.all
        }.value
    }

    static func search(_ query: String, limit: Int = 1_000) -> [AirlineRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let emptyLimit = min(limit, 80)
        guard !trimmed.isEmpty else { return Array(all.prefix(emptyLimit)) }

        let exact = all.filter {
            $0.code.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.icao.caseInsensitiveCompare(trimmed) == .orderedSame
        }
        if !exact.isEmpty { return Array(exact.prefix(limit)) }

        if let aliasCode = AirlineSearchAliases.code(for: trimmed) {
            let aliased = all.filter {
                $0.code.caseInsensitiveCompare(aliasCode) == .orderedSame
            }
            if !aliased.isEmpty {
                let normalized = trimmed.lowercased()
                let namedMatches = aliased.filter {
                    $0.searchText.contains(normalized)
                }
                return Array((namedMatches.isEmpty ? aliased : namedMatches).prefix(limit))
            }
        }

        let tokens = trimmed
            .split(whereSeparator: { $0.isWhitespace })
            .map(String.init)
        guard !tokens.isEmpty else { return Array(all.prefix(emptyLimit)) }
        let tokenTerms = tokens.map {
            AirportSearchAliases.aliasTerms(for: $0).map { $0.lowercased() }
        }
        let matched = all.filter { airline in
            tokenTerms.allSatisfy { terms in
                terms.contains { airline.searchText.contains($0) }
            }
        }
        return Array(matched.prefix(limit))
    }

    static func airline(code: String) -> AirlineRecord? {
        all.first {
            $0.code.caseInsensitiveCompare(code) == .orderedSame
                || $0.icao.caseInsensitiveCompare(code) == .orderedSame
        }
    }

    private static func loadAirlines() -> [AirlineRecord] {
        guard let url = Bundle.main.url(forResource: "airlines", withExtension: "csv"),
              let text = try? String(contentsOf: url, encoding: .utf8) else {
            return fallbackAirlines
        }
        let records = text
            .split(whereSeparator: { $0.isNewline })
            .dropFirst()
            .compactMap { line -> AirlineRecord? in
                let fields = CSVLine.fields(from: String(line))
                guard fields.count >= 8, !fields[3].isEmpty else { return nil }
                let country = fields[5]
                let countryAL = CountryDirectory.chineseNameIfKnown(forEnglishName: country)
                let displayCountry = countryAL ?? (country == country.uppercased() ? "" : country)
                return AirlineRecord(
                    airlineID: Int(fields[0]) ?? 0,
                    code: fields[1],
                    icao: fields[2],
                    name: fields[3],
                    nameCN: fields[4],
                    alias: fields[7],
                    callsign: fields.count > 8 ? fields[8] : "",
                    country: country,
                    countryCN: displayCountry,
                    isActive: fields[6].uppercased() == "Y" || fields[6] == "1"
                )
            }
        guard !records.isEmpty else { return fallbackAirlines }
        return records.sorted { lhs, rhs in
            if lhs.rankScore != rhs.rankScore { return lhs.rankScore > rhs.rankScore }
            let comparison = lhs.localizedName.localizedCaseInsensitiveCompare(rhs.localizedName)
            if comparison != .orderedSame { return comparison == .orderedAscending }
            return lhs.airlineID < rhs.airlineID
        }
    }

    private static let fallbackAirlines: [AirlineRecord] = [
        AirlineRecord(airlineID: 1, code: "CA", icao: "CCA", name: "Air China", nameCN: "中国国际航空", country: "China", countryCN: "中国", isActive: true),
        AirlineRecord(airlineID: 2, code: "MU", icao: "CES", name: "China Eastern Airlines", nameCN: "中国东方航空", country: "China", countryCN: "中国", isActive: true),
        AirlineRecord(airlineID: 3, code: "CZ", icao: "CSN", name: "China Southern Airlines", nameCN: "中国南方航空", country: "China", countryCN: "中国", isActive: true),
        AirlineRecord(airlineID: 4, code: "CX", icao: "CPA", name: "Cathay Pacific", nameCN: "国泰航空", country: "Hong Kong", countryCN: "中国香港", isActive: true),
        AirlineRecord(airlineID: 5, code: "SQ", icao: "SIA", name: "Singapore Airlines", nameCN: "新加坡航空", country: "Singapore", countryCN: "新加坡", isActive: true),
        AirlineRecord(airlineID: 6, code: "BA", icao: "BAW", name: "British Airways", nameCN: "英国航空", country: "United Kingdom", countryCN: "英国", isActive: true)
    ]
}

enum CSVLine {
    static func fields(from line: String) -> [String] {
        var result: [String] = []
        var current = ""
        var inQuotes = false
        var index = line.startIndex
        while index < line.endIndex {
            let character = line[index]
            if character == "\"" {
                let next = line.index(after: index)
                if inQuotes, next < line.endIndex, line[next] == "\"" {
                    current.append("\"")
                    index = line.index(after: next)
                    continue
                }
                inQuotes.toggle()
            } else if character == ",", !inQuotes {
                result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
                current = ""
            } else {
                current.append(character)
            }
            index = line.index(after: index)
        }
        result.append(current.trimmingCharacters(in: .whitespacesAndNewlines))
        return result
    }
}
