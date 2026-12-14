import Foundation
import UIKit

// MARK: - Result

struct CalorieLabelMeasure: Equatable {
    var amount: Double
    var unit: CalorieAmountUnit
}

struct CalorieLabelParse {
    var facts: [CalorieNutrient] = []
    var basis: CalorieLabelBasis?
    var servingSize: CalorieLabelMeasure?
    var packageSize: CalorieLabelMeasure?
    var foodName: String?
    var brand: String?
    var manufacturer: String?
    var ingredients: String?
    var rawText: String = ""
    var score: Int = 0
    var warnings: [String] = []
}

// MARK: - Parser

enum CalorieLabelParser {
    private struct Row {
        var text: String
        var lineCount: Int
    }

    private struct ParsedMeasurement {
        var value: Double
        var unit: String
        var isPercent: Bool
        var raw: String
        var comparator: String
    }

    // MARK: Entry point

    static func parse(lines: [OCRService.Line]) -> CalorieLabelParse {
        let rows = makeRows(from: lines)
        let rowTexts = rows.map(\.text)
        let allText = rowTexts.joined(separator: "\n")

        var result = CalorieLabelParse()
        result.rawText = OCRService.orderedText(lines)
        result.basis = detectBasis(in: allText)
        result.servingSize = detectServingSize(in: allText)
        result.packageSize = detectPackageSize(in: allText)
        result.facts = parseFacts(from: rowTexts)
        result.foodName = extractFoodName(from: rowTexts)
        result.brand = extractValue(
            keywords: ["品牌", "brand"],
            rows: rowTexts,
            avoid: ["配料", "营养成分"]
        )
        result.manufacturer = extractValue(
            keywords: [
                "生产商", "制造商", "生产企业", "生产厂家", "生产方",
                "委托方", "受委托方", "出品方", "厂名", "manufacturer", "produced by"
            ],
            rows: rowTexts,
            avoid: ["营养成分"]
        )
        result.ingredients = extractIngredients(from: rowTexts)

        if let manufacturer = result.manufacturer {
            result.manufacturer = trimAtAddress(manufacturer)
        }
        if let brand = result.brand {
            result.brand = trimAtAddress(brand)
        }

        if case .some(.perServing) = result.basis, result.servingSize == nil {
            result.warnings.append("标签按每份标示，但没有识别到每份的克数/毫升数")
        }
        if result.basis == nil {
            result.warnings.append("没有识别到计量基准（每100g / 每100mL / 每份 / 每包），请手动确认")
        }
        if result.facts.isEmpty {
            result.warnings.append("没有识别到营养成分表，请手动填写或重新拍照")
        } else if CalorieMath.labelEnergyKcal(from: result.facts) == nil,
                  CalorieMath.macroEnergyKcal(from: result.facts) == nil {
            result.warnings.append("没有识别到能量，也没有足够的蛋白质/脂肪/碳水数据")
        }

        let hasEnergy = result.facts.contains { $0.key.hasPrefix("energy") }
        result.score = result.facts.count * 3
            + (hasEnergy ? 4 : 0)
            + (result.basis != nil ? 2 : 0)
            + (result.servingSize != nil ? 1 : 0)
            + (result.foodName != nil ? 1 : 0)
        return result
    }

    // MARK: Rows

    private static func makeRows(from lines: [OCRService.Line]) -> [Row] {
        guard !lines.isEmpty else { return [] }
        let heights = lines.map { $0.box.height }.sorted()
        let medianHeight = heights[heights.count / 2]
        let tolerance = max(0.008, medianHeight * 0.65)
        let sorted = lines.sorted { $0.box.midY > $1.box.midY }

        var groups: [[OCRService.Line]] = []
        for line in sorted {
            if let lastIndex = groups.indices.last {
                let group = groups[lastIndex]
                let midpoint = group.map { $0.box.midY }.reduce(0, +) / CGFloat(group.count)
                if abs(line.box.midY - midpoint) <= tolerance {
                    groups[lastIndex].append(line)
                    continue
                }
            }
            groups.append([line])
        }

        return groups.map { group in
            let ordered = group.sorted { $0.box.minX < $1.box.minX }
            return Row(
                text: ordered.map(\.text).joined(separator: " "),
                lineCount: group.count
            )
        }
    }

