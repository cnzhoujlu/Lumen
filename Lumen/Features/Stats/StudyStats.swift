import SwiftUI
import SwiftData
import Charts

// MARK: - Stats models

enum StudyStatsScope: String, CaseIterable, Identifiable {
    case semester
    case all

    var id: String { rawValue }

    var label: String {
        switch self {
        case .semester: return "本学期"
        case .all: return "全部历史"
        }
    }
}

enum StudyStatsPeriod: String, CaseIterable, Identifiable {
    case all
    case month
    case quarter

    var id: String { rawValue }

    var label: String {
        switch self {
        case .all: return "全部时间"
        case .month: return "近 30 天"
        case .quarter: return "近 90 天"
        }
    }
}

private struct StatsPoint: Identifiable {
    let id = UUID()
    let label: String
    let total: Int
    let done: Int
}

private struct HeatCell: Identifiable {
    let id = UUID()
    let weekday: String
    let weekdayIndex: Int
    let period: String
    let value: Int
}

// MARK: - Full stats

struct StudyStatsView: View {
    @Query private var assignments: [Assignment]
    @Query private var exams: [Exam]
    @Query private var courses: [Course]
    @Query private var semesters: [Semester]
    @Query private var schedules: [ScheduleItem]

    @State private var scope: StudyStatsScope = .semester
    @State private var period: StudyStatsPeriod = .all
    @State private var courseFilter = "all"

    private var range: (start: Date, end: Date)? {
        let now = Date()
        switch scope {
        case .semester:
            guard let semester = semesters.active else { return nil }
            let start = semester.startDate
            let end = Calendar.current.date(byAdding: .day, value: semester.totalWeeks * 7, to: start) ?? now
            return (start, end)
        case .all:
            guard let first = assignments.map(\.dueDate).min() ?? exams.map(\.date).min() else { return nil }
            return (first, Calendar.current.date(byAdding: .day, value: 1, to: now) ?? now)
        }
    }

    private var periodStart: Date? {
        switch period {
        case .all: return nil
        case .month: return Calendar.current.date(byAdding: .day, value: -30, to: .now)
        case .quarter: return Calendar.current.date(byAdding: .day, value: -90, to: .now)
        }
    }

    private var selectedAssignments: [Assignment] {
        assignments.filter { item in
            matchesScope(item.dueDate) && matchesPeriod(item.dueDate) && matchesCourse(item.effectiveCourseName)
        }
    }

    private var selectedExams: [Exam] {
        exams.filter { item in
            matchesScope(item.date) && matchesPeriod(item.date) && matchesCourse(item.effectiveCourseName)
        }
    }

    private var completedAssignments: Int { selectedAssignments.filter(\.done).count }
    private var completedExams: Int { selectedExams.filter(\.done).count }
    private var overdueAssignments: Int {
        selectedAssignments.filter { !$0.done && $0.dueDateTime < .now }.count
    }
    private var completionRate: Double {
        selectedAssignments.isEmpty ? 0 : Double(completedAssignments) / Double(selectedAssignments.count)
    }

    private var points: [StatsPoint] {
        let calendar = Calendar.current
        let now = Date()
        return (0..<6).reversed().compactMap { offset in
            guard let month = calendar.date(byAdding: .month, value: -offset, to: now),
                  let interval = calendar.dateInterval(of: .month, for: month) else { return nil }
            let key = interval.start
            let items = selectedAssignments.filter { interval.contains($0.dueDate) }
            let examsInMonth = selectedExams.filter { interval.contains($0.date) }
            return StatsPoint(
                label: key.formatted(.dateTime.month(.abbreviated)),
                total: items.count + examsInMonth.count,
                done: items.filter(\.done).count + examsInMonth.filter(\.done).count
            )
        }
    }

    private struct CourseStat: Identifiable {
        let id = UUID()
        let name: String
        let total: Int
        let done: Int
    }

