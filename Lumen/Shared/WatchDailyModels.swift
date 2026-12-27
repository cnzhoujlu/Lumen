import Foundation

// Shared daily-module payload for the iPhone app and the Watch companion.
// SwiftData stays on the phone; this snapshot is what the Watch displays.

enum WatchSyncKeys {
    static let snapshot = "snapshot"
    static let mutation = "mutation"
    static let request = "request"
    static let requestSnapshot = "snapshot"
}

struct WatchDailySnapshot: Codable, Equatable {
    var generatedAt: Date
    var clock24h: Bool
    var languageCode: String
    var weekLabel: String
    var semesterName: String
    var semesterStart: Date?
    var semesterWeeks: Int
    var periods: [WatchPeriod]
    var courses: [WatchCourse]
    var schedules: [WatchSchedule]
    var assignments: [WatchAssignment]
    var exams: [WatchExam]
    /// Optional so snapshots cached before notices were synced still decode.
    var notices: [WatchNotice]?

    static let empty = WatchDailySnapshot(
        generatedAt: .distantPast,
        clock24h: true,
        languageCode: "zh-Hans",
        weekLabel: "学期未设置",
        semesterName: "",
        semesterStart: nil,
        semesterWeeks: 18,
        periods: [],
        courses: [],
        schedules: [],
        assignments: [],
        exams: [],
        notices: []
    )

    var pendingAssignments: [WatchAssignment] {
        assignments.filter { !$0.done }.sorted { $0.dueDateTime < $1.dueDateTime }
    }

    var pendingExams: [WatchExam] {
        exams.filter { !$0.done }.sorted { $0.startDateTime < $1.startDateTime }
    }
}

struct WatchPeriod: Codable, Equatable, Identifiable {
    var index: Int
    var startMinute: Int
    var endMinute: Int
    var id: Int { index }
}

struct WatchCourse: Codable, Equatable, Identifiable {
    var id: String
    var name: String
    var teacher: String
    var colorKey: String
    var slots: [WatchCourseSlot]
}

struct WatchCourseSlot: Codable, Equatable, Identifiable {
    var id: String
    var weekdays: [Int]
    var startPeriod: Int
    var endPeriod: Int
    var startWeek: Int
    var endWeek: Int
    var parity: String
    var room: String
    var teacher: String
}

struct WatchSchedule: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var date: Date
    var startMinute: Int
    var endMinute: Int
    var location: String
    var notes: String
    var category: String
    var accentKey: String
}

struct WatchAssignment: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var courseName: String
    var dueDate: Date
    var dueMinute: Int
    var dueSecond: Int
    var notes: String
    var done: Bool
    var updatedAt: Date
    var showOnHome: Bool

    init(
        id: String,
        title: String,
        courseName: String,
        dueDate: Date,
        dueMinute: Int,
        dueSecond: Int,
        notes: String,
        done: Bool,
        updatedAt: Date,
        showOnHome: Bool = true
    ) {
        self.id = id
        self.title = title
        self.courseName = courseName
        self.dueDate = dueDate
        self.dueMinute = dueMinute
        self.dueSecond = dueSecond
        self.notes = notes
        self.done = done
        self.updatedAt = updatedAt
        self.showOnHome = showOnHome
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        courseName = try container.decode(String.self, forKey: .courseName)
        dueDate = try container.decode(Date.self, forKey: .dueDate)
        dueMinute = try container.decode(Int.self, forKey: .dueMinute)
        dueSecond = try container.decode(Int.self, forKey: .dueSecond)
        notes = try container.decode(String.self, forKey: .notes)
        done = try container.decode(Bool.self, forKey: .done)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        showOnHome = try container.decodeIfPresent(Bool.self, forKey: .showOnHome) ?? true
    }

    var dueDateTime: Date {
        Calendar.current.date(
            bySettingHour: dueMinute / 60,
            minute: dueMinute % 60,
            second: dueSecond,
            of: dueDate
        ) ?? dueDate
    }
}

