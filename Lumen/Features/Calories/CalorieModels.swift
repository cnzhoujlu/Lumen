import Foundation
import SwiftData

// MARK: - Enums

enum CalorieMealType: String, Codable, CaseIterable, Identifiable {
    case breakfast
    case brunch
    case lunch
    case afternoonTea
    case dinner
    case lateNight
    case extra
    case snack

    var id: String { rawValue }

    var title: String {
        switch self {
        case .breakfast: return "早餐"
        case .brunch: return "早午餐"
        case .lunch: return "午餐"
        case .afternoonTea: return "下午茶"
        case .dinner: return "晚餐"
        case .lateNight: return "夜宵"
        case .extra: return "加餐"
        case .snack: return "零食"
        }
    }

    var symbol: String {
        switch self {
        case .breakfast: return "sunrise.fill"
        case .brunch: return "sun.max.fill"
        case .lunch: return "fork.knife"
        case .afternoonTea: return "cup.and.saucer.fill"
        case .dinner: return "moon.fill"
        case .lateNight: return "moon.stars.fill"
        case .extra: return "plus.circle.fill"
        case .snack: return "bag.fill"
        }
    }

    static func suggested(for date: Date) -> CalorieMealType {
        let hour = Calendar.current.component(.hour, from: date)
        switch hour {
        case 5..<10: return .breakfast
        case 10..<11: return .brunch
        case 11..<14: return .lunch
        case 14..<17: return .afternoonTea
        case 17..<21: return .dinner
        case 21..<24: return .lateNight
        default: return .snack
        }
    }
}

enum CalorieAmountUnit: String, Codable, CaseIterable, Identifiable {
    case gram
    case milliliter
    case serving
    case package

    var id: String { rawValue }

    var title: String {
        switch self {
        case .gram: return "克"
        case .milliliter: return "毫升"
        case .serving: return "份"
        case .package: return "包"
        }
    }

    var symbol: String {
        switch self {
        case .gram: return "g"
        case .milliliter: return "mL"
        case .serving: return "份"
        case .package: return "包"
        }
    }

    var isPhysical: Bool {
        self == .gram || self == .milliliter
    }
}

enum CalorieLabelBasis: String, Codable, CaseIterable, Identifiable {
    case per100g
    case per100ml
    case perServing
    case perPackage

    var id: String { rawValue }

    var title: String {
        switch self {
        case .per100g: return "每100g"
        case .per100ml: return "每100mL"
        case .perServing: return "每份"
        case .perPackage: return "每包"
        }
    }

    var referenceUnit: CalorieAmountUnit {
        switch self {
        case .per100g: return .gram
        case .per100ml: return .milliliter
        case .perServing: return .serving
        case .perPackage: return .package
        }
    }

    var defaultAmount: Double {
        switch self {
        case .per100g, .per100ml: return 100
        case .perServing, .perPackage: return 1
        }
    }
}

enum CalorieEntrySource: String, Codable {
    case manual
    case photo

    var title: String {
        switch self {
        case .manual: return "手动"
        case .photo: return "拍照"
        }
    }
}

// MARK: - Nutrient catalog

struct CalorieNutrient: Codable, Identifiable, Hashable {
    var key: String
    var name: String
    var value: Double
    var unit: String
    var nrvPercent: Double
    var rawText: String

    var id: String { key }

    init(
        key: String,
        name: String,
        value: Double = 0,
        unit: String,
        nrvPercent: Double = 0,
        rawText: String = ""
    ) {
        self.key = key
        self.name = name
        self.value = value
        self.unit = unit
        self.nrvPercent = nrvPercent
        self.rawText = rawText
    }
}

struct CalorieNutrientDefinition: Identifiable {
    let key: String
    let name: String
    let defaultUnit: String
    let aliases: [String]
    let nrv: Double?
    let isCore: Bool

    var id: String { key }
}

