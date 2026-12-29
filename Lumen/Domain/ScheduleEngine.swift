import Foundation

// MARK: - Formatting helpers
//
// One place for every Chinese label and every date shape, so the screens never
// invent their own copy.

enum LumenText {
    static let weekdays: [String] = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]

    static func weekdaySymbol(_ index: Int) -> String {
        let clamped = min(max(index, 1), 7)
        return weekdays[clamped - 1]
    }

    static func weekdaySymbol(for date: Date) -> String {
        let weekday = Calendar.current.component(.weekday, from: date) // 1 = Sunday
        let mondayBased = ((weekday + 5) % 7) + 1
        return weekdaySymbol(mondayBased)
    }

    /// "3 月 14 日 · 周五"
    static func dateLabel(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 1) 月 \(c.day ?? 1) 日 · \(weekdaySymbol(for: date))"
    }

    /// "3/14"
    static func shortDate(_ date: Date) -> String {
        let c = Calendar.current.dateComponents([.month, .day], from: date)
        return "\(c.month ?? 1)/\(c.day ?? 1)"
    }

    static func timeLabel(_ minute: Int, clock24h: Bool = true) -> String {
        if minute >= 24 * 60 {
            return clock24h ? "24:00" : "12:00 AM"
        }
        let h = min(max(minute / 60, 0), 23)
        let m = min(max(minute % 60, 0), 59)
        if clock24h {
            return "\(two(h)):\(two(m))"
        }
        let suffix = h < 12 ? "AM" : "PM"
        let display: Int
        switch h {
        case 0: display = 12
        case 13...: display = h - 12
        default: display = h
        }
        return "\(display):\(two(m)) \(suffix)"
    }

    /// Zero-padded two digit number without `String(format:)`, whose `%d`
    /// argument handling is fragile for Swift `Int` on 64-bit platforms.
    static func two(_ value: Int) -> String {
        value < 10 ? "0\(value)" : "\(value)"
    }

    static func timeRange(_ start: Int, _ end: Int, clock24h: Bool = true) -> String {
        "\(timeLabel(start, clock24h: clock24h)) – \(timeLabel(end, clock24h: clock24h))"
    }

    static func relativeTime(since timestamp: Date, now: Date = .now) -> String {
        let minutes = max(Int(now.timeIntervalSince(timestamp) / 60), 0)
        if minutes < 1 { return "刚刚" }
        if minutes < 60 { return "\(minutes) 分钟前" }
        if minutes < 24 * 60 { return "\(minutes / 60) 小时前" }
        return "\(minutes / (24 * 60)) 天前"
    }

    static func greeting(now: Date = .now) -> String {
        let hour = Calendar.current.component(.hour, from: now)
        switch hour {
        case 5..<11: return "早上好"
        case 11..<13: return "中午好"
        case 13..<18: return "下午好"
        case 18..<23: return "晚上好"
        default: return "夜深了"
        }
    }
}

// MARK: - Snapshot

/// A value-type view of everything a screen needs to reason about. Views build
/// it from `@Query` results; the engine stays pure and easy to reason about.
struct LumenSnapshot {
    var semester: Semester?
    var periods: [PeriodSlot] = []
    var courses: [Course] = []
    var schedules: [ScheduleItem] = []
    var assignments: [Assignment] = []
    var exams: [Exam] = []
    var notices: [Notice] = []
    var tripEvents: [TripEvent] = []
    var preferences: AppPreferences?

    var sortedPeriods: [PeriodSlot] { periods.sorted { $0.index < $1.index } }

    func period(_ index: Int) -> PeriodSlot? { periods.first { $0.index == index } }

    func courseName(for assignment: Assignment) -> String {
        assignment.course?.name ?? assignment.courseName
    }
}

// MARK: - Agenda value types

struct TimelineBlock: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let startMinute: Int
    let endMinute: Int
    let kind: EntryKind
    let accentKey: String
    let sourceLabel: String
    var colorHex: String = ""
    var typeLabel: String = ""
    var location: String = ""
    var detail: String = ""
}