struct WatchExam: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var courseName: String
    var date: Date
    var startMinute: Int
    var endMinute: Int
    var location: String
    var notes: String
    var done: Bool
    var updatedAt: Date
    var showOnHome: Bool

    init(
        id: String,
        title: String,
        courseName: String,
        date: Date,
        startMinute: Int,
        endMinute: Int,
        location: String,
        notes: String,
        done: Bool,
        updatedAt: Date,
        showOnHome: Bool = true
    ) {
        self.id = id
        self.title = title
        self.courseName = courseName
        self.date = date
        self.startMinute = startMinute
        self.endMinute = endMinute
        self.location = location
        self.notes = notes
        self.done = done
        self.updatedAt = updatedAt
        self.showOnHome = showOnHome
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decode(String.self, forKey: .id)
        title = try container.decode(String.self, forKey: .title)
        courseName = try container.decode(String.self, forKey: .courseName)
        date = try container.decode(Date.self, forKey: .date)
        startMinute = try container.decode(Int.self, forKey: .startMinute)
        endMinute = try container.decode(Int.self, forKey: .endMinute)
        location = try container.decode(String.self, forKey: .location)
        notes = try container.decode(String.self, forKey: .notes)
        done = try container.decode(Bool.self, forKey: .done)
        updatedAt = try container.decode(Date.self, forKey: .updatedAt)
        showOnHome = try container.decodeIfPresent(Bool.self, forKey: .showOnHome) ?? true
    }

    var startDateTime: Date {
        Calendar.current.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: date) ?? date
    }

    var endDateTime: Date {
        Calendar.current.date(bySettingHour: endMinute / 60, minute: endMinute % 60, second: 0, of: date) ?? startDateTime
    }
}

enum WatchUrgentKind: String, Equatable {
    case assignment
    case exam
}

struct WatchUrgentItem: Equatable {
    var kind: WatchUrgentKind
    var title: String
    var detail: String
    var target: Date
    var accentKey: String
}

enum WatchMutation: Codable, Equatable {
    case setAssignmentDone(id: String, done: Bool, updatedAt: Date)
    case setExamDone(id: String, done: Bool, updatedAt: Date)
}

struct WatchNotice: Codable, Equatable, Identifiable {
    var id: String
    var title: String
    var deadlineDate: Date?
    var deadlineMinute: Int?
    var urgencyLevel: Int
    var showOnHome: Bool

    var deadlineDateTime: Date? {
        guard let deadlineDate, let deadlineMinute else { return nil }
        return Calendar.current.date(
            bySettingHour: deadlineMinute / 60,
            minute: deadlineMinute % 60,
            second: 0,
            of: deadlineDate
        )
    }
}

struct WatchAgendaItem: Identifiable, Equatable {
    var id: String
    var title: String
    var detail: String
    var startMinute: Int
    var endMinute: Int
    var kind: String
    var accentKey: String
    var location: String
}

enum WatchDailyEngine {
    static func weekdayMondayBased(_ date: Date) -> Int {
        ((Calendar.current.component(.weekday, from: date) + 5) % 7) + 1
    }

