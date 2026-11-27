package com.example.lumen.domain

import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.CourseSlot
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.ScheduleItem
import org.junit.Assert.assertEquals
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertSame
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

class DeveloperPreviewTest {

    private val base = LumenData(
        courses = listOf(
            Course(
                id = "c1",
                name = "高等数学",
                teacher = "王老师",
                slots = listOf(
                    CourseSlot(
                        id = "s1",
                        weekdays = listOf(1, 3),
                        room = "A101",
                        teacher = "李老师"
                    )
                )
            )
        ),
        schedules = listOf(
            ScheduleItem(
                id = "schedule-real",
                title = "真实日程",
                dateIso = "2026-11-27",
                startMinute = 600,
                endMinute = 660
            )
        ),
        assignments = listOf(
            Assignment(
                id = "assignment-real",
                title = "真实作业",
                dueDateIso = "2026-12-01",
                dueMinute = 600
            )
        ),
        exams = listOf(
            Exam(
                id = "exam-real",
                title = "真实考试",
                dateIso = "2026-12-02",
                startMinute = 600,
                endMinute = 720
            )
        ),
        notices = listOf(Notice(id = "notice-real", title = "真实通知", summary = "真实内容"))
    )

    @Test
    fun `at least sixty pseudonyms are available`() {
        assertTrue(DeveloperPreviewData.pseudonyms.size >= 60)
        assertEquals(
            DeveloperPreviewData.pseudonyms.size,
            DeveloperPreviewData.pseudonyms.toSet().size
        )
    }

    @Test
    fun `no options leaves data untouched`() {
        val result = DeveloperPreviewData.build(base, DeveloperPreviewOptions())
        assertSame(base, result)
    }

    @Test
    fun `anonymizes teachers but preserves course and room information`() {
        val result = DeveloperPreviewData.build(
            base,
            DeveloperPreviewOptions(anonymizeTeachers = true),
            LocalDateTime.of(2026, 11, 27, 10, 0)
        )
        val course = result.courses.single()
        assertEquals("高等数学", course.name)
        assertEquals("A101", course.slots.single().room)
        assertEquals(listOf(1, 3), course.slots.single().weekdays)
        assertTrue(course.teacher in DeveloperPreviewData.pseudonyms)
        assertTrue(course.slots.single().teacher in DeveloperPreviewData.pseudonyms)
        assertNotEquals("王老师", course.teacher)
        assertNotEquals("李老师", course.slots.single().teacher)
        assertEquals("王老师", base.courses.single().teacher)
    }

    @Test
    fun `fills demo rows without removing originals`() {
        val now = LocalDateTime.of(2026, 11, 27, 10, 0)
        val result = DeveloperPreviewData.build(
            base,
            DeveloperPreviewOptions(
                fillSchedules = true,
                fillAssignments = true,
                fillExams = true,
                fillNotices = true
            ),
            now
        )
        assertEquals(base.schedules.size + 3, result.schedules.size)
        assertEquals(base.assignments.size + 8, result.assignments.size)
        assertEquals(base.exams.size + 6, result.exams.size)
        assertEquals(base.notices.size + 7, result.notices.size)
        assertTrue(result.schedules.any { it.id == "schedule-real" })
        assertTrue(result.assignments.any { it.id == "assignment-real" })
        assertTrue(result.exams.any { it.id == "exam-real" })
        assertTrue(result.notices.any { it.id == "notice-real" })
        assertTrue(result.assignments.filter { it.id.startsWith("dev-") }.all { it.dueDateIso > "2026-11-27" })
    }
}