    // MARK: Basis & serving

    private static func detectBasis(in text: String) -> CalorieLabelBasis? {
        let compact = CalorieNutrientCatalog.normalize(text)
        guard !compact.isEmpty else { return nil }

        let per100g = ["每100g", "每100克", "每100公克", "per100g", "per100gram", "per100grams"]
        let per100ml = ["每100ml", "每100毫升", "per100ml", "per100milliliter", "per100millilitre"]
        let perServing = ["每份", "每1份", "每一份", "perserving", "perserve"]
        let perPackage = ["每包装", "每包", "每袋", "每瓶", "每罐", "每盒", "每盒装", "perpackage"]

        if per100g.contains(where: { compact.contains($0) }) { return .per100g }
        if per100ml.contains(where: { compact.contains($0) }) { return .per100ml }
        if perServing.contains(where: { compact.contains($0) }) { return .perServing }
        if perPackage.contains(where: { compact.contains($0) }) { return .perPackage }
        return nil
    }

    private static func detectServingSize(in text: String) -> CalorieLabelMeasure? {
        let patterns = [
            #"每份[^0-9]{0,10}([0-9]+(?:[.,][0-9]+)?)\s*(克|g|毫升|ml|mL|L|升)"#,
            #"一份[^0-9]{0,10}([0-9]+(?:[.,][0-9]+)?)\s*(克|g|毫升|ml|mL|L|升)"#,
            #"per\s*serving[^0-9]{0,12}([0-9]+(?:[.,][0-9]+)?)\s*(g|ml|mL|L)"#,
            #"serving\s*size[^0-9]{0,12}([0-9]+(?:[.,][0-9]+)?)\s*(g|ml|mL|L)"#,
            #"每份食用量[^0-9]{0,10}([0-9]+(?:[.,][0-9]+)?)\s*(克|g|毫升|ml|mL|L|升)"#
        ]
        for pattern in patterns {
            if let measure = firstMeasure(pattern: pattern, in: text) {
                return measure
            }
        }
        return nil
    }

    private static func detectPackageSize(in text: String) -> CalorieLabelMeasure? {
        let patterns = [
            #"净含量[^0-9]{0,8}([0-9]+(?:[.,][0-9]+)?)\s*(kg|千克|g|克|ml|mL|毫升|L|升)"#,
            #"净重[^0-9]{0,8}([0-9]+(?:[.,][0-9]+)?)\s*(kg|千克|g|克|ml|mL|毫升|L|升)"#,
            #"规格[^0-9]{0,8}([0-9]+(?:[.,][0-9]+)?)\s*(kg|千克|g|克|ml|mL|毫升|L|升)"#,
            #"每包[^0-9]{0,8}([0-9]+(?:[.,][0-9]+)?)\s*(克|g|毫升|ml|mL|L|升)"#,
            #"每袋[^0-9]{0,8}([0-9]+(?:[.,][0-9]+)?)\s*(克|g|毫升|ml|mL|L|升)"#,
            #"net\s*(?:weight|content)[^0-9]{0,12}([0-9]+(?:[.,][0-9]+)?)\s*(kg|g|ml|mL|L)"#
        ]
        for pattern in patterns {
            if let measure = firstMeasure(pattern: pattern, in: text) {
                return measure
            }
        }
        return nil
    }