enum CalorieNutrientCatalog {
    static let definitions: [CalorieNutrientDefinition] = [
        .init(
            key: "energy", name: "能量", defaultUnit: "kJ",
            aliases: ["能量", "热量", "energy", "calories", "卡路里"],
            nrv: 8400, isCore: true
        ),
        .init(
            key: "protein", name: "蛋白质", defaultUnit: "g",
            aliases: ["蛋白质", "protein"],
            nrv: 60, isCore: true
        ),
        .init(
            key: "fat", name: "脂肪", defaultUnit: "g",
            aliases: ["脂肪", "脂肪酸", "total fat", "fat"],
            nrv: 60, isCore: true
        ),
        .init(
            key: "saturatedFat", name: "饱和脂肪", defaultUnit: "g",
            aliases: ["饱和脂肪", "饱和脂肪酸", "saturated fat", "saturated fat acid", "saturates"],
            nrv: 20, isCore: true
        ),
        .init(
            key: "transFat", name: "反式脂肪", defaultUnit: "g",
            aliases: ["反式脂肪", "反式脂肪酸", "trans fat", "trans fat acid", "trans"],
            nrv: nil, isCore: false
        ),
        .init(
            key: "cholesterol", name: "胆固醇", defaultUnit: "mg",
            aliases: ["胆固醇", "cholesterol"],
            nrv: 300, isCore: false
        ),
        .init(
            key: "carbohydrate", name: "碳水化合物", defaultUnit: "g",
            aliases: ["碳水化合物", "碳水", "total carbohydrate", "carbohydrate", "carbs"],
            nrv: 300, isCore: true
        ),
        .init(
            key: "sugar", name: "糖", defaultUnit: "g",
            aliases: ["糖", "糖类", "总糖", "total sugars", "total sugar", "sugars", "sugar"],
            nrv: nil, isCore: true
        ),
        .init(
            key: "dietaryFiber", name: "膳食纤维", defaultUnit: "g",
            aliases: ["膳食纤维", "纤维", "dietary fiber", "dietary fibre", "fiber", "fibre"],
            nrv: 25, isCore: false
        ),
        .init(
            key: "sodium", name: "钠", defaultUnit: "mg",
            aliases: ["钠", "sodium"],
            nrv: 2000, isCore: true
        ),
        .init(
            key: "potassium", name: "钾", defaultUnit: "mg",
            aliases: ["钾", "potassium"],
            nrv: 2000, isCore: false
        ),
        .init(
            key: "calcium", name: "钙", defaultUnit: "mg",
            aliases: ["钙", "calcium"],
            nrv: 800, isCore: false
        ),
        .init(
            key: "iron", name: "铁", defaultUnit: "mg",
            aliases: ["铁", "iron"],
            nrv: 15, isCore: false
        ),
        .init(
            key: "vitaminA", name: "维生素 A", defaultUnit: "μg",
            aliases: ["维生素a", "vitamin a", "vitamin a (rae)", "vitamin a rae"],
            nrv: 800, isCore: false
        ),
        .init(
            key: "vitaminC", name: "维生素 C", defaultUnit: "mg",
            aliases: ["维生素c", "vitamin c"],
            nrv: 100, isCore: false
        ),
        .init(
            key: "vitaminD", name: "维生素 D", defaultUnit: "μg",
            aliases: ["维生素d", "vitamin d"],
            nrv: 5, isCore: false
        ),
        .init(
            key: "vitaminE", name: "维生素 E", defaultUnit: "mg",
            aliases: ["维生素e", "vitamin e"],
            nrv: 14, isCore: false
        )
    ]

    /// Longest alias first, so "反式脂肪" and "饱和脂肪" win over "脂肪".
    static let aliasIndex: [(alias: String, key: String)] = {
        definitions
            .flatMap { definition in
                definition.aliases.map { alias in
                    (alias: normalize(alias), key: definition.key)
                }
            }
            .sorted { $0.alias.count > $1.alias.count }
    }()

    static func definition(for key: String) -> CalorieNutrientDefinition? {
        if key.hasPrefix("energy") {
            return definitions.first { $0.key == "energy" }
        }
        return definitions.first { $0.key == key }
    }

