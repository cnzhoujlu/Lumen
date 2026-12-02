import Foundation
import SwiftUI

// MARK: - External-AI prompt import
//
// This feature does not call any model. It builds a prompt for the user to
// paste into an external AI, then parses the returned JSON locally.

struct PromptImportResult {
    var drafts: [EntryDraft]
    var isTimetable: Bool
}

enum PromptImportParser {

    static func prompt(courses: [String]) -> String {
        let courseList = courses.isEmpty
            ? "（当前还没有课程；课程名可以留空）"
            : courses.map { "- \($0)" }.joined(separator: "\n")

        return """
        你是校园信息识别助手。用户会提供一张或多张图片，或者一段文字。请识别其中的课程表、日程、考试、作业和通知。

        请严格只输出一个 ```json 代码块，不要输出解释、前后缀或多余文字。JSON 结构如下：

        ```json
        {
          "isTimetable": false,
          "items": [
            {
              "kind": "assignment | exam | notice | schedule | course",
              "title": "标题或课程名",
              "courseName": "关联课程；无法匹配时留空字符串",
              "date": "yyyy-MM-dd",
              "startTime": "HH:mm",
              "endTime": "HH:mm",
              "location": "地点",
              "teacher": "教师",
              "room": "教室",
              "notes": "备注",
              "colorKey": "blue | mint | violet | amber | coral",
              "weekdays": [1, 2, 3, 4, 5, 6, 7],
              "startPeriod": 1,
              "endPeriod": 2,
              "startWeek": 1,
              "endWeek": 16
            }
          ]
        }
        ```

        规则：
        1. 如果输入是整张课程表，把 isTimetable 设为 true，每个课程时段输出一条 kind="course"；普通作业、考试、通知输出 kind 对应值，isTimetable=false。
        2. 只有确认是课程表时才把 isTimetable 设为 true，不要因为出现“课程”两个字就误判。
        3. courseName 只能从下面的已有课程中选择；无法匹配时必须留空字符串，不要猜测。
        4. 日期使用 yyyy-MM-dd，时间使用 24 小时制 HH:mm。
        5. 考试尽量填写 startTime/endTime；作业填写截止时间；通知填写活动时间。
        6. 课程表条目尽量填写 weekdays、startPeriod、endPeriod、startWeek、endWeek、teacher、room。
        7. 不要输出 Markdown 表格，不要输出 JSON 之外的内容。

        用户已有课程：
        \(courseList)
        """
    }

    static func parse(_ raw: String, reference: Date = Date(), knownCourses: [String] = []) throws -> PromptImportResult {
        let cleaned = stripCodeFence(raw)
        guard let jsonText = extractJSON(from: cleaned),
              let data = jsonText.data(using: .utf8) else {
            throw PromptImportError.message("没有找到 JSON。请粘贴外部 AI 返回的完整 JSON 代码块。")
        }

        var object: Any
        do {
            object = try JSONSerialization.jsonObject(with: data)
        } catch {
            let repaired = jsonText.replacingOccurrences(
                of: #",\s*([}\]])"#,
                with: "$1",
                options: .regularExpression
            )
            guard let repairedData = repaired.data(using: .utf8),
                  let repairedObject = try? JSONSerialization.jsonObject(with: repairedData) else {
                throw PromptImportError.message("JSON 格式无法解析：\(error.localizedDescription)")
            }
            object = repairedObject
        }

        var isTimetable = false
        var itemObjects: [[String: Any]] = []

        if let array = object as? [[String: Any]] {
            itemObjects = array
        } else if let root = object as? [String: Any] {
            isTimetable = boolValue(value(root, keys: ["isTimetable", "is_timetable", "isCourseTable", "is_course_table", "timetable", "courseTable", "课程表"])) ?? false
            if let items = value(root, keys: ["items", "entries", "data", "results", "tasks", "courses", "list"]) as? [[String: Any]] {
                itemObjects = items
            } else if let dataObject = value(root, keys: ["data"]) as? [String: Any],
                      let items = value(dataObject, keys: ["items", "entries", "results", "tasks", "courses", "list"]) as? [[String: Any]] {
                itemObjects = items
            } else if value(root, keys: ["title", "kind", "type", "titleName"]) != nil {
                itemObjects = [root]
            }
        }

        guard !itemObjects.isEmpty else {
            throw PromptImportError.message("JSON 里没有 items 数组，或数组为空。")
        }

        var drafts: [EntryDraft] = []
        for item in itemObjects {
            if let draft = draft(from: item, reference: reference, knownCourses: knownCourses, isTimetable: isTimetable) {
                if draft.kind == .course { isTimetable = true }
                drafts.append(draft)
            }
        }
        guard !drafts.isEmpty else {
            throw PromptImportError.message("没有解析到可导入的条目，请检查 kind 和 title 字段。")
        }
        return PromptImportResult(drafts: drafts, isTimetable: isTimetable)
    }

