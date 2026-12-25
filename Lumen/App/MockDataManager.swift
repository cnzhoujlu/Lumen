import Foundation
import SwiftData

// MARK: - MockDataManager
//
// Seeds a rich, *virtual* data set so CI screenshots have something worth
// looking at. Nothing here touches the network or the user's real store: it only
// runs when the process is launched by the UI test (CI=true) and the database is
// still empty.
//
// The data is deliberately spread across every state the UI can render:
//   • assignments that are overdue (red), due today (urgent), due later, done
//   • a full week of courses, including odd/even week slots and different rooms
//   • two exams, six schedule items (today included, so the timeline grid is full)
//   • notices with different urgency levels and a fee-payment deadline
//   • mistakes with options, answers, explanations and image placeholders

enum MockDataManager {

    /// True when the app was started by the UI test runner (or by hand with
    /// `UITEST_SEED=1`). GitHub Actions sets `CI=true`; the UI test also passes
    /// it explicitly through `launchEnvironment` so the flag survives the
    /// simulator boundary.
    static var isSeedingRequested: Bool {
        let environment = ProcessInfo.processInfo.environment
        if environment["CI"] == "true" { return true }
        if environment["UITEST_SEED"] == "1" { return true }
        return ProcessInfo.processInfo.arguments.contains("-UITestSeed")
    }

    /// Entry point used from `LumenApp.init()`. Synchronous on purpose: seeding
    /// must finish before the first `@Query` runs, otherwise the first frame is
    /// empty and the screenshot is wasted.
    static func seedIfNeeded(container: ModelContainer) {
        guard isSeedingRequested else { return }

        let context = ModelContext(container)
        let existingCourses = (try? context.fetchCount(FetchDescriptor<Course>())) ?? 0
        guard existingCourses == 0 else { return }

        seed(into: context)
        do {
            try context.save()
        } catch {
            // A failed seed should not take the app down; the UI test simply
            // captures empty states, which is still a valid (if dull) signal.
            assertionFailure("MockDataManager failed to save: \(error)")
        }
    }

    // MARK: - Seed

    struct SeedOptions {
        var assignments = true
        var timeline = true
        var mistakes = true
        var resources = true
        var studybuddy = true

        static let all = SeedOptions()
    }

    static func seed(into context: ModelContext, options: SeedOptions = .all) {
        seedSupportingObjects(into: context)
        let courses = seedCourses(into: context)
        if options.assignments {
            seedAssignments(into: context, courses: courses)
        }
        if options.timeline {
            seedTimeline(into: context, courses: courses)
        }
        if options.mistakes {
            seedMistakes(into: context, courses: courses)
        }
        if options.resources {
            seedResources(into: context, courses: courses)
        }
        if options.studybuddy {
            seedStudybuddy(into: context)
        }
    }

    // MARK: Studybuddy