struct TimelineDeadline: Identifiable, Hashable {
    let id: String
    let title: String
    let minute: Int
    let kind: String
    let sourceLabel: String
}

struct DayAgenda {
    let date: Date
    var blocks: [TimelineBlock] = []
    var deadlines: [TimelineDeadline] = []

    var isEmpty: Bool { blocks.isEmpty && deadlines.isEmpty }
}

struct HomeAgendaItem: Identifiable, Hashable {
    let id: String
    let title: String
    let detail: String
    let timeLabel: String
    let startMinute: Int
    let endMinute: Int
    let date: Date
    let isCurrent: Bool
    let kind: EntryKind
}

enum UrgentModule: Hashable {
    case assignment
    case exam
    case notice
    case tripEvent
}

struct UrgentItem {
    let module: UrgentModule
    let target: Date
    let rank: Int
    let noticeLevel: Int
}

struct CountdownValue {
    let value: String
    let unitLabel: String
}

// MARK: - Engine

enum ScheduleEngine {

    // MARK: Formatting
    //
    // `LumenText` owns every label shape. The engine re-exports the zero-padded
    // number helper because the timeline grid formats hour ticks in engine
    // terms, and `countdown` below uses the same helper for its 天/时/分 output.

    static func two(_ value: Int) -> String {
        LumenText.two(value)
    }

    /// Monday-based weekday label: 1 = 周一, 7 = 周日.
    static func weekdaySymbol(_ index: Int) -> String {
        LumenText.weekdaySymbol(index)
    }

    // MARK: Week maths

    static func weekNumber(_ snapshot: LumenSnapshot, date: Date) -> Int? {
        snapshot.semester?.week(of: date)
    }

    static func weekLabel(_ snapshot: LumenSnapshot, date: Date) -> String {
        if let week = weekNumber(snapshot, date: date) { return "第 \(week) 周" }
        return "学期未设置"
    }

    static func weekRangeLabel(_ snapshot: LumenSnapshot, dates: [Date]) -> String {
        let weeks = Set(dates.compactMap { weekNumber(snapshot, date: $0) }).sorted()
        guard let first = weeks.first, let last = weeks.last else { return "学期未设置" }
        return first == last ? "第 \(first) 周" : "第 \(first)–\(last) 周"
    }

    // MARK: Occurs on

    static func slotOccurs(_ slot: CourseSlot, on date: Date, semester: Semester) -> Bool {
        guard let week = semester.week(of: date) else { return false }
        guard (slot.startWeek...slot.endWeek).contains(week) else { return false }
        let weekday = ((Calendar.current.component(.weekday, from: date) + 5) % 7) + 1
        guard slot.weekdays.contains(weekday) else { return false }
        return slot.parity.matches(week: week)
    }

    // MARK: Agenda

