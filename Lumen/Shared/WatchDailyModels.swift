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
        exams: []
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

    var startDateTime: Date {
        Calendar.current.date(bySettingHour: startMinute / 60, minute: startMinute % 60, second: 0, of: date) ?? date
    }

    var endDateTime: Date {
        Calendar.current.date(bySettingHour: endMinute / 60, minute: endMinute % 60, second: 0, of: date) ?? startDateTime
    }
}

enum WatchMutation: Codable, Equatable {
    case setAssignmentDone(id: String, done: Bool, updatedAt: Date)
    case setExamDone(id: String, done: Bool, updatedAt: Date)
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
            ]
        )
    }
}