    private static func seedStudybuddy(into context: ModelContext) {
        let rootFolder = StudyQuestionFolder(
            id: "mock_folder_calculus",
            courseName: "高等数学",
            source: "2024 期末",
            name: "第一章"
        )
        let childFolder = StudyQuestionFolder(
            id: "mock_folder_limits",
            courseName: "高等数学",
            source: "2024 期末",
            parentID: rootFolder.id,
            name: "极限"
        )
        context.insert(rootFolder)
        context.insert(childFolder)

        let q1 = StudyQuestion(
            id: "mock_q_derivative",
            courseName: "高等数学",
            title: "函数在 x=2 处的导数",
            type: .single,
            stem: "函数 f(x)=x^2 在 x=2 处的导数是？",
            options: ["2", "4", "8", "16"],
            answer: "B",
            analysis: "f'(x)=2x，所以 f'(2)=4。",
            source: "2024 期末",
            classicLevel: .must,
            difficulty: 2,
            tags: ["导数"],
            answerSourceRaw: "manual",
            answerConfidenceRaw: "high",
            folderID: childFolder.id
        )
        let q2 = StudyQuestion(
            id: "mock_q_limit",
            courseName: "高等数学",
            title: "极限的性质",
            type: .multiple,
            stem: "下列哪些是函数极限的性质？",
            options: ["唯一性", "局部有界性", "局部保号性", "四则运算只适用于乘法"],
            answer: "ABC",
            analysis: "极限具有唯一性、局部有界性和局部保号性。",
            source: "2024 期末",
            classicLevel: .classic,
            difficulty: 3,
            tags: ["极限", "性质"],
            favorite: true,
            needsReview: true,
            answerSourceRaw: "manual",
            answerConfidenceRaw: "high",
            folderID: rootFolder.id
        )
        let q3 = StudyQuestion(
            id: "mock_q_newton",
            courseName: "大学物理",
            title: "力的单位",
            type: .judge,
            stem: "力的国际单位是牛顿。",
            answer: "正确",
            answerBoolean: true,
            analysis: "力的国际单位是牛顿（N）。",
            source: "课堂练习",
            classicLevel: .normal,
            difficulty: 1,
            tags: ["力学"],
            favorite: false,
            needsReview: false,
            answerSourceRaw: "manual",
            answerConfidenceRaw: "high"
        )
        let q4 = StudyQuestion(
            id: "mock_q_blank",
            courseName: "高等数学",
            title: "空白题",
            type: .blank,
            stem: "1 + 1 = ____",
            answer: "2",
            blanks: ["2"],
            analysis: "基础加法。",
            source: "",
            classicLevel: .rare,
            difficulty: 1,
            tags: ["基础"],
            answerSourceRaw: "manual",
            answerConfidenceRaw: "high"
        )
        context.insert(q1)
        context.insert(q2)
        context.insert(q3)
        context.insert(q4)

        let snapshots = [
            q1.id: StudyQuizQuestionSnapshot(question: q1),
            q2.id: StudyQuizQuestionSnapshot(question: q2),
            q3.id: StudyQuizQuestionSnapshot(question: q3),
            q4.id: StudyQuizQuestionSnapshot(question: q4),
        ]
        var config = StudyQuizConfig()
        config.questionCount = 4
        config.gradingMode = "immediate"
        config.autoAddMistakes = false
        var items = StudyQuizSessionFactory.items(for: [q1.id, q2.id, q3.id, q4.id], snapshots: snapshots, config: config)
        if items.indices.contains(0) {
            items[0].selectedOptions = [1]
            items[0].userAnswer = "B"
            items[0].result = "correct"
            items[0].answeredAt = Date().addingTimeInterval(-50)
            items[0].elapsedMs = 12_000
        }
        if items.indices.contains(1) {
            items[1].selectedOptions = [3]
            items[1].userAnswer = "D"
            items[1].result = "wrong"
            items[1].answeredAt = Date().addingTimeInterval(-20)
            items[1].elapsedMs = 18_000
        }
        if items.indices.contains(2) {
            items[2].textAnswer = "true"
            items[2].userAnswer = "正确"
            items[2].result = "correct"
            items[2].answeredAt = Date().addingTimeInterval(-15)
            items[2].elapsedMs = 8_000
        }
        if items.indices.contains(3) {
            items[3].blankAnswers = ["3"]
            items[3].textAnswer = "3"
            items[3].userAnswer = "3"
            items[3].result = "wrong"
            items[3].answeredAt = Date().addingTimeInterval(-8)
            items[3].elapsedMs = 10_000
        }
        let state = StudyQuizSessionState(
            config: config,
            questionIDs: [q1.id, q2.id, q3.id, q4.id],
            items: items,
            questionSnapshots: snapshots,
            elapsedMs: 60_000
        )
        let finished = Date().addingTimeInterval(-600)
        let record = StudyQuizRecord(
            id: "mock_quiz_record_1",
            kind: "self-test",
            startedAt: finished.addingTimeInterval(-660),
            finishedAt: finished,
            total: 4,
            correct: 2,
            wrong: 2,
            questionIDs: [q1.id, q2.id, q3.id, q4.id],
            detailJSON: StudyQuizSessionFactory.encode(state),
            title: "2024 期末 · 自测",
            defaultTitle: "2024 期末",
            statusRaw: "completed",
            elapsedMs: 60_000,
            endReasonRaw: "completed",
            updatedAt: finished
        )
        context.insert(record)

        let mistakeItems = [
            StudyQuizItem(
                questionID: q2.id,
                selectedOptions: [3],
                userAnswer: "D",
                result: "wrong",
                elapsedMs: 9_000,
                answeredAt: finished.addingTimeInterval(-30)
            )
        ]
        let mistakeState = StudyQuizSessionState(
            config: config,
            questionIDs: [q2.id],
            items: mistakeItems,
            questionSnapshots: snapshots,
            elapsedMs: 20_000
        )
        let reviewRecord = StudyQuizRecord(
            id: "mock_mistake_review_1",
            kind: "mistake-review",
            startedAt: finished.addingTimeInterval(-300),
            finishedAt: finished.addingTimeInterval(-240),
            total: 1,
            correct: 0,
            wrong: 1,
            questionIDs: [q2.id],
            detailJSON: StudyQuizSessionFactory.encode(mistakeState),
            title: StudyQuizTitle.mistakeReviewTitle,
            defaultTitle: StudyQuizTitle.mistakeReviewTitle,
            statusRaw: "completed",
            elapsedMs: 20_000,
            endReasonRaw: "completed",
            updatedAt: finished.addingTimeInterval(-240)
        )
        context.insert(reviewRecord)

        let retryRecord = StudyQuizRecord(
            id: "mock_quiz_retry_1",
            kind: "self-test",
            startedAt: finished.addingTimeInterval(-180),
            finishedAt: finished.addingTimeInterval(-120),
            total: 1,
            correct: 0,
            wrong: 1,
            questionIDs: [q2.id],
            detailJSON: StudyQuizSessionFactory.encode(mistakeState),
            title: "2024 期末 · 错题重练",
            defaultTitle: "2024 期末 · 错题重练",
            retryKindRaw: "wrong",
            parentSessionID: record.id,
            statusRaw: "completed",
            elapsedMs: 20_000,
            endReasonRaw: "completed",
            updatedAt: finished.addingTimeInterval(-120)
        )
        context.insert(retryRecord)
    }