    private static func firstMeasure(pattern: String, in text: String) -> CalorieLabelMeasure? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let ns = text as NSString
        let range = NSRange(location: 0, length: ns.length)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              let valueRange = Range(match.range(at: 1), in: text),
              let unitRange = Range(match.range(at: 2), in: text) else {
            return nil
        }
        let rawNumber = String(text[valueRange]).replacingOccurrences(of: ",", with: ".")
        guard let number = Double(rawNumber) else { return nil }
        let rawUnit = String(text[unitRange]).lowercased()
        switch rawUnit {
        case "kg", "千克":
            return CalorieLabelMeasure(amount: number * 1000, unit: .gram)
        case "g", "克":
            return CalorieLabelMeasure(amount: number, unit: .gram)
        case "l", "升":
            return CalorieLabelMeasure(amount: number * 1000, unit: .milliliter)
        case "ml", "毫升":
            return CalorieLabelMeasure(amount: number, unit: .milliliter)
        default:
            return nil
        }
    }

    // MARK: Facts

    private static func parseFacts(from rows: [String]) -> [CalorieNutrient] {
        var facts: [CalorieNutrient] = []
        var seen = Set<String>()
        var index = 0

        while index < rows.count {
            let row = rows[index]
            guard let key = CalorieNutrientCatalog.matchKey(in: row) else {
                index += 1
                continue
            }

            var combined = row
            var consumed = 1
            let hasNonPercentValue = parsedMeasurements(in: row).contains { !$0.isPercent }
            if !hasNonPercentValue {
                var look = index + 1
                var added = 0
                while look < rows.count, added < 2 {
                    let next = rows[look]
                    if CalorieNutrientCatalog.matchKey(in: next) != nil { break }
                    if next.contains("每100") || next.contains("每份") || next.contains("NRV")
                        || next.contains("项目") || next.contains("营养") {
                        break
                    }
                    let nextMeasures = parsedMeasurements(in: next)
                    if nextMeasures.isEmpty, plainNumbers(in: next).isEmpty { break }
                    combined += " " + next
                    consumed += 1
                    added += 1
                    look += 1
                }
            }

            let newFacts = makeFacts(key: key, rowText: combined)
            for fact in newFacts where !seen.contains(fact.key) {
                facts.append(fact)
                seen.insert(fact.key)
            }
            index += consumed
        }

        if facts.isEmpty {
            facts = fallbackFacts(from: rows)
        }
        return facts
    }

    private static func fallbackFacts(from rows: [String]) -> [CalorieNutrient] {
        var facts: [CalorieNutrient] = []
        var seen = Set<String>()
        for row in rows {
            if row.contains("配料") { continue }
            for definition in CalorieNutrientCatalog.definitions {
                guard !seen.contains(definition.key) else { continue }
                for alias in definition.aliases.sorted(by: { $0.count > $1.count }) {
                    guard let range = row.range(of: alias, options: [.caseInsensitive]) else { continue }
                    let before = String(row[..<range.lowerBound]).trimmingCharacters(in: .whitespaces)
                    guard before.count <= 8 else { continue }
                    let after = String(row[range.upperBound...])
                    let newFacts = makeFacts(key: definition.key, rowText: after)
                    for fact in newFacts where !seen.contains(fact.key) {
                        facts.append(fact)
                        seen.insert(fact.key)
                    }
                    break
                }
            }
        }
        return facts
    }

    private static func makeFacts(key: String, rowText: String) -> [CalorieNutrient] {
        let measurements = parsedMeasurements(in: rowText)
        let nonPercent = measurements.filter { !$0.isPercent }
        let nrv = measurements.first(where: { $0.isPercent })?.value ?? 0
        let numbers = plainNumbers(in: rowText)
        let hasDash = rowText.contains("—") || rowText.contains("–")
            || rowText.lowercased().contains("未检出")
            || rowText.lowercased().contains("n/a")
            || rowText.lowercased().contains("nd")

        if key == "energy" {
            let energyValues = nonPercent.filter { $0.unit == "kJ" || $0.unit == "kcal" }
            if energyValues.isEmpty {
                if let value = numbers.first {
                    return [CalorieNutrient(
                        key: "energy",
                        name: "能量",
                        value: value,
                        unit: "kJ",
                        nrvPercent: nrv,
                        rawText: rowText
                    )]
                }
                if hasDash {
                    return [CalorieNutrient(
                        key: "energy", name: "能量", value: 0, unit: "kJ", nrvPercent: nrv, rawText: rowText
                    )]
                }
                return []
            }

            let primary = energyValues.first(where: { $0.unit == "kJ" }) ?? energyValues[0]
            var result = [CalorieNutrient(
                key: "energy",
                name: "能量",
                value: primary.value,
                unit: primary.unit,
                nrvPercent: nrv,
                rawText: rowText
            )]

            if let secondary = energyValues.first(where: { $0.unit != primary.unit }) {
                if primary.unit == "kJ" {
                    result.append(CalorieNutrient(
                        key: "energy_kcal",
                        name: "能量 (kcal)",
                        value: secondary.value,
                        unit: "kcal",
                        nrvPercent: 0,
                        rawText: rowText
                    ))
                } else {
                    result.append(CalorieNutrient(
                        key: "energy_kj",
                        name: "能量 (kJ)",
                        value: secondary.value,
                        unit: "kJ",
                        nrvPercent: 0,
                        rawText: rowText
                    ))
                }
            }
            return result
        }

        guard let definition = CalorieNutrientCatalog.definition(for: key) else { return [] }
        let allowedUnits = ["g", "mg", "μg"]
        let chosen = nonPercent.first(where: { $0.unit == definition.defaultUnit })
            ?? nonPercent.first(where: { allowedUnits.contains($0.unit) })

        if let chosen {
            return [CalorieNutrient(
                key: definition.key,
                name: definition.name,
                value: chosen.value,
                unit: chosen.unit,
                nrvPercent: nrv,
                rawText: rowText
            )]
        }
        if let value = numbers.first {
            return [CalorieNutrient(
                key: definition.key,
                name: definition.name,
                value: value,
                unit: definition.defaultUnit,
                nrvPercent: nrv,
                rawText: rowText
            )]
        }
        if hasDash {
            return [CalorieNutrient(
                key: definition.key,
                name: definition.name,
                value: 0,
                unit: definition.defaultUnit,
                nrvPercent: nrv,
                rawText: rowText
            )]
        }
        return []
    }

    // MARK: Measurements

    private static func parsedMeasurements(in text: String) -> [ParsedMeasurement] {
        let pattern = #"(?i)([<>≤≥]?)\s*(\d+(?:[.,]\d+)?)\s*(kcal|kj|千焦|千卡|大卡|mcg|μg|µg|ug|mg|毫克|g|克|%)"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return []
        }
        let ns = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        var result: [ParsedMeasurement] = []
        for match in matches {
            guard let numberRange = Range(match.range(at: 2), in: text),
                  let unitRange = Range(match.range(at: 3), in: text),
                  let wholeRange = Range(match.range, in: text) else { continue }
            let numberText = String(text[numberRange]).replacingOccurrences(of: ",", with: ".")
            guard let value = Double(numberText) else { continue }
            var comparator = ""
            if match.range(at: 1).location != NSNotFound,
               let range = Range(match.range(at: 1), in: text) {
                comparator = String(text[range])
            }
            let unit = normalizeUnit(String(text[unitRange]))
            result.append(ParsedMeasurement(
                value: value,
                unit: unit,
                isPercent: unit == "%",
                raw: String(text[wholeRange]),
                comparator: comparator
            ))
        }
        return result
    }

    private static func normalizeUnit(_ raw: String) -> String {
        switch raw.lowercased() {
        case "kcal", "千卡", "大卡": return "kcal"
        case "kj", "千焦": return "kJ"
        case "g", "克": return "g"
        case "mg", "毫克": return "mg"
        case "μg", "µg", "ug", "mcg": return "μg"
        case "%": return "%"
        default: return raw
        }
    }

    private static func plainNumbers(in text: String) -> [Double] {
        let pattern = #"(?<![\d.])\d+(?:[.,]\d+)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = text as NSString
        let matches = regex.matches(in: text, options: [], range: NSRange(location: 0, length: ns.length))
        var result: [Double] = []
        for match in matches {
            guard let range = Range(match.range, in: text) else { continue }
            let tail = text[range.upperBound...].drop(while: { $0 == " " || $0 == "\t" })
            if tail.first == "%" { continue }
            let raw = String(text[range]).replacingOccurrences(of: ",", with: ".")
            if let value = Double(raw) {
                result.append(value)
            }
        }
        return result
    }

    // MARK: Metadata

    private static func extractFoodName(from rows: [String]) -> String? {
        let labels = ["产品名称", "食品名称", "商品名称", "产品名", "食品名", "品名", "product name", "food name"]
        if let value = extractValue(keywords: labels, rows: rows, avoid: ["营养", "配料"]) {
            return value
        }

        let skipWords = [
            "营养", "项目", "每100", "每份", "NRV", "配料", "生产", "制造", "地址", "电话",
            "净含量", "保质期", "贮存", "储存", "产地", "执行标准", "许可证", "食用方法", "SC"
        ]
        for row in rows {
            let trimmed = row.trimmingCharacters(in: .whitespacesAndNewlines)
            if trimmed.count < 2 || trimmed.count > 48 { continue }
            if skipWords.contains(where: { trimmed.localizedCaseInsensitiveContains($0) }) { continue }
            if CalorieNutrientCatalog.matchKey(in: trimmed) != nil { continue }
            if trimmed.rangeOfCharacter(from: .decimalDigits) != nil { continue }
            if trimmed.contains("%") { continue }
            return trimmed
        }
        return nil
    }

    private static func extractValue(keywords: [String], rows: [String], avoid: [String]) -> String? {
        for keyword in keywords {
            for (index, row) in rows.enumerated() {
                if avoid.contains(where: { row.localizedCaseInsensitiveContains($0) }) {
                    continue
                }
                guard let range = row.range(of: keyword, options: [.caseInsensitive]) else { continue }
                var rest = String(row[range.upperBound...])
                rest = rest.trimmingCharacters(in: .whitespacesAndNewlines)
                rest = rest.trimmingCharacters(in: CharacterSet(charactersIn: "：: -—"))
                if rest.isEmpty, index + 1 < rows.count {
                    let next = rows[index + 1].trimmingCharacters(in: .whitespacesAndNewlines)
                    if !next.isEmpty,
                       CalorieNutrientCatalog.matchKey(in: next) == nil,
                       !avoid.contains(where: { next.localizedCaseInsensitiveContains($0) }) {
                        rest = next
                    }
                }
                if !rest.isEmpty {
                    return rest
                }
            }
        }
        return nil
    }

    private static func extractIngredients(from rows: [String]) -> String? {
        let stopWords = [
            "生产商", "制造商", "生产企业", "生产厂家", "生产方", "地址", "电话", "净含量", "净重",
            "保质期", "贮存", "储存", "营养成分", "执行标准", "产地", "食用方法", "致敏", "许可证",
            "SC", "产品标准", "邮编"
        ]
        guard let startIndex = rows.firstIndex(where: { row in
            row.contains("配料表") || row.hasPrefix("配料") || row.contains("原料")
        }) else { return nil }

        var parts: [String] = []
        var index = startIndex
        while index < rows.count, index < startIndex + 12 {
            let row = rows[index].trimmingCharacters(in: .whitespacesAndNewlines)
            if index > startIndex, stopWords.contains(where: { row.localizedCaseInsensitiveContains($0) }) {
                break
            }
            if index > startIndex, CalorieNutrientCatalog.matchKey(in: row) != nil {
                break
            }
            var text = row
            if index == startIndex {
                for keyword in ["配料表", "配料", "原料"] where text.contains(keyword) {
                    if let range = text.range(of: keyword) {
                        text = String(text[range.upperBound...])
                        break
                    }
                }
            }
            text = text.trimmingCharacters(in: CharacterSet(charactersIn: "：: -\u{3000}"))
            if !text.isEmpty {
                parts.append(text)
            }
            index += 1
        }
        let joined = parts.joined(separator: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return joined.isEmpty ? nil : String(joined.prefix(600))
    }

    private static func trimAtAddress(_ value: String) -> String {
        var text = value
        for stop in ["地址", "电话", "产地", "网址", "邮编", "服务热线"] {
            if let range = text.range(of: stop) {
                text = String(text[..<range.lowerBound])
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
