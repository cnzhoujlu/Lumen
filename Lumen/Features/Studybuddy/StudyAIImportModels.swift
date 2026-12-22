import Foundation

enum StudyAITarget: String, CaseIterable, Identifiable, Hashable {
    case flashcards
    case questions
    case mistakes

    var id: String { rawValue }

    var label: String {
        switch self {
        case .flashcards: return "闪卡"
        case .questions: return "题库"
        case .mistakes: return "错题"
        }
    }

    var symbol: String {
        switch self {
        case .flashcards: return "rectangle.stack.fill"
        case .questions: return "checklist"
        case .mistakes: return "exclamationmark.bubble"
        }
    }

    var skillID: String {
        switch self {
        case .flashcards: return "lumen-flashcard-extractor"
        case .questions: return "lumen-question-extractor"
        case .mistakes: return "lumen-mistake-extractor"
        }
    }

    var fileExtension: String {
        switch self {
        case .flashcards: return "studybuddyf"
        case .questions, .mistakes: return "studybuddyq"
        }
    }

    var importDescription: String {
        switch self {
        case .flashcards:
            return "在外部 AI 中运行 Prompt 和 Skill，导入生成的 .studybuddyf 文件。"
        case .questions:
            return "在外部 AI 中运行 Prompt 和 Skill，导入生成的 .studybuddyq 文件。"
        case .mistakes:
            return "使用错题 Prompt 和 Skill，把批改资料转成题目，同时写入题库和错题本。"
        }
    }
}

struct StudyAIOption: Identifiable, Hashable {
    let value: String
    let label: String
    var id: String { value }
}

enum StudyAIOptions {
    static let granularity: [StudyAIOption] = [
        StudyAIOption(value: "1", label: "1 · 极简核心"),
        StudyAIOption(value: "2", label: "2 · 精简"),
        StudyAIOption(value: "3", label: "3 · 标准"),
        StudyAIOption(value: "4", label: "4 · 细致"),
        StudyAIOption(value: "5", label: "5 · 详尽"),
    ]

    static let language: [StudyAIOption] = [
        StudyAIOption(value: "follow", label: "跟随资料语言"),
        StudyAIOption(value: "zh-CN", label: "简体中文"),
        StudyAIOption(value: "en", label: "English"),
        StudyAIOption(value: "bilingual", label: "中英双语（中文为主，关键术语附英文）"),
    ]

    static let flashcardImagePolicy: [StudyAIOption] = [
        StudyAIOption(value: "source-and-web", label: "优先从资料截取，必要时搜索补充在线图片"),
        StudyAIOption(value: "source-only", label: "只使用资料中的图片，不进行在线搜索"),
        StudyAIOption(value: "none", label: "不使用图片，只用文字说明"),
    ]

    static let coverMode: [StudyAIOption] = [
        StudyAIOption(value: "default", label: "默认封面（本轮统一随机渐变 + 标题文字）"),
        StudyAIOption(value: "subject", label: "学科封面（按学科主题生成）"),
        StudyAIOption(value: "ai-draw", label: "AI 绘图（生成 SVG 背景图）"),
        StudyAIOption(value: "ai-search", label: "AI 搜索图片（搜不到回退 AI 绘图）"),
    ]

    static let quizImagePolicy: [StudyAIOption] = [
        StudyAIOption(value: "source-only", label: "只保留资料中的题目/公式/图表截图"),
        StudyAIOption(value: "necessary-only", label: "仅在必要时截取原图还原公式、图形或表格"),
        StudyAIOption(value: "none", label: "不使用图片，只用文字与 Unicode 符号"),
    ]

    static let answerDepth: [StudyAIOption] = [
        StudyAIOption(value: "low", label: "Low：独立作答并做基础自检"),
        StudyAIOption(value: "high", label: "High：二次验证，检索核对关键结论"),
        StudyAIOption(value: "max", label: "Max：多方法、多来源交叉验证"),
    ]

    static let dedupe: [StudyAIOption] = [
        StudyAIOption(value: "standard", label: "标准（合并题干、选项、答案高度相似的题）"),
        StudyAIOption(value: "strict", label: "更严格去重（略相似也合并）"),
        StudyAIOption(value: "loose", label: "较宽松去重（只合并几乎完全相同的题）"),
    ]

    static let solveMissing: [StudyAIOption] = [
        StudyAIOption(value: "solve", label: "AI 自行解答并写下可信解析"),
        StudyAIOption(value: "skip", label: "跳过没有答案的题"),
    ]