    // MARK: Dates

    private static var calendar: Calendar { .current }

    /// Start of day `offset` days from today, at a given wall-clock time.
    private static func day(_ offset: Int, hour: Int = 0, minute: Int = 0) -> Date {
        let base = calendar.startOfDay(for: .now)
        let shifted = calendar.date(byAdding: .day, value: offset, to: base) ?? base
        return calendar.date(bySettingHour: hour, minute: minute, second: 0, of: shifted) ?? shifted
    }

    /// Today at `minutes` past midnight — used for timeline blocks.
    private static func today(minute: Int) -> Date {
        calendar.startOfDay(for: .now)
    }

    private static func minuteOfDay(_ hour: Int, _ minute: Int = 0) -> Int {
        hour * 60 + minute
    }

    /// Monday eleven weeks ago, so "today" lands around week 12 of 18.
    private static var semesterStart: Date {
        let today = calendar.startOfDay(for: .now)
        let weekday = calendar.component(.weekday, from: today) // 1 = Sunday
        let daysFromMonday = (weekday + 5) % 7
        let thisMonday = calendar.date(byAdding: .day, value: -daysFromMonday, to: today) ?? today
        return calendar.date(byAdding: .weekOfYear, value: -11, to: thisMonday) ?? thisMonday
    }

    // MARK: Supporting objects