    static func firstMonday(of startDate: Date) -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: startDate)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysFromMonday, to: startDate) ?? startDate)
    }

    static func monday(containing date: Date) -> Date {
        let calendar = Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        let daysFromMonday = (weekday + 5) % 7
        return calendar.startOfDay(for: calendar.date(byAdding: .day, value: -daysFromMonday, to: date) ?? date)
    }

    static func weekNumber(snapshot: WatchDailySnapshot, date: Date) -> Int? {
        guard let start = snapshot.semesterStart else { return nil }
        let target = monday(containing: date)
        guard let days = Calendar.current.dateComponents([.day], from: firstMonday(of: start), to: target).day else {
            return nil
        }
        let value = days / 7 + 1
        return (1...max(snapshot.semesterWeeks, 1)).contains(value) ? value : nil
    }

    static func parityMatches(_ parity: String, week: Int) -> Bool {
        switch parity {
        case "ODD": return week % 2 == 1
        case "EVEN": return week % 2 == 0
        default: return true
        }
    }

    static func agenda(snapshot: WatchDailySnapshot, on date: Date) -> [WatchAgendaItem] {
        var items: [WatchAgendaItem] = []
        let day = Calendar.current.startOfDay(for: date)
        let weekday = weekdayMondayBased(day)
        let week = weekNumber(snapshot: snapshot, date: day)

        if let week {
            for course in snapshot.courses {
                for slot in course.slots {
                    guard slot.weekdays.contains(weekday) else { continue }
                    guard (slot.startWeek...slot.endWeek).contains(week) else { continue }
                    guard parityMatches(slot.parity, week: week) else { continue }
                    guard let start = snapshot.periods.first(where: { $0.index == slot.startPeriod })?.startMinute,
                          let end = snapshot.periods.first(where: { $0.index == slot.endPeriod })?.endMinute else { continue }
                    let teacher = slot.teacher.isEmpty ? course.teacher : slot.teacher
                    let detail = [slot.room, teacher].filter { !$0.isEmpty }.joined(separator: " · ")
                    items.append(
                        WatchAgendaItem(
                            id: "course-\(course.id)-\(slot.id)",
                            title: course.name,
                            detail: detail.isEmpty ? "课程" : detail,
                            startMinute: start,
                            endMinute: end,
                            kind: "课程",
                            accentKey: course.colorKey,
                            location: slot.room
                        )
                    )
                }
            }
        }

        for item in snapshot.schedules where Calendar.current.isDate(item.date, inSameDayAs: day) {
            let detail = [item.category, item.location, item.notes].filter { !$0.isEmpty }.joined(separator: " · ")
            items.append(
                WatchAgendaItem(
                    id: "schedule-\(item.id)",
                    title: item.title,
                    detail: detail.isEmpty ? "日程" : detail,
                    startMinute: item.startMinute,
                    endMinute: item.endMinute,
                    kind: "日程",
                    accentKey: item.accentKey,
                    location: item.location
                )
            )
        }

        for exam in snapshot.exams where !exam.done && Calendar.current.isDate(exam.date, inSameDayAs: day) {
            let detail = [exam.location, exam.courseName].filter { !$0.isEmpty }.joined(separator: " · ")
            items.append(
                WatchAgendaItem(
                    id: "exam-\(exam.id)",
                    title: exam.title,
                    detail: detail.isEmpty ? "考试" : detail,
                    startMinute: exam.startMinute,
                    endMinute: exam.endMinute,
                    kind: "考试",
                    accentKey: "violet",
                    location: exam.location
                )
            )
        }

        return items.sorted {
            $0.startMinute == $1.startMinute ? $0.endMinute < $1.endMinute : $0.startMinute < $1.startMinute
        }
    }

    static func currentAndNext(snapshot: WatchDailySnapshot, now: Date) -> (current: WatchAgendaItem?, next: WatchAgendaItem?) {
        let today = agenda(snapshot: snapshot, on: now)
        let minute = Calendar.current.component(.hour, from: now) * 60 + Calendar.current.component(.minute, from: now)
        let current = today.first { minute >= $0.startMinute && minute < $0.endMinute }
        let next = today.first { $0.startMinute > minute }
        return (current, next)
    }

    /// Same show/hide and assignment-versus-exam choice as `HomeScreen.urgent`.
    /// Phone home compares each agenda item's `date` (start of that day) with
    /// now, so a later class or schedule today hides the card, and a next item
    /// on a future day hides it only when that day's midnight is within 120
    /// minutes. Notices stay off the Watch UI: if a notice wins on the phone,
    /// the Watch card stays hidden instead of promoting a different item.
    static func mostUrgent(snapshot: WatchDailySnapshot, now: Date) -> WatchUrgentItem? {
        guard shouldPromoteDeadline(snapshot: snapshot, now: now) else { return nil }
        switch phoneWinningModule(snapshot: snapshot, now: now) {
        case .assignment:
            guard let assignment = homeAssignments(snapshot: snapshot, now: now).first else { return nil }
            return assignmentItem(assignment)
        case .exam:
            guard let exam = homeExams(snapshot: snapshot, now: now).first else { return nil }
            return examItem(exam)
        case .notice, .none:
            return nil
        }
    }

    static func shouldPromoteDeadline(snapshot: WatchDailySnapshot, now: Date) -> Bool {
        let agenda = homeAgenda(snapshot: snapshot, now: now)
        if agenda.contains(where: \.isCurrent) { return false }
        let soonest = agenda.map { $0.date.timeIntervalSince(now) }.min() ?? 1_000_000
        return soonest > 120 * 60
    }

    static func homeAssignments(snapshot: WatchDailySnapshot, now: Date) -> [WatchAssignment] {
        let open = snapshot.assignments.filter { !$0.done && $0.showOnHome }
        let upcoming = open.filter { $0.dueDateTime >= now }.sorted { $0.dueDateTime < $1.dueDateTime }
        let overdue = open.filter { $0.dueDateTime < now }.sorted { $0.dueDateTime > $1.dueDateTime }
        return upcoming + overdue
    }

    static func homeExams(snapshot: WatchDailySnapshot, now: Date) -> [WatchExam] {
        snapshot.exams
            .filter { !$0.done && $0.showOnHome && $0.startDateTime >= now }
            .sorted { $0.startDateTime < $1.startDateTime }
    }

    static func remainingLabel(to target: Date, now: Date) -> String {
        let total = max(Int(target.timeIntervalSince(now)), 0)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        if days > 0 { return "\(days)天\(hours)小时" }
        if hours > 0 { return "\(hours)小时\(minutes)分" }
        return "\(minutes)分钟"
    }

    static func deadlineLabel(_ target: Date, clock24h: Bool) -> String {
        let calendar = Calendar.current
        let day: String
        if calendar.isDateInToday(target) { day = "今天" }
        else if calendar.isDateInTomorrow(target) { day = "明天" }
        else { day = shortDate(target) }
        let minute = calendar.component(.hour, from: target) * 60 + calendar.component(.minute, from: target)
        return "\(day) \(timeLabel(minute, clock24h: clock24h))"
    }

    private static func assignmentItem(_ assignment: WatchAssignment) -> WatchUrgentItem {
        WatchUrgentItem(
            kind: .assignment,
            title: assignment.title,
            detail: assignment.courseName.isEmpty ? "未分类" : assignment.courseName,
            target: assignment.dueDateTime,
            accentKey: "blue"
        )
    }

    private static func examItem(_ exam: WatchExam) -> WatchUrgentItem {
        WatchUrgentItem(
            kind: .exam,
            title: exam.title,
            detail: [exam.courseName, exam.location].filter { !$0.isEmpty }.joined(separator: " · "),
            target: exam.startDateTime,
            accentKey: "violet"
        )
    }

    private enum PhoneUrgentModule {
        case assignment
        case exam
        case notice
    }

    /// Mirrors `ScheduleEngine.mostUrgent`: unfiltered pending lists, time first,
    /// then rank on an exact tie (assignment 2, exam 4, notice 1/3/5).
    private static func phoneWinningModule(snapshot: WatchDailySnapshot, now: Date) -> PhoneUrgentModule? {
        var candidates: [(module: PhoneUrgentModule, target: Date, rank: Int)] = []
        if let assignment = pendingAssignmentsForUrgency(snapshot: snapshot, now: now).first {
            candidates.append((.assignment, assignment.dueDateTime, 2))
        }
        if let exam = pendingExamsForUrgency(snapshot: snapshot, now: now).first {
            candidates.append((.exam, exam.startDateTime, 4))
        }
        if let notice = upcomingNotices(snapshot: snapshot, now: now).first,
           let target = notice.deadlineDateTime {
            candidates.append((.notice, target, noticeUrgencyRank(notice.urgencyLevel)))
        }
        return candidates.min { lhs, rhs in
            if lhs.target == rhs.target { return lhs.rank > rhs.rank }
            return lhs.target < rhs.target
        }?.module
    }

    private static func pendingAssignmentsForUrgency(snapshot: WatchDailySnapshot, now: Date) -> [WatchAssignment] {
        let open = snapshot.assignments.filter { !$0.done }
        let upcoming = open.filter { $0.dueDateTime >= now }.sorted { $0.dueDateTime < $1.dueDateTime }
        let overdue = open.filter { $0.dueDateTime < now }.sorted { $0.dueDateTime > $1.dueDateTime }
        return upcoming + overdue
    }

    private static func pendingExamsForUrgency(snapshot: WatchDailySnapshot, now: Date) -> [WatchExam] {
        snapshot.exams
            .filter { !$0.done && $0.startDateTime >= now }
            .sorted { $0.startDateTime < $1.startDateTime }
    }

    private static func upcomingNotices(snapshot: WatchDailySnapshot, now: Date) -> [WatchNotice] {
        (snapshot.notices ?? [])
            .compactMap { notice in notice.deadlineDateTime.map { (notice, $0) } }
            .filter { $0.1 >= now }
            .sorted { lhs, rhs in
                if lhs.1 == rhs.1 {
                    return noticeUrgencyRank(lhs.0.urgencyLevel) > noticeUrgencyRank(rhs.0.urgencyLevel)
                }
                return lhs.1 < rhs.1
            }
            .map(\.0)
    }

    private static func noticeUrgencyRank(_ level: Int) -> Int {
        switch min(max(level, 1), 3) {
        case 1: return 1
        case 2: return 3
        default: return 5
        }
    }

    private struct HomeAgendaEntry {
        var date: Date
        var startMinute: Int
        var endMinute: Int
        var isCurrent: Bool
    }

    /// Same current/next window as `ScheduleEngine.homeAgenda`: courses and
    /// schedules only, exams excluded, and `date` is the start of that day.
    private static func homeAgenda(snapshot: WatchDailySnapshot, now: Date) -> [HomeAgendaEntry] {
        if snapshot.semesterStart == nil && snapshot.schedules.isEmpty { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var candidates: [HomeAgendaEntry] = []

        for offset in 0..<14 {
            guard let day = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            for item in agenda(snapshot: snapshot, on: day) where item.kind != "考试" {
                candidates.append(
                    HomeAgendaEntry(
                        date: day,
                        startMinute: item.startMinute,
                        endMinute: item.endMinute,
                        isCurrent: false
                    )
                )
            }
        }

        let nowMinute = Double(calendar.component(.hour, from: now)) * 60
            + Double(calendar.component(.minute, from: now))
            + Double(calendar.component(.second, from: now)) / 60

        let current = candidates
            .filter { calendar.isDate($0.date, inSameDayAs: today) }
            .filter { nowMinute >= Double($0.startMinute) && nowMinute < Double($0.endMinute) }
            .min { $0.startMinute < $1.startMinute }

        let next = candidates
            .filter { item in
                let laterToday = calendar.isDate(item.date, inSameDayAs: today)
                    && Double(item.startMinute) > nowMinute
                return item.date > today || laterToday
            }
            .min { lhs, rhs in
                if lhs.date == rhs.date { return lhs.startMinute < rhs.startMinute }
                return lhs.date < rhs.date
            }

        var result: [HomeAgendaEntry] = []
        if var current {
            current.isCurrent = true
            result.append(current)
        }
        if let next { result.append(next) }
        return result
    }

    static func timeLabel(_ minute: Int, clock24h: Bool) -> String {
        let h = min(max(minute / 60, 0), 23)
        let m = min(max(minute % 60, 0), 59)
        let mm = m < 10 ? "0\(m)" : "\(m)"
        if clock24h {
            let hh = h < 10 ? "0\(h)" : "\(h)"
            return "\(hh):\(mm)"
        }
        let suffix = h < 12 ? "AM" : "PM"
        let display: Int
        switch h {
        case 0: display = 12
        case 13...: display = h - 12
        default: display = h
        }
        return "\(display):\(mm) \(suffix)"
    }

    static func timeRange(_ start: Int, _ end: Int, clock24h: Bool) -> String {
        "\(timeLabel(start, clock24h: clock24h)) – \(timeLabel(end, clock24h: clock24h))"
    }

    static func shortDate(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 1)/\(c.day ?? 1)"
    }

    static func weekdayLabel(_ date: Date) -> String {
        let names = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return names[weekdayMondayBased(date) - 1]
    }
}