    private var courseBreakdown: [CourseStat] {
        let grouped = Dictionary(grouping: selectedAssignments, by: { $0.effectiveCourseName.isEmpty ? "未分类" : $0.effectiveCourseName })
        return grouped.map { name, items in
            CourseStat(name: name, total: items.count, done: items.filter(\.done).count)
        }.sorted { $0.total > $1.total }
    }

    private var heatCells: [HeatCell] {
        let calendar = Calendar.current
        let periods = ["早晨", "上午", "下午", "晚上"]
        var counts: [String: Int] = [:]
        for assignment in selectedAssignments {
            let day = calendar.component(.weekday, from: assignment.dueDate)
            let hour = assignment.dueMinute / 60
            let bucket = hour < 9 ? 0 : hour < 12 ? 1 : hour < 18 ? 2 : 3
            counts["\(day)-\(bucket)", default: 0] += 1
        }
        for exam in selectedExams {
            let day = calendar.component(.weekday, from: exam.date)
            let bucket = exam.startMinute < 12 * 60 ? 1 : 2
            counts["\(day)-\(bucket)", default: 0] += 1
        }
        let symbols = ["日", "一", "二", "三", "四", "五", "六"]
        return (1...7).flatMap { day in
            periods.enumerated().map { index, period in
                HeatCell(
                    weekday: "周\(symbols[day - 1])",
                    weekdayIndex: day,
                    period: period,
                    value: counts["\(day)-\(index)", default: 0]
                )
            }
        }
    }