    private static func seedSupportingObjects(into context: ModelContext) {
        if ((try? context.fetchCount(FetchDescriptor<Semester>())) ?? 0) == 0 {
            context.insert(Semester(startDate: semesterStart, totalWeeks: 18))
        }

        if ((try? context.fetchCount(FetchDescriptor<PeriodSlot>())) ?? 0) == 0 {
            for (offset, pair) in LumenSeeder.defaultPeriods.enumerated() {
                context.insert(PeriodSlot(index: offset + 1, startMinute: pair.0, endMinute: pair.1))
            }
        }

        if ((try? context.fetchCount(FetchDescriptor<AppPreferences>())) ?? 0) == 0 {
            context.insert(AppPreferences())
        }
    }

    // MARK: Courses

    private static func seedCourses(into context: ModelContext) -> [String: Course] {
        struct CourseSeed {
            let name: String
            let teacher: String
            let color: String
            let slots: [(weekdays: [Int], start: Int, end: Int, weeks: ClosedRange<Int>, parity: WeekParity, room: String)]
        }

        let seeds: [CourseSeed] = [
            CourseSeed(
                name: "高等数学",
                teacher: "陈立",
                color: "blue",
                slots: [
                    ([1], 1, 2, 1...16, .all, "教三 201"),
                    ([3], 3, 4, 1...16, .all, "教三 201")
                ]
            ),
            CourseSeed(
                name: "大学物理",
                teacher: "王敏",
                color: "violet",
                slots: [
                    ([2], 3, 4, 1...16, .all, "理科楼 B203"),
                    ([4], 5, 6, 1...16, .odd, "物理实验室 2")
                ]
            ),
            CourseSeed(
                name: "C 语言程序设计",
                teacher: "李强",
                color: "mint",
                slots: [
                    ([1], 5, 6, 1...14, .all, "计算机楼 305"),
                    ([5], 3, 4, 1...14, .all, "计算机楼 305")
                ]
            ),
            CourseSeed(
                name: "线性代数",
                teacher: "周岚",
                color: "amber",
                slots: [
                    ([2], 1, 2, 1...16, .all, "教二 108"),
                    ([4], 1, 2, 1...16, .even, "教二 108")
                ]
            ),
            CourseSeed(
                name: "大学英语",
                teacher: "Emily Chen",
                color: "blue",
                slots: [
                    ([3], 7, 8, 1...16, .all, "外语楼 402"),
                    ([5], 5, 6, 1...16, .all, "外语楼 402")
                ]
            ),
            CourseSeed(
                name: "体育（羽毛球）",
                teacher: "赵雷",
                color: "mint",
                slots: [
                    ([5], 9, 10, 2...16, .all, "体育馆 2 号场")
                ]
            )
        ]

        var result: [String: Course] = [:]
        for seed in seeds {
            let course = Course(name: seed.name, teacher: seed.teacher, colorKey: seed.color)
            context.insert(course)
            for slot in seed.slots {
                let meeting = CourseSlot(
                    weekdays: slot.weekdays,
                    startPeriod: slot.start,
                    endPeriod: slot.end,
                    startWeek: slot.weeks.lowerBound,
                    endWeek: slot.weeks.upperBound,
                    parity: slot.parity,
                    room: slot.room,
                    course: course
                )
                context.insert(meeting)
            }
            result[seed.name] = course
        }
        return result
    }

    // MARK: Assignments