    private static func draft(
        from item: [String: Any],
        reference: Date,
        knownCourses: [String],
        isTimetable: Bool
    ) -> EntryDraft? {
        let kindText = stringValue(value(item, keys: ["kind", "type", "category", "类型", "类别"]))?.lowercased() ?? ""
        let kind: EntryDraftKind
        switch kindText {
        case "course", "课程", "class", "lesson", "timetable", "课程表":
            kind = .course
        case "schedule", "日程", "event", "calendar":
            kind = .schedule
        case "exam", "考试", "测试":
            kind = .exam
        case "notice", "通知", "公告":
            kind = .notice
        case "assignment", "homework", "作业":
            kind = .assignment
        default:
            kind = isTimetable ? .course : .assignment
        }

        var title = stringValue(value(item, keys: ["title", "name", "标题", "名称", "courseName", "课程名称"])) ?? ""
        let rawCourse = stringValue(value(item, keys: ["courseName", "course", "课程", "关联课程"])) ?? ""
        let matchedCourse = knownCourses.first { name in
            !name.isEmpty && (rawCourse == name || rawCourse.localizedCaseInsensitiveContains(name) || title.localizedCaseInsensitiveContains(name))
        } ?? ""
        let courseName = matchedCourse

        if kind == .course, title.isEmpty {
            title = rawCourse
        }
        title = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return nil }

        let dateValue = value(item, keys: ["date", "day", "日期", "startDate"])
        let date = parseDate(dateValue, reference: reference) ?? Calendar.current.startOfDay(for: reference)
        let combinedTime = parseDateAndTime(dateValue, reference: reference)
        let startMinute = parseMinute(value(item, keys: ["startTime", "start", "time", "beginTime", "开始时间", "时间"]))
            ?? combinedTime?.minute
            ?? defaultMinute(for: kind)
        let endMinute = parseMinute(value(item, keys: ["endTime", "end", "finishTime", "结束时间"]))
            ?? (kind == .exam ? min(startMinute + 90, 1439) : nil)

        let location = stringValue(value(item, keys: ["location", "place", "地点", "venue"])) ?? ""
        let teacher = stringValue(value(item, keys: ["teacher", "instructor", "教师", "老师"])) ?? ""
        let room = stringValue(value(item, keys: ["room", "classroom", "教室"])) ?? ""
        let notes = stringValue(value(item, keys: ["notes", "note", "description", "summary", "备注", "说明"])) ?? ""
        let colorKey = normalizeColor(stringValue(value(item, keys: ["colorKey", "color", "颜色"])))
        let colorHex = stringValue(value(item, keys: ["colorHex", "hex"])) ?? ""
        let weekdays = parseWeekdays(value(item, keys: ["weekdays", "days", "weekday", "星期", "周几"]))
        let period = parsePeriod(item)
        let weeks = parseWeeks(item)

