import Foundation
import SwiftData

// MARK: - Titles and labels

enum StudyQuizTitle {
    static let mistakeReviewTitle = "错题本快速重练"

    static func selfTestDefault(sources: [String], courses: [String]) -> String {
        let uniqueSources = uniqueNames(sources)
        if uniqueSources.count == 1, let source = uniqueSources.first {
            return truncate(source)
        }
        let uniqueCourses = uniqueNames(courses)
        if uniqueCourses.count == 1, let course = uniqueCourses.first {
            return truncate(course)
        }
        if uniqueCourses.count > 1 {
            let prefix = uniqueCourses.prefix(3).joined(separator: "、")
            return truncate(uniqueCourses.count > 3 ? "\(prefix)等" : prefix)
        }
        return "自测"
    }

    static func retryWrongDefault(parentTitle: String) -> String {
        truncate("\(parentTitle) · 错题重练")
    }

    static func replayDefault(parentTitle: String) -> String {
        truncate("\(parentTitle) · 复现")
    }

    static func truncate(_ value: String, limit: Int = 60) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count > limit else { return trimmed }
        return String(trimmed.prefix(limit))
    }

    static func uniqueNames(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            let cleaned = value.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !cleaned.isEmpty else { continue }
            let key = cleaned.lowercased()
            guard seen.insert(key).inserted else { continue }
            result.append(cleaned)
        }
        return result
    }
}

/// Decodes `detailJSON` once per record payload. Question-bank screens rebuild
/// statistics often; without this cache each rebuild re-parses every quiz snapshot.
enum StudyQuizSessionStateCache {
    private static let lock = NSLock()
    private static var storage: [String: (fingerprint: Int, state: StudyQuizSessionState?)] = [:]

    static func state(for record: StudyQuizRecord) -> StudyQuizSessionState? {
        let json = record.detailJSON
        guard let data = json.data(using: .utf8), !json.isEmpty else { return nil }
        let fingerprint = json.hashValue
        let key = record.id

        lock.lock()
        if let cached = storage[key], cached.fingerprint == fingerprint {
            lock.unlock()
            return cached.state
        }
        lock.unlock()

        let decoded = try? JSONDecoder().decode(StudyQuizSessionState.self, from: data)

        lock.lock()
        storage[key] = (fingerprint, decoded)
        if storage.count > 256 {
            storage.removeAll(keepingCapacity: true)
            storage[key] = (fingerprint, decoded)
        }
        lock.unlock()
        return decoded
    }
}

enum StudyQuizLabel {
    static func typeLabel(for record: StudyQuizRecord) -> String {
        if record.kindRaw == "mistake-review" {
            return "错题本重练"
        }
        if record.retryKindRaw == "wrong" {
            return "本轮错题重练"
        }
        return "自测"
    }

    static func showsReplayTag(for record: StudyQuizRecord) -> Bool {
        record.replayOf != nil
    }

    static func statusLabel(for record: StudyQuizRecord) -> String {
        if record.statusRaw == "in_progress" { return "进行中" }
        if record.statusRaw == "abandoned" { return "已放弃" }
        if record.statusRaw == "completed" {
            switch record.endReasonRaw {
            case "timeout": return "超时"
            case "ended", "abandoned": return "中途退出"
            default: return "已完成"
            }
        }
        return "已完成"
    }
}

extension StudyQuizRecord {
    var sessionState: StudyQuizSessionState? {
        StudyQuizSessionStateCache.state(for: self)
    }

    var resolvedTitle: String {
        let current = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !current.isEmpty { return current }
        let fallback = defaultTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        if !fallback.isEmpty { return fallback }
        if kindRaw == "mistake-review" { return StudyQuizTitle.mistakeReviewTitle }
        if retryKindRaw == "wrong" { return "错题重练" }
        return "自测"
    }

    var typeLabel: String { StudyQuizLabel.typeLabel(for: self) }
    var statusLabel: String { StudyQuizLabel.statusLabel(for: self) }
    var showsReplayTag: Bool { StudyQuizLabel.showsReplayTag(for: self) }
    var isInProgress: Bool { statusRaw == "in_progress" }
    var isMistakeReview: Bool { kindRaw == "mistake-review" }
    var isCompleted: Bool { statusRaw == "completed" }

    var sessionStateEncoding: String {
        get {
            guard let state = sessionState, let data = try? JSONEncoder().encode(state),
                  let text = String(data: data, encoding: .utf8) else { return detailJSON }
            return text
        }
        set { detailJSON = newValue }
    }