    static func normalize(_ text: String) -> String {
        text
            .lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "\u{3000}", with: "")
            .replacingOccurrences(of: "\n", with: "")
    }

    static func matchKey(in row: String) -> String? {
        var text = row.trimmingCharacters(in: .whitespacesAndNewlines)
        let junk: Set<Character> = ["-", "—", "–", "·", "•", "*", ":", "：", " ", "\u{3000}", ">", "▶"]
        while let first = text.first, junk.contains(first) {
            text.removeFirst()
        }
        if text.hasPrefix("其中") {
            text.removeFirst(2)
        }
        let normalized = normalize(text)
        guard !normalized.isEmpty else { return nil }
        for item in aliasIndex where normalized.hasPrefix(item.alias) {
            let remainder = normalized.dropFirst(item.alias.count)
            if let first = remainder.first {
                let allowed = "0123456789.:：()（）/-—–<>≤≥=gkmμu克千毫微，,；;"
                if !allowed.contains(first) {
                    continue
                }
            }
            return item.key
        }
        return nil
    }

    static func manualDefaults() -> [CalorieNutrient] {
        definitions
            .filter(\.isCore)
            .map { CalorieNutrient(key: $0.key, name: $0.name, unit: $0.defaultUnit) }
    }

    static func fact(key: String, value: Double = 0) -> CalorieNutrient? {
        guard let definition = definition(for: key) else { return nil }
        return CalorieNutrient(key: definition.key, name: definition.name, value: value, unit: definition.defaultUnit)
    }

    static func nrvPercent(for fact: CalorieNutrient) -> Double? {
        guard let definition = definition(for: fact.key),
              let nrv = definition.nrv,
              nrv > 0 else { return nil }
        guard let converted = convertedValue(fact.value, from: fact.unit, to: definition.defaultUnit) else {
            return nil
        }
        return converted / nrv * 100
    }

    /// Converts a value between base units used by the catalog (kJ/kcal, g/mg/μg).
    static func convertedValue(_ value: Double, from rawUnit: String, to rawBase: String) -> Double? {
        let unit = rawUnit.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let base = rawBase.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()

        switch base {
        case "g":
            switch unit {
            case "g", "克", "gram", "grams": return value
            case "mg", "毫克", "milligram", "milligrams": return value / 1_000
            case "μg", "µg", "ug", "mcg", "微克": return value / 1_000_000
            default: return nil
            }
        case "mg":
            switch unit {
            case "mg", "毫克", "milligram", "milligrams": return value
            case "g", "克", "gram", "grams": return value * 1_000
            case "μg", "µg", "ug", "mcg", "微克": return value / 1_000
            default: return nil
            }
        case "μg":
            switch unit {
            case "μg", "µg", "ug", "mcg", "微克": return value
            case "mg", "毫克", "milligram", "milligrams": return value * 1_000
            case "g", "克", "gram", "grams": return value * 1_000_000
            default: return nil
            }
        case "kj":
            switch unit {
            case "kj", "千焦": return value
            case "kcal", "千卡", "大卡", "calorie", "calories": return value * CalorieMath.kjPerKcal
            default: return nil
            }
        case "kcal":
            switch unit {
            case "kcal", "千卡", "大卡", "calorie", "calories": return value
            case "kj", "千焦": return value / CalorieMath.kjPerKcal
            default: return nil
            }
        default:
            return nil
        }
    }
}

// MARK: - Energy math

enum CalorieEnergySource: String, Codable {
    case label
    case macro

    var title: String {
        switch self {
        case .label: return "按营养表能量"
        case .macro: return "按宏量营养素计算"
        }
    }
}

struct CalorieEnergyResult {
    var kcal: Double
    var kJ: Double
    var source: CalorieEnergySource
    var labelKcal: Double?
    var macroKcal: Double?
    var mismatch: Bool

    static let zero = CalorieEnergyResult(
        kcal: 0, kJ: 0, source: .macro, labelKcal: nil, macroKcal: nil, mismatch: false
    )
}

enum CalorieMath {
    static let kjPerKcal = 4.184

    static func labelEnergyKcal(from facts: [CalorieNutrient]) -> Double? {
        guard let fact = facts.first(where: { $0.key == "energy" })
            ?? facts.first(where: { $0.key == "energy_kcal" })
            ?? facts.first(where: { $0.key == "energy_kj" }) else { return nil }
        guard fact.value > 0 else { return nil }
        let unit = fact.unit.lowercased()
        if unit == "kcal" || unit == "千卡" || unit == "大卡" {
            return fact.value
        }
        if unit == "kj" || unit == "千焦" {
            return fact.value / kjPerKcal
        }
        return nil
    }

    static func macroEnergyKJ(from facts: [CalorieNutrient]) -> Double? {
        // GB 28050-2025 energy conversion coefficients (kJ/g):
        // protein 17, fat 37, carbohydrate 17, dietary fibre 8.
        let protein = convertedGrams(facts, key: "protein") ?? 0
        let fat = convertedGrams(facts, key: "fat") ?? 0
        let carbs = convertedGrams(facts, key: "carbohydrate") ?? 0
        let fiber = convertedGrams(facts, key: "dietaryFiber") ?? 0
        let total = protein * 17 + fat * 37 + carbs * 17 + fiber * 8
        return total > 0 ? total : nil
    }

    static func macroEnergyKcal(from facts: [CalorieNutrient]) -> Double? {
        guard let kJ = macroEnergyKJ(from: facts) else { return nil }
        return kJ / kjPerKcal
    }

    static func resolvedEnergy(from facts: [CalorieNutrient]) -> CalorieEnergyResult {
        let label = labelEnergyKcal(from: facts)
        let macro = macroEnergyKcal(from: facts)

        let kcal: Double
        let source: CalorieEnergySource
        if let label {
            kcal = label
            source = .label
        } else if let macro {
            kcal = macro
            source = .macro
        } else {
            kcal = 0
            source = .macro
        }

        var mismatch = false
        if let label, let macro, label > 0, macro > 0 {
            mismatch = abs(label - macro) / label > 0.2
        }

        return CalorieEnergyResult(
            kcal: kcal,
            kJ: kcal * kjPerKcal,
            source: source,
            labelKcal: label,
            macroKcal: macro,
            mismatch: mismatch
        )
    }