    static func agenda(_ snapshot: LumenSnapshot, on date: Date) -> DayAgenda {
        var blocks: [TimelineBlock] = []
        let day = Calendar.current.startOfDay(for: date)

        if let semester = snapshot.semester {
            for course in snapshot.courses {
                for slot in course.orderedSlots where slotOccurs(slot, on: day, semester: semester) {
                    guard let start = snapshot.period(slot.startPeriod)?.startMinute,
                          let end = snapshot.period(slot.endPeriod)?.endMinute else { continue }
                    let detail = [slot.room, slot.teacher.isEmpty ? course.teacher : slot.teacher]
                        .filter { !$0.isEmpty }
                        .joined(separator: " · ")
                    blocks.append(
                        TimelineBlock(
                            id: "course-\(course.id)-\(slot.id)-\(day.timeIntervalSince1970)",
                            title: course.name,
                            subtitle: detail.isEmpty ? "课程" : detail,
                            startMinute: start,
                            endMinute: end,
                            kind: .course,
                            accentKey: course.colorKey,
                            sourceLabel: course.source.label,
                            colorHex: course.colorHex,
                            typeLabel: "课程",
                            location: slot.room,
                            detail: slot.teacher.isEmpty ? course.teacher : slot.teacher
                        )
                    )
                }
            }
        }

        for item in snapshot.schedules where Calendar.current.isDate(item.date, inSameDayAs: day) {
            let detail = [item.category.label, item.location, item.notes]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            blocks.append(
                TimelineBlock(
                    id: "schedule-\(item.id)",
                    title: item.title,
                    subtitle: detail.isEmpty ? "日程" : detail,
                    startMinute: item.startMinute,
                    endMinute: item.endMinute,
                    kind: .schedule,
                    accentKey: item.category.accentKey,
                    sourceLabel: item.source.label,
                    colorHex: item.colorHex,
                    typeLabel: item.category.label,
                    location: item.location,
                    detail: item.notes
                )
            )
        }

        for event in snapshot.tripEvents {
            guard let segment = event.segment(on: day) else { continue }
            let place = event.place
            let detailParts = [
                event.kindInfo.category.title,
                place.name,
                event.notes
            ]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            let subtitleParts = [
                event.kindInfo.title,
                place.name,
                event.isList ? event.listStatusTitle : ""
            ]
            .filter { !$0.isEmpty }
            .joined(separator: " · ")
            blocks.append(
                TimelineBlock(
                    id: "trip-\(event.id)-\(day.timeIntervalSince1970)",
                    title: event.title.isEmpty ? event.kindInfo.title : event.title,
                    subtitle: subtitleParts.isEmpty ? "旅程日程" : subtitleParts,
                    startMinute: segment.start,
                    endMinute: segment.end,
                    kind: .trip,
                    accentKey: event.kindInfo.accentKey,
                    sourceLabel: "旅程",
                    colorHex: "",
                    typeLabel: "旅程 · \(event.kindInfo.title)",
                    location: place.name,
                    detail: detailParts
                )
            )
        }

        for exam in snapshot.exams where !exam.done && Calendar.current.isDate(exam.date, inSameDayAs: day) {
            let detail = [exam.location, exam.courseName, examFormatLabel(exam)]
                .filter { !$0.isEmpty }
                .joined(separator: " · ")
            blocks.append(
                TimelineBlock(
                    id: "exam-\(exam.id)",
                    title: exam.title,
                    subtitle: detail.isEmpty ? "考试" : detail,
                    startMinute: exam.startMinute,
                    endMinute: exam.endMinute,
                    kind: .exam,
                    accentKey: "coral",
                    sourceLabel: exam.source.label,
                    colorHex: exam.colorHex,
                    typeLabel: "考试",
                    location: exam.location,
                    detail: [exam.courseName, examFormatLabel(exam)].filter { !$0.isEmpty }.joined(separator: " · ")
                )
            )
        }

        var deadlines: [TimelineDeadline] = []
        for assignment in snapshot.assignments
        where !assignment.done && Calendar.current.isDate(assignment.dueDate, inSameDayAs: day) {
            deadlines.append(
                TimelineDeadline(
                    id: "assignment-\(assignment.id)",
                    title: assignment.title,
                    minute: assignment.dueMinute,
                    kind: "作业截止",
                    sourceLabel: assignment.source.label
                )
            )
        }
        for notice in snapshot.notices
        where notice.deadlineDate.map({ Calendar.current.isDate($0, inSameDayAs: day) }) == true {
            deadlines.append(
                TimelineDeadline(
                    id: "notice-\(notice.id)",
                    title: notice.title,
                    minute: notice.deadlineMinute ?? (23 * 60 + 59),
                    kind: "通知截止",
                    sourceLabel: "通知"
                )
            )
        }

        blocks.sort { lhs, rhs in
            lhs.startMinute == rhs.startMinute ? lhs.endMinute < rhs.endMinute : lhs.startMinute < rhs.startMinute
        }
        deadlines.sort { $0.minute < $1.minute }
        return DayAgenda(date: day, blocks: blocks, deadlines: deadlines)
    }

