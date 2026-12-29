import Foundation
import SwiftUI

// MARK: - Enumerations
//
// These mirror the Android entities one-to-one so that every field, filter and
// piece of business logic has a home on iOS. Raw values stay in the Android
// spelling ("ODD", "STUDY", …) so nothing is lost if data is ever round-tripped
// through an export file.

enum WeekParity: String, Codable, CaseIterable, Identifiable, Sendable {
    case all = "ALL"
    case odd = "ODD"
    case even = "EVEN"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "每周"
        case .odd: return "单周"
        case .even: return "双周"
        }
    }

    func matches(week: Int) -> Bool {
        switch self {
        case .all: return true
        case .odd: return week % 2 == 1
        case .even: return week % 2 == 0
        }
    }
}

enum EntrySource: String, Codable, CaseIterable, Identifiable, Sendable {
    case manual = "MANUAL"
    case xuexitong = "XUEXITONG"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .manual: return "手动"
        case .xuexitong: return "学习通"
        }
    }
}

enum EntryKind: String, Codable, CaseIterable, Sendable {
    case course = "COURSE"
    case schedule = "SCHEDULE"
    case exam = "EXAM"
    case trip = "TRIP"

    var label: String {
        switch self {
        case .course: return "课程"
        case .schedule: return "日程"
        case .exam: return "考试"
        case .trip: return "旅程"
        }
    }
}

enum ScheduleCategory: String, Codable, CaseIterable, Identifiable, Sendable {
    case study = "STUDY"
    case lecture = "LECTURE"
    case payment = "PAYMENT"
    case social = "SOCIAL"
    case meal = "MEAL"
    case other = "OTHER"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .study: return "学习"
        case .lecture: return "讲座"
        case .payment: return "缴费"
        case .social: return "聚会"
        case .meal: return "用餐"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .study: return "book.closed"
        case .lecture: return "person.3"
        case .payment: return "creditcard"
        case .social: return "bubble.left.and.bubble.right"
        case .meal: return "fork.knife"
        case .other: return "square.grid.2x2"
        }
    }

    /// Accent keys map onto `Color.lumenAccent(_:)` so course colours and
    /// schedule categories share one palette.
    var accentKey: String {
        switch self {
        case .study: return "blue"
        case .lecture: return "violet"
        case .payment: return "amber"
        case .social: return "mint"
        case .meal: return "coral"
        case .other: return "blue"
        }
    }
}

enum MistakeQuestionType: String, Codable, CaseIterable, Identifiable, Sendable {
    case choice = "CHOICE"
    case fill = "FILL"
    case judge = "JUDGE"
    case other = "OTHER"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .choice: return "选择题"
        case .fill: return "填空题"
        case .judge:
            return "判断题"
        case .other: return "其他"
        }
    }

    var symbol: String {
        switch self {
        case .choice: return "a.circle"
        case .fill: return "rectangle.and.pencil.and.ellipsis"
        case .judge: return "checkmark.seal"
        case .other: return "questionmark.circle"
        }
    }
}

enum ExamDeliveryMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case offline = "OFFLINE"
    case online = "ONLINE"
    case hybrid = "HYBRID"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .offline: return "线下"
        case .online: return "线上"
        case .hybrid: return "混合"
        }
    }
}

enum ExamScoreType: String, Codable, CaseIterable, Identifiable, Sendable {
    case raw = "RAW"
    case weighted = "WEIGHTED"
    case scaled = "SCALED"
    case other = "OTHER"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .raw: return "原始分"
        case .weighted: return "折合分"
        case .scaled: return "赋分"
        case .other: return "自定义"
        }
    }
}

enum TimelineMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case day = "DAY"
    case threeDay = "THREE_DAY"
    case week = "WEEK"
    case semester = "SEMESTER"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .day: return "日"
        case .threeDay: return "三日"
        case .week: return "周"
        case .semester: return "学期"
        }
    }

    var symbol: String {
        switch self {
        case .day: return "calendar.day.timeline.left"
        case .threeDay: return "rectangle.split.3x1"
        case .week: return "calendar"
        case .semester: return "square.grid.3x3"
        }
    }
}

enum EntryLayoutStyle: String, Codable, CaseIterable, Identifiable, Sendable {
    case vertical = "VERTICAL"
    case horizontal = "HORIZONTAL"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .vertical: return "纵向"
        case .horizontal: return "横向"
        }
    }
}

// MARK: - Reminder presets
//
// Minutes before the deadline. The Android build ships the same four presets;
// keeping the list in one place means the notification engine and the picker
// can never disagree.

struct ReminderPreset: Identifiable, Hashable, Sendable {
    let minutes: Int
    var id: Int { minutes }

    var label: String {
        ReminderText.offsetLabel(minutes)
    }

    static let assignmentDefaults: [Int] = [4320, 1440, 360, 60]
    static let examDefaults: [Int] = [10080, 2880, 120, 30]
    static let scheduleDefaults: [Int] = [1440, 60, 15]
    static let noticeDefaults: [Int] = [1440, 60, 10]
    static let tripDefaults: [Int] = [1_440, 120, 30]

    /// Every offset the editor offers, ordered from earliest to latest.
    static let editable: [Int] = [5, 10, 15, 30, 60, 120, 360, 720, 1_440, 2_880, 4_320, 10_080]
}

enum ReminderText {
    static func offsetLabel(_ minutes: Int) -> String {
        if minutes < 60 { return "\(minutes) 分钟" }
        if minutes % 1_440 == 0 { return "\(minutes / 1_440) 天" }
        if minutes % 60 == 0 { return "\(minutes / 60) 小时" }
        return "\(minutes) 分钟"
    }

    /// "1天2小时后" style compaction used in notification bodies.
    static func durationShort(_ minutes: Int) -> String {
        guard minutes > 0 else { return "现在" }
        let days = minutes / 1_440
        let hours = (minutes % 1_440) / 60
        let mins = minutes % 60
        var parts: [String] = []
        if days > 0 { parts.append("\(days) 天") }
        if hours > 0 { parts.append("\(hours) 小时") }
        if mins > 0 && days == 0 { parts.append("\(mins) 分钟") }
        return parts.joined()
    }
}