    static func hasUsableEnergy(_ facts: [CalorieNutrient]) -> Bool {
        resolvedEnergy(from: facts).kcal > 0
    }

    static func scaled(_ facts: [CalorieNutrient], factor: Double) -> [CalorieNutrient] {
        facts.map { fact in
            CalorieNutrient(
                key: fact.key,
                name: fact.name,
                value: fact.value * factor,
                unit: fact.unit,
                nrvPercent: fact.nrvPercent * factor,
                rawText: fact.rawText
            )
        }
    }

    static func nutritionValue(for key: String, in facts: [CalorieNutrient]) -> CalorieNutrient? {
        facts.first { $0.key == key }
    }

    private static func convertedGrams(_ facts: [CalorieNutrient], key: String) -> Double? {
        guard let fact = nutritionValue(for: key, in: facts) else { return nil }
        guard fact.value > 0 else { return nil }
        return CalorieNutrientCatalog.convertedValue(fact.value, from: fact.unit, to: "g")
    }
}

// MARK: - Serving conversion

struct CalorieServingSpec {
    var basis: CalorieLabelBasis
    var servingSizeAmount: Double
    var servingSizeUnit: CalorieAmountUnit
    var packageSizeAmount: Double
    var packageSizeUnit: CalorieAmountUnit
    var density: Double
    var amount: Double
    var amountUnit: CalorieAmountUnit
}

struct CalorieConversionResult {
    var factor: Double?
    var note: String?
    var error: String?
}

enum CalorieConversion {
    private enum Dimension: Equatable {
        case mass
        case volume
        case serving
        case package
    }

    private struct Measure {
        var dimension: Dimension
        var value: Double
    }

    static func result(for spec: CalorieServingSpec) -> CalorieConversionResult {
        guard spec.amount > 0 else {
            return CalorieConversionResult(factor: nil, note: nil, error: "食用量必须大于 0")
        }
        guard let reference = referenceMeasure(spec) else {
            return CalorieConversionResult(factor: nil, note: nil, error: "营养表基准无法确定")
        }
        guard let actual = measure(quantity: spec.amount, unit: spec.amountUnit, spec: spec) else {
            return CalorieConversionResult(factor: nil, note: nil, error: "缺少每份或每包的克数 / 毫升数")
        }

        if reference.dimension == actual.dimension {
            guard reference.value > 0 else {
                return CalorieConversionResult(factor: nil, note: nil, error: "营养表基准必须大于 0")
            }
            return CalorieConversionResult(factor: actual.value / reference.value, note: nil, error: nil)
        }

        if reference.dimension == .mass, actual.dimension == .volume {
            let density = spec.density > 0 ? spec.density : 1
            let note = spec.density > 0 ? nil : "未填写密度，已按 1 g ≈ 1 mL 估算"
            return CalorieConversionResult(
                factor: (actual.value * density) / reference.value,
                note: note,
                error: nil
            )
        }

        if reference.dimension == .volume, actual.dimension == .mass {
            let density = spec.density > 0 ? spec.density : 1
            let note = spec.density > 0 ? nil : "未填写密度，已按 1 g ≈ 1 mL 估算"
            return CalorieConversionResult(
                factor: (actual.value / density) / reference.value,
                note: note,
                error: nil
            )
        }

        return CalorieConversionResult(
            factor: nil,
            note: nil,
            error: "无法换算：请填写每份 / 每包的克数或选择相同的计量单位"
        )
    }

    private static func referenceMeasure(_ spec: CalorieServingSpec) -> Measure? {
        switch spec.basis {
        case .per100g:
            return Measure(dimension: .mass, value: 100)
        case .per100ml:
            return Measure(dimension: .volume, value: 100)
        case .perServing:
            if spec.servingSizeAmount > 0 {
                return physicalMeasure(quantity: 1, unit: spec.servingSizeUnit, size: spec.servingSizeAmount)
            }
            return Measure(dimension: .serving, value: 1)
        case .perPackage:
            if spec.packageSizeAmount > 0 {
                return physicalMeasure(quantity: 1, unit: spec.packageSizeUnit, size: spec.packageSizeAmount)
            }
            return Measure(dimension: .package, value: 1)
        }
    }

    private static func measure(quantity: Double, unit: CalorieAmountUnit, spec: CalorieServingSpec) -> Measure? {
        switch unit {
        case .gram:
            return Measure(dimension: .mass, value: quantity)
        case .milliliter:
            return Measure(dimension: .volume, value: quantity)
        case .serving:
            if spec.servingSizeAmount > 0 {
                return physicalMeasure(quantity: quantity, unit: spec.servingSizeUnit, size: spec.servingSizeAmount)
            }
            return Measure(dimension: .serving, value: quantity)
        case .package:
            if spec.packageSizeAmount > 0 {
                return physicalMeasure(quantity: quantity, unit: spec.packageSizeUnit, size: spec.packageSizeAmount)
            }
            return Measure(dimension: .package, value: quantity)
        }
    }