    /// Home shows at most two things: what is happening now, and what is next.
    static func homeAgenda(_ snapshot: LumenSnapshot, now: Date) -> [HomeAgendaItem] {
        if snapshot.semester == nil && snapshot.schedules.isEmpty && snapshot.tripEvents.isEmpty { return [] }
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: now)
        var candidates: [HomeAgendaItem] = []

        for offset in 0..<14 {
            guard let date = calendar.date(byAdding: .day, value: offset, to: today) else { continue }
            let dayAgenda = agenda(snapshot, on: date)
            for block in dayAgenda.blocks where block.kind != .exam {
                candidates.append(
                    HomeAgendaItem(
                        id: block.id,
                        title: block.title,
                        detail: block.subtitle,
                        timeLabel: LumenText.timeRange(
                            block.startMinute,
                            block.endMinute,
                            clock24h: snapshot.preferences?.clock24h ?? true
                        ),
                        startMinute: block.startMinute,
                        endMinute: block.endMinute,
                        date: date,
                        isCurrent: false,
                        kind: block.kind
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
            .min { lhs, rhs in
                let lhsAllDay = lhs.startMinute == 0 && lhs.endMinute >= 24 * 60
                let rhsAllDay = rhs.startMinute == 0 && rhs.endMinute >= 24 * 60
                if lhsAllDay != rhsAllDay { return !lhsAllDay }
                return lhs.startMinute < rhs.startMinute
            }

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

        var result: [HomeAgendaItem] = []
        if let current { result.append(current.with(isCurrent: true)) }
        if let next { result.append(next.with(isCurrent: false)) }
        return result
    }

    // MARK: Pending work

    static func pendingAssignments(_ snapshot: LumenSnapshot, now: Date) -> [Assignment] {
        let open = snapshot.assignments.filter { !$0.done }
        let upcoming = open.filter { $0.dueDateTime >= now }.sorted { $0.dueDateTime < $1.dueDateTime }
        let overdue = open.filter { $0.dueDateTime < now }.sorted { $0.dueDateTime > $1.dueDateTime }
        return upcoming + overdue
    }

    static func pendingExams(_ snapshot: LumenSnapshot, now: Date) -> [Exam] {
        snapshot.exams
            .filter { !$0.done && $0.startDateTime >= now }
            .sorted { $0.startDateTime < $1.startDateTime }
    }

    static func upcomingNotices(_ snapshot: LumenSnapshot, now: Date) -> [Notice] {
        snapshot.notices
            .compactMap { notice in notice.deadlineDateTime.map { (notice, $0) } }
            .filter { $0.1 >= now }
            .sorted { lhs, rhs in
                if lhs.1 == rhs.1 { return noticeUrgencyRank(lhs.0.urgencyLevel) > noticeUrgencyRank(rhs.0.urgencyLevel) }
                return lhs.1 < rhs.1
            }
            .map(\.0)
    }

    static func isAssignmentUrgent(_ assignment: Assignment, now: Date, hours: Int) -> Bool {
        !assignment.done && assignment.dueDateTime <= now.addingTimeInterval(Double(hours) * 3600)
    }

    static func isExamUrgent(_ exam: Exam, now: Date, hours: Int) -> Bool {
        !exam.done && exam.startDateTime >= now
            && exam.startDateTime <= now.addingTimeInterval(Double(hours) * 3600)
    }

    static func noticeUrgencyRank(_ level: Int) -> Int {
        switch min(max(level, 1), 3) {
        case 1: return 1
        case 2: return 3
        default: return 5
        }
    }

    /// Time is the primary key; urgency breaks exact ties:
    /// normal notice < assignment < important notice < exam < critical notice.
    static func mostUrgent(_ snapshot: LumenSnapshot, now: Date) -> UrgentItem? {
        var candidates: [UrgentItem] = []
        if let assignment = pendingAssignments(snapshot, now: now).first {
            candidates.append(UrgentItem(module: .assignment, target: assignment.dueDateTime, rank: 2, noticeLevel: 0))
        }
        if let exam = pendingExams(snapshot, now: now).first {
            candidates.append(UrgentItem(module: .exam, target: exam.startDateTime, rank: 4, noticeLevel: 0))
        }
        if let notice = upcomingNotices(snapshot, now: now).first, let target = notice.deadlineDateTime {
            candidates.append(
                UrgentItem(
                    module: .notice,
                    target: target,
                    rank: noticeUrgencyRank(notice.urgencyLevel),
                    noticeLevel: min(max(notice.urgencyLevel, 1), 3)
                )
            )
        }
        if let tripEvent = snapshot.tripEvents
            .filter({ $0.startDateTime >= now })
            .sorted(by: { $0.startDateTime < $1.startDateTime })
            .first {
            candidates.append(
                UrgentItem(
                    module: .tripEvent,
                    target: tripEvent.startDateTime,
                    rank: 3,
                    noticeLevel: 0
                )
            )
        }
        return candidates.min { lhs, rhs in
            if lhs.target == rhs.target { return lhs.rank > rhs.rank }
            return lhs.target < rhs.target
        }
    }

    static func examFormatLabel(_ exam: Exam) -> String {
        var parts: [String] = []
        if let openBook = exam.openBook { parts.append(openBook ? "开卷" : "闭卷") }
        switch exam.deliveryMode {
        case .online: parts.append("线上")
        case .hybrid: parts.append("混合")
        case .offline: break
        }
        switch exam.scoreType {
        case .weighted: parts.append("折合分")
        case .scaled: parts.append("赋分")
        case .other: parts.append("自定义计分")
        case .raw: break
        }
        if !exam.scoreNote.isEmpty { parts.append(String(exam.scoreNote.prefix(18))) }
        return parts.joined(separator: " · ")
    }

    // MARK: Countdown

    static func countdown(
        to target: Date,
        now: Date,
        showSecondsForLong: Bool = false,
        useChineseUnits: Bool = false
    ) -> CountdownValue {
        let total = max(Int(target.timeIntervalSince(now)), 0)
        let days = total / 86_400
        let hours = (total % 86_400) / 3_600
        let minutes = (total % 3_600) / 60
        let seconds = total % 60

        if total >= 86_400 {
            if showSecondsForLong {
                return CountdownValue(
                    value: "\(two(days))天\(two(hours))时\(two(minutes))分\(two(seconds))秒",
                    unitLabel: ""
                )
            }
            return CountdownValue(
                value: "\(two(days))天\(two(hours))时\(two(minutes))分",
                unitLabel: ""
            )
        }

        if useChineseUnits {
            return CountdownValue(
                value: "\(two(hours))时\(two(minutes))分\(two(seconds))秒",
                unitLabel: ""
            )
        }
        return CountdownValue(
            value: "\(two(hours)):\(two(minutes)):\(two(seconds))",
            unitLabel: "时 : 分 : 秒"
        )
    }

    static func formattedCountdown(
        to target: Date,
        now: Date,
        showSecondsForLong: Bool = false,
        useChineseUnits: Bool = false
    ) -> String {
        countdown(to: target, now: now, showSecondsForLong: showSecondsForLong, useChineseUnits: useChineseUnits).value
    }
}

private extension HomeAgendaItem {
    func with(isCurrent: Bool) -> HomeAgendaItem {
        HomeAgendaItem(
            id: id,
            title: title,
            detail: detail,
            timeLabel: timeLabel,
            startMinute: startMinute,
            endMinute: endMinute,
            date: date,
            isCurrent: isCurrent,
            kind: kind
        )
    }
}
