import Foundation
import SwiftData

// MARK: - Semester

/// One semester: a Monday-anchored week grid plus the number of teaching weeks.
/// Week numbers always advance on Monday, matching the Android source, even
/// when the chosen start day is mid-week.
@Model
final class Semester {
    @Attribute(.unique) var id: String = UUID().uuidString
    var name: String = "我的学期"
    var startDate: Date
    var totalWeeks: Int
    var isCurrent: Bool = false
    var createdAt: Date
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        name: String = "我的学期",
        startDate: Date = Date(),
        totalWeeks: Int = 18,
        isCurrent: Bool = false,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.startDate = startDate
        self.totalWeeks = totalWeeks
        self.isCurrent = isCurrent
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var firstMonday: Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: startDate) // 1 = Sunday
        let daysFromMonday = (weekday + 5) % 7
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysFromMonday, to: startDate) ?? startDate)
    }

    /// Monday of the week that contains `date`, independent of the device's
    /// firstWeekday setting.
    func monday(containing date: Date) -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysFromMonday, to: date) ?? date)
    }

    func week(of date: Date) -> Int? {
        let calendar = Calendar.current
        let target = monday(containing: date)
        guard let days = calendar.dateComponents([.day], from: firstMonday, to: target).day else {
            return nil
        }
        let value = days / 7 + 1
        return (1...max(totalWeeks, 1)).contains(value) ? value : nil
    }

    func monday(ofWeek week: Int) -> Date {
        Calendar.current.date(byAdding: .weekOfYear, value: week - 1, to: firstMonday) ?? firstMonday
    }
}

extension Array where Element == Semester {
    /// The semester selected in Course Settings, falling back to the oldest
    /// semester for installs created before multi-semester support.
    var active: Semester? {
        first(where: \.isCurrent) ?? first
    }
}

// MARK: - Vacation

/// A local holiday window between semesters. It is date-driven: no manual
/// "vacation mode" switch is required while the window is active.
@Model
final class Vacation {
    @Attribute(.unique) var id: String = UUID().uuidString
    var name: String = "假期"
    var startDate: Date
    var endDate: Date
    var startMinute: Int = 0
    var endMinute: Int = 23 * 60 + 59
    var isEnabled: Bool = true
    var createdAt: Date
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        name: String = "假期",
        startDate: Date = Date(),
        endDate: Date = Date(),
        startMinute: Int = 0,
        endMinute: Int = 23 * 60 + 59,
        isEnabled: Bool = true,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.endDate = Calendar.current.startOfDay(for: endDate)
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var startDateTime: Date {
        Calendar.current.date(
            byAdding: .minute,
            value: startMinute,
            to: Calendar.current.startOfDay(for: startDate)
        ) ?? startDate
    }

    var endDateTime: Date {
        Calendar.current.date(
            byAdding: .minute,
            value: endMinute,
            to: Calendar.current.startOfDay(for: endDate)
        ) ?? endDate
    }

    func isActive(now: Date = Date()) -> Bool {
        guard isEnabled else { return false }
        return now >= startDateTime && now <= endDateTime
    }

    /// Date-based containment used for the exam-card rule. An exam on the
    /// first or last day belongs to the vacation even if it starts before the
    /// vacation's start minute.
    func containsDay(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let startDay = calendar.startOfDay(for: min(startDate, endDate))
        let endDay = calendar.startOfDay(for: max(startDate, endDate))
        let day = calendar.startOfDay(for: date)
        return day >= startDay && day <= endDay
    }

    func contains(dateTime: Date) -> Bool {
        guard isEnabled else { return false }
        return dateTime >= startDateTime && dateTime <= endDateTime
    }

    func overlaps(startDate otherStart: Date, endDate otherEnd: Date) -> Bool {
        let calendar = Calendar.current
        let ownStart = calendar.startOfDay(for: min(startDate, endDate))
        let ownEnd = calendar.startOfDay(for: max(startDate, endDate))
        let otherStartDay = calendar.startOfDay(for: min(otherStart, otherEnd))
        let otherEndDay = calendar.startOfDay(for: max(otherStart, otherEnd))
        return ownStart <= otherEndDay && otherStartDay <= ownEnd
    }

    var dayCount: Int {
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: min(startDate, endDate))
        let end = calendar.startOfDay(for: max(startDate, endDate))
        return max((calendar.dateComponents([.day], from: start, to: end).day ?? 0) + 1, 1)
    }

    var dateRangeLabel: String {
        "\(LumenText.shortDate(startDate)) – \(LumenText.shortDate(endDate))"
    }
}

enum VacationPlanTemplate: String, CaseIterable, Identifiable, Codable, Hashable {
    case reading
    case review
    case vocabulary
    case project

    var id: String { rawValue }

    var title: String {
        switch self {
        case .reading: return "阅读"
        case .review: return "复习"
        case .vocabulary: return "单词"
        case .project: return "项目"
        }
    }

    var symbol: String {
        switch self {
        case .reading: return "book.fill"
        case .review: return "checkmark.seal.fill"
        case .vocabulary: return "textformat.abc"
        case .project: return "hammer.fill"
        }
    }

    var unit: String {
        switch self {
        case .reading: return "页"
        case .review: return "分钟"
        case .vocabulary: return "词"
        case .project: return "分钟"
        }
    }

    var defaultTitle: String {
        switch self {
        case .reading: return "假期阅读"
        case .review: return "假期复习"
        case .vocabulary: return "假期背单词"
        case .project: return "假期项目"
        }
    }

    var defaultTotalAmount: Int {
        switch self {
        case .reading: return 300
        case .review: return 600
        case .vocabulary: return 500
        case .project: return 600
        }
    }

    var defaultStartMinute: Int {
        switch self {
        case .reading: return 9 * 60
        case .review: return 10 * 60
        case .vocabulary: return 20 * 60
        case .project: return 19 * 60
        }
    }

