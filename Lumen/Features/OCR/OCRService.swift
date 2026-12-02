import Foundation
import Vision
import UIKit

// MARK: - Vision OCR

enum OCRService {
    struct Line {
        let text: String
        let confidence: Float
        let box: CGRect // normalized, origin bottom-left (Vision)
    }

    enum OCRError: LocalizedError {
        case noImage
        case noText

        var errorDescription: String? {
            switch self {
            case .noImage: return "无法读取图片"
            case .noText: return "没有识别到文字"
            }
        }
    }

    static func recognizeLines(in image: UIImage) async throws -> [Line] {
        guard let cgImage = image.cgImage else { throw OCRError.noImage }

        return try await withCheckedThrowingContinuation { continuation in
            let request = VNRecognizeTextRequest { request, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                let observations = (request.results as? [VNRecognizedTextObservation]) ?? []
                let lines: [Line] = observations.compactMap { observation in
                    guard let candidate = observation.topCandidates(1).first else { return nil }
                    return Line(text: candidate.string, confidence: candidate.confidence, box: observation.boundingBox)
                }
                if lines.isEmpty {
                    continuation.resume(throwing: OCRError.noText)
                } else {
                    continuation.resume(returning: lines)
                }
            }
            request.recognitionLevel = .accurate
            request.usesLanguageCorrection = true
            request.recognitionLanguages = ["zh-Hans", "en-US"]
            request.minimumTextHeight = 0.008

            let handler = VNImageRequestHandler(cgImage: cgImage, options: [:])
            do {
                try handler.perform([request])
            } catch {
                continuation.resume(throwing: error)
            }
        }
    }

    /// Plain text in reading order (top to bottom, left to right).
    static func recognizeText(in image: UIImage) async throws -> String {
        let lines = try await recognizeLines(in: image)
        return orderedText(lines)
    }

    static func orderedText(_ lines: [Line]) -> String {
        let sorted = lines.sorted { lhs, rhs in
            if abs(lhs.box.maxY - rhs.box.maxY) < 0.012 {
                return lhs.box.minX < rhs.box.minX
            }
            return lhs.box.maxY > rhs.box.maxY
        }
        return sorted.map(\.text).joined(separator: "\n")
    }
}

// MARK: - Screenshot → entries

enum EntryDraftKind: String, CaseIterable, Identifiable {
    case assignment
    case exam
    case notice
    case schedule
    case course

    var id: String { rawValue }

    var label: String {
        switch self {
        case .assignment: return "作业"
        case .exam: return "考试"
        case .notice: return "通知"
        case .schedule: return "日程"
        case .course: return "课程"
        }
    }
}

struct EntryDraft: Identifiable {
    let id = UUID()
    var kind: EntryDraftKind
    var title: String
    var courseName: String = ""
    var dueDate: Date
    var dueMinute: Int
    var endMinute: Int?
    var location: String = ""
    var notes: String = ""
    var sourcePlatform: String = ""
    var colorKey: String = "blue"
    var colorHex: String = ""
    var teacher: String = ""
    var room: String = ""
    var weekdays: [Int] = []
    var startPeriod: Int = 1
    var endPeriod: Int = 2
    var startWeek: Int = 1
    var endWeek: Int = 16
}

enum EntryExtractor {

    private static let platformKeywords: [(String, String)] = [
        ("学习通", "学习通"),
        ("超星", "学习通"),
        ("雨课堂", "雨课堂"),
        ("知到", "知到"),
        ("智慧树", "智慧树"),
        ("钉钉", "钉钉"),
        ("企业微信", "企业微信"),
        ("QQ", "QQ"),
        ("微信", "微信"),
        ("邮箱", "邮件"),
        ("邮件", "邮件"),
        ("Canvas", "Canvas"),
        ("Blackboard", "Blackboard"),
        ("Moodle", "Moodle")
    ]

    private static let deadlineHints = ["截止", "提交时间", "结束时间", "due", "Due", "DEADLINE", "Deadline"]
    private static let examHints = ["考试", "测验", "测试", "期中", "期末", "补考", "随堂"]
    private static let noticeHints = ["通知", "公告", "提醒", "缴费", "选课", "报名", "开会", "培训"]

    // MARK: Public