    static let sourceFallback: [StudyAIOption] = [
        StudyAIOption(value: "auto", label: "按「文件形式-日期」命名"),
        StudyAIOption(value: "empty", label: "留空，不编造"),
    ]

    static let scoreMissing: [StudyAIOption] = [
        StudyAIOption(value: "empty", label: "留空，不猜测"),
        StudyAIOption(value: "estimate", label: "按题型合理估计并注明"),
    ]

    static let mistakeRule: [StudyAIOption] = [
        StudyAIOption(value: "clear", label: "只提取明确判错的题"),
        StudyAIOption(value: "include-unanswered", label: "同时包含空题、未作答或写“不会”的题"),
    ]

    static let errorAnalysis: [StudyAIOption] = [
        StudyAIOption(value: "off", label: "关闭"),
        StudyAIOption(value: "brief", label: "简短：1–3 个错因标签 + 一句分析"),
        StudyAIOption(value: "detailed", label: "详细：1–4 个错因标签 + 完整分析与复核建议"),
    ]

    static let typeFilterMode: [StudyAIOption] = [
        StudyAIOption(value: "all", label: "全部题型"),
        StudyAIOption(value: "include", label: "只提取指定题型"),
        StudyAIOption(value: "exclude", label: "排除指定题型"),
    ]

    static let coverPresetNames: [String: String] = [
        "math": "数学",
        "science": "理科",
        "humanities": "文科",
        "language": "语言",
        "cs": "计算机",
        "biology": "生物",
    ]

    static func label(_ options: [StudyAIOption], _ value: String) -> String {
        options.first { $0.value == value }?.label ?? value
    }
}

struct StudyFlashcardPromptSettings: Codable, Equatable {
    var focus = ""
    var exclude = ""
    var granularity = 3
    var language = "follow"
    var imagePolicy = "source-and-web"
    var defaultCourse = ""
    var extra = ""
    var coverMode = "default"
    var defineImportance = false
    var defineReviewIndex = false
    var maxCards = ""

    static func load() -> StudyFlashcardPromptSettings {
        guard let data = UserDefaults.standard.data(forKey: "lumen.study.ai.flashcardPrompt.v1"),
              let value = try? JSONDecoder().decode(StudyFlashcardPromptSettings.self, from: data) else {
            return StudyFlashcardPromptSettings()
        }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "lumen.study.ai.flashcardPrompt.v1")
        }
    }

    var clampedMaxCards: String {
        guard let value = Int(maxCards.trimmingCharacters(in: .whitespacesAndNewlines)), value > 0 else { return "" }
        return String(min(value, 5000))
    }
}

struct StudyQuizPromptSettings: Codable, Equatable {
    var focus = ""
    var exclude = ""
    var typeFilterMode = "all"
    var types: [String] = []
    var answerDepth = "high"
    var language = "follow"
    var imagePolicy = "source-only"
    var defaultCourse = ""
    var extra = ""
    var maxQuestions = ""
    var dedupe = "standard"
    var solveMissing = "solve"
    var matchFlashcards = true
    var sourceFallback = "auto"
    var sourceOverride = ""
    var scoreMissing = "empty"
    var mistakeRule = "clear"
    var recordWrongAnswer = true
    var errorAnalysis = "brief"

    private enum CodingKeys: String, CodingKey {
        case focus, exclude, typeFilterMode, types, answerDepth, language, imagePolicy
        case defaultCourse, extra, maxQuestions, dedupe, solveMissing, matchFlashcards
        case sourceFallback, sourceOverride, scoreMissing, mistakeRule, recordWrongAnswer, errorAnalysis
    }