    var defaultTitleFromState: String {
        if let state = sessionState {
            let sources = state.questionIDs.compactMap { state.questionSnapshots[$0]?.source }
            let courses = state.questionIDs.compactMap { state.questionSnapshots[$0]?.courseName }
            if kindRaw == "mistake-review" {
                return StudyQuizTitle.mistakeReviewTitle
            }
            if let parent = state.parentTitle, !parent.isEmpty {
                if replayOf != nil { return StudyQuizTitle.replayDefault(parentTitle: parent) }
                if retryKindRaw == "wrong" { return StudyQuizTitle.retryWrongDefault(parentTitle: parent) }
            }
            return StudyQuizTitle.selfTestDefault(sources: sources, courses: courses)
        }
        return kindRaw == "mistake-review" ? StudyQuizTitle.mistakeReviewTitle : "自测"
    }
}

// MARK: - Session configuration

struct StudyQuizConfig: Codable, Equatable {
    var courseNames: [String] = []
    var sources: [String] = []
    var types: [String] = []
    var classicLevels: [String] = []
    var minDifficulty: Int? = nil
    var maxDifficulty: Int? = nil
    var minReviewIndex: Double = 1
    var answerStatus: String = "all"
    var tags: [String] = []
    var questionCount: Int? = nil
    var order: String = "random"
    var shuffleOptions: Bool = false
    var timeLimitMinutes: Int? = nil
    var gradingMode: String = "immediate"
    var autoAddMistakes: Bool = true
    var includeMastered: Bool = true
}

struct StudyQuizQuestionSnapshot: Codable, Hashable {
    let id: String
    let title: String
    let courseName: String
    let typeRaw: String
    let stem: String
    let options: [String]
    let answer: String
    let answerBoolean: Bool?
    let blanks: [String]
    let blankGroups: [[String]]?
    let analysis: String
    let hint: String
    let source: String
    let classicLevelRaw: String
    let difficulty: Int?
    let reviewIndex: Double
    let tags: [String]
    let imageFileNames: [String]?

    init(question: StudyQuestion) {
        id = question.id
        title = question.title
        courseName = question.courseName
        typeRaw = question.typeRaw
        stem = question.stem
        options = question.options
        answer = question.answer
        answerBoolean = question.answerBoolean
        blanks = question.blanks
        blankGroups = question.type == .blank ? question.effectiveBlankGroups : nil
        analysis = question.analysis
        hint = question.hint
        source = question.source
        classicLevelRaw = question.classicLevelRaw
        difficulty = question.difficulty
        reviewIndex = question.effectiveReviewIndex
        tags = question.tags
        imageFileNames = question.imageFileNames.isEmpty ? nil : question.imageFileNames
    }

    init(mistake: Mistake) {
        id = mistake.questionID ?? "mistake:\(mistake.id)"
        title = mistake.stem
        courseName = mistake.courseName
        typeRaw = {
            switch mistake.questionType {
            case .choice: return StudyQuestionType.single.rawValue
            case .fill: return StudyQuestionType.blank.rawValue
            case .judge: return StudyQuestionType.judge.rawValue
            case .other: return StudyQuestionType.other.rawValue
            }
        }()
        stem = mistake.stem
        options = mistake.options
        answer = mistake.answer
        answerBoolean = mistake.questionType == .judge ? mistake.answer.contains("正确") : nil
        blanks = mistake.questionType == .fill ? mistake.effectiveBlankGroups.flatMap { $0 } : []
        blankGroups = mistake.questionType == .fill ? mistake.effectiveBlankGroups : nil
        analysis = mistake.explanation
        hint = ""
        source = ""
        classicLevelRaw = StudyClassicLevel.normal.rawValue
        difficulty = nil
        reviewIndex = 1
        tags = []
        imageFileNames = mistake.imageFileNames.isEmpty ? nil : mistake.imageFileNames
    }

