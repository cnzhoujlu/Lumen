import Foundation
import SwiftData

enum StudyBlankGroups {
    static func decode(_ json: String) -> [[String]] {
        guard let data = json.data(using: .utf8),
              let values = try? JSONDecoder().decode([[String]].self, from: data) else {
            return []
        }
        return normalize(values)
    }

    static func encode(_ groups: [[String]]) -> String {
        let values = normalize(groups)
        guard !values.isEmpty,
              let data = try? JSONEncoder().encode(values) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func normalize(_ groups: [[String]]) -> [[String]] {
        groups
            .map { group in
                group
                    .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                    .filter { !$0.isEmpty }
            }
            .filter { !$0.isEmpty }
    }

    static func flatten(_ groups: [[String]]) -> [String] {
        normalize(groups).flatMap { $0 }
    }
}

enum StudyQuestionType: String, Codable, CaseIterable, Identifiable {
    case single, multiple, blank, judge, proof, solution, drawing, other

    var id: String { rawValue }

    var label: String {
        switch self {
        case .single: return "单选"
        case .multiple: return "多选"
        case .blank: return "填空"
        case .judge: return "判断"
        case .proof: return "证明"
        case .solution: return "解答"
        case .drawing: return "作图"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .single: return "largecircle.fill.circle"
        case .multiple: return "checkmark.square"
        case .blank: return "rectangle.and.pencil.and.ellipsis"
        case .judge: return "checkmark.seal"
        case .proof: return "text.book.closed"
        case .solution: return "pencil.and.ruler"
        case .drawing: return "scribble"
        case .other: return "questionmark.circle"
        }
    }

    var isChoice: Bool { self == .single || self == .multiple }
    var isSelfAssessed: Bool { self == .proof || self == .solution || self == .drawing || self == .other }
}

enum StudyClassicLevel: String, Codable, CaseIterable, Identifiable {
    case must, classic, normal, innovative, rare

    var id: String { rawValue }

    var label: String {
        switch self {
        case .must: return "必考"
        case .classic: return "经典"
        case .normal: return "一般"
        case .innovative: return "创新"
        case .rare: return "罕见"
        }
    }
}

@Model
final class StudyQuestion {
    @Attribute(.unique) var id: String
    var courseName: String
    var title: String
    var typeRaw: String
    var stem: String
    var options: [String]
    var answer: String
    var answerBoolean: Bool?
    var blanks: [String]
    var blankGroupsJSON: String = ""
    var analysis: String
    var hint: String
    var source: String
    var classicLevelRaw: String
    var difficulty: Int?
    var reviewIndex: Int
    var reviewIndexDecimal: Double? = nil
    var score: Double?
    var tags: [String]
    var favorite: Bool
    var pinned: Bool
    var needsReview: Bool
    var answerSourceRaw: String
    var answerConfidenceRaw: String
    var reviewNote: String
    var flashcardIDs: [String] = []
    var attachmentNames: [String] = []
    var imageFileNames: [String] = []
    var folderID: String? = nil
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        courseName: String = "",
        title: String = "",
        type: StudyQuestionType = .single,
        stem: String = "",
        options: [String] = [],
        answer: String = "",
        answerBoolean: Bool? = nil,
        blanks: [String] = [],
        blankGroups: [[String]] = [],
        analysis: String = "",
        hint: String = "",
        source: String = "",
        classicLevel: StudyClassicLevel = .normal,
        difficulty: Int? = nil,
        reviewIndex: Int = 1,
        reviewIndexDecimal: Double? = nil,
        score: Double? = nil,
        tags: [String] = [],
        favorite: Bool = false,
        pinned: Bool = false,
        needsReview: Bool = false,
        answerSourceRaw: String = "manual",
        answerConfidenceRaw: String = "medium",
        reviewNote: String = "",
        flashcardIDs: [String] = [],
        attachmentNames: [String] = [],
        imageFileNames: [String] = [],
        folderID: String? = nil,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.courseName = courseName
        self.title = title
        self.typeRaw = type.rawValue
        self.stem = stem
        self.options = options
        self.answer = answer
        self.answerBoolean = answerBoolean
        let normalizedGroups = StudyBlankGroups.normalize(blankGroups)
        self.blanks = blanks.isEmpty ? StudyBlankGroups.flatten(normalizedGroups) : blanks
        self.blankGroupsJSON = StudyBlankGroups.encode(blankGroups)
        self.analysis = analysis
        self.hint = hint
        self.source = source
        self.classicLevelRaw = classicLevel.rawValue
        self.difficulty = difficulty
        self.reviewIndex = max(reviewIndex, 1)
        self.reviewIndexDecimal = reviewIndexDecimal.map { max($0, 1) }
        self.score = score
        self.tags = tags
        self.favorite = favorite
        self.pinned = pinned
        self.needsReview = needsReview
        self.answerSourceRaw = answerSourceRaw
        self.answerConfidenceRaw = answerConfidenceRaw
        self.reviewNote = reviewNote
        self.flashcardIDs = flashcardIDs
        self.attachmentNames = attachmentNames
        self.imageFileNames = imageFileNames
        self.folderID = folderID
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var type: StudyQuestionType {
        get { StudyQuestionType(rawValue: typeRaw) ?? .other }
        set { typeRaw = newValue.rawValue }
    }