    private var maxHeat: Int { max(heatCells.map(\.value).max() ?? 1, 1) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: LumenSpacing.lg) {
                filterBar
                heroCard
                metricGrid
                chartCard
                courseChart
                heatmapCard
                achievementCard
            }
            .padding(LumenSpacing.lg)
            .padding(.bottom, 100)
        }
        .background(LumenBackground())
        .scrollIndicators(.hidden)
        .navigationTitle("学习统计")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var filterBar: some View {
        VStack(spacing: LumenSpacing.sm) {
            Picker("范围", selection: $scope) {
                ForEach(StudyStatsScope.allCases) { Text($0.label).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack(spacing: 8) {
                Picker("时间", selection: $period) {
                    ForEach(StudyStatsPeriod.allCases) { Text($0.label).tag($0) }
                }
                .pickerStyle(.menu)

                Picker("课程", selection: $courseFilter) {
                    Text("全部课程").tag("all")
                    ForEach(courses) { course in
                        Text(course.name).tag(course.name)
                    }
                }
                .pickerStyle(.menu)
                .lineLimit(1)
            }
            .font(.caption)
        }
        .lumenCard()
    }

    private var heroCard: some View {
        HStack(spacing: LumenSpacing.xl) {
            ZStack {
                Circle()
                    .stroke(Color.lumenHairline, lineWidth: 12)
                Circle()
                    .trim(from: 0, to: max(0.001, completionRate))
                    .stroke(
                        LinearGradient(colors: [Color.lumenMint, Color.lumenAccent], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: 12, lineCap: .round)
                    )
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 1) {
                    Text("\(Int(completionRate * 100))%")
                        .font(.system(size: 26, weight: .bold, design: .rounded))
                        .foregroundStyle(Color.lumenInk)
                    Text("完成率").font(.caption2).foregroundStyle(Color.lumenInkSecondary)
                }
            }
            .frame(width: 124, height: 124)

            VStack(alignment: .leading, spacing: 8) {
                Text("本学期进度").font(.headline)
                Text("每完成一项，都是看得见的进步。")
                    .font(.caption)
                    .foregroundStyle(Color.lumenInkSecondary)
                HStack(spacing: 6) {
                    Label("\(completedAssignments)/\(selectedAssignments.count) 作业", systemImage: "checkmark.circle.fill")
                    Text("·")
                    Label("\(completedExams)/\(selectedExams.count) 考试", systemImage: "graduationcap.fill")
                }
                .font(.caption2)
                .foregroundStyle(Color.lumenMint)
            }
            Spacer(minLength: 0)
        }
        .lumenCard()
    }

    private var metricGrid: some View {
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: LumenSpacing.sm) {
            metric("总作业", "\(selectedAssignments.count)", "checklist", .lumenAccent)
            metric("已完成", "\(completedAssignments)", "checkmark.seal.fill", .lumenMint)
            metric("待完成", "\(selectedAssignments.count - completedAssignments)", "clock.fill", .lumenAmber)
            metric("已逾期", "\(overdueAssignments)", "exclamationmark.triangle.fill", .lumenCoral)
            metric("总考试", "\(selectedExams.count)", "doc.text.fill", .lumenViolet)
            metric("已完成考试", "\(completedExams)", "graduationcap.fill", .lumenMint)
            metric("即将考试", "\(selectedExams.filter { !$0.done && $0.date >= .now }.count)", "calendar.badge.clock", .lumenAmber)
            metric("最忙课程", courseBreakdown.first?.name ?? "—", "flame.fill", .lumenCoral)
        }
    }

    private func metric(_ title: String, _ value: String, _ symbol: String, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol)
                .foregroundStyle(color)
                .frame(width: 26, height: 26)
                .background(Circle().fill(color.opacity(0.12)))
            VStack(alignment: .leading, spacing: 1) {
                Text(value).font(.headline).foregroundStyle(Color.lumenInk).lineLimit(1).minimumScaleFactor(0.7)
                Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
            }
            Spacer(minLength: 0)
        }
        .lumenCard(padding: LumenSpacing.md)
    }

    private var chartCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("完成趋势").font(.headline)
            Chart(points) { point in
                LineMark(x: .value("月份", point.label), y: .value("总数", point.total))
                    .foregroundStyle(Color.lumenAccent)
                    .symbol(Circle())
                LineMark(x: .value("月份", point.label), y: .value("完成", point.done))
                    .foregroundStyle(Color.lumenMint)
                    .symbol(Circle())
            }
            .frame(height: 170)
            HStack(spacing: 14) {
                legend("总数", .lumenAccent)
                legend("完成", .lumenMint)
            }
            .font(.caption2)
        }
        .lumenCard()
    }

    private var courseChart: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("课程分布").font(.headline)
            if courseBreakdown.isEmpty {
                Text("当前筛选下没有数据").font(.caption).foregroundStyle(Color.lumenInkSecondary)
            } else {
                Chart(courseBreakdown) { item in
                    BarMark(x: .value("作业数", item.total), y: .value("课程", item.name))
                        .foregroundStyle(Color.lumenViolet.gradient)
                        .annotation(position: .trailing) { Text("\(item.done)/\(item.total)").font(.caption2) }
                }
                .frame(height: CGFloat(max(courseBreakdown.count, 1)) * 34 + 20)
            }
        }
        .lumenCard()
    }

    private var heatmapCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("任务热力").font(.headline)
            Text("颜色越深，截止或考试越集中。").font(.caption2).foregroundStyle(Color.lumenInkSecondary)
            Chart(heatCells) { cell in
                RectangleMark(
                    x: .value("时段", cell.period),
                    y: .value("星期", cell.weekday)
                )
                .foregroundStyle(Color.lumenAccent.opacity(Double(cell.value) / Double(maxHeat) * 0.85 + 0.05))
            }
            .frame(height: 210)
            .chartXAxis { AxisMarks(values: ["早晨", "上午", "下午", "晚上"]) }
        }
        .lumenCard()
    }

    private var achievementCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("成就").font(.headline)
            HStack(spacing: 10) {
                achievement("\(completedAssignments)", "完成作业", .lumenMint)
                achievement("\(completedExams)", "完成考试", .lumenViolet)
                achievement("\(maxHeat)", "最忙时段", .lumenAmber)
            }
        }
        .lumenCard()
    }

    private func achievement(_ value: String, _ title: String, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title3.weight(.bold)).foregroundStyle(color)
            Text(title).font(.caption2).foregroundStyle(Color.lumenInkSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 10).fill(color.opacity(0.08)))
    }

    private func legend(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(title)
        }
    }

    private func matchesCourse(_ name: String) -> Bool {
        courseFilter == "all" || name == courseFilter
    }

    private func matchesScope(_ date: Date) -> Bool {
        guard let range else { return true }
        return date >= Calendar.current.startOfDay(for: range.start) && date <= range.end
    }

    private func matchesPeriod(_ date: Date) -> Bool {
        guard let periodStart else { return true }
        return date >= periodStart
    }
}

