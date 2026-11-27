package com.example.lumen.domain

import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.CourseSlot
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.PeriodSlot
import com.example.lumen.data.model.ScheduleItem
import com.example.lumen.data.model.SemesterConfig
import com.example.lumen.data.model.WeekParity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDate
import java.time.LocalDateTime

class ScheduleEngineTest {

    private val semester = SemesterConfig(startDateIso = "2026-09-07", totalWeeks = 18)
    private val periods = listOf(
        PeriodSlot(1, 8 * 60, 8 * 60 + 45),
        PeriodSlot(2, 8 * 60 + 55, 9 * 60 + 40),
        PeriodSlot(9, 18 * 60, 18 * 60 + 45),
        PeriodSlot(10, 18 * 60 + 55, 19 * 60 + 40),
        PeriodSlot(11, 20 * 60, 20 * 60 + 45),
        PeriodSlot(12, 20 * 60 + 55, 21 * 60 + 40)
    )
    private val math = Course(
        id = "course-math",
        name = "高等数学",
        teacher = "张老师",
        room = "教三 201",
        weekdays = listOf(4),
        startPeriod = 9,
        endPeriod = 10,
        startWeek = 1,
        endWeek = 18,
        colorKey = "blue"
    )
    private val physics = math.copy(
        id = "course-physics",
        name = "大学物理",
        startPeriod = 11,
        endPeriod = 12,
        colorKey = "violet"
    )
    private val data = LumenData(
        semester = semester,
        periods = periods,
        courses = listOf(math, physics),
        schedules = listOf(
            ScheduleItem(
                id = "s-1",
                title = "图书馆自习",
                dateIso = "2026-11-27",
                startMinute = 9 * 60,
                endMinute = 10 * 60 + 30
            )
        ),
        assignments = listOf(
            Assignment(
                id = "a-1",
                title = "实验报告",
                dueDateIso = "2026-11-27",
                dueMinute = 23 * 60 + 59
            )
        ),
        exams = listOf(
            Exam(
                id = "e-1",
                title = "期中测试",
                dateIso = "2026-12-05",
                startMinute = 9 * 60,
                endMinute = 11 * 60
            )
        )
    )

    @Test
    fun `week number follows semester Monday anchor`() {
        assertEquals(1, semester.weekOf(LocalDate.parse("2026-09-07")))
        assertEquals(12, semester.weekOf(LocalDate.parse("2026-11-26")))
    }

    @Test
    fun `agenda includes course block and assignment deadline`() {
        val agenda = ScheduleEngine.agendaFor(data, LocalDate.parse("2026-11-27"))
        assertEquals(1, agenda.blocks.count { it.title == "图书馆自习" })
        assertEquals(1, agenda.deadlines.count { it.kind == "作业截止" })
    }

    @Test
    fun `home shows current and next course`() {
        val agenda = ScheduleEngine.homeAgenda(
            data,
            LocalDateTime.parse("2026-11-26T18:20:00")
        )
        assertEquals(2, agenda.size)
        assertEquals("高等数学", agenda[0].title)
        assertTrue(agenda[0].isCurrent)
        assertEquals("大学物理", agenda[1].title)
    }

    @Test
    fun `empty data produces no home agenda`() {
        assertTrue(ScheduleEngine.homeAgenda(LumenData(), LocalDateTime.now()).isEmpty())
    }

    @Test
    fun `pending assignments puts upcoming before overdue`() {
        val overdue = Assignment(
            id = "old",
            title = "旧作业",
            dueDateIso = "2026-11-20",
            dueMinute = 600
        )
        val upcoming = Assignment(
            id = "new",
            title = "新作业",
            dueDateIso = "2026-11-28",
            dueMinute = 600
        )
        val list = ScheduleEngine.pendingAssignments(
            data.copy(assignments = listOf(overdue, upcoming)),
            LocalDateTime.parse("2026-11-26T12:00:00")
        )
        assertEquals(listOf("new", "old"), list.map { it.id })
    }

    @Test
    fun `one course can generate blocks for multiple slots`() {
        val multiSlotCourse = Course(
            id = "multi",
            name = "多时段课程",
            teacher = "默认老师",
            slots = listOf(
                CourseSlot(
                    id = "wed",
                    weekdays = listOf(3),
                    startPeriod = 1,
                    endPeriod = 2,
                    startWeek = 1,
                    endWeek = 18,
                    room = "A101",
                    teacher = "甲老师"
                ),
                CourseSlot(
                    id = "fri",
                    weekdays = listOf(5),
                    startPeriod = 9,
                    endPeriod = 10,
                    startWeek = 1,
                    endWeek = 18,
                    parity = WeekParity.EVEN,
                    room = "B202"
                )
            )
        )
        val multi = data.copy(courses = listOf(multiSlotCourse))
        val wednesday = ScheduleEngine.agendaFor(multi, LocalDate.parse("2026-11-25"))
        val friday = ScheduleEngine.agendaFor(multi, LocalDate.parse("2026-11-27"))
        assertEquals(1, wednesday.blocks.count { it.title == "多时段课程" })
        assertEquals("A101 · 甲老师", wednesday.blocks.first { it.title == "多时段课程" }.subtitle)
        assertEquals(1, friday.blocks.count { it.title == "多时段课程" })
        assertEquals("B202 · 默认老师", friday.blocks.first { it.title == "多时段课程" }.subtitle)
    }