    var type: StudyQuestionType {
        StudyQuestionType(rawValue: typeRaw) ?? .other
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

    var effectiveBlankGroups: [[String]] {
        guard type == .blank else { return [] }
        let groups = StudyBlankGroups.normalize(blankGroups ?? [])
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
}

struct StudyQuizItem: Codable, Identifiable, Hashable {
    var questionID: String
    var optionOrder: [Int] = []
    var selectedOptions: [Int] = []
    var textAnswer: String = ""
    var blankAnswers: [String]? = nil
    var userAnswer: String = ""
    var result: String? = nil
    var selfAssessed: Bool? = nil
    var skipped: Bool = false
    var hintUsed: Bool = false
    var elapsedMs: Int = 0
    var answeredAt: Date? = nil
    var markedUnknown: Bool? = nil

    var id: String { questionID }
    var isAnswered: Bool {
        if result != nil || markedUnknown == true { return true }
        if userAnswer.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty { return true }
        if let blankAnswers {
            return blankAnswers.contains { $0.trimmingCharacters(in: .whitespacesAndNewlines).nonEmpty }
        }
        return false
    }
    var isCorrect: Bool? {
        if let result { return result == "correct" }
        return selfAssessed
    }
}

struct StudyQuizSessionState: Codable {
    var config: StudyQuizConfig
    var questionIDs: [String]
    var items: [StudyQuizItem]
    var questionSnapshots: [String: StudyQuizQuestionSnapshot]
    var currentIndex: Int = 0
    var paused: Bool = false
    var elapsedMs: Int = 0
    var parentTitle: String? = nil
}

// MARK: - Question filtering and statistics

enum StudyQuestionStatusFilter: String, CaseIterable, Identifiable {
    case all = "全部"
    case unattempted = "未练过"
    case wrong = "答错过"
    case favorite = "收藏"

    var id: String { rawValue }
}

enum StudyQuestionSortKey: String, CaseIterable, Identifiable {
    case createdAt = "添加时间"
    case title = "标题"
    case classic = "经典度"
    case difficulty = "难度"
    case reviewIndex = "复习指数"
    case score = "分值"
    case source = "来源"
    case attempts = "作答次数"
    case accuracy = "正确率"
    case lastAttempt = "最近作答"

    var id: String { rawValue }
}

struct StudyQuestionFilter: Equatable {
    var text = ""
    var type: StudyQuestionType? = nil
    var classicLevel: StudyClassicLevel? = nil
    var difficulty: ClosedRange<Int>? = nil
    var source = ""
    var tag = ""
    var status: StudyQuestionStatusFilter = .all

    var isActive: Bool {
        type != nil || classicLevel != nil || difficulty != nil || !source.isEmpty || !tag.isEmpty || status != .all
    }

    func matches(_ question: StudyQuestion, stats: StudyQuestionStats?, isMistake: Bool) -> Bool {
        if let type, question.type != type { return false }
        if let classicLevel, question.classicLevel != classicLevel { return false }
        if let difficulty {
            guard let value = question.difficulty, difficulty.contains(value) else { return false }
        }
        if !source.isEmpty, question.source != source { return false }
        if !tag.isEmpty, !question.tags.contains(where: { $0.localizedCaseInsensitiveCompare(tag) == .orderedSame }) { return false }
        switch status {
        case .all: break
        case .unattempted:
            if (stats?.attempts ?? 0) > 0 { return false }
        case .wrong:
            if (stats?.wrong ?? 0) == 0, !isMistake { return false }
        case .favorite:
            if !question.favorite { return false }
        }
        let keyword = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if !keyword.isEmpty {
            let haystack = ([question.displayTitle, question.stem, question.source, question.courseName] + question.tags)
                .joined(separator: " ")
            if !haystack.localizedCaseInsensitiveContains(keyword) { return false }
        }
        return true
    }
}

struct StudyQuestionStats: Equatable {
    var attempts: Int = 0
    var correct: Int = 0
    var wrong: Int = 0
    var lastAttempt: Date? = nil

    var accuracy: Double? {
        guard attempts > 0 else { return nil }
        return Double(correct) / Double(attempts)
    }
}

enum StudyQuestionStatistics {
    static func build(
        records: [StudyQuizRecord],
        mistakes: [Mistake] = [],
        questions: [StudyQuestion] = []
    ) -> [String: StudyQuestionStats] {
        var statsByID: [String: StudyQuestionStats] = [:]
        for record in records {
            guard let state = record.sessionState else { continue }
            for item in state.items {
                guard let result = item.result, result == "correct" || result == "wrong" else { continue }
                var stats = statsByID[item.questionID] ?? StudyQuestionStats()
                stats.attempts += 1
                if result == "correct" { stats.correct += 1 } else { stats.wrong += 1 }
                if let answeredAt = item.answeredAt {
                    if stats.lastAttempt == nil || answeredAt > stats.lastAttempt! {
                        stats.lastAttempt = answeredAt
                    }
                } else if record.finishedAt > (stats.lastAttempt ?? .distantPast) {
                    stats.lastAttempt = record.finishedAt
                }
                statsByID[item.questionID] = stats
            }
        }
        var questionIDByStemKey: [String: String] = [:]
        questionIDByStemKey.reserveCapacity(questions.count)
        for question in questions {
            let key = stemKey(courseName: question.courseName, stem: question.stem)
            if questionIDByStemKey[key] == nil {
                questionIDByStemKey[key] = question.id
            }
        }

        for mistake in mistakes {
            let matchedQuestionID = mistake.questionID
                ?? questionIDByStemKey[stemKey(courseName: mistake.courseName, stem: mistake.stem)]
            guard let id = matchedQuestionID else { continue }
            var stats = statsByID[id] ?? StudyQuestionStats()
            stats.wrong = max(stats.wrong, max(mistake.wrongCount, mistake.reviewCount - mistake.correctCount))
            if stats.lastAttempt == nil || mistake.lastReviewedAt > (stats.lastAttempt ?? .distantPast) {
                stats.lastAttempt = mistake.lastReviewedAt
            }
            statsByID[id] = stats
        }
        return statsByID
    }

    static func stemKey(courseName: String, stem: String) -> String {
        "\(courseName.trimmingCharacters(in: .whitespacesAndNewlines))\u{1e}\(stem)"
    }
}

struct StudyMistakeIndex {
    private let questionIDs: Set<String>
    private let stemKeys: Set<String>

    init(_ mistakes: [Mistake]) {
        var ids = Set<String>()
        var keys = Set<String>()
        ids.reserveCapacity(mistakes.count)
        keys.reserveCapacity(mistakes.count)
        for mistake in mistakes {
            if let questionID = mistake.questionID {
                ids.insert(questionID)
            } else {
                keys.insert(StudyQuestionStatistics.stemKey(courseName: mistake.courseName, stem: mistake.stem))
            }
        }
        questionIDs = ids
        stemKeys = keys
    }

    func matches(_ question: StudyQuestion) -> Bool {
        if questionIDs.contains(question.id) { return true }
        return stemKeys.contains(
            StudyQuestionStatistics.stemKey(courseName: question.courseName, stem: question.stem)
        )
    }
}

extension String {
    var nonEmpty: Bool { !trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
}

extension StudyQuestionType {
    var mistakeType: MistakeQuestionType {
        switch self {
        case .single, .multiple: return .choice
        case .blank: return .fill
        case .judge: return .judge
        case .proof, .solution, .drawing, .other: return .other
        }
    }
}

// MARK: - Session helpers

enum StudyQuizEvaluator {
    static func normalizeBlank(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
    }

    static func optionLetters(_ indices: [Int]) -> String {
        indices.sorted().map { optionLetter($0) }.joined()
    }

    static func optionLetter(_ index: Int) -> String {
        let letters = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        guard index >= 0, index < letters.count else { return "?" }
        return String(letters[index])
    }

    static func correctOptionIndices(for snapshot: StudyQuizQuestionSnapshot) -> Set<Int> {
        let letters = snapshot.answer.uppercased().filter { $0.isLetter }
        var result = Set<Int>()
        for letter in letters {
            guard let scalar = letter.unicodeScalars.first else { continue }
            let index = Int(scalar.value) - 65
            if index >= 0, index < snapshot.options.count {
                result.insert(index)
            }
        }
        return result
    }

    static func isCorrect(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> Bool {
        switch snapshot.type {
        case .single, .multiple:
            let selected = Set(item.selectedOptions)
            let expected = correctOptionIndices(for: snapshot)
            if snapshot.type == .multiple {
                return !selected.isEmpty && selected == expected
            }
            return selected.count == 1 && selected == expected
        case .judge:
            let expected = snapshot.answerBoolean ?? snapshot.answer.contains("正确")
            return item.textAnswer == (expected ? "true" : "false")
        case .blank:
            let groups = snapshot.effectiveBlankGroups
            let answers = item.blankAnswers ?? [item.textAnswer]
            guard !groups.isEmpty, answers.count >= groups.count else { return false }
            for (index, accepted) in groups.enumerated() {
                let normalized = normalizeBlank(answers[index])
                if !accepted.contains(where: { normalizeBlank($0) == normalized }) {
                    return false
                }
            }
            return true
        case .proof, .solution, .drawing, .other:
            return item.selfAssessed ?? false
        }
    }

    static func userAnswerText(item: StudyQuizItem, snapshot: StudyQuizQuestionSnapshot) -> String {
        switch snapshot.type {
        case .single, .multiple:
            return optionLetters(item.selectedOptions)
        case .judge:
            if item.textAnswer == "true" { return "正确" }
            if item.textAnswer == "false" { return "错误" }
            return ""
        case .blank:
            if let answers = item.blankAnswers {
                let trimmed = answers.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                guard trimmed.contains(where: { !$0.isEmpty }) else { return "" }
                if trimmed.count > 1 {
                    return trimmed.enumerated()
                        .map { "空\($0.offset + 1)：\($0.element)" }
                        .joined(separator: "；")
                }
                if let first = trimmed.first, !first.isEmpty { return first }
                return ""
            }
            return item.textAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        default:
            return item.textAnswer.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    static func finalizeResult(
        item: StudyQuizItem,
        snapshot: StudyQuizQuestionSnapshot,
        immediate: Bool,
        now: Date = .now
    ) -> StudyQuizItem {
        var result = item
        _ = immediate
        result.userAnswer = userAnswerText(item: item, snapshot: snapshot)
        if result.markedUnknown == true {
            result.result = "wrong"
            result.userAnswer = "不会"
        } else if snapshot.type.isSelfAssessed {
            if let selfAssessed = result.selfAssessed {
                result.result = selfAssessed ? "correct" : "wrong"
            } else if result.result == nil {
                result.result = "unanswered"
            }
        } else if result.result == nil {
            if !result.userAnswer.nonEmpty {
                result.result = "unanswered"
            } else {
                result.result = isCorrect(item: item, snapshot: snapshot) ? "correct" : "wrong"
            }
        }
        if result.result == nil { result.result = "unanswered" }
        if result.result != "unanswered" {
            result.answeredAt = result.answeredAt ?? now
        }
        return result
    }
}

enum StudyQuizSessionFactory {
    static func snapshots(for questions: [StudyQuestion]) -> [String: StudyQuizQuestionSnapshot] {
        Dictionary(uniqueKeysWithValues: questions.map { ($0.id, StudyQuizQuestionSnapshot(question: $0)) })
    }

    static func snapshots(for mistakes: [Mistake]) -> [String: StudyQuizQuestionSnapshot] {
        var result: [String: StudyQuizQuestionSnapshot] = [:]
        for mistake in mistakes {
            let id = mistake.questionID ?? "mistake:\(mistake.id)"
            result[id] = StudyQuizQuestionSnapshot(mistake: mistake)
        }
        return result
    }

    static func items(
        for ids: [String],
        snapshots: [String: StudyQuizQuestionSnapshot],
        config: StudyQuizConfig
    ) -> [StudyQuizItem] {
        ids.map { id in
            let snapshot = snapshots[id]
            let count = snapshot?.options.count ?? 0
            let canShuffle = config.shuffleOptions && (snapshot?.type.isChoice ?? false) && canShuffleOptions(snapshot)
            let order = canShuffle ? Array(0..<count).shuffled() : Array(0..<count)
            return StudyQuizItem(questionID: id, optionOrder: order)
        }
    }

    static func canShuffleOptions(_ snapshot: StudyQuizQuestionSnapshot?) -> Bool {
        guard let snapshot, !snapshot.options.isEmpty else { return false }
        let joined = snapshot.options.joined(separator: " ")
        if joined.contains("以上") || joined.contains("上述") || joined.contains("见上") {
            return false
        }
        let combined = snapshot.stem + " " + joined
        if combined.range(
            of: #"选项\s*[A-F]|[（(]\s*[A-F]\s*[）)]|\b[A-F][.、．]"#,
            options: .regularExpression
        ) != nil {
            return false
        }
        return true
    }

    @MainActor
    @discardableResult
    static func createRecord(
        context: ModelContext,
        kind: String,
        config: StudyQuizConfig,
        questionIDs: [String],
        snapshots: [String: StudyQuizQuestionSnapshot],
        defaultTitle: String,
        retryKindRaw: String? = nil,
        parentSessionID: String? = nil,
        replayOf: String? = nil,
        parentTitle: String? = nil,
        startedAt: Date = .now
    ) -> StudyQuizRecord {
        let ids = questionIDs.filter { snapshots[$0] != nil }
        let title = StudyQuizTitle.truncate(defaultTitle)
        let items = items(for: ids, snapshots: snapshots, config: config)
        let state = StudyQuizSessionState(
            config: config,
            questionIDs: ids,
            items: items,
            questionSnapshots: snapshots,
            parentTitle: parentTitle
        )
        let detail = encode(state)
        let record = StudyQuizRecord(
            id: UUID().uuidString,
            kind: kind,
            startedAt: startedAt,
            finishedAt: startedAt,
            total: ids.count,
            correct: 0,
            wrong: 0,
            questionIDs: ids,
            detailJSON: detail,
            title: title,
            defaultTitle: title,
            retryKindRaw: retryKindRaw,
            parentSessionID: parentSessionID,
            replayOf: replayOf,
            statusRaw: "in_progress",
            elapsedMs: 0,
            endReasonRaw: nil,
            updatedAt: startedAt
        )
        context.insert(record)
        try? context.save()
        return record
    }

    static func encode(_ state: StudyQuizSessionState) -> String {
        guard let data = try? JSONEncoder().encode(state) else { return "" }
        return String(data: data, encoding: .utf8) ?? ""
    }

    static func filteredQuestions(
        _ questions: [StudyQuestion],
        filter: StudyQuestionFilter,
        stats: [String: StudyQuestionStats],
        mistakes: [Mistake]
    ) -> [StudyQuestion] {
        let mistakeIndex = StudyMistakeIndex(mistakes)
        return questions.filter { question in
            filter.matches(
                question,
                stats: stats[question.id],
                isMistake: mistakeIndex.matches(question)
            )
        }
    }

    static func filteredQuestionsForConfig(
        _ questions: [StudyQuestion],
        config: StudyQuizConfig,
        stats: [String: StudyQuestionStats],
        mistakes: [Mistake]
    ) -> [StudyQuestion] {
        let mistakeIndex = StudyMistakeIndex(mistakes)
        return questions.filter { question in
            let questionCourse = question.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
            if !config.courseNames.isEmpty, !config.courseNames.contains(questionCourse) { return false }
            if !config.sources.isEmpty, !config.sources.contains(question.source) { return false }
            if !config.types.isEmpty, !config.types.contains(question.typeRaw) { return false }
            if !config.classicLevels.isEmpty, !config.classicLevels.contains(question.classicLevelRaw) { return false }
            if let min = config.minDifficulty, let value = question.difficulty, value < min { return false }
            if let max = config.maxDifficulty, let value = question.difficulty, value > max { return false }
            if config.minDifficulty != nil, question.difficulty == nil { return false }
            if config.maxDifficulty != nil, question.difficulty == nil { return false }
            if question.effectiveReviewIndex < config.minReviewIndex { return false }
            if !config.tags.isEmpty, Set(question.tags).isDisjoint(with: config.tags) { return false }
            let s = stats[question.id]
            switch config.answerStatus {
            case "unattempted":
                if (s?.attempts ?? 0) > 0 { return false }
            case "wrong":
                if (s?.wrong ?? 0) == 0, !mistakeIndex.matches(question) { return false }
            case "favorite":
                if !question.favorite { return false }
            default:
                break
            }
            return true
        }
    }

    static func mistakeMatches(question: StudyQuestion, mistakes: [Mistake]) -> Bool {
        StudyMistakeIndex(mistakes).matches(question)
    }

    static func sortQuestions(
        _ questions: [StudyQuestion],
        key: StudyQuestionSortKey,
        descending: Bool,
        stats: [String: StudyQuestionStats]
    ) -> [StudyQuestion] {
        let sorted = questions.sorted { left, right in
            switch key {
            case .createdAt:
                return left.createdAt < right.createdAt
            case .title:
                return left.displayTitle.localizedCaseInsensitiveCompare(right.displayTitle) == .orderedAscending
            case .classic:
                let order: [StudyClassicLevel: Int] = [
                    .rare: 0, .innovative: 1, .normal: 2, .classic: 3, .must: 4,
                ]
                return (order[left.classicLevel] ?? 0) < (order[right.classicLevel] ?? 0)
            case .difficulty:
                return (left.difficulty ?? 0) < (right.difficulty ?? 0)
            case .reviewIndex:
                return left.effectiveReviewIndex < right.effectiveReviewIndex
            case .score:
                return (left.score ?? 0) < (right.score ?? 0)
            case .source:
                return left.source.localizedCaseInsensitiveCompare(right.source) == .orderedAscending
            case .attempts:
                return (stats[left.id]?.attempts ?? 0) < (stats[right.id]?.attempts ?? 0)
            case .accuracy:
                return (stats[left.id]?.accuracy ?? -1) < (stats[right.id]?.accuracy ?? -1)
            case .lastAttempt:
                return (stats[left.id]?.lastAttempt ?? .distantPast) < (stats[right.id]?.lastAttempt ?? .distantPast)
            }
        }
        return descending ? Array(sorted.reversed()) : sorted
    }
}

enum StudyMistakeRecorder {
    enum Mode {
        case selfTest
        case manualAdd
        case mistakeReview
    }

    @MainActor
    static func record(
        record: StudyQuizRecord,
        state: StudyQuizSessionState,
        context: ModelContext,
        mode: Mode
    ) {
        let existing = (try? context.fetch(FetchDescriptor<Mistake>())) ?? []
        var working = existing
        let now = Date()
        for item in state.items {
            guard let snapshot = state.questionSnapshots[item.questionID] else { continue }
            let result = item.result ?? "unanswered"
            if mode == .manualAdd, result != "wrong" { continue }
            if mode == .selfTest, result == "correct" { continue }

            let mistake = findMistake(snapshot: snapshot, questionID: item.questionID, in: working)
            if let mistake {
                if snapshot.type == .blank, mistake.blankGroups.isEmpty {
                    mistake.blankGroups = snapshot.effectiveBlankGroups
                }
                if mistake.imageFileNames.isEmpty, let images = snapshot.imageFileNames, !images.isEmpty {
                    mistake.imageFileNames = images
                }
                if mode == .mistakeReview, result == "correct" {
                    mistake.reviewCount += 1
                    mistake.correctCount += 1
                    mistake.correctStreak += 1
                    mistake.lastCorrectAt = now
                    mistake.lastReviewedAt = now
                    mistake.masteredAt = mistake.correctStreak >= 2 ? now : mistake.masteredAt
                } else if result == "correct" {
                    mistake.reviewCount += 1
                    mistake.correctCount += 1
                    mistake.correctStreak += 1
                    mistake.lastCorrectAt = now
                    mistake.lastReviewedAt = now
                    mistake.masteredAt = mistake.correctStreak >= 2 ? now : mistake.masteredAt
                } else {
                    mistake.reviewCount += 1
                    mistake.wrongCount += 1
                    mistake.correctStreak = 0
                    mistake.lastWrongAt = now
                    mistake.lastReviewedAt = now
                    mistake.masteredAt = nil
                }
                if !mistake.sourceSessionIDs.contains(record.id) {
                    mistake.sourceSessionIDs.append(record.id)
                }
                if mistake.questionID == nil, !snapshot.id.hasPrefix("mistake:") {
                    mistake.questionID = snapshot.id
                }
            } else if result != "correct" || mode == .mistakeReview {
                let sourceTag: String
                switch mode {
                case .mistakeReview: sourceTag = "mistake-review"
                case .manualAdd: sourceTag = "settlement"
                case .selfTest: sourceTag = "self-test"
                }
                let mistake = Mistake(
                    courseName: snapshot.courseName,
                    questionType: mistakeType(for: snapshot.type),
                    stem: snapshot.stem,
                    options: snapshot.options,
                    answer: snapshot.correctAnswerText,
                    blankGroups: snapshot.type == .blank ? snapshot.effectiveBlankGroups : [],
                    explanation: snapshot.analysis,
                    imageFileNames: snapshot.imageFileNames ?? [],
                    createdAt: record.startedAt,
                    reviewCount: 1,
                    correctCount: result == "correct" ? 1 : 0,
                    lastReviewedAt: now,
                    questionID: snapshot.id.hasPrefix("mistake:") ? nil : snapshot.id,
                    wrongCount: result == "correct" ? 0 : 1,
                    lastWrongAt: result == "correct" ? nil : now,
                    lastCorrectAt: result == "correct" ? now : nil,
                    correctStreak: result == "correct" ? 1 : 0,
                    sourceSessionIDs: [record.id],
                    addedByRaw: sourceTag
                )
                context.insert(mistake)
                working.append(mistake)
            }
        }
        try? context.save()
    }

    private static func findMistake(
        snapshot: StudyQuizQuestionSnapshot,
        questionID: String,
        in mistakes: [Mistake]
    ) -> Mistake? {
        if questionID.hasPrefix("mistake:"), let byID = mistakes.first(where: { "mistake:\($0.id)" == questionID }) {
            return byID
        }
        if let byQuestion = mistakes.first(where: { $0.questionID == questionID }) {
            return byQuestion
        }
        return mistakes.first {
            $0.stem == snapshot.stem
                && $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                    == snapshot.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
        }
    }

    private static func mistakeType(for type: StudyQuestionType) -> MistakeQuestionType {
        switch type {
        case .single, .multiple: return .choice
        case .blank: return .fill
        case .judge: return .judge
        case .proof, .solution, .drawing, .other: return .other
        }
    }
}

enum StudyQuestionFolderService {
    static let maxDepth = 24
    static let maxNameLength = 60

    static func depth(of folderID: String?, in folders: [StudyQuestionFolder]) -> Int {
        guard let folderID else { return 0 }
        var byID: [String: StudyQuestionFolder] = [:]
        for folder in folders { byID[folder.id] = folder }
        var current = byID[folderID]
        var seen = Set<String>()
        var depth = 0
        while let folder = current, seen.insert(folder.id).inserted {
            depth += 1
            current = folder.parentID.flatMap { byID[$0] }
        }
        return depth
    }

    static func children(
        courseName: String,
        source: String,
        parentID: String?,
        folders: [StudyQuestionFolder]
    ) -> [StudyQuestionFolder] {
        folders
            .filter {
                $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                    && $0.source == source
                    && $0.parentID == parentID
            }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static func descendantIDs(of folderID: String, in folders: [StudyQuestionFolder]) -> Set<String> {
        var result = Set<String>()
        var queue = [folderID]
        while let next = queue.popLast() {
            for child in folders where child.parentID == next {
                if result.insert(child.id).inserted {
                    queue.append(child.id)
                }
            }
        }
        return result
    }

    static func path(
        to folderID: String?,
        courseName: String,
        source: String,
        folders: [StudyQuestionFolder]
    ) -> [StudyQuestionFolder] {
        var byID: [String: StudyQuestionFolder] = [:]
        for folder in folders {
            if folder.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName,
               folder.source == source {
                byID[folder.id] = folder
            }
        }
        var result: [StudyQuestionFolder] = []
        var current = folderID.flatMap { byID[$0] }
        var seen = Set<String>()
        while let folder = current, seen.insert(folder.id).inserted {
            result.insert(folder, at: 0)
            current = folder.parentID.flatMap { byID[$0] }
        }
        return result
    }

    static func validationError(
        name: String,
        courseName: String,
        source: String,
        parentID: String?,
        folders: [StudyQuestionFolder],
        excluding: String? = nil
    ) -> String? {
        let cleaned = name.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return "文件夹名称不能为空" }
        if cleaned.count > maxNameLength { return "文件夹名称不能超过 60 个字符" }
        let duplicate = folders.contains {
            $0.id != excluding
                && $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines) == courseName
                && $0.source == source
                && $0.parentID == parentID
                && $0.name.localizedCaseInsensitiveCompare(cleaned) == .orderedSame
        }
        if duplicate { return "同一级已经有同名文件夹" }
        if depth(of: parentID, in: folders) >= maxDepth {
            return "文件夹最多嵌套 \(maxDepth) 层"
        }
        return nil
    }

    static func subtreeHeight(of folderID: String, in folders: [StudyQuestionFolder]) -> Int {
        func height(_ id: String, seen: Set<String>) -> Int {
            guard !seen.contains(id) else { return 1 }
            var next = seen
            next.insert(id)
            let children = folders.filter { $0.parentID == id && !next.contains($0.id) }
            guard !children.isEmpty else { return 1 }
            return 1 + (children.map { height($0.id, seen: next) }.max() ?? 0)
        }
        return height(folderID, seen: [])
    }

    static func moveValidationError(
        folder: StudyQuestionFolder,
        toParentID parentID: String?,
        folders: [StudyQuestionFolder]
    ) -> String? {
        if let parentID {
            if parentID == folder.id { return "不能把文件夹移动到自身" }
            if descendantIDs(of: folder.id, in: folders).contains(parentID) {
                return "不能把文件夹移动到它的子文件夹中"
            }
        }
        let newDepthOfFolder = depth(of: parentID, in: folders) + 1
        let deepestNewDepth = depth(of: parentID, in: folders) + subtreeHeight(of: folder.id, in: folders)
        if newDepthOfFolder > maxDepth || deepestNewDepth > maxDepth {
            return "文件夹最多嵌套 \(maxDepth) 层"
        }
        let duplicate = folders.contains {
            $0.id != folder.id
                && $0.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                    == folder.courseName.trimmingCharacters(in: .whitespacesAndNewlines)
                && $0.source == folder.source
                && $0.parentID == parentID
                && $0.name.localizedCaseInsensitiveCompare(folder.name) == .orderedSame
        }
        if duplicate { return "同一级已经有同名文件夹" }
        return nil
    }
}