// MARK: - Inline list insights

struct EntryInsightsCard: View {
    enum Mode { case assignment, exam, schedule }

    let mode: Mode
    let assignments: [Assignment]
    let exams: [Exam]
    let schedules: [ScheduleItem]
    var tripEvents: [TripEvent] = []

    private var points: [StatsPoint] {
        let calendar = Calendar.current
        let now = Date()
        let count = 6
        return (0..<count).reversed().compactMap { offset in
            guard let interval = calendar.dateInterval(of: .month, value: offset, from: now) else { return nil }
            switch mode {
            case .assignment:
                let items = assignments.filter { interval.contains($0.dueDate) }
                return StatsPoint(label: interval.start.formatted(.dateTime.month(.abbreviated)), total: items.count, done: items.filter(\.done).count)
            case .exam:
                let items = exams.filter { interval.contains($0.date) }
                return StatsPoint(label: interval.start.formatted(.dateTime.month(.abbreviated)), total: items.count, done: items.filter(\.done).count)
            case .schedule:
                let items = schedules.filter { interval.contains($0.date) }
                return StatsPoint(label: interval.start.formatted(.dateTime.month(.abbreviated)), total: items.count, done: items.count)
            }
        }
    }

    private var doneCount: Int {
        switch mode {
        case .assignment: return assignments.filter(\.done).count
        case .exam: return exams.filter(\.done).count
        case .schedule: return schedules.count + tripEvents.count
        }
    }

    private var totalCount: Int {
        switch mode {
        case .assignment: return assignments.count
        case .exam: return exams.count
        case .schedule: return schedules.count + tripEvents.count
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title).font(.headline)
                Spacer()
                Text("\(doneCount)/\(totalCount)").font(.caption.weight(.semibold)).foregroundStyle(Color.lumenMint)
            }
            Chart {
                ForEach(points) { point in
                    LineMark(x: .value("月份", point.label), y: .value("数量", point.total))
                        .foregroundStyle(Color.lumenAccent)
                        .symbol(Circle())
                    if mode != .schedule {
                        LineMark(x: .value("月份", point.label), y: .value("完成", point.done))
                            .foregroundStyle(Color.lumenMint)
                            .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 3]))
                    }
                }
                if mode == .schedule {
                    ForEach(tripPoints) { point in
                        LineMark(x: .value("月份", point.label), y: .value("旅程", point.total))
                            .foregroundStyle(Color.lumenAmber)
                            .symbol(Circle())
                    }
                }
            }
            .frame(height: 110)
            .chartXAxis { AxisMarks(values: .automatic(desiredCount: 4)) }
        }
        .padding(.vertical, 6)
    }

    private var title: String {
        switch mode {
        case .assignment: return "作业趋势"
        case .exam: return "考试趋势"
        case .schedule: return "日程趋势"
        }
    }

    private var tripPoints: [StatsPoint] {
        let calendar = Calendar.current
        let now = Date()
        return (0..<6).reversed().compactMap { offset in
            guard let interval = calendar.dateInterval(of: .month, value: offset, from: now) else { return nil }
            let items = tripEvents.filter { interval.contains($0.startDate) }
            return StatsPoint(
                label: interval.start.formatted(.dateTime.month(.abbreviated)),
                total: items.count,
                done: items.count
            )
        }
    }
}

private extension Calendar {
    func dateInterval(of component: Calendar.Component, value: Int, from date: Date) -> DateInterval? {
        guard let shifted = self.date(byAdding: component, value: -value, to: date) else { return nil }
        return dateInterval(of: component, for: shifted)
    }
}