    private static func physicalMeasure(quantity: Double, unit: CalorieAmountUnit, size: Double) -> Measure? {
        switch unit {
        case .gram:
            return Measure(dimension: .mass, value: quantity * size)
        case .milliliter:
            return Measure(dimension: .volume, value: quantity * size)
        default:
            return nil
        }
    }
}

// MARK: - Draft

struct CalorieDraft {
    var foodName: String = ""
    var brand: String = ""
    var manufacturer: String = ""
    var ingredients: String = ""
    var notes: String = ""
    var mealType: CalorieMealType = .snack
    var eatenAt: Date = .now

    var basis: CalorieLabelBasis = .per100g
    var servingSizeAmount: Double = 0
    var servingSizeUnit: CalorieAmountUnit = .gram
    var packageSizeAmount: Double = 0
    var packageSizeUnit: CalorieAmountUnit = .gram
    var density: Double = 0

    var amount: Double = 100
    var amountUnit: CalorieAmountUnit = .gram

    var facts: [CalorieNutrient] = CalorieNutrientCatalog.manualDefaults()
    var imageFileNames: [String] = []
    var ocrText: String = ""
    var source: CalorieEntrySource = .manual

    init(now: Date = .now) {
        eatenAt = now
        mealType = CalorieMealType.suggested(for: now)
    }

    init(entry: CalorieEntry) {
        foodName = entry.foodName
        brand = entry.brand
        manufacturer = entry.manufacturer
        ingredients = entry.ingredients
        notes = entry.notes
        mealType = entry.mealType
        eatenAt = entry.eatenAt
        basis = entry.basis
        servingSizeAmount = entry.servingSizeAmount
        servingSizeUnit = entry.servingSizeUnit
        packageSizeAmount = entry.packageSizeAmount
        packageSizeUnit = entry.packageSizeUnit
        density = entry.density
        amount = entry.amount
        amountUnit = entry.amountUnit
        facts = entry.labelFacts
        imageFileNames = entry.imageFileNames
        ocrText = entry.ocrText
        source = entry.source
    }

    init(duplicating entry: CalorieEntry) {
        self.init(entry: entry)
        eatenAt = .now
        mealType = CalorieMealType.suggested(for: .now)
        imageFileNames = []
        ocrText = ""
        source = .manual
    }

    init(favorite: CalorieFavorite, now: Date = .now) {
        foodName = favorite.name
        brand = favorite.brand
        manufacturer = favorite.manufacturer
        ingredients = favorite.ingredients
        basis = favorite.basis
        servingSizeAmount = favorite.servingSizeAmount
        servingSizeUnit = favorite.servingSizeUnit
        packageSizeAmount = favorite.packageSizeAmount
        packageSizeUnit = favorite.packageSizeUnit
        density = favorite.density
        amount = favorite.basis.defaultAmount
        amountUnit = favorite.basis.referenceUnit
        facts = favorite.facts
        eatenAt = now
        mealType = CalorieMealType.suggested(for: now)
        source = .manual
    }

    var servingSpec: CalorieServingSpec {
        CalorieServingSpec(
            basis: basis,
            servingSizeAmount: servingSizeAmount,
            servingSizeUnit: servingSizeUnit,
            packageSizeAmount: packageSizeAmount,
            packageSizeUnit: packageSizeUnit,
            density: density,
            amount: amount,
            amountUnit: amountUnit
        )
    }

    var conversion: CalorieConversionResult {
        CalorieConversion.result(for: servingSpec)
    }

    var scaledFacts: [CalorieNutrient] {
        guard let factor = conversion.factor else { return [] }
        return CalorieMath.scaled(facts, factor: factor)
    }

    var referenceEnergy: CalorieEnergyResult {
        CalorieMath.resolvedEnergy(from: facts)
    }

    var totalEnergy: CalorieEnergyResult {
        guard let factor = conversion.factor else { return .zero }
        let scaled = CalorieMath.scaled(facts, factor: factor)
        return CalorieMath.resolvedEnergy(from: scaled)
    }

    var basisDescription: String {
        switch basis {
        case .per100g: return "每100g"
        case .per100ml: return "每100mL"
        case .perServing:
            if servingSizeAmount > 0 {
                return "每份（\(CalorieFormat.number(servingSizeAmount))\(servingSizeUnit.symbol)）"
            }
            return "每份"
        case .perPackage:
            if packageSizeAmount > 0 {
                return "每包（\(CalorieFormat.number(packageSizeAmount))\(packageSizeUnit.symbol)）"
            }
            return "每包"
        }
    }

    var amountDescription: String {
        "\(CalorieFormat.number(amount))\(amountUnit.symbol)"
    }
}