    @Test
    fun `urgency thresholds include exactly the configured window`() {
        val now = LocalDateTime.parse("2026-11-27T11:00:00")
        val dueSoon = Assignment(
            id = "soon",
            title = "临近作业",
            dueDateIso = "2026-11-27",
            dueMinute = 22 * 60
        )
        val dueLater = dueSoon.copy(
            id = "later",
            dueDateIso = "2026-11-28",
            dueMinute = 0
        )
        assertTrue(ScheduleEngine.isAssignmentUrgent(dueSoon, now, 12))
        assertTrue(!ScheduleEngine.isAssignmentUrgent(dueLater, now, 12))

        val examSoon = Exam(
            id = "soon",
            title = "临近考试",
            dateIso = "2026-11-28",
            startMinute = 22 * 60,
            endMinute = 23 * 60
        )
        val examLater = examSoon.copy(id = "later", dateIso = "2026-11-29", startMinute = 0)
        assertTrue(ScheduleEngine.isExamUrgent(examSoon, now, 36))
        assertTrue(!ScheduleEngine.isExamUrgent(examLater, now, 36))
    }

    @Test
    fun `countdown formats days hours minutes`() {
        val value = ScheduleEngine.formatDayCountdown(
            LocalDateTime.parse("2026-11-29T12:00:00"),
            LocalDateTime.parse("2026-11-27T21:40:00")
        )
        assertEquals("01天14时20分", value)
    }

    @Test
    fun `countdown under one day uses chinese units when enabled`() {
        val target = LocalDateTime.parse("2026-11-27T13:30:40")
        val now = LocalDateTime.parse("2026-11-27T00:00:00")
        val display = ScheduleEngine.countdownDisplay(
            target,
            now,
            useChineseUnits = true
        )
        assertEquals("13时30分40秒", display.value)
        assertEquals("", display.unitLabel)
    }

    @Test
    fun `countdown under one day always includes seconds`() {
        val display = ScheduleEngine.countdownDisplay(
            LocalDateTime.parse("2026-11-27T11:00:03"),
            LocalDateTime.parse("2026-11-27T11:00:00")
        )
        assertEquals("00:00:03", display.value)
        assertEquals("时 : 分 : 秒", display.unitLabel)
    }

    @Test
    fun `countdown over one day includes seconds only when enabled`() {
        val target = LocalDateTime.parse("2026-11-29T12:00:00")
        val now = LocalDateTime.parse("2026-11-27T21:40:00")
        assertEquals("01天14时20分", ScheduleEngine.formatDayCountdown(target, now))
        assertEquals(
            "01天14时20分00秒",
            ScheduleEngine.formatDayCountdown(target, now, showSecondsForLong = true)
        )
        assertEquals("01天00时00分", ScheduleEngine.formatDayCountdown(
            LocalDateTime.parse("2026-11-28T21:40:00"),
            now
        ))
    }

    @Test
    fun `same deadline urgency follows notice level ranking`() {
        val now = LocalDateTime.parse("2026-11-26T10:00:00")
        val assignment = Assignment(
            id = "assignment",
            title = "作业",
            dueDateIso = "2026-11-27",
            dueMinute = 12 * 60
        )
        val exam = Exam(
            id = "exam",
            title = "考试",
            dateIso = "2026-11-27",
            startMinute = 12 * 60,
            endMinute = 13 * 60
        )
        fun notice(level: Int) = Notice(
            id = "notice-$level",
            title = "通知",
            summary = "",
            deadlineDateIso = "2026-11-27",
            deadlineMinute = 12 * 60,
            urgencyLevel = level
        )

        val withoutExam = LumenData(assignments = listOf(assignment))
        assertEquals(
            UrgentModule.ASSIGNMENT,
            ScheduleEngine.mostUrgentItem(
                withoutExam.copy(notices = listOf(notice(1))), now
            )?.module
        )
        assertEquals(
            UrgentModule.NOTICE,
            ScheduleEngine.mostUrgentItem(
                withoutExam.copy(notices = listOf(notice(2))), now
            )?.module
        )
        assertEquals(
            UrgentModule.NOTICE,
            ScheduleEngine.mostUrgentItem(
                withoutExam.copy(notices = listOf(notice(3))), now
            )?.module
        )

        val withExam = LumenData(assignments = listOf(assignment), exams = listOf(exam))
        assertEquals(
            UrgentModule.EXAM,
            ScheduleEngine.mostUrgentItem(
                withExam.copy(notices = listOf(notice(2))), now
            )?.module
        )
        assertEquals(
            UrgentModule.NOTICE,
            ScheduleEngine.mostUrgentItem(
                withExam.copy(notices = listOf(notice(3))), now
            )?.module
        )

        val earlierNotice = notice(1).copy(
            id = "early",
            deadlineDateIso = "2026-11-27",
            deadlineMinute = 11 * 60
        )
        assertEquals(
            UrgentModule.NOTICE,
            ScheduleEngine.mostUrgentItem(
                withExam.copy(notices = listOf(earlierNotice)), now
            )?.module
        )
    }
}