    static func drafts(
        fromLines lines: [OCRService.Line],
        reference: Date,
        knownCourses: [String]
    ) -> [EntryDraft] {
        let blocks = cluster(lines)
        var drafts: [EntryDraft] = []

        // A single long notice is often split by Vision into several visual
        // blocks (title, body, signature, contact). If the page has exactly
        // one document title, keep it as one notice instead of emitting a card
        // for every paragraph.
        let titleBlocks = blocks.filter { hasNoticeTitle(OCRService.orderedText($0)) }
        if titleBlocks.count <= 1, blocks.count > 1,
           hasNoticeTitle(OCRService.orderedText(lines)),
           let merged = draft(
               from: OCRService.orderedText(lines),
               reference: reference,
               knownCourses: knownCourses
           ) {
            return [merged]
        }

        for block in blocks {
            let text = OCRService.orderedText(block)
            if let draft = draft(from: text, reference: reference, knownCourses: knownCourses) {
                drafts.append(draft)
            }
        }
        if drafts.isEmpty, let draft = draft(
            from: OCRService.orderedText(lines),
            reference: reference,
            knownCourses: knownCourses
        ) {
            drafts.append(draft)
        }
        return drafts
    }

    static func draft(
        from text: String,
        reference: Date,
        knownCourses: [String]
    ) -> EntryDraft? {
        let normalized = text.replacingOccurrences(of: "\u{3000}", with: " ")
        let lines = normalized
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        guard !lines.isEmpty else { return nil }

        let platform = detectPlatform(in: normalized)
        let deadline = parseDeadline(in: normalized, reference: reference)
        let kind = detectKind(in: normalized)

        var title = ""
        let titleCandidates = lines.filter { !isMetadata($0) && !isJunkTitle($0) }
        if let noticeTitle = titleCandidates.first(where: { hasNoticeTitle($0) }) {
            title = String(cleanTitle(noticeTitle).prefix(80))
        } else if let first = titleCandidates.first {
            let cleaned = cleanTitle(first)
            if cleaned.count >= 2, cleaned.count <= 80 {
                title = String(cleaned.prefix(80))
            }
        }
        if title.isEmpty {
            title = kind == .notice ? "截图通知" : "截图导入"
        }

        var notes: [String] = []
        if let platform {
            notes.append("提交方式：\(platform)")
        }
        if let course = knownCourses.first(where: { normalized.contains($0) }) {
            notes.append("课程：\(course)")
        }
        if kind == .exam {
            notes.append("来源截图识别，请核对考试时间与地点")
        }

        let dueDate = deadline?.date ?? Calendar.current.startOfDay(for: reference)
        let dueMinute = deadline?.minute ?? defaultMinute(for: kind)

        return EntryDraft(
            kind: kind,
            title: title,
            courseName: knownCourses.first(where: { normalized.contains($0) }) ?? "",
            dueDate: dueDate,
            dueMinute: dueMinute,
            endMinute: nil,
            location: "",
            notes: notes.joined(separator: "\n"),
            sourcePlatform: platform ?? ""
        )
    }