    init() {}

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        focus = try container.decodeIfPresent(String.self, forKey: .focus) ?? ""
        exclude = try container.decodeIfPresent(String.self, forKey: .exclude) ?? ""
        typeFilterMode = try container.decodeIfPresent(String.self, forKey: .typeFilterMode) ?? "all"
        types = try container.decodeIfPresent([String].self, forKey: .types) ?? []
        answerDepth = try container.decodeIfPresent(String.self, forKey: .answerDepth) ?? "high"
        language = try container.decodeIfPresent(String.self, forKey: .language) ?? "follow"
        imagePolicy = try container.decodeIfPresent(String.self, forKey: .imagePolicy) ?? "source-only"
        defaultCourse = try container.decodeIfPresent(String.self, forKey: .defaultCourse) ?? ""
        extra = try container.decodeIfPresent(String.self, forKey: .extra) ?? ""
        maxQuestions = try container.decodeIfPresent(String.self, forKey: .maxQuestions) ?? ""
        dedupe = try container.decodeIfPresent(String.self, forKey: .dedupe) ?? "standard"
        solveMissing = try container.decodeIfPresent(String.self, forKey: .solveMissing) ?? "solve"
        matchFlashcards = try container.decodeIfPresent(Bool.self, forKey: .matchFlashcards) ?? true
        sourceFallback = try container.decodeIfPresent(String.self, forKey: .sourceFallback) ?? "auto"
        sourceOverride = try container.decodeIfPresent(String.self, forKey: .sourceOverride) ?? ""
        scoreMissing = try container.decodeIfPresent(String.self, forKey: .scoreMissing) ?? "empty"
        mistakeRule = try container.decodeIfPresent(String.self, forKey: .mistakeRule) ?? "clear"
        recordWrongAnswer = try container.decodeIfPresent(Bool.self, forKey: .recordWrongAnswer) ?? true
        errorAnalysis = try container.decodeIfPresent(String.self, forKey: .errorAnalysis) ?? "brief"
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(focus, forKey: .focus)
        try container.encode(exclude, forKey: .exclude)
        try container.encode(typeFilterMode, forKey: .typeFilterMode)
        try container.encode(types, forKey: .types)
        try container.encode(answerDepth, forKey: .answerDepth)
        try container.encode(language, forKey: .language)
        try container.encode(imagePolicy, forKey: .imagePolicy)
        try container.encode(defaultCourse, forKey: .defaultCourse)
        try container.encode(extra, forKey: .extra)
        try container.encode(maxQuestions, forKey: .maxQuestions)
        try container.encode(dedupe, forKey: .dedupe)
        try container.encode(solveMissing, forKey: .solveMissing)
        try container.encode(matchFlashcards, forKey: .matchFlashcards)
        try container.encode(sourceFallback, forKey: .sourceFallback)
        try container.encode(sourceOverride, forKey: .sourceOverride)
        try container.encode(scoreMissing, forKey: .scoreMissing)
        try container.encode(mistakeRule, forKey: .mistakeRule)
        try container.encode(recordWrongAnswer, forKey: .recordWrongAnswer)
        try container.encode(errorAnalysis, forKey: .errorAnalysis)
    }

    static func load() -> StudyQuizPromptSettings {
        guard let data = UserDefaults.standard.data(forKey: "lumen.study.ai.quizPrompt.v1"),
              let value = try? JSONDecoder().decode(StudyQuizPromptSettings.self, from: data) else {
            return StudyQuizPromptSettings()
        }
        return value
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: "lumen.study.ai.quizPrompt.v1")
        }
    }

    var clampedMaxQuestions: String {
        guard let value = Int(maxQuestions.trimmingCharacters(in: .whitespacesAndNewlines)), value > 0 else { return "" }
        return String(min(value, 5000))
    }
}

struct StudySkill: Identifiable, Hashable {
    let id: String
    let title: String
    let version: String
    let resourceName: String
    let content: String
    let fileURL: URL?
}

enum StudySkillLibrary {
    private static let targets: [(StudyAITarget, String, String)] = [
        (.flashcards, "lumen-flashcard-extractor.md", "Lumen Studybuddy 闪卡提取"),
        (.questions, "lumen-question-extractor.md", "Lumen Studybuddy 题目提取"),
        (.mistakes, "lumen-mistake-extractor.md", "Lumen Studybuddy 错题提取"),
    ]

    static let all: [StudySkill] = targets.compactMap { entry in
        let (target, resource, title) = entry
        let url = Bundle.main.url(forResource: (resource as NSString).deletingPathExtension, withExtension: "md")
        let content = url.flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
        let skillVersion = parseVersion(from: content) ?? "1.2.0"
        return StudySkill(
            id: target.skillID,
            title: title,
            version: skillVersion,
            resourceName: target.skillID,
            content: content,
            fileURL: url
        )
    }

    static func skill(for target: StudyAITarget) -> StudySkill? {
        all.first { $0.id == target.skillID }
    }

    private static func parseVersion(from content: String) -> String? {
        for line in content.components(separatedBy: .newlines) {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("version:") {
                return trimmed
                    .replacingOccurrences(of: "version:", with: "")
                    .trimmingCharacters(in: CharacterSet(charactersIn: " \"'"))
            }
        }
        return nil
    }
}