    private static func seedAssignments(into context: ModelContext, courses: [String: Course]) {
        struct AssignmentSeed {
            let title: String
            let course: String
            let due: Date
            let done: Bool
            let notes: String
        }

        let seeds: [AssignmentSeed] = [
            // Overdue — the red state
            AssignmentSeed(title: "高数第 8 章习题 8.3–8.6", course: "高等数学", due: day(-3, hour: 23, minute: 59), done: false, notes: "写到作业本上，下节课交。"),
            AssignmentSeed(title: "大学物理实验报告：单摆测重力加速度", course: "大学物理", due: day(-1, hour: 18), done: false, notes: "包含误差分析。"),
            AssignmentSeed(title: "C 语言课设：图书管理系统", course: "C 语言程序设计", due: day(-1, hour: 12), done: false, notes: "提交源码 + 设计文档。"),
            // Due today — the urgent state
            AssignmentSeed(title: "英语四级词汇 Unit 12 抄写", course: "大学英语", due: day(0, hour: 18), done: false, notes: "抄写到听写本。"),
            AssignmentSeed(title: "线性代数作业：矩阵的秩", course: "线性代数", due: day(0, hour: 23, minute: 59), done: false, notes: ""),
            // Upcoming
            AssignmentSeed(title: "高数第 9 章预习提纲", course: "高等数学", due: day(1, hour: 20), done: false, notes: "拍照上传。"),
            AssignmentSeed(title: "大学物理课后题 5-12、5-15", course: "大学物理", due: day(2, hour: 22), done: false, notes: ""),
            AssignmentSeed(title: "C 语言上机实验 6：指针与链表", course: "C 语言程序设计", due: day(3, hour: 23, minute: 59), done: false, notes: "在机房完成。"),
            AssignmentSeed(title: "英语作文：My Campus Life", course: "大学英语", due: day(4, hour: 21), done: false, notes: "不少于 200 词。"),
            AssignmentSeed(title: "线性代数习题册 P42–P45", course: "线性代数", due: day(5, hour: 22), done: false, notes: ""),
            AssignmentSeed(title: "体育：800 米体测预约", course: "体育（羽毛球）", due: day(6, hour: 12), done: false, notes: "在教务系统预约。"),
            // Done — makes the "已完成" section non-empty
            AssignmentSeed(title: "高数第 7 章习题", course: "高等数学", due: day(-6, hour: 23, minute: 59), done: true, notes: "")
        ]

        for seed in seeds {
            let assignment = Assignment(
                title: seed.title,
                courseName: seed.course,
                dueDate: seed.due,
                dueMinute: minuteOfDay(
                    calendar.component(.hour, from: seed.due),
                    calendar.component(.minute, from: seed.due)
                ),
                notes: seed.notes,
                done: seed.done,
                course: courses[seed.course]
            )
            context.insert(assignment)
        }
    }

    // MARK: Timeline: schedules, exams, notices

    private static func seedTimeline(into context: ModelContext, courses: [String: Course]) {
        // Schedules deliberately include "now-ish" blocks so the timeline grid
        // has content around the auto-scrolled current hour.
        let nowMinute = calendar.component(.hour, from: .now) * 60 + calendar.component(.minute, from: .now)
        let nearStart = max(min(nowMinute + 30, 22 * 60), 8 * 60)
        let nearEnd = min(nearStart + 90, 23 * 60 + 30)

        let schedules: [(String, Date, Int, Int, String, ScheduleCategory, String)] = [
            ("图书馆自习", today(minute: 0), minuteOfDay(8), minuteOfDay(9, 40), "图书馆 3F", .study, "带高数习题"),
            ("物理实验小组讨论", today(minute: 0), nearStart, nearEnd, "理科楼 B203", .study, "准备实验报告"),
            ("社团例会", today(minute: 0), minuteOfDay(19), minuteOfDay(20, 30), "学生活动中心 204", .social, ""),
            ("讲座：学习方法与效率", day(1, hour: 14), minuteOfDay(14), minuteOfDay(15, 30), "图书馆报告厅", .lecture, "提前十分钟入场"),
            ("学费缴纳截止", day(2, hour: 18), minuteOfDay(18), minuteOfDay(18, 30), "线上", .payment, "务必在截止前完成"),
            ("班级聚餐", day(4, hour: 18), minuteOfDay(18), minuteOfDay(20), "南门火锅", .meal, "")
        ]

        for item in schedules {
            context.insert(
                ScheduleItem(
                    title: item.0,
                    date: item.1,
                    startMinute: item.2,
                    endMinute: item.3,
                    location: item.4,
                    notes: item.6,
                    category: item.5
                )
            )
        }

        let exams: [(String, String, Date, Int, Int, String, Bool, ExamDeliveryMode)] = [
            ("高等数学 · 期中考试", "高等数学", day(4, hour: 9), minuteOfDay(9), minuteOfDay(11), "教三 201", false, .offline),
            ("线性代数 · 随堂测验", "线性代数", day(2, hour: 10), minuteOfDay(10), minuteOfDay(10, 45), "教二 108", true, .online),
            ("大学物理 · 期末考试", "大学物理", day(12, hour: 14), minuteOfDay(14), minuteOfDay(16), "教二 305", false, .offline)
        ]

        for exam in exams {
            context.insert(
                Exam(
                    title: exam.0,
                    courseName: exam.1,
                    date: exam.2,
                    startMinute: exam.3,
                    endMinute: exam.4,
                    location: exam.5,
                    openBook: exam.6,
                    deliveryMode: exam.7,
                    scoreType: .raw,
                    course: courses[exam.1]
                )
            )
        }

        let notices: [(String, String, Date?, Int?, Int, Bool)] = [
            ("本学期学费缴纳提醒", "请在截止日前完成缴费，逾期将影响选课。", day(2, hour: 18), minuteOfDay(18), 3, false),
            ("期中考试安排已公布", "高数与线代期中考试时间已确定，请查看教务系统。", day(1, hour: 12), minuteOfDay(12), 2, false),
            ("图书馆闭馆通知", "本周六图书馆进行设备维护，全天闭馆。", nil, nil, 1, false),
            ("实验室安全培训", "所有选修物理实验的同学必须参加。", day(5, hour: 16), minuteOfDay(16), 2, true)
        ]

        for notice in notices {
            context.insert(
                Notice(
                    title: notice.0,
                    summary: notice.1,
                    read: notice.5,
                    deadlineDate: notice.2,
                    deadlineMinute: notice.3,
                    urgencyLevel: notice.4
                )
            )
        }
    }

