import SwiftUI

struct WatchCoursesView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        List {
            if session.snapshot.courses.isEmpty {
                Text(session.hasData ? "还没有课程" : "还没有同步到课程")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                ForEach(session.snapshot.courses) { course in
                    NavigationLink {
                        WatchCourseDetailView(course: course)
                    } label: {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(WatchPalette.accent(course.colorKey, scheme: scheme))
                                .frame(width: 8, height: 8)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(course.name)
                                    .font(.headline)
                                if !course.teacher.isEmpty {
                                    Text(course.teacher)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                }
            }
        }
        .navigationTitle("课程")
    }
}

struct WatchCourseDetailView: View {
    @EnvironmentObject private var session: WatchSession
    @Environment(\.colorScheme) private var scheme
    let course: WatchCourse

    var body: some View {
        List {
            if !course.teacher.isEmpty {
                labeled("教师", course.teacher)
            }
            if course.slots.isEmpty {
                Text("还没有上课时段")
                    .foregroundStyle(WatchPalette.inkSecondary(scheme))
            } else {
                ForEach(course.slots) { slot in
                    VStack(alignment: .leading, spacing: 2) {
                        Text(weekdayLabel(slot.weekdays))
                            .font(.headline)
                        Text(periodLabel(slot))
                            .font(.caption2)
                            .foregroundStyle(WatchPalette.inkSecondary(scheme))
                        Text(weekLabel(slot))
                            .font(.caption2)
                            .foregroundStyle(WatchPalette.inkTertiary(scheme))
                        if !slot.room.isEmpty {
                            Text(slot.room)
                                .font(.caption2)
                                .foregroundStyle(WatchPalette.inkSecondary(scheme))
                        }
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .navigationTitle(course.name)
    }

    private func labeled(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(WatchPalette.inkSecondary(scheme))
            Text(value)
                .font(.headline)
        }
    }

    private func weekdayLabel(_ days: [Int]) -> String {
        let names = ["周一", "周二", "周三", "周四", "周五", "周六", "周日"]
        return days.compactMap { day in
            (1...7).contains(day) ? names[day - 1] : nil
        }.joined(separator: "、")
    }

    private func periodLabel(_ slot: WatchCourseSlot) -> String {
        let range = slot.startPeriod == slot.endPeriod ? "第 \(slot.startPeriod) 节" : "第 \(slot.startPeriod)–\(slot.endPeriod) 节"
        if let start = session.snapshot.periods.first(where: { $0.index == slot.startPeriod })?.startMinute,
           let end = session.snapshot.periods.first(where: { $0.index == slot.endPeriod })?.endMinute {
            return "\(range) · \(WatchDailyEngine.timeRange(start, end, clock24h: session.snapshot.clock24h))"
        }
        return range
    }

    private func weekLabel(_ slot: WatchCourseSlot) -> String {
        let base = slot.startWeek == slot.endWeek ? "第 \(slot.startWeek) 周" : "第 \(slot.startWeek)–\(slot.endWeek) 周"
        switch slot.parity {
        case "ODD": return "\(base) · 单周"
        case "EVEN": return "\(base) · 双周"
        default: return base
        }
    }
}