// MARK: - Formatting

enum CalorieFormat {
    static func number(_ value: Double, maximumFractionDigits: Int = 1) -> String {
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.numberStyle = .decimal
        formatter.maximumFractionDigits = maximumFractionDigits
        formatter.minimumFractionDigits = 0
        return formatter.string(from: NSNumber(value: value)) ?? String(value)
    }

    static func kcal(_ value: Double) -> String {
        "\(Int(value.rounded())) kcal"
    }

    static func nutrient(_ value: Double, unit: String) -> String {
        "\(number(value, maximumFractionDigits: 2))\(unit)"
    }
}

// MARK: - JSON helpers

enum CalorieJSON {
    static func encode<T: Encodable>(_ value: T) -> String {
        guard let data = try? JSONEncoder().encode(value),
              let text = String(data: data, encoding: .utf8) else { return "" }
        return text
    }

    static func decode<T: Decodable>(_ type: T.Type, from string: String) -> T? {
        guard let data = string.data(using: .utf8) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}

// MARK: - SwiftData models

@Model
final class CalorieEntry {
    @Attribute(.unique) var id: String
    var foodName: String
    var brand: String
    var manufacturer: String
    var ingredients: String
    var notes: String
    var mealTypeRaw: String
    var eatenAt: Date
    var basisRaw: String
    var servingSizeAmount: Double
    var servingSizeUnitRaw: String
    var packageSizeAmount: Double
    var packageSizeUnitRaw: String
    var density: Double
    var amount: Double
    var amountUnitRaw: String
    var labelFactsJSON: String
    var scaledFactsJSON: String
    var referenceKcal: Double
    var totalKcal: Double
    var totalKJ: Double
    var energySourceRaw: String
    var imageFileNamesJSON: String
    var ocrText: String
    var sourceRaw: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        foodName: String,
        brand: String = "",
        manufacturer: String = "",
        ingredients: String = "",
        notes: String = "",
        mealType: CalorieMealType = .snack,
        eatenAt: Date = .now,
        basis: CalorieLabelBasis = .per100g,
        servingSizeAmount: Double = 0,
        servingSizeUnit: CalorieAmountUnit = .gram,
        packageSizeAmount: Double = 0,
        packageSizeUnit: CalorieAmountUnit = .gram,
        density: Double = 0,
        amount: Double,
        amountUnit: CalorieAmountUnit,
        labelFacts: [CalorieNutrient],
        scaledFacts: [CalorieNutrient],
        referenceKcal: Double,
        totalKcal: Double,
        totalKJ: Double,
        energySource: CalorieEnergySource,
        imageFileNames: [String] = [],
        ocrText: String = "",
        source: CalorieEntrySource = .manual,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.foodName = foodName
        self.brand = brand
        self.manufacturer = manufacturer
        self.ingredients = ingredients
        self.notes = notes
        self.mealTypeRaw = mealType.rawValue
        self.eatenAt = eatenAt
        self.basisRaw = basis.rawValue
        self.servingSizeAmount = servingSizeAmount
        self.servingSizeUnitRaw = servingSizeUnit.rawValue
        self.packageSizeAmount = packageSizeAmount
        self.packageSizeUnitRaw = packageSizeUnit.rawValue
        self.density = density
        self.amount = amount
        self.amountUnitRaw = amountUnit.rawValue
        self.labelFactsJSON = CalorieJSON.encode(labelFacts)
        self.scaledFactsJSON = CalorieJSON.encode(scaledFacts)
        self.referenceKcal = referenceKcal
        self.totalKcal = totalKcal
        self.totalKJ = totalKJ
        self.energySourceRaw = energySource.rawValue
        self.imageFileNamesJSON = CalorieJSON.encode(imageFileNames)
        self.ocrText = ocrText
        self.sourceRaw = source.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var mealType: CalorieMealType {
        get { CalorieMealType(rawValue: mealTypeRaw) ?? .snack }
        set { mealTypeRaw = newValue.rawValue }
    }

    var basis: CalorieLabelBasis {
        get { CalorieLabelBasis(rawValue: basisRaw) ?? .per100g }
        set { basisRaw = newValue.rawValue }
    }

    var servingSizeUnit: CalorieAmountUnit {
        get { CalorieAmountUnit(rawValue: servingSizeUnitRaw) ?? .gram }
        set { servingSizeUnitRaw = newValue.rawValue }
    }

    var packageSizeUnit: CalorieAmountUnit {
        get { CalorieAmountUnit(rawValue: packageSizeUnitRaw) ?? .gram }
        set { packageSizeUnitRaw = newValue.rawValue }
    }

    var amountUnit: CalorieAmountUnit {
        get { CalorieAmountUnit(rawValue: amountUnitRaw) ?? .gram }
        set { amountUnitRaw = newValue.rawValue }
    }

