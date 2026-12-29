import Foundation
import CoreLocation

struct AirportRecord: Identifiable, Hashable {
    let iata: String
    let icao: String
    let name: String
    let city: String
    let country: String
    let latitude: Double
    let longitude: Double
    let timeZoneID: String

    var id: String { iata.isEmpty ? name : iata }

    var coordinate: CLLocationCoordinate2D {
        CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }

    var displayName: String {
        let code = iata.isEmpty ? icao : iata
        return "\(name) (\(code))"
    }

    var place: TripPlace {
        TripPlace(
            name: name,
            address: [city, country].filter { !$0.isEmpty }.joined(separator: ", "),
            latitude: latitude,
            longitude: longitude,
            category: "机场",
            code: iata.isEmpty ? icao : iata,
            city: city
        )
    }
}

struct AirlineRecord: Identifiable, Hashable {
    let code: String
    let icao: String
    let name: String
    let nameCN: String
    let country: String

    var id: String { code }

    var localizedName: String {
        nameCN.isEmpty ? name : nameCN
    }

    var displayName: String {
        "\(localizedName) (\(code))"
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
}

private enum AirlineSearchAliases {
    static let codeByAlias: [String: String] = [
        "国航": "CA", "东航": "MU", "南航": "CZ", "海航": "HU", "川航": "3U",
        "深航": "ZH", "厦航": "MF", "春秋": "9C", "吉祥": "HO", "上航": "FM",
        "长龙": "GJ", "国泰": "CX", "港航": "HX", "香港快运": "UO",
        "长荣": "BR", "华航": "CI", "日航": "JL", "全日空": "NH",
        "大韩": "KE", "韩亚": "OZ", "新航": "SQ", "酷航": "TR",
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

enum AirportDirectory {
    static let all: [AirportRecord] = loadAirports()

    static func search(_ query: String, limit: Int = 80) -> [AirportRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return Array(all.prefix(limit))
        }
        if let exact = all.first(where: {
            $0.iata.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.icao.caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return [exact]
        }
        let terms = AirportSearchAliases.aliasTerms(for: trimmed)
        let matched = all.filter { airport in
            terms.contains { term in
                airport.iata.localizedCaseInsensitiveContains(term)
                    || airport.icao.localizedCaseInsensitiveContains(term)
                    || airport.name.localizedCaseInsensitiveContains(term)
                    || airport.city.localizedCaseInsensitiveContains(term)
                    || airport.country.localizedCaseInsensitiveContains(term)
            }
        }
        return Array(
            matched.sorted { lhs, rhs in
                let lhsExact = lhs.iata.caseInsensitiveCompare(trimmed) == .orderedSame
                let rhsExact = rhs.iata.caseInsensitiveCompare(trimmed) == .orderedSame
                if lhsExact != rhsExact { return lhsExact }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }.prefix(limit)
        )
    }

    static func airport(code: String) -> AirportRecord? {
        all.first { $0.iata.caseInsensitiveCompare(code) == .orderedSame }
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
                guard fields.count >= 7,
                      let lat = Double(fields[5]),
                      let lon = Double(fields[6]) else { return nil }
                return AirportRecord(
                    iata: fields[0],
                    icao: fields[1],
                    name: fields[2],
                    city: fields[3],
                    country: fields[4],
                    latitude: lat,
                    longitude: lon,
                    timeZoneID: fields.count > 7 ? fields[7] : ""
                )
            }
        return records.isEmpty ? fallbackAirports : records
    }

    private static let fallbackAirports: [AirportRecord] = [
        AirportRecord(iata: "PEK", icao: "ZBAA", name: "Beijing Capital International Airport", city: "Beijing", country: "China", latitude: 40.0799, longitude: 116.6031, timeZoneID: "Asia/Shanghai"),
        AirportRecord(iata: "PVG", icao: "ZSPD", name: "Shanghai Pudong International Airport", city: "Shanghai", country: "China", latitude: 31.1443, longitude: 121.8083, timeZoneID: "Asia/Shanghai"),
        AirportRecord(iata: "CAN", icao: "ZGGG", name: "Guangzhou Baiyun International Airport", city: "Guangzhou", country: "China", latitude: 23.3924, longitude: 113.2988, timeZoneID: "Asia/Shanghai"),
        AirportRecord(iata: "HKG", icao: "VHHH", name: "Hong Kong International Airport", city: "Hong Kong", country: "Hong Kong", latitude: 22.3080, longitude: 113.9185, timeZoneID: "Asia/Hong_Kong"),
        AirportRecord(iata: "NRT", icao: "RJAA", name: "Narita International Airport", city: "Tokyo", country: "Japan", latitude: 35.7720, longitude: 140.3929, timeZoneID: "Asia/Tokyo"),
        AirportRecord(iata: "LHR", icao: "EGLL", name: "Heathrow Airport", city: "London", country: "United Kingdom", latitude: 51.4700, longitude: -0.4543, timeZoneID: "Europe/London")
    ]
}

enum AirlineDirectory {
    static let all: [AirlineRecord] = loadAirlines()