    // MARK: Mistakes

    private static func seedMistakes(into context: ModelContext, courses: [String: Course]) {
        struct MistakeSeed {
            let course: String
            let type: MistakeQuestionType
            let stem: String
            let options: [String]
            let answer: String
            let explanation: String
            let images: [String]
            let reviews: Int
            let correct: Int
        }

        let seeds: [MistakeSeed] = [
            MistakeSeed(
                course: "高等数学",
                type: .choice,
                stem: "设 f(x) = x² + 2x + 1，则 f′(1) 的值为（　）。",
                options: ["A. 2", "B. 3", "C. 4", "D. 6"],
                answer: "C",
                explanation: "f′(x) = 2x + 2，代入 x = 1 得 4。注意不要把 f(1) = 4 与导数值混淆。",
                images: ["mock-mistake-calculus.png"],
                reviews: 3,
                correct: 2
            ),
            MistakeSeed(
                course: "线性代数",
                type: .choice,
                stem: "下列矩阵中，可逆的是（　）。",
                options: [
                    "A. [[1, 2], [2, 4]]",
                    "B. [[1, 2], [0, 3]]",
                    "C. [[0, 1], [0, 2]]",
                    "D. [[1, 1], [1, 1]]"
                ],
                answer: "B",
                explanation: "行列式 |B| = 1×3 − 2×0 = 3 ≠ 0，故可逆；A、C、D 的行列式均为 0。",
                images: [],
                reviews: 1,
                correct: 0
            ),
            MistakeSeed(
                course: "大学物理",
                type: .fill,
                stem: "单摆做小角度摆动时，其周期 T = ______（用摆长 L 与重力加速度 g 表示）。",
                options: [],
                answer: "2π√(L/g)",
                explanation: "小角度近似下 sinθ ≈ θ，周期只与摆长和重力加速度有关，与摆球质量、振幅无关。",
                images: ["mock-mistake-pendulum.png"],
                reviews: 2,
                correct: 2
            ),
            MistakeSeed(
                course: "C 语言程序设计",
                type: .fill,
                stem: "在 C 语言中，用于在堆上动态分配内存的标准库函数是 ______。",
                options: [],
                answer: "malloc",
                explanation: "malloc 申请指定字节数并返回 void*；配套使用 free 释放，calloc 会额外清零。",
                images: [],
                reviews: 0,
                correct: 0
            ),
            MistakeSeed(
                course: "大学英语",
                type: .choice,
                stem: "The word “ubiquitous” most nearly means ______.",
                options: ["A. rare", "B. everywhere", "C. temporary", "D. obvious"],
                answer: "B",
                explanation: "ubiquitous 意为“无处不在的”，与 everywhere 对应；rare 是其反义。",
                images: [],
                reviews: 4,
                correct: 3
            ),
            MistakeSeed(
                course: "高等数学",
                type: .fill,
                stem: "计算定积分 ∫₀¹ 2x dx = ______。",
                options: [],
                answer: "1",
                explanation: "原函数为 x²，代入上下限得 1² − 0² = 1，可用面积法快速验证。",
                images: [],
                reviews: 5,
                correct: 4
            )
        ]

        for (index, seed) in seeds.enumerated() {
            let mistake = Mistake(
                courseName: seed.course,
                questionType: seed.type,
                stem: seed.stem,
                options: seed.options,
                answer: seed.answer,
                explanation: seed.explanation,
                imageFileNames: seed.images,
                createdAt: day(-index * 2 - 1, hour: 20),
                reviewCount: seed.reviews,
                correctCount: seed.correct,
                lastReviewedAt: day(-index, hour: 21),
                course: courses[seed.course]
            )
            context.insert(mistake)
        }
    }