    var energySource: CalorieEnergySource {
        get { CalorieEnergySource(rawValue: energySourceRaw) ?? .macro }
        set { energySourceRaw = newValue.rawValue }
    }

    var source: CalorieEntrySource {
        get { CalorieEntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var labelFacts: [CalorieNutrient] {
        CalorieJSON.decode([CalorieNutrient].self, from: labelFactsJSON) ?? []
    }

    var scaledFacts: [CalorieNutrient] {
        CalorieJSON.decode([CalorieNutrient].self, from: scaledFactsJSON) ?? []
    }

    var imageFileNames: [String] {
        CalorieJSON.decode([String].self, from: imageFileNamesJSON) ?? []
    }

    var basisDescription: String {
        switch basis {
        case .per100g: return "每100g"
        case .per100ml: return "每100mL"
        case .perServing:
            if servingSizeAmount > 0 {
                return "每份（\(CalorieFormat.number(servingSizeAmount))\(servingSizeUnit.symbol)）"
            }
            return "每份"
        case .perPackage:
            if packageSizeAmount > 0 {
                return "每包（\(CalorieFormat.number(packageSizeAmount))\(packageSizeUnit.symbol)）"
            }
            return "每包"
        }
    }

    var amountDescription: String {
        "\(CalorieFormat.number(amount))\(amountUnit.symbol)"
    }

    static func make(from draft: CalorieDraft, factor: Double, imageNames: [String]) -> CalorieEntry {
        let scaled = CalorieMath.scaled(draft.facts, factor: factor)
        let reference = CalorieMath.resolvedEnergy(from: draft.facts)
        let total = CalorieMath.resolvedEnergy(from: scaled)
        let source: CalorieEntrySource = imageNames.isEmpty ? .manual : draft.source
        return CalorieEntry(
            foodName: draft.foodName.trimmingCharacters(in: .whitespacesAndNewlines),
            brand: draft.brand.trimmingCharacters(in: .whitespacesAndNewlines),
            manufacturer: draft.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines),
            ingredients: draft.ingredients.trimmingCharacters(in: .whitespacesAndNewlines),
            notes: draft.notes.trimmingCharacters(in: .whitespacesAndNewlines),
            mealType: draft.mealType,
            eatenAt: draft.eatenAt,
            basis: draft.basis,
            servingSizeAmount: draft.servingSizeAmount,
            servingSizeUnit: draft.servingSizeUnit,
            packageSizeAmount: draft.packageSizeAmount,
            packageSizeUnit: draft.packageSizeUnit,
            density: draft.density,
            amount: draft.amount,
            amountUnit: draft.amountUnit,
            labelFacts: draft.facts,
            scaledFacts: scaled,
            referenceKcal: reference.kcal,
            totalKcal: total.kcal,
            totalKJ: total.kJ,
            energySource: total.source,
            imageFileNames: imageNames,
            ocrText: draft.ocrText,
            source: source
        )
    }

    func apply(_ draft: CalorieDraft, factor: Double, imageNames: [String]) {
        let scaled = CalorieMath.scaled(draft.facts, factor: factor)
        let reference = CalorieMath.resolvedEnergy(from: draft.facts)
        let total = CalorieMath.resolvedEnergy(from: scaled)

        foodName = draft.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
        brand = draft.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        manufacturer = draft.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines)
        ingredients = draft.ingredients.trimmingCharacters(in: .whitespacesAndNewlines)
        notes = draft.notes.trimmingCharacters(in: .whitespacesAndNewlines)
        mealType = draft.mealType
        eatenAt = draft.eatenAt
        basis = draft.basis
        servingSizeAmount = draft.servingSizeAmount
        servingSizeUnit = draft.servingSizeUnit
        packageSizeAmount = draft.packageSizeAmount
        packageSizeUnit = draft.packageSizeUnit
        density = draft.density
        amount = draft.amount
        amountUnit = draft.amountUnit
        labelFactsJSON = CalorieJSON.encode(draft.facts)
        scaledFactsJSON = CalorieJSON.encode(scaled)
        referenceKcal = reference.kcal
        totalKcal = total.kcal
        totalKJ = total.kJ
        energySource = total.source
        imageFileNamesJSON = CalorieJSON.encode(imageNames)
        ocrText = draft.ocrText
        source = imageNames.isEmpty ? .manual : draft.source
        updatedAt = .now
    }
}

@Model
final class CalorieFavorite {
    @Attribute(.unique) var id: String
    var name: String
    var brand: String
    var manufacturer: String
    var ingredients: String
    var basisRaw: String
    var servingSizeAmount: Double
    var servingSizeUnitRaw: String
    var packageSizeAmount: Double
    var packageSizeUnitRaw: String
    var density: Double
    var factsJSON: String
    var createdAt: Date
    var updatedAt: Date
    var lastUsedAt: Date