    static func search(_ query: String, limit: Int = 80) -> [AirlineRecord] {
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return Array(all.prefix(limit)) }
        if let exact = all.first(where: {
            $0.code.caseInsensitiveCompare(trimmed) == .orderedSame
                || $0.icao.caseInsensitiveCompare(trimmed) == .orderedSame
        }) {
            return [exact]
        }
        if let aliasCode = AirlineSearchAliases.code(for: trimmed),
           let aliasAirline = all.first(where: {
               $0.code.caseInsensitiveCompare(aliasCode) == .orderedSame
           }) {
            return [aliasAirline]
        }
        let terms = AirportSearchAliases.aliasTerms(for: trimmed)
        let matched = all.filter { airline in
            terms.contains { term in
                airline.code.localizedCaseInsensitiveContains(term)
                    || airline.icao.localizedCaseInsensitiveContains(term)
                    || airline.name.localizedCaseInsensitiveContains(term)
                    || airline.nameCN.localizedCaseInsensitiveContains(term)
                    || airline.country.localizedCaseInsensitiveContains(term)
            }
        }
        return Array(
            matched.sorted { lhs, rhs in
                let lhsExact = lhs.code.caseInsensitiveCompare(trimmed) == .orderedSame
                let rhsExact = rhs.code.caseInsensitiveCompare(trimmed) == .orderedSame
                if lhsExact != rhsExact { return lhsExact }
                return lhs.name.localizedCaseInsensitiveCompare(rhs.name) == .orderedAscending
            }.prefix(limit)
        )
    }

    static func airline(code: String) -> AirlineRecord? {
        all.first { $0.code.caseInsensitiveCompare(code) == .orderedSame }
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
                guard fields.count >= 4, !fields[0].isEmpty, !fields[2].isEmpty else { return nil }
                let nameCN = fields.count > 4 ? fields[3] : ""
                let country = fields.count > 4 ? fields[4] : (fields.count > 3 ? fields[3] : "")
                return AirlineRecord(code: fields[0], icao: fields[1], name: fields[2], nameCN: nameCN, country: country)
            }
        return records.isEmpty ? fallbackAirlines : records
    }

    private static let fallbackAirlines: [AirlineRecord] = [
        AirlineRecord(code: "CA", icao: "CCA", name: "Air China", nameCN: "中国国际航空", country: "China"),
        AirlineRecord(code: "MU", icao: "CES", name: "China Eastern Airlines", nameCN: "中国东方航空", country: "China"),
        AirlineRecord(code: "CZ", icao: "CSN", name: "China Southern Airlines", nameCN: "中国南方航空", country: "China"),
        AirlineRecord(code: "CX", icao: "CPA", name: "Cathay Pacific", nameCN: "国泰航空", country: "Hong Kong"),
        AirlineRecord(code: "SQ", icao: "SIA", name: "Singapore Airlines", nameCN: "新加坡航空", country: "Singapore"),
        AirlineRecord(code: "BA", icao: "BAW", name: "British Airways", nameCN: "英国航空", country: "United Kingdom")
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