    // MARK: Resources

    private static func seedResources(into context: ModelContext, courses: [String: Course]) {
        struct ResourceSeed {
            let title: String
            let course: String
            let type: String
            let size: Int64
            let progress: Int
            let position: String
        }

        let seeds: [ResourceSeed] = [
            ResourceSeed(title: "高等数学 第八章 课件", course: "高等数学", type: "application/pdf", size: 2_400_000, progress: 45, position: "P32"),
            ResourceSeed(title: "大学物理实验指导", course: "大学物理", type: "application/pdf", size: 5_100_000, progress: 12, position: "P8"),
            ResourceSeed(title: "C 语言课程设计模板", course: "C 语言程序设计", type: "application/zip", size: 860_000, progress: 0, position: ""),
            ResourceSeed(title: "四级听力真题 2024", course: "大学英语", type: "audio/mpeg", size: 18_300_000, progress: 60, position: "12:40")
        ]

        for (index, seed) in seeds.enumerated() {
            var fileName = ""
            var mime = seed.type
            var size = seed.size
            var tags: [String] = []

            if index == 0 {
                LumenFiles.ensureDirectories()
                let markdown = """
                # 高等数学 第八章

                ## 8.3 偏导数

                设 z = f(x, y)，对 x 求偏导时把 y 视为常数。

                ## 8.4 全微分

                dz = ∂z/∂x · dx + ∂z/∂y · dy

                ## 复习要点

                - 混合偏导连续时与求导次序无关
                - 全微分存在 ⇔ 可微
                """
                fileName = "高等数学-第八章.md"
                try? LumenFiles.writeText(markdown, to: fileName)
                mime = "text/markdown"
                size = Int64(markdown.utf8.count)
                tags = ["重点", "期末"]
            } else if index == 3 {
                tags = ["听力"]
            }

            let resource = StudyResource(
                title: seed.title,
                fileName: fileName,
                tags: tags,
                displayName: seed.title,
                mimeType: mime,
                sizeBytes: size,
                courseName: seed.course,
                progressPercent: seed.progress,
                lastPosition: seed.position,
                addedAt: day(-7, hour: 10),
                lastOpenedAt: day(-1, hour: 21),
                course: courses[seed.course]
            )
            context.insert(resource)
            context.insert(
                ResourceNote(
                    content: "重点：第 3 节与第 5 节，考试会考。",
                    createdAt: day(-2, hour: 22),
                    resource: resource
                )
            )
        }
    }
}