    init(
        id: String = UUID().uuidString,
        name: String,
        brand: String = "",
        manufacturer: String = "",
        ingredients: String = "",
        basis: CalorieLabelBasis = .per100g,
        servingSizeAmount: Double = 0,
        servingSizeUnit: CalorieAmountUnit = .gram,
        packageSizeAmount: Double = 0,
        packageSizeUnit: CalorieAmountUnit = .gram,
        density: Double = 0,
        facts: [CalorieNutrient],
        createdAt: Date = .now,
        updatedAt: Date = .now,
        lastUsedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.brand = brand
        self.manufacturer = manufacturer
        self.ingredients = ingredients
        self.basisRaw = basis.rawValue
        self.servingSizeAmount = servingSizeAmount
        self.servingSizeUnitRaw = servingSizeUnit.rawValue
        self.packageSizeAmount = packageSizeAmount
        self.packageSizeUnitRaw = packageSizeUnit.rawValue
        self.density = density
        self.factsJSON = CalorieJSON.encode(facts)
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastUsedAt = lastUsedAt
    }

    var basis: CalorieLabelBasis {
        get { CalorieLabelBasis(rawValue: basisRaw) ?? .per100g }
        set { basisRaw = newValue.rawValue }
    }

    var servingSizeUnit: CalorieAmountUnit {
        get { CalorieAmountUnit(rawValue: servingSizeUnitRaw) ?? .gram }
        set { servingSizeUnitRaw = newValue.rawValue }
    }

    var packageSizeUnit: CalorieAmountUnit {
        get { CalorieAmountUnit(rawValue: packageSizeUnitRaw) ?? .gram }
        set { packageSizeUnitRaw = newValue.rawValue }
    }

    var facts: [CalorieNutrient] {
        CalorieJSON.decode([CalorieNutrient].self, from: factsJSON) ?? []
    }

    var energyKcal: Double {
        CalorieMath.resolvedEnergy(from: facts).kcal
    }

    var basisDescription: String {
        switch basis {
        case .per100g: return "每100g"
        case .per100ml: return "每100mL"
        case .perServing: return servingSizeAmount > 0
            ? "每份（\(CalorieFormat.number(servingSizeAmount))\(servingSizeUnit.symbol)）"
            : "每份"
        case .perPackage: return packageSizeAmount > 0
            ? "每包（\(CalorieFormat.number(packageSizeAmount))\(packageSizeUnit.symbol)）"
            : "每包"
        }
    }

    func apply(_ draft: CalorieDraft) {
        name = draft.foodName.trimmingCharacters(in: .whitespacesAndNewlines)
        brand = draft.brand.trimmingCharacters(in: .whitespacesAndNewlines)
        manufacturer = draft.manufacturer.trimmingCharacters(in: .whitespacesAndNewlines)
        ingredients = draft.ingredients.trimmingCharacters(in: .whitespacesAndNewlines)
        basis = draft.basis
        servingSizeAmount = draft.servingSizeAmount
        servingSizeUnit = draft.servingSizeUnit
        packageSizeAmount = draft.packageSizeAmount
        packageSizeUnit = draft.packageSizeUnit
        density = draft.density
        factsJSON = CalorieJSON.encode(draft.facts)
        updatedAt = .now
        lastUsedAt = .now
    }
}

@Model
final class CalorieGoalSettings {
    @Attribute(.unique) var id: String
    var dailyEnabled: Bool
    var dailyLimit: Double
    var monthlyEnabled: Bool
    var monthlyLimit: Double
    var customEnabled: Bool
    var customLimit: Double
    var customStart: Date
    var customEnd: Date
    var updatedAt: Date

    init(
        id: String = "calorie.goal.settings",
        dailyEnabled: Bool = false,
        dailyLimit: Double = 0,
        monthlyEnabled: Bool = false,
        monthlyLimit: Double = 0,
        customEnabled: Bool = false,
        customLimit: Double = 0,
        customStart: Date = .now,
        customEnd: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.dailyEnabled = dailyEnabled
        self.dailyLimit = dailyLimit
        self.monthlyEnabled = monthlyEnabled
        self.monthlyLimit = monthlyLimit
        self.customEnabled = customEnabled
        self.customLimit = customLimit
        self.customStart = customStart
        self.customEnd = customEnd
        self.updatedAt = updatedAt
    }

    static func fetchOrCreate(_ context: ModelContext) -> CalorieGoalSettings {
        let descriptor = FetchDescriptor<CalorieGoalSettings>()
        if let existing = (try? context.fetch(descriptor))?.first {
            return existing
        }
        let settings = CalorieGoalSettings()
        context.insert(settings)
        try? context.save()
        return settings
    }
}