    var accentKey: String {
        switch self {
        case .reading: return "blue"
        case .review: return "violet"
        case .vocabulary: return "amber"
        case .project: return "mint"
        }
    }

    var colorHex: String {
        switch self {
        case .reading: return "3B82F6"
        case .review: return "8B5CF6"
        case .vocabulary: return "F59E0B"
        case .project: return "10B981"
        }
    }

    var supportsCourse: Bool { self == .review }
    var supportsDeck: Bool { self == .vocabulary }

    func quota(totalAmount: Int, dayCount: Int) -> (dailyAmount: Int, durationMinutes: Int) {
        let days = max(dayCount, 1)
        let raw = max(Int(ceil(Double(max(totalAmount, 0)) / Double(days))), 1)
        switch self {
        case .reading:
            return (raw, 45)
        case .vocabulary:
            return (raw, 30)
        case .review, .project:
            let rounded = ((max(raw, 15) + 4) / 5) * 5
            let capped = min(rounded, 480)
            return (capped, capped)
        }
    }
}

@Model
final class VacationPlan {
    @Attribute(.unique) var id: String = UUID().uuidString
    var vacationID: String
    var templateRaw: String
    var title: String
    var totalAmount: Int
    var dailyAmount: Int
    var unit: String
    var focusName: String = ""
    var startDate: Date
    var endDate: Date
    var startMinute: Int
    var durationMinutes: Int
    var createdAt: Date
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        vacationID: String,
        template: VacationPlanTemplate,
        title: String,
        totalAmount: Int,
        dailyAmount: Int,
        unit: String,
        focusName: String = "",
        startDate: Date,
        endDate: Date,
        startMinute: Int,
        durationMinutes: Int,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.vacationID = vacationID
        self.templateRaw = template.rawValue
        self.title = title
        self.totalAmount = totalAmount
        self.dailyAmount = dailyAmount
        self.unit = unit
        self.focusName = focusName
        self.startDate = Calendar.current.startOfDay(for: startDate)
        self.endDate = Calendar.current.startOfDay(for: endDate)
        self.startMinute = startMinute
        self.durationMinutes = durationMinutes
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var template: VacationPlanTemplate {
        VacationPlanTemplate(rawValue: templateRaw) ?? .reading
    }

    var quotaText: String {
        "每天 \(dailyAmount) \(unit)"
    }

    var dateRangeLabel: String {
        "\(LumenText.shortDate(startDate)) – \(LumenText.shortDate(endDate))"
    }
}

// MARK: - Periods

@Model
final class PeriodSlot {
    var index: Int
    var startMinute: Int
    var endMinute: Int
    var updatedAt: Date = Date.now

    init(index: Int, startMinute: Int, endMinute: Int, updatedAt: Date = .now) {
        self.index = index
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.updatedAt = updatedAt
    }

    var durationMinutes: Int { max(endMinute - startMinute, 0) }
}

// MARK: - Courses

@Model
final class Course {
    var id: String
    var name: String
    var teacher: String
    var colorKey: String
    var colorHex: String = ""
    var sourceRaw: String
    var createdAt: Date
    var updatedAt: Date

    @Relationship(deleteRule: .cascade, inverse: \CourseSlot.course)
    var slots: [CourseSlot] = []

    @Relationship(deleteRule: .nullify, inverse: \Assignment.course)
    var assignments: [Assignment] = []

    @Relationship(deleteRule: .nullify, inverse: \Exam.course)
    var exams: [Exam] = []

    @Relationship(deleteRule: .nullify, inverse: \StudyResource.course)
    var resources: [StudyResource] = []

    @Relationship(deleteRule: .nullify, inverse: \Mistake.course)
    var mistakes: [Mistake] = []