enum WatchPreviewSeed {
    static func snapshot(now: Date = .now) -> WatchDailySnapshot {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        let start = calendar.date(byAdding: .day, value: -14, to: today) ?? today
        return WatchDailySnapshot(
            generatedAt: now,
            clock24h: true,
            languageCode: "zh-Hans",
            weekLabel: "第 3 周",
            semesterName: "示例学期",
            semesterStart: start,
            semesterWeeks: 18,
            periods: [
                WatchPeriod(index: 1, startMinute: 8 * 60, endMinute: 8 * 60 + 45),
                WatchPeriod(index: 2, startMinute: 8 * 60 + 55, endMinute: 9 * 60 + 40),
                WatchPeriod(index: 3, startMinute: 10 * 60, endMinute: 10 * 60 + 45),
                WatchPeriod(index: 4, startMinute: 10 * 60 + 55, endMinute: 11 * 60 + 40),
                WatchPeriod(index: 5, startMinute: 14 * 60, endMinute: 14 * 60 + 45),
                WatchPeriod(index: 6, startMinute: 14 * 60 + 55, endMinute: 15 * 60 + 40)
            ],
            courses: [
                WatchCourse(
                    id: "c1",
                    name: "高等数学",
                    teacher: "王老师",
                    colorKey: "blue",
                    slots: [
                        WatchCourseSlot(id: "s1", weekdays: [1, 2, 3, 4, 5, 6, 7], startPeriod: 1, endPeriod: 2, startWeek: 1, endWeek: 18, parity: "ALL", room: "A101", teacher: "")
                    ]
                ),
                WatchCourse(
                    id: "c2",
                    name: "大学英语",
                    teacher: "李老师",
                    colorKey: "mint",
                    slots: [
                        WatchCourseSlot(id: "s2", weekdays: [1, 2, 3, 4, 5, 6, 7], startPeriod: 5, endPeriod: 6, startWeek: 1, endWeek: 18, parity: "ALL", room: "B203", teacher: "")
                    ]
                )
            ],
            schedules: [
                WatchSchedule(id: "sch1", title: "小组讨论", date: today, startMinute: 16 * 60, endMinute: 17 * 60, location: "图书馆", notes: "", category: "学习", accentKey: "blue")
            ],
            assignments: [
                WatchAssignment(id: "a1", title: "高数习题三", courseName: "高等数学", dueDate: today, dueMinute: 23 * 60, dueSecond: 0, notes: "", done: false, updatedAt: now),
                WatchAssignment(id: "a2", title: "英语作文", courseName: "大学英语", dueDate: calendar.date(byAdding: .day, value: 1, to: today) ?? today, dueMinute: 22 * 60, dueSecond: 0, notes: "", done: false, updatedAt: now)
            ],
            exams: [
                WatchExam(id: "e1", title: "高数期中", courseName: "高等数学", date: calendar.date(byAdding: .day, value: 3, to: today) ?? today, startMinute: 9 * 60, endMinute: 11 * 60, location: "教三 201", notes: "", done: false, updatedAt: now)
            ],
            notices: []
        )
    }
}
