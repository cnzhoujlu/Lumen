package com.example.lumen.data

import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.CourseSlot
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.WeekParity
import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test

class CourseMigrationTest {

    @Test
    fun `legacy duplicate courses become one course with all slots`() {
        val primary = Course(
            id = "c1",
            name = "人工智能引论B",
            teacher = "魏老师",
            room = "实验室",
            weekdays = listOf(3),
            startPeriod = 3,
            endPeriod = 4,
            startWeek = 12,
            endWeek = 15,
            parity = WeekParity.EVEN,
            colorKey = "violet",
            createdAt = 100
        )
        val duplicate = Course(
            id = "c2",
            name = " 人工智能引论B ",
            teacher = "",
            room = "阶梯教室",
            weekdays = listOf(5),
            startPeriod = 1,
            endPeriod = 2,
            startWeek = 12,
            endWeek = 15,
            parity = WeekParity.ALL,
            colorKey = "blue",
            createdAt = 200
        )
        val data = LumenData(
            schemaVersion = 1,
            courses = listOf(primary, duplicate),
            assignments = listOf(
                Assignment(
                    id = "a1",
                    title = "作业",
                    courseId = "c2",
                    courseName = "人工智能引论B",
                    dueDateIso = "2026-12-01",
                    dueMinute = 600
                )
            ),
            exams = listOf(
                Exam(
                    id = "e1",
                    title = "考试",
                    courseId = "c1",
                    courseName = "人工智能引论B",
                    dateIso = "2026-12-05",
                    startMinute = 540,
                    endMinute = 600
                )
            )
        )

        val migrated = CourseMigration.migrate(data)

        assertEquals(2, migrated.schemaVersion)
        assertEquals(1, migrated.courses.size)
        val merged = migrated.courses.single()
        assertEquals("c1", merged.id)
        assertEquals("魏老师", merged.teacher)
        assertEquals(2, merged.slots.size)
        assertTrue(merged.slots.any { it.weekdays == listOf(3) && it.room == "实验室" })
        assertTrue(merged.slots.any { it.weekdays == listOf(5) && it.room == "阶梯教室" })
        assertEquals("c1", migrated.assignments.single().courseId)
        assertEquals("c1", migrated.exams.single().courseId)
        assertEquals(emptyList<Int>(), merged.weekdays)
        assertEquals("", merged.room)
    }

    @Test
    fun `identical slots are de-duplicated`() {
        val a = Course(
            id = "a",
            name = "同一门课",
            weekdays = listOf(3),
            startPeriod = 1,
            endPeriod = 2,
            startWeek = 1,
            endWeek = 8
        )
        val b = a.copy(id = "b", colorKey = "mint")
        val migrated = CourseMigration.migrate(LumenData(schemaVersion = 1, courses = listOf(a, b)))
        assertEquals(1, migrated.courses.size)
        assertEquals(1, migrated.courses.single().slots.size)
    }

    @Test
    fun `already migrated courses do not change`() {
        val course = Course(
            id = "a",
            name = "高数",
            slots = listOf(
                CourseSlot(
                    id = "s1",
                    weekdays = listOf(1),
                    startPeriod = 1,
                    endPeriod = 2,
                    startWeek = 1,
                    endWeek = 16
                )
            )
        )
        val data = LumenData(schemaVersion = 2, courses = listOf(course))
        assertEquals(data, CourseMigration.migrate(data))
    }
}