    /// Long-form notices: split paragraphs, keep the ones with a deadline or an
    /// explicit notice keyword. Also used for pasted text.
    static func noticeDrafts(from text: String, reference: Date) -> [EntryDraft] {
        let normalized = text.replacingOccurrences(of: "\r\n", with: "\n")
        if hasNoticeTitle(normalized),
           let merged = draft(from: normalized, reference: reference, knownCourses: []) {
            var notice = merged
            notice.kind = .notice
            return [notice]
        }

        let parts = normalized
            .components(separatedBy: "\n\n")
            .flatMap { $0.components(separatedBy: "\n") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        var drafts: [EntryDraft] = []
        for part in parts {
            guard part.count >= 6 else { continue }
            let hasDeadline = parseDeadline(in: part, reference: reference) != nil
            let hasNoticeWord = noticeHints.contains(where: { part.contains($0) })
            guard hasDeadline || hasNoticeWord else { continue }
            if let draft = draft(from: part, reference: reference, knownCourses: []) {
                var notice = draft
                notice.kind = .notice
                drafts.append(notice)
            }
        }
        return drafts
    }

    // MARK: Clustering

    private static func cluster(_ lines: [OCRService.Line]) -> [[OCRService.Line]] {
        guard lines.count > 2 else { return lines.isEmpty ? [] : [lines] }
        let sorted = lines.sorted { $0.box.maxY > $1.box.maxY }
        let heights = sorted.map(\.box.height).sorted()
        let median = heights[heights.count / 2]

        var blocks: [[OCRService.Line]] = []
        var current: [OCRService.Line] = []
        var previousBottom: CGFloat?

        for line in sorted {
            if let previousBottom {
                let gap = previousBottom - line.box.maxY
                if gap > median * 1.3, !current.isEmpty {
                    blocks.append(current)
                    current = []
                }
            }
            current.append(line)
            previousBottom = line.box.minY
        }
        if !current.isEmpty { blocks.append(current) }
        return blocks
    }

    // MARK: Heuristics

    private static func detectPlatform(in text: String) -> String? {
        for (keyword, name) in platformKeywords where text.contains(keyword) {
            return name
        }
        return nil
    }

    private static func detectKind(in text: String) -> EntryDraftKind {
        if examHints.contains(where: { text.contains($0) }) { return .exam }
        if noticeHints.contains(where: { text.contains($0) }) { return .notice }
        return .assignment
    }

    private static func defaultMinute(for kind: EntryDraftKind) -> Int {
        switch kind {
        case .assignment: return 23 * 60 + 59
        case .exam: return 9 * 60
        case .notice: return 18 * 60
        case .schedule: return 9 * 60
        case .course: return 8 * 60
        }
    }

    private static func isMetadata(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.count <= 1 { return true }
        if trimmed.range(of: #"^\d{1,2}[:：]\d{2}$"#, options: .regularExpression) != nil { return true }
        if trimmed.range(of: #"^(还剩|剩余|截止|截止时间|提交|提交方式|成绩|状态|时间|地点)[:：]?"#, options: .regularExpression) != nil {
            return true
        }
        if isPublishLine(trimmed) { return true }
        if isJunkTitle(trimmed) { return true }
        if deadlineHints.contains(where: { trimmed.hasPrefix($0) }) { return true }
        if platformKeywords.contains(where: { trimmed == $0.0 }) { return true }
        return false
    }

    /// A document heading rather than a salutation/signature/contact line.
    private static func hasNoticeTitle(_ text: String) -> Bool {
        let cleaned = cleanTitle(text)
        guard cleaned.count >= 6 else { return false }
        if cleaned.contains("关于"), cleaned.contains("通知") || cleaned.contains("公告") || cleaned.contains("通告") {
            return true
        }
        if cleaned.hasSuffix("通知") || cleaned.hasSuffix("公告") || cleaned.hasSuffix("通告") {
            return cleaned.count >= 8
        }
        return false
    }

    private static func isJunkTitle(_ line: String) -> Bool {
        let trimmed = line.trimmingCharacters(in: .whitespaces)
        if trimmed.hasSuffix("：") || trimmed.hasSuffix(":") { return true }
        let prefixes = [
            "全体", "校内各", "各单位", "各位", "亲爱的", "联系人", "联系电话",
            "党委", "团委", "共青团", "宣传部", "学生会", "研究生会", "班级",
            "2026年", "2025年", "2027年"
        ]
        if prefixes.contains(where: { trimmed.hasPrefix($0) }) { return true }
        if trimmed.contains("联系电话") || trimmed.contains("联系方式") { return true }
        if trimmed.range(of: #"^\d{4}[年\-/]\d{1,2}[月\-/]\d{1,2}日?$"#, options: .regularExpression) != nil {
            return true
        }
        return false
    }

    /// Timestamp lines at the top of a notice (publish time), not the event time.
    private static func isPublishLine(_ line: String) -> Bool {
        guard line.range(of: #"\d{4}[年\-/]\d{1,2}[月\-/]\d{1,2}"#, options: .regularExpression) != nil else {
            return false
        }
        return line.contains("团委") || line.contains("发布") || line.contains("来源")
            || line.contains("公众号") || line.contains("编辑")
    }

    private static func cleanTitle(_ line: String) -> String {
        var text = line
        text = text.replacingOccurrences(of: #"^[\-\•\*\d\.\)、\s]+"#, with: "", options: .regularExpression)
        text = text.replacingOccurrences(of: #"^[【\[](.*?)[】\]]\s*"#, with: "", options: .regularExpression)
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: Deadline parsing

    private static func parseDeadline(in text: String, reference: Date) -> (date: Date, minute: Int)? {
        let calendar = Calendar.current
        let lines = text
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        // Prefer an explicit activity/deadline label. A notice usually has
        // "一、活动时间" followed by the real date, while the publishing
        // timestamp at the top is not the event time.
        let labels = ["活动时间", "演出时间", "举办时间", "开始时间", "考试时间", "截止时间", "提交时间", "报名时间", "时间", "日期"]
        for (index, line) in lines.enumerated() {
            guard !isPublishLine(line),
                  labels.contains(where: { line.contains($0) }) else { continue }
            let next = index + 1 < lines.count ? " " + lines[index + 1] : ""
            if let value = absoluteDateTime(in: line + next, reference: reference) {
                return value
            }
        }

        // Then any non-publishing line that carries a full date.
        let candidates = lines.filter { !isPublishLine($0) }
        for line in candidates {
            if let value = absoluteDateTime(in: line, reference: reference) {
                return value
            }
        }

        // Relative words: 今天/明天/后天 + time.
        if let match = firstMatch(#"(今天|明天|后天|今晚|明晚)\s*(\d{1,2})[:：](\d{2})"#, in: text) {
            let dayOffset: Int
            switch match[0] {
            case "明天", "明晚": dayOffset = 1
            case "后天": dayOffset = 2
            default: dayOffset = 0
            }
            let base = calendar.date(byAdding: .day, value: dayOffset, to: calendar.startOfDay(for: reference)) ?? reference
            return (base, Int(match[1])! * 60 + Int(match[2])!)
        }

        // Countdown: 还剩 2 天 3 小时 10 分.
        if let match = firstMatch(#"(?:还剩|剩余|还有)\s*(?:(\d+)\s*天)?\s*(?:(\d+)\s*(?:小时|时))?\s*(?:(\d+)\s*分)?"#, in: text) {
            let days = Int(match[0]) ?? 0
            let hours = Int(match[1]) ?? 0
            let minutes = Int(match[2]) ?? 0
            let total = days * 1_440 + hours * 60 + minutes
            if total > 0 {
                let target = calendar.date(byAdding: .minute, value: total, to: reference) ?? reference
                let parts = calendar.dateComponents([.hour, .minute], from: target)
                return (calendar.startOfDay(for: target), (parts.hour ?? 0) * 60 + (parts.minute ?? 0))
            }
        }

        // Bare time only when there is an explicit deadline/time label.
        if labels.contains(where: { text.contains($0) }) || deadlineHints.contains(where: { text.contains($0) }) {
            if let match = firstMatch(#"(?:(\d{1,2})[:：](\d{2}))"#, in: text) {
                let minute = Int(match[0])! * 60 + Int(match[1])!
                var day = calendar.startOfDay(for: reference)
                let nowMinute = calendar.component(.hour, from: reference) * 60 + calendar.component(.minute, from: reference)
                if minute < nowMinute {
                    day = calendar.date(byAdding: .day, value: 1, to: day) ?? day
                }
                return (day, minute)
            }
        }

        return nil
    }

    private static func absoluteDateTime(in text: String, reference: Date) -> (date: Date, minute: Int)? {
        let calendar = Calendar.current

        if let match = firstMatch(
            #"(\d{4})\s*[年\-/]\s*(\d{1,2})\s*[月\-/]\s*(\d{1,2})\s*日?[^\d]{0,20}(\d{1,2})\s*[:：]\s*(\d{2})"#,
            in: text
        ) {
            var components = DateComponents()
            components.year = Int(match[0])
            components.month = Int(match[1])
            components.day = Int(match[2])
            if let date = calendar.date(from: components) {
                return (calendar.startOfDay(for: date), Int(match[3])! * 60 + Int(match[4])!)
            }
        }

        if let match = firstMatch(
            #"(\d{1,2})\s*[月\-/]\s*(\d{1,2})\s*日?[^\d]{0,20}(\d{1,2})\s*[:：]\s*(\d{2})"#,
            in: text
        ) {
            var components = calendar.dateComponents([.year], from: reference)
            components.month = Int(match[0])
            components.day = Int(match[1])
            if let date = calendar.date(from: components) {
                return (calendar.startOfDay(for: date), Int(match[2])! * 60 + Int(match[3])!)
            }
        }

        // Date-only; use the first clock time in the same candidate if any.
        if let match = firstMatch(
            #"(\d{4})\s*[年\-/]\s*(\d{1,2})\s*[月\-/]\s*(\d{1,2})\s*日?"#,
            in: text
        ) {
            var components = DateComponents()
            components.year = Int(match[0])
            components.month = Int(match[1])
            components.day = Int(match[2])
            if let date = calendar.date(from: components) {
                return (calendar.startOfDay(for: date), 18 * 60)
            }
        }

        return nil
    }

    private static func firstMatch(_ pattern: String, in text: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range) else { return nil }
        var groups: [String] = []
        for index in 1..<match.numberOfRanges {
            if let groupRange = Range(match.range(at: index), in: text) {
                groups.append(String(text[groupRange]))
            } else {
                groups.append("")
            }
        }
        return groups
    }
}