        return EntryDraft(
            kind: kind,
            title: title,
            courseName: courseName,
            dueDate: date,
            dueMinute: min(max(startMinute, 0), 1439),
            endMinute: endMinute.map { min(max($0, 0), 1439) },
            location: location.isEmpty ? room : location,
            notes: notes,
            sourcePlatform: "外部 AI Prompt",
            colorKey: colorKey,
            colorHex: colorHex,
            teacher: teacher,
            room: room,
            weekdays: weekdays.isEmpty ? [1] : weekdays,
            startPeriod: period.0,
            endPeriod: period.1,
            startWeek: weeks.0,
            endWeek: weeks.1
        )
    }

    private static func stripCodeFence(_ raw: String) -> String {
        var text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.hasPrefix("```") {
            if let firstNewline = text.firstIndex(of: "\n") {
                text = String(text[text.index(after: firstNewline)...])
            }
            if let fence = text.range(of: "```", options: .backwards) {
                text = String(text[..<fence.lowerBound])
            }
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func extractJSON(from text: String) -> String? {
        let objectStart = text.firstIndex(of: "{")
        let objectEnd = text.lastIndex(of: "}")
        let arrayStart = text.firstIndex(of: "[")
        let arrayEnd = text.lastIndex(of: "]")

        if let start = arrayStart, let end = arrayEnd, start < end,
           (objectStart == nil || start < objectStart!) {
            return String(text[start...end])
        }
        if let start = objectStart, let end = objectEnd, start < end {
            return String(text[start...end])
        }
        return nil
    }

    private static func value(_ dict: [String: Any], keys: [String]) -> Any? {
        for key in keys {
            if let value = dict[key], !(value is NSNull) { return value }
        }
        let normalizedKeys = Set(keys.map { normalizeKey($0) })
        for (key, value) in dict where normalizedKeys.contains(normalizeKey(key)) {
            if !(value is NSNull) { return value }
        }
        return nil
    }

    private static func normalizeKey(_ value: String) -> String {
        value.lowercased().replacingOccurrences(of: "_", with: "").replacingOccurrences(of: "-", with: "")
    }

    private static func stringValue(_ value: Any?) -> String? {
        switch value {
        case let value as String:
            return value
        case let value as NSNumber:
            return value.stringValue
        default:
            return nil
        }
    }

    private static func boolValue(_ value: Any?) -> Bool? {
        switch value {
        case let value as Bool:
            return value
        case let value as NSNumber:
            return value.boolValue
        case let value as String:
            let normalized = value.lowercased().trimmingCharacters(in: .whitespaces)
            if ["true", "yes", "1", "是", "课程表", "timetable"].contains(normalized) { return true }
            if ["false", "no", "0", "否", "不是"].contains(normalized) { return false }
            return nil
        default:
            return nil
        }
    }

    private static func parseDate(_ value: Any?, reference: Date, depth: Int = 0) -> Date? {
        guard depth < 3 else { return nil }
        guard let text = stringValue(value)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return nil
        }
        let formatters: [DateFormatter] = ["yyyy-MM-dd", "yyyy/MM/dd", "yyyy年M月d日", "MM-dd", "M月d日"].map { format in
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "zh_CN")
            formatter.timeZone = .autoupdatingCurrent
            formatter.dateFormat = format
            return formatter
        }
        for formatter in formatters {
            if let date = formatter.date(from: text) {
                if formatter.dateFormat.contains("yyyy") { return Calendar.current.startOfDay(for: date) }
                var components = Calendar.current.dateComponents([.year], from: reference)
                let parts = Calendar.current.dateComponents([.month, .day], from: date)
                components.month = parts.month
                components.day = parts.day
                return Calendar.current.date(from: components).map { Calendar.current.startOfDay(for: $0) }
            }
        }
        let iso = ISO8601DateFormatter()
        if let date = iso.date(from: text) { return Calendar.current.startOfDay(for: date) }
        if let range = text.range(of: #"\d{4}[-/]\d{1,2}[-/]\d{1,2}"#, options: .regularExpression) {
            let extracted = String(text[range])
            if extracted != text { return parseDate(extracted, reference: reference, depth: depth + 1) }
        }
        if let range = text.range(of: #"\d{4}年\d{1,2}月\d{1,2}日"#, options: .regularExpression) {
            let extracted = String(text[range])
            if extracted != text { return parseDate(extracted, reference: reference, depth: depth + 1) }
        }
        return nil
    }

    private static func parseDateAndTime(_ value: Any?, reference: Date) -> (date: Date, minute: Int)? {
        guard let text = stringValue(value) else { return nil }
        guard let time = parseMinute(text), let date = parseDate(text, reference: reference) else { return nil }
        return (date, time)
    }

    private static func parseMinute(_ value: Any?) -> Int? {
        if let number = value as? NSNumber {
            let minute = number.intValue
            if (0...1439).contains(minute) { return minute }
        }
        guard let text = stringValue(value)?.trimmingCharacters(in: .whitespaces), !text.isEmpty else { return nil }
        if let match = text.range(of: #"(\d{1,2})\s*[:：]\s*(\d{2})"#, options: .regularExpression) {
            let parts = String(text[match]).components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
            if parts.count >= 2 { return min(parts[0] * 60 + parts[1], 1439) }
        }
        if let match = text.range(of: #"(\d{1,2})\s*[点时]\s*(\d{1,2})?"#, options: .regularExpression) {
            let parts = String(text[match]).components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
            if let hour = parts.first {
                return min(hour * 60 + (parts.count > 1 ? parts[1] : 0), 1439)
            }
        }
        if let number = Int(text), (0...1439).contains(number) { return number }
        return nil
    }

    private static func parseWeekdays(_ value: Any?) -> [Int] {
        if let array = value as? [Any] {
            return Array(Set(array.compactMap { weekdayValue($0) })).sorted()
        }
        guard let text = stringValue(value) else { return [] }
        let tokens = text.components(separatedBy: CharacterSet(charactersIn: "、,，/ "))
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return Array(Set(tokens.compactMap { weekdayValue($0) })).sorted()
    }

    private static func weekdayValue(_ value: Any) -> Int? {
        if let number = value as? NSNumber {
            let day = number.intValue
            return (1...7).contains(day) ? day : nil
        }
        guard let text = stringValue(value)?.trimmingCharacters(in: .whitespaces).lowercased() else { return nil }
        if let number = Int(text), (1...7).contains(number) { return number }
        let map: [String: Int] = [
            "一": 1, "二": 2, "三": 3, "四": 4, "五": 5, "六": 6, "日": 7, "天": 7,
            "周一": 1, "周二": 2, "周三": 3, "周四": 4, "周五": 5, "周六": 6, "周日": 7, "周天": 7,
            "星期一": 1, "星期二": 2, "星期三": 3, "星期四": 4, "星期五": 5, "星期六": 6, "星期日": 7,
            "monday": 1, "tuesday": 2, "wednesday": 3, "thursday": 4, "friday": 5, "saturday": 6, "sunday": 7
        ]
        return map[text]
    }

    private static func parsePeriod(_ item: [String: Any]) -> (Int, Int) {
        let startValue = intValue(value(item, keys: ["startPeriod", "开始节次"]))
        let endValue = intValue(value(item, keys: ["endPeriod", "结束节次"]))
        if let startValue, let endValue, endValue >= startValue {
            return (min(max(startValue, 1), 12), min(max(endValue, 1), 12))
        }
        if let startValue {
            return (min(max(startValue, 1), 12), min(max(startValue, 1), 12))
        }

        guard let text = stringValue(value(item, keys: ["period", "periods", "节次"])) else { return (1, 2) }
        let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        if numbers.count >= 2 { return (numbers[0], numbers[1]) }
        if let one = numbers.first { return (one, one) }
        return (1, 2)
    }

    private static func parseWeeks(_ item: [String: Any]) -> (Int, Int) {
        let startValue = intValue(value(item, keys: ["startWeek", "开始周"]))
        let endValue = intValue(value(item, keys: ["endWeek", "结束周"]))
        if let startValue, let endValue, endValue >= startValue {
            return (max(startValue, 1), max(endValue, 1))
        }
        if let startValue {
            return (max(startValue, 1), max(startValue, 1))
        }

        guard let text = stringValue(value(item, keys: ["weeks", "week", "周次"])) else { return (1, 16) }
        let numbers = text.components(separatedBy: CharacterSet.decimalDigits.inverted).compactMap(Int.init)
        if numbers.count >= 2 { return (numbers[0], numbers[1]) }
        if let one = numbers.first { return (one, one) }
        return (1, 16)
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? NSNumber { return number.intValue }
        if let text = stringValue(value) { return Int(text.trimmingCharacters(in: .whitespaces)) }
        return nil
    }

    private static func normalizeColor(_ value: String?) -> String {
        guard let value = value?.lowercased() else { return "blue" }
        if ["blue", "mint", "violet", "amber", "coral"].contains(value) { return value }
        if value.contains("紫") { return "violet" }
        if value.contains("绿") || value.contains("薄荷") { return "mint" }
        if value.contains("橙") || value.contains("黄") || value.contains("琥珀") { return "amber" }
        if value.contains("红") || value.contains("珊瑚") { return "coral" }
        return "blue"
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
}

enum PromptImportError: LocalizedError {
    case message(String)
    var errorDescription: String? {
        switch self {
        case .message(let value): return value
        }
    }
}