    init(
        id: String = UUID().uuidString,
        name: String,
        teacher: String = "",
        colorKey: String = "blue",
        colorHex: String = "",
        source: EntrySource = .manual,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.name = name
        self.teacher = teacher
        self.colorKey = colorKey
        self.colorHex = colorHex
        self.sourceRaw = source.rawValue
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var source: EntrySource {
        get { EntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var orderedSlots: [CourseSlot] {
        slots.sorted { lhs, rhs in
            let l = lhs.weekdays.min() ?? 0
            let r = rhs.weekdays.min() ?? 0
            if l == r { return lhs.startPeriod < rhs.startPeriod }
            return l < r
        }
    }

    /// True when two meeting slots can occupy the same real-world time window.
    var hasOverlappingSlots: Bool {
        let list = slots
        guard list.count > 1 else { return false }
        for i in list.indices {
            for j in (i + 1)..<list.count where list[i].overlaps(list[j]) {
                return true
            }
        }
        return false
    }

    var meetingCount: Int { slots.count }
}

@Model
final class CourseSlot {
    var id: String
    var weekdays: [Int]          // 1 = Monday … 7 = Sunday
    var startPeriod: Int
    var endPeriod: Int
    var startWeek: Int
    var endWeek: Int
    var parityRaw: String
    var room: String
    var teacher: String          // blank falls back to the course's teacher
    var course: Course?
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        weekdays: [Int] = [1],
        startPeriod: Int = 1,
        endPeriod: Int = 2,
        startWeek: Int = 1,
        endWeek: Int = 16,
        parity: WeekParity = .all,
        room: String = "",
        teacher: String = "",
        course: Course? = nil,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.weekdays = weekdays.sorted()
        self.startPeriod = startPeriod
        self.endPeriod = endPeriod
        self.startWeek = startWeek
        self.endWeek = endWeek
        self.parityRaw = parity.rawValue
        self.room = room
        self.teacher = teacher
        self.course = course
        self.updatedAt = updatedAt
    }

    var parity: WeekParity {
        get { WeekParity(rawValue: parityRaw) ?? .all }
        set { parityRaw = newValue.rawValue }
    }

    func overlaps(_ other: CourseSlot) -> Bool {
        guard !Set(weekdays).isDisjoint(with: Set(other.weekdays)) else { return false }
        guard endPeriod >= other.startPeriod, other.endPeriod >= startPeriod else { return false }
        guard endWeek >= other.startWeek, other.endWeek >= startWeek else { return false }
        if parity == .all || other.parity == .all { return true }
        return parity == other.parity
    }

    var weekdayLabel: String {
        weekdays.map { LumenText.weekdaySymbol($0) }.joined(separator: "、")
    }

    var periodLabel: String {
        startPeriod == endPeriod ? "第 \(startPeriod) 节" : "第 \(startPeriod)–\(endPeriod) 节"
    }

    var weekLabel: String {
        let base = startWeek == endWeek ? "第 \(startWeek) 周" : "第 \(startWeek)–\(endWeek) 周"
        return parity == .all ? base : "\(base) · \(parity.label)"
    }
}

// MARK: - Schedule items

@Model
final class ScheduleItem {
    var id: String
    var title: String
    var date: Date
    var startMinute: Int
    var endMinute: Int
    var location: String
    var notes: String
    var categoryRaw: String
    var sourceRaw: String
    var reminderOffsets: [Int]?
    var tags: [String] = []
    var colorHex: String = ""
    var imageFileNames: [String] = []
    var linkURL: String = ""
    var createdAt: Date
    var updatedAt: Date = Date.now
    var vacationPlanID: String? = nil

    init(
        id: String = UUID().uuidString,
        title: String,
        date: Date,
        startMinute: Int,
        endMinute: Int,
        location: String = "",
        notes: String = "",
        category: ScheduleCategory = .study,
        source: EntrySource = .manual,
        reminderOffsets: [Int]? = nil,
        tags: [String] = [],
        colorHex: String = "",
        imageFileNames: [String] = [],
        linkURL: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        vacationPlanID: String? = nil
    ) {
        self.id = id
        self.title = title
        self.date = Calendar.current.startOfDay(for: date)
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.location = location
        self.notes = notes
        self.categoryRaw = category.rawValue
        self.sourceRaw = source.rawValue
        self.reminderOffsets = reminderOffsets
        self.tags = tags
        self.colorHex = colorHex
        self.imageFileNames = imageFileNames
        self.linkURL = linkURL
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.vacationPlanID = vacationPlanID
    }

    var category: ScheduleCategory {
        get { ScheduleCategory(rawValue: categoryRaw) ?? .other }
        set { categoryRaw = newValue.rawValue }
    }

    var source: EntrySource {
        get { EntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }
}

// MARK: - Assignments

@Model
final class Assignment {
    var id: String
    var title: String
    var courseName: String
    var dueDate: Date
    var dueMinute: Int
    var dueSecond: Int
    var notes: String
    var sourceRaw: String
    var externalKey: String?
    var done: Bool
    var reminderOffsets: [Int]?
    var sourcePlatform: String
    var sourcePackage: String
    var importedFromScreenshot: Bool
    var showOnHome: Bool = true
    var vacationID: String? = nil
    var vacationOriginalDueDate: Date? = nil
    var vacationOriginalDueMinute: Int? = nil
    var vacationOriginalDueSecond: Int? = nil
    var createdAt: Date
    var updatedAt: Date
    var course: Course?

    init(
        id: String = UUID().uuidString,
        title: String,
        courseName: String = "",
        dueDate: Date,
        dueMinute: Int = 23 * 60,
        dueSecond: Int = 0,
        notes: String = "",
        source: EntrySource = .manual,
        externalKey: String? = nil,
        done: Bool = false,
        reminderOffsets: [Int]? = nil,
        sourcePlatform: String = "",
        sourcePackage: String = "",
        importedFromScreenshot: Bool = false,
        showOnHome: Bool = true,
        createdAt: Date = .now,
        updatedAt: Date = .now,
        course: Course? = nil,
        vacationID: String? = nil,
        vacationOriginalDueDate: Date? = nil,
        vacationOriginalDueMinute: Int? = nil,
        vacationOriginalDueSecond: Int? = nil
    ) {
        self.id = id
        self.title = title
        self.courseName = courseName
        self.dueDate = Calendar.current.startOfDay(for: dueDate)
        self.dueMinute = dueMinute
        self.dueSecond = dueSecond
        self.notes = notes
        self.sourceRaw = source.rawValue
        self.externalKey = externalKey
        self.done = done
        self.reminderOffsets = reminderOffsets
        self.sourcePlatform = sourcePlatform
        self.sourcePackage = sourcePackage
        self.importedFromScreenshot = importedFromScreenshot
        self.showOnHome = showOnHome
        self.vacationID = vacationID
        self.vacationOriginalDueDate = vacationOriginalDueDate
        self.vacationOriginalDueMinute = vacationOriginalDueMinute
        self.vacationOriginalDueSecond = vacationOriginalDueSecond
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.course = course
    }

    var source: EntrySource {
        get { EntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var dueDateTime: Date {
        Calendar.current.date(
            bySettingHour: dueMinute / 60,
            minute: dueMinute % 60,
            second: dueSecond,
            of: dueDate
        ) ?? dueDate
    }

    var hasRestorableVacationDeadline: Bool {
        vacationOriginalDueDate != nil
    }

    func deferToVacationEnd(_ vacation: Vacation) {
        if vacationOriginalDueDate == nil {
            vacationOriginalDueDate = dueDate
            vacationOriginalDueMinute = dueMinute
            vacationOriginalDueSecond = dueSecond
        }
        vacationID = vacation.id
        dueDate = Calendar.current.startOfDay(for: vacation.endDate)
        dueMinute = vacation.endMinute
        dueSecond = 0
        updatedAt = .now
    }

    func restoreVacationDeadline() {
        guard let originalDate = vacationOriginalDueDate else { return }
        dueDate = Calendar.current.startOfDay(for: originalDate)
        dueMinute = vacationOriginalDueMinute ?? dueMinute
        dueSecond = vacationOriginalDueSecond ?? dueSecond
        vacationOriginalDueDate = nil
        vacationOriginalDueMinute = nil
        vacationOriginalDueSecond = nil
        vacationID = nil
        updatedAt = .now
    }

    func unlinkVacationKeepingDeadline() {
        vacationID = nil
        vacationOriginalDueDate = nil
        vacationOriginalDueMinute = nil
        vacationOriginalDueSecond = nil
        updatedAt = .now
    }

    var effectiveCourseName: String {
        course?.name ?? courseName
    }
}

// MARK: - Exams

@Model
final class Exam {
    var id: String
    var title: String
    var courseName: String
    var date: Date
    var startMinute: Int
    var endMinute: Int
    var location: String
    var notes: String
    var sourceRaw: String
    var externalKey: String?
    var done: Bool
    var reminderOffsets: [Int]?
    var openBook: Bool?
    var deliveryModeRaw: String
    var scoreTypeRaw: String
    var scoreNote: String
    var showOnHome: Bool = true
    var colorHex: String = ""
    var allowReminderDuringVacation: Bool = false
    var createdAt: Date
    var updatedAt: Date
    var course: Course?

    init(
        id: String = UUID().uuidString,
        title: String,
        courseName: String = "",
        date: Date,
        startMinute: Int = 9 * 60,
        endMinute: Int = 11 * 60,
        location: String = "",
        notes: String = "",
        source: EntrySource = .manual,
        externalKey: String? = nil,
        done: Bool = false,
        reminderOffsets: [Int]? = nil,
        openBook: Bool? = nil,
        deliveryMode: ExamDeliveryMode = .offline,
        scoreType: ExamScoreType = .raw,
        scoreNote: String = "",
        showOnHome: Bool = true,
        colorHex: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        course: Course? = nil,
        allowReminderDuringVacation: Bool = false
    ) {
        self.id = id
        self.title = title
        self.courseName = courseName
        self.date = Calendar.current.startOfDay(for: date)
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.location = location
        self.notes = notes
        self.sourceRaw = source.rawValue
        self.externalKey = externalKey
        self.done = done
        self.reminderOffsets = reminderOffsets
        self.openBook = openBook
        self.deliveryModeRaw = deliveryMode.rawValue
        self.scoreTypeRaw = scoreType.rawValue
        self.scoreNote = scoreNote
        self.showOnHome = showOnHome
        self.colorHex = colorHex
        self.allowReminderDuringVacation = allowReminderDuringVacation
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.course = course
    }

    var source: EntrySource {
        get { EntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var deliveryMode: ExamDeliveryMode {
        get { ExamDeliveryMode(rawValue: deliveryModeRaw) ?? .offline }
        set { deliveryModeRaw = newValue.rawValue }
    }

    var scoreType: ExamScoreType {
        get { ExamScoreType(rawValue: scoreTypeRaw) ?? .raw }
        set { scoreTypeRaw = newValue.rawValue }
    }

    var startDateTime: Date {
        Calendar.current.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: date) ?? date
    }

    var endDateTime: Date {
        Calendar.current.date(bySettingHour: endMinute / 60, minute: endMinute % 60, second: 0, of: date) ?? startDateTime
    }

    var effectiveCourseName: String { course?.name ?? courseName }
}

// MARK: - Notices

@Model
final class Notice {
    var id: String
    var title: String
    var summary: String
    var createdAt: Date
    var read: Bool
    var deadlineDate: Date?
    var deadlineMinute: Int?
    var urgencyLevel: Int
    var reminderOffsets: [Int]?
    var sourceRaw: String
    var showOnHome: Bool = true
    var updatedAt: Date = Date.now

    init(
        id: String = UUID().uuidString,
        title: String,
        summary: String = "",
        createdAt: Date = .now,
        read: Bool = false,
        deadlineDate: Date? = nil,
        deadlineMinute: Int? = nil,
        urgencyLevel: Int = 1,
        reminderOffsets: [Int]? = nil,
        source: EntrySource = .manual,
        showOnHome: Bool = true,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.createdAt = createdAt
        self.read = read
        self.deadlineDate = deadlineDate.map { Calendar.current.startOfDay(for: $0) }
        self.deadlineMinute = deadlineMinute
        self.urgencyLevel = min(max(urgencyLevel, 1), 3)
        self.reminderOffsets = reminderOffsets
        self.sourceRaw = source.rawValue
        self.showOnHome = showOnHome
        self.updatedAt = updatedAt
    }

    var source: EntrySource {
        get { EntrySource(rawValue: sourceRaw) ?? .manual }
        set { sourceRaw = newValue.rawValue }
    }

    var deadlineDateTime: Date? {
        guard let deadlineDate, let deadlineMinute else { return nil }
        return Calendar.current.date(
            bySettingHour: deadlineMinute / 60,
            minute: deadlineMinute % 60,
            second: 0,
            of: deadlineDate
        )
    }

    var urgencyLabel: String {
        switch min(max(urgencyLevel, 1), 3) {
        case 1: return "普通"
        case 2: return "重要"
        default: return "紧急"
        }
    }
}

// MARK: - Resources

@Model
final class StudyResource {
    var id: String
    var title: String
    var bookmarkData: Data?
    /// File name inside the app's managed Resources folder. The original path
    /// is never used after import.
    var fileName: String = ""
    var tags: [String] = []
    var displayName: String
    var mimeType: String
    var sizeBytes: Int64
    var courseName: String
    var progressPercent: Int
    var lastPosition: String
    var addedAt: Date
    var lastOpenedAt: Date
    var course: Course?

    @Relationship(deleteRule: .cascade, inverse: \ResourceNote.resource)
    var notes: [ResourceNote] = []

    init(
        id: String = UUID().uuidString,
        title: String,
        bookmarkData: Data? = nil,
        fileName: String = "",
        tags: [String] = [],
        displayName: String = "",
        mimeType: String = "",
        sizeBytes: Int64 = 0,
        courseName: String = "",
        progressPercent: Int = 0,
        lastPosition: String = "",
        addedAt: Date = .now,
        lastOpenedAt: Date = .now,
        course: Course? = nil
    ) {
        self.id = id
        self.title = title
        self.bookmarkData = bookmarkData
        self.fileName = fileName
        self.tags = tags
        self.displayName = displayName
        self.mimeType = mimeType
        self.sizeBytes = sizeBytes
        self.courseName = courseName
        self.progressPercent = progressPercent
        self.lastPosition = lastPosition
        self.addedAt = addedAt
        self.lastOpenedAt = lastOpenedAt
        self.course = course
    }

    var orderedNotes: [ResourceNote] {
        notes.sorted { $0.createdAt < $1.createdAt }
    }

    var effectiveCourseName: String { course?.name ?? courseName }
}

@Model
final class ResourceNote {
    var id: String
    var content: String
    var createdAt: Date
    var resource: StudyResource?

    init(id: String = UUID().uuidString, content: String, createdAt: Date = .now, resource: StudyResource? = nil) {
        self.id = id
        self.content = content
        self.createdAt = createdAt
        self.resource = resource
    }
}

// MARK: - Mistakes

@Model
final class Mistake {
    var id: String
    var courseName: String
    var questionTypeRaw: String
    var stem: String
    var options: [String]
    var answer: String
    var blankGroupsJSON: String = ""
    var explanation: String
    var imageFileNames: [String]
    var createdAt: Date
    var reviewCount: Int
    var correctCount: Int
    var lastReviewedAt: Date
    var questionID: String? = nil
    var wrongCount: Int = 0
    var masteredAt: Date? = nil
    var lastWrongAt: Date? = nil
    var lastCorrectAt: Date? = nil
    var correctStreak: Int = 0
    var sourceSessionIDs: [String] = []
    var note: String = ""
    var userAnswer: String = ""
    var errorTags: [String] = []
    var errorAnalysis: String = ""
    var addedByRaw: String = "manual"
    var course: Course?

    init(
        id: String = UUID().uuidString,
        courseName: String = "",
        questionType: MistakeQuestionType = .other,
        stem: String = "",
        options: [String] = [],
        answer: String = "",
        blankGroups: [[String]] = [],
        explanation: String = "",
        imageFileNames: [String] = [],
        createdAt: Date = .now,
        reviewCount: Int = 0,
        correctCount: Int = 0,
        lastReviewedAt: Date = .distantPast,
        questionID: String? = nil,
        wrongCount: Int = 0,
        masteredAt: Date? = nil,
        lastWrongAt: Date? = nil,
        lastCorrectAt: Date? = nil,
        correctStreak: Int = 0,
        sourceSessionIDs: [String] = [],
        note: String = "",
        userAnswer: String = "",
        errorTags: [String] = [],
        errorAnalysis: String = "",
        addedByRaw: String = "manual",
        course: Course? = nil
    ) {
        self.id = id
        self.courseName = courseName
        self.questionTypeRaw = questionType.rawValue
        self.stem = stem
        self.options = options
        self.answer = answer
        self.blankGroupsJSON = StudyBlankGroups.encode(blankGroups)
        self.explanation = explanation
        self.imageFileNames = imageFileNames
        self.createdAt = createdAt
        self.reviewCount = reviewCount
        self.correctCount = correctCount
        self.lastReviewedAt = lastReviewedAt
        self.questionID = questionID
        self.wrongCount = wrongCount
        self.masteredAt = masteredAt
        self.lastWrongAt = lastWrongAt
        self.lastCorrectAt = lastCorrectAt
        self.correctStreak = correctStreak
        self.sourceSessionIDs = sourceSessionIDs
        self.note = note
        self.userAnswer = userAnswer
        self.errorTags = errorTags
        self.errorAnalysis = errorAnalysis
        self.addedByRaw = addedByRaw
        self.course = course
    }

    var questionType: MistakeQuestionType {
        get { MistakeQuestionType(rawValue: questionTypeRaw) ?? .other }
        set { questionTypeRaw = newValue.rawValue }
    }

    var effectiveCourseName: String { course?.name ?? courseName }

    var blankGroups: [[String]] {
        get { StudyBlankGroups.decode(blankGroupsJSON) }
        set { blankGroupsJSON = StudyBlankGroups.encode(newValue) }
    }

    var effectiveBlankGroups: [[String]] {
        guard questionType == .fill else { return [] }
        let groups = StudyBlankGroups.normalize(blankGroups)
        if !groups.isEmpty { return groups }
        if !answer.isEmpty {
            let parts = answer
                .split(separator: "|")
                .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty }
            if !parts.isEmpty { return [parts] }
        }
        return []
    }

    var accuracy: Double {
        reviewCount == 0 ? 0 : Double(correctCount) / Double(reviewCount)
    }
}

// MARK: - Preferences

/// Singleton row. `LumenApp` creates it on first launch and every screen reads
/// through `@Query`.
@Model
final class AppPreferences {
    var clock24h: Bool
    var defaultTimelineModeRaw: String
    var showCompletedAssignments: Bool
    var assignmentUrgentHours: Int
    var examUrgentHours: Int
    var assignmentLayoutRaw: String
    var examLayoutRaw: String
    var showSecondsForLongCountdowns: Bool
    var useChineseCountdownUnits: Bool
    var vacationHideExamCard: Bool = true
    var vacationShowCountdown: Bool = true
    var vacationShowOnHome: Bool = true
    var tripShowOnHome: Bool = true
    var tripShowOnTimeline: Bool = true
    var tripShowTravelGaps: Bool = true
    var tripDefaultSearchRadiusMeters: Double = 10_000

    // Notifications
    var notificationsEnabled: Bool
    var assignmentNotificationsEnabled: Bool
    var examNotificationsEnabled: Bool
    var scheduleNotificationsEnabled: Bool
    var noticeNotificationsEnabled: Bool
    var vacationNotificationsEnabled: Bool = true
    var tripNotificationsEnabled: Bool = true
    var assignmentTemplateMinutes: [Int]
    var examTemplateMinutes: [Int]
    var scheduleTemplateMinutes: [Int]
    var noticeTemplateMinutes: [Int]
    var tripTemplateMinutes: [Int] = [1_440, 120, 30]
    var quietHoursEnabled: Bool
    var quietStartMinute: Int
    var quietEndMinute: Int
    var weekendQuiet: Bool
    var examFullScreen: Bool
    var hideCourseOnLockScreen: Bool
    var groupNotifications: Bool
    var defaultSnoozeMinutes: Int
    var setupGuideSeen: Bool

    // MARK: Customisation
    var languageCode: String = "zh-Hans"
    var timelineBackgroundImage: String = ""
    var timelineBackgroundOpacity: Double = 0.28
    var entrySortKeyRaw: String = "deadline"
    var entrySortAscending: Bool = true
    var appearanceRaw: String = "system"
    var openResourcesExternally: Bool = false

    // Study tools (local by default; cloud sync is opt-in)
    var gpaScaleRaw: String = "4.0"
    var gpaSyncEnabled: Bool = false
    var ledgerSyncEnabled: Bool = false
    var cineSyncEnabled: Bool = false

    // Focus
    var focusPlanMinutes: Int = 45
    var focusGlobalGraceSeconds: Int = 15
    var focusBreakSeconds: Int = 60
    var focusAutoForgive: Bool = true
    var focusReasons: [String] = ["我在使用电脑", "我有重要消息", "查资料", "接电话"]
    var focusLeftWidget: String = "assignment"
    var focusCenterWidget: String = "clock"
    var focusRightWidget: String = "exam"
    var focusClock24h: Bool = true
    var focusShowSeconds: Bool = true
    var focusAccentKey: String = "blue"
    var focusBackgroundKey: String = "midnight"

    var updatedAt: Date = Date.now

    init() {
        clock24h = true
        defaultTimelineModeRaw = TimelineMode.threeDay.rawValue
        showCompletedAssignments = false
        assignmentUrgentHours = 12
        examUrgentHours = 36
        assignmentLayoutRaw = EntryLayoutStyle.vertical.rawValue
        examLayoutRaw = EntryLayoutStyle.vertical.rawValue
        showSecondsForLongCountdowns = false
        useChineseCountdownUnits = false
        vacationHideExamCard = true
        vacationShowCountdown = true
        vacationShowOnHome = true
        tripShowOnHome = true
        tripShowOnTimeline = true
        tripShowTravelGaps = true
        tripDefaultSearchRadiusMeters = 10_000

        notificationsEnabled = true
        assignmentNotificationsEnabled = true
        examNotificationsEnabled = true
        scheduleNotificationsEnabled = true
        noticeNotificationsEnabled = true
        vacationNotificationsEnabled = true
        tripNotificationsEnabled = true
        assignmentTemplateMinutes = ReminderPreset.assignmentDefaults
        examTemplateMinutes = ReminderPreset.examDefaults
        scheduleTemplateMinutes = ReminderPreset.scheduleDefaults
        noticeTemplateMinutes = ReminderPreset.noticeDefaults
        tripTemplateMinutes = ReminderPreset.tripDefaults
        quietHoursEnabled = false
        quietStartMinute = 23 * 60
        quietEndMinute = 7 * 60
        weekendQuiet = false
        examFullScreen = false
        hideCourseOnLockScreen = false
        groupNotifications = true
        defaultSnoozeMinutes = 10
        setupGuideSeen = false
        languageCode = "zh-Hans"
        timelineBackgroundImage = ""
        timelineBackgroundOpacity = 0.28
        entrySortKeyRaw = "deadline"
        entrySortAscending = true
        appearanceRaw = "system"
        openResourcesExternally = false

        gpaScaleRaw = "4.0"
        gpaSyncEnabled = false
        ledgerSyncEnabled = false
        cineSyncEnabled = false

        focusPlanMinutes = 45
        focusGlobalGraceSeconds = 15
        focusBreakSeconds = 60
        focusAutoForgive = true
        focusReasons = ["我在使用电脑", "我有重要消息", "查资料", "接电话"]
        focusLeftWidget = "assignment"
        focusCenterWidget = "clock"
        focusRightWidget = "exam"
        focusClock24h = true
        focusShowSeconds = true
        focusAccentKey = "blue"
        focusBackgroundKey = "midnight"
        updatedAt = .now
    }

    var defaultTimelineMode: TimelineMode {
        get { TimelineMode(rawValue: defaultTimelineModeRaw) ?? .threeDay }
        set { defaultTimelineModeRaw = newValue.rawValue }
    }

    var assignmentLayout: EntryLayoutStyle {
        get { EntryLayoutStyle(rawValue: assignmentLayoutRaw) ?? .vertical }
        set { assignmentLayoutRaw = newValue.rawValue }
    }

    var examLayout: EntryLayoutStyle {
        get { EntryLayoutStyle(rawValue: examLayoutRaw) ?? .vertical }
        set { examLayoutRaw = newValue.rawValue }
    }

    /// Quiet hours may wrap midnight; the check handles both shapes.
    func isQuiet(at date: Date, calendar: Calendar = .current) -> Bool {
        guard quietHoursEnabled else { return false }
        let weekday = calendar.component(.weekday, from: date)
        if weekendQuiet && (weekday == 1 || weekday == 7) { return true }
        let minute = calendar.component(.hour, from: date) * 60 + calendar.component(.minute, from: date)
        if quietStartMinute == quietEndMinute { return false }
        if quietStartMinute < quietEndMinute {
            return minute >= quietStartMinute && minute < quietEndMinute
        }
        return minute >= quietStartMinute || minute < quietEndMinute
    }

    /// Reminders that land in a quiet window move to the first minute after it.
    func deferredNotificationDate(_ date: Date, calendar: Calendar = .current) -> Date {
        var cursor = date
        for _ in 0..<10 {
            guard isQuiet(at: cursor, calendar: calendar) else { return cursor }
            let weekday = calendar.component(.weekday, from: cursor)
            if weekendQuiet && (weekday == 1 || weekday == 7) {
                let daysToMonday = weekday == 7 ? 2 : 1
                cursor = calendar.date(
                    byAdding: .day,
                    value: daysToMonday,
                    to: calendar.startOfDay(for: cursor)
                ) ?? cursor
                continue
            }
            guard quietStartMinute != quietEndMinute else { return cursor }
            let minute = calendar.component(.hour, from: cursor) * 60 + calendar.component(.minute, from: cursor)
            var endDay = calendar.startOfDay(for: cursor)
            if quietStartMinute > quietEndMinute, minute >= quietStartMinute {
                endDay = calendar.date(byAdding: .day, value: 1, to: endDay) ?? endDay
            }
            let quietEnd = calendar.date(byAdding: .minute, value: quietEndMinute, to: endDay) ?? cursor
            cursor = quietEnd > cursor ? quietEnd : (calendar.date(byAdding: .day, value: 1, to: quietEnd) ?? quietEnd)
        }
        return cursor
    }

    func template(for kind: ReminderKind) -> [Int] {
        switch kind {
        case .assignment: return assignmentTemplateMinutes
        case .exam: return examTemplateMinutes
        case .schedule: return scheduleTemplateMinutes
        case .notice: return noticeTemplateMinutes
        }
    }
}

// MARK: - Reminder kinds

enum ReminderKind: String, CaseIterable, Identifiable, Sendable {
    case assignment
    case exam
    case schedule
    case notice

    var id: String { rawValue }

    var label: String {
        switch self {
        case .assignment: return "作业"
        case .exam: return "考试"
        case .schedule: return "日程"
        case .notice: return "通知"
        }
    }
}

// MARK: - GPA

@Model
final class GPARecord {
    @Attribute(.unique) var id: String
    var courseName: String
    var credits: Double
    var score: Double
    var gradePoint: Double
    var semester: String
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        courseName: String,
        credits: Double,
        score: Double,
        gradePoint: Double,
        semester: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.courseName = courseName
        self.credits = credits
        self.score = score
        self.gradePoint = gradePoint
        self.semester = semester
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - Ledger

@Model
final class LedgerEntry {
    @Attribute(.unique) var id: String
    var title: String
    var amount: Double
    var isIncome: Bool
    var category: String
    var note: String
    var date: Date
    var paymentMethod: String = "微信"
    var tags: String = ""
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        amount: Double,
        isIncome: Bool = false,
        category: String = "餐饮",
        note: String = "",
        date: Date = .now,
        paymentMethod: String = "微信",
        tags: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.amount = amount
        self.isIncome = isIncome
        self.category = category
        self.note = note
        self.date = date
        self.paymentMethod = paymentMethod
        self.tags = tags
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

@Model
final class LedgerBudget {
    @Attribute(.unique) var id: String
    var monthKey: String
    var amount: Double
    var updatedAt: Date

    init(id: String = UUID().uuidString, monthKey: String, amount: Double, updatedAt: Date = .now) {
        self.id = id
        self.monthKey = monthKey
        self.amount = amount
        self.updatedAt = updatedAt
    }
}

// MARK: - Focus

@Model
final class FocusSessionRecord {
    @Attribute(.unique) var id: String
    var title: String
    var linkedKind: String
    var linkedID: String
    var startedAt: Date
    var endedAt: Date
    var plannedSeconds: Int
    var focusedSeconds: Int
    var awaySeconds: Int
    var breaks: Int
    var reasons: String
    var completed: Bool
    var createdAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        linkedKind: String = "free",
        linkedID: String = "",
        startedAt: Date = .now,
        endedAt: Date = .now,
        plannedSeconds: Int = 0,
        focusedSeconds: Int = 0,
        awaySeconds: Int = 0,
        breaks: Int = 0,
        reasons: String = "",
        completed: Bool = false,
        createdAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.linkedKind = linkedKind
        self.linkedID = linkedID
        self.startedAt = startedAt
        self.endedAt = endedAt
        self.plannedSeconds = plannedSeconds
        self.focusedSeconds = focusedSeconds
        self.awaySeconds = awaySeconds
        self.breaks = breaks
        self.reasons = reasons
        self.completed = completed
        self.createdAt = createdAt
    }
}

// MARK: - Cinelife

@Model
final class CineEntry {
    @Attribute(.unique) var id: String
    var title: String
    var alias: String
    var year: Int
    var nation: String
    var mediaTypeRaw: String
    var directors: [String]
    var actors: [String]
    var tags: [String]
    var presetRating: Double?
    var watchDate: Date?
    var watchMethod: String
    var userRating: Double?
    var watchCount: Int
    var notes: String
    var posterFileName: String = ""
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        title: String,
        alias: String = "",
        year: Int = Calendar.current.component(.year, from: .now),
        nation: String = "",
        mediaType: String = "mov",
        directors: [String] = [],
        actors: [String] = [],
        tags: [String] = [],
        presetRating: Double? = nil,
        watchDate: Date? = nil,
        watchMethod: String = "",
        userRating: Double? = nil,
        watchCount: Int = 1,
        notes: String = "",
        posterFileName: String = "",
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.title = title
        self.alias = alias
        self.year = year
        self.nation = nation
        self.mediaTypeRaw = mediaType
        self.directors = directors
        self.actors = actors
        self.tags = tags
        self.presetRating = presetRating
        self.watchDate = watchDate
        self.watchMethod = watchMethod
        self.userRating = userRating
        self.watchCount = watchCount
        self.notes = notes
        self.posterFileName = posterFileName
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

// MARK: - MagicCards

struct MagicQuizQuestion: Codable, Identifiable, Hashable {
    var id: String = UUID().uuidString
    var kind: String = "boolean"     // boolean / fill / single / multiple
    var prompt: String
    var options: [String] = []
    var answer: String = ""
    var answers: [String] = []
    var explanation: String = ""
}

@Model
final class MagicCard {
    @Attribute(.unique) var id: String
    var title: String
    var summary: String
    var content: String
    var courseName: String
    var tags: [String]
    var icon: String
    var importance: Int
    var reviewIndex: Int = 5
    var mastery: Int
    var viewCount: Int
    var quizCount: Int
    var quizTargetCount: Int = 5
    var backgroundKind: String       // color / gradient / image / preset / svg
    var backgroundValue: String
    var backgroundImageName: String
    var backgroundSVG: String = ""
    var backgroundColor1: String = ""
    var backgroundColor2: String = ""
    var backgroundAngle: Int = 135
    var attachmentNames: [String]
    var questionsJSON: String
    var sourceTitle: String = ""
    var chapter: String = ""
    var page: String = ""
    var sourceURL: String = ""
    var reviewDate: Date?
    var isFavorite: Bool = false
    var isPinned: Bool = false
    var relatedCardIDs: [String] = []
    var secondaryTitle: String = ""
    var secondaryContent: String = ""
    var formulaMode: String = "text"
    var createdAt: Date
    var updatedAt: Date
    var lastReviewedAt: Date?

    init(
        id: String = UUID().uuidString,
        title: String,
        summary: String = "",
        content: String = "",
        courseName: String = "",
        tags: [String] = [],
        icon: String = "sparkles",
        importance: Int = 5,
        reviewIndex: Int = 5,
        mastery: Int = 0,
        viewCount: Int = 0,
        quizCount: Int = 0,
        quizTargetCount: Int = 5,
        backgroundKind: String = "gradient",
        backgroundValue: String = "blue",
        backgroundImageName: String = "",
        backgroundSVG: String = "",
        backgroundColor1: String = "",
        backgroundColor2: String = "",
        backgroundAngle: Int = 135,
        attachmentNames: [String] = [],
        questionsJSON: String = "",
        sourceTitle: String = "",
        chapter: String = "",
        page: String = "",
        sourceURL: String = "",
        reviewDate: Date? = nil,
        isFavorite: Bool = false,
        isPinned: Bool = false,
        relatedCardIDs: [String] = [],
        secondaryTitle: String = "",
        secondaryContent: String = "",
        formulaMode: String = "text",
        createdAt: Date = .now,
        updatedAt: Date = .now,
        lastReviewedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.summary = summary
        self.content = content
        self.courseName = courseName
        self.tags = tags
        self.icon = icon
        self.importance = min(max(importance, 1), 10)
        self.reviewIndex = min(max(reviewIndex, 1), 20)
        self.quizTargetCount = max(quizTargetCount, 1)
        self.mastery = min(max(mastery, 0), max(quizTargetCount, 1))
        self.viewCount = max(viewCount, 0)
        self.quizCount = max(quizCount, 0)
        self.backgroundKind = backgroundKind
        self.backgroundValue = backgroundValue
        self.backgroundImageName = backgroundImageName
        self.backgroundSVG = backgroundSVG
        self.backgroundColor1 = backgroundColor1
        self.backgroundColor2 = backgroundColor2
        self.backgroundAngle = backgroundAngle
        self.attachmentNames = attachmentNames
        self.questionsJSON = questionsJSON
        self.sourceTitle = sourceTitle
        self.chapter = chapter
        self.page = page
        self.sourceURL = sourceURL
        self.reviewDate = reviewDate
        self.isFavorite = isFavorite
        self.isPinned = isPinned
        self.relatedCardIDs = relatedCardIDs
        self.secondaryTitle = secondaryTitle
        self.secondaryContent = secondaryContent
        self.formulaMode = formulaMode
        self.createdAt = createdAt
        self.updatedAt = updatedAt
        self.lastReviewedAt = lastReviewedAt
    }

    var questions: [MagicQuizQuestion] {
        get {
            guard let data = questionsJSON.data(using: .utf8),
                  let decoded = try? JSONDecoder().decode([MagicQuizQuestion].self, from: data) else { return [] }
            return decoded
        }
        set {
            if let data = try? JSONEncoder().encode(newValue), let text = String(data: data, encoding: .utf8) {
                questionsJSON = text
            }
        }
    }
}

// MARK: - Gradebook

@Model
final class GradeRecord {
    var id: String = UUID().uuidString
    var examID: String?
    var title: String
    var courseName: String
    var semesterID: String?
    var score: Double
    var maxScore: Double
    var createdAt: Date
    var updatedAt: Date

    init(
        id: String = UUID().uuidString,
        examID: String? = nil,
        title: String,
        courseName: String = "",
        semesterID: String? = nil,
        score: Double,
        maxScore: Double = 100,
        createdAt: Date = .now,
        updatedAt: Date = .now
    ) {
        self.id = id
        self.examID = examID
        self.title = title
        self.courseName = courseName
        self.semesterID = semesterID
        self.score = score
        self.maxScore = maxScore
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    var percentage: Double {
        maxScore > 0 ? score / maxScore * 100 : 0
    }
}