    var classicLevel: StudyClassicLevel {
        get { StudyClassicLevel(rawValue: classicLevelRaw) ?? .normal }
        set { classicLevelRaw = newValue.rawValue }
    }

    var displayTitle: String {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty { return trimmed }
        let text = stem.replacingOccurrences(of: "\n", with: " ")
        return String(text.prefix(60))
    }

    var correctAnswerText: String {
        switch type {
        case .single, .multiple:
            return answer
        case .judge:
            return answerBoolean == true ? "正确" : "错误"
        case .blank:
            let groups = effectiveBlankGroups
            if groups.count > 1 {
                return groups.enumerated()
                    .map { "空\($0.offset + 1)：\($0.element.joined(separator: " / "))" }
                    .joined(separator: "；")
            }
            if let first = groups.first {
                return first.joined(separator: " / ")
            }
            return answer
        default:
            return answer
        }
    }

    var blankGroups: [[String]] {
        get { StudyBlankGroups.decode(blankGroupsJSON) }
        set {
            let groups = StudyBlankGroups.normalize(newValue)
            blankGroupsJSON = StudyBlankGroups.encode(groups)
            if type == .blank {
                blanks = StudyBlankGroups.flatten(groups)
            }
        }
    }

    var effectiveBlankGroups: [[String]] {
        guard type == .blank else { return [] }
        let groups = StudyBlankGroups.normalize(blankGroups)
        if !groups.isEmpty { return groups }
        if !blanks.isEmpty { return [blanks] }
        if !answer.isEmpty {
            let parts = answer
                .split(separator: "|")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !parts.isEmpty { return [parts] }
        }
        return []
    }

    var effectiveReviewIndex: Double {
        max(reviewIndexDecimal ?? Double(reviewIndex), 1)
    }

    var reviewIndexText: String {
        let value = effectiveReviewIndex
        if value == value.rounded() {
            return String(Int(value))
        }
        return String(format: "%.2f", value)
            .replacingOccurrences(of: "0+$", with: "", options: .regularExpression)
            .replacingOccurrences(of: "\\.$", with: "", options: .regularExpression)
    }
}

@Model
final class StudyQuestionFolder {
    @Attribute(.unique) var id: String
    var courseName: String
    var source: String
    var parentID: String?
    var name: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        courseName: String,
        source: String,
        parentID: String? = nil,
        name: String,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.courseName = courseName
        self.source = source
        self.parentID = parentID
        self.name = name
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

@Model
final class StudyQuizRecord {
    var id: String = UUID().uuidString
    var kindRaw: String
    var startedAt: Date
    var finishedAt: Date
    var total: Int
    var correct: Int
    var wrong: Int
    var questionIDs: [String]
    var detailJSON: String
    var title: String = ""
    var defaultTitle: String = ""
    var retryKindRaw: String? = nil
    var parentSessionID: String? = nil
    var replayOf: String? = nil
    var statusRaw: String = "completed"
    var elapsedMs: Int = 0
    var endReasonRaw: String? = nil
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        kind: String = "self-test",
        startedAt: Date,
        finishedAt: Date,
        total: Int,
        correct: Int,
        wrong: Int,
        questionIDs: [String],
        detailJSON: String = "",
        title: String = "",
        defaultTitle: String = "",
        retryKindRaw: String? = nil,
        parentSessionID: String? = nil,
        replayOf: String? = nil,
        statusRaw: String = "completed",
        elapsedMs: Int = 0,
        endReasonRaw: String? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.kindRaw = kind
        self.startedAt = startedAt
        self.finishedAt = finishedAt
        self.total = total
        self.correct = correct
        self.wrong = wrong
        self.questionIDs = questionIDs
        self.detailJSON = detailJSON
        self.title = title
        self.defaultTitle = defaultTitle
        self.retryKindRaw = retryKindRaw
        self.parentSessionID = parentSessionID
        self.replayOf = replayOf
        self.statusRaw = statusRaw
        self.elapsedMs = max(elapsedMs, 0)
        self.endReasonRaw = endReasonRaw
        self.updatedAt = updatedAt
    }
}
