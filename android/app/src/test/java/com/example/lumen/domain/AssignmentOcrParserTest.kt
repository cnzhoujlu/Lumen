package com.example.lumen.domain

import com.example.lumen.data.model.Course
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

class AssignmentOcrParserTest {

    private val now = LocalDateTime.parse("2026-11-27T12:00:00")
    private val math = Course(
        id = "course-math",
        name = "高等数学",
        teacher = "张老师",
        room = "教三201"
    )
    private val english = Course(
        id = "course-english",
        name = "大学英语",
        teacher = "李老师",
        room = "外语楼"
    )

    @Test
    fun `explicit deadline wins over countdown and source is detected`() {
        val text = """
            学习通
            作业名称：第三章习题
            课程：高等数学
            截止时间：2026-11-29 23:59
            剩余 2天 03:20:10
        """.trimIndent()

        val draft = AssignmentOcrParser.parse(text, listOf(math, english), now)

        assertNotNull(draft)
        assertEquals("第三章习题", draft!!.title)
        assertEquals("course-math", draft.courseId)
        assertEquals("高等数学", draft.courseName)
        assertEquals("2026-11-29", draft.dueDate.toString())
        assertEquals(23 * 60 + 59, draft.dueMinute)
        assertEquals("学习通", draft.sourcePlatform)
        assertEquals("com.chaoxing.mobile", draft.sourcePackage)
        assertFalse(draft.usedCountdown)
    }

    @Test
    fun `countdown is converted to a local deadline`() {
        val text = """
            作业：英语作文
            课程：大学英语
            剩余 1天 2小时 30分 15秒
        """.trimIndent()

        val draft = AssignmentOcrParser.parse(text, listOf(math, english), now)

        assertNotNull(draft)
        assertEquals("英语作文", draft!!.title)
        assertEquals("大学英语", draft.courseName)
        assertEquals(
            "2026-11-28T14:30:15",
            draft.dueDate.atTime(
                draft.dueMinute / 60,
                draft.dueMinute % 60,
                draft.dueSecond
            ).toString()
        )
        assertTrue(draft.usedCountdown)
    }

    @Test
    fun `clock countdown is supported`() {
        val text = """
            学习通
            作业名称：实验报告
            截止倒计时 00:45:30
        """.trimIndent()

        val draft = AssignmentOcrParser.parse(text, listOf(math), now)
        assertNotNull(draft)
        assertEquals("实验报告", draft!!.title)
        assertEquals(12 * 60 + 45, draft.dueMinute)
    }

    @Test
    fun `labels and values on separate OCR lines are handled`() {
        val text = """
            学习通
            作业详情
            作业名称
            第三章习题
            课程
            线性代数
            截止时间
            2026-11-29 23:59
            剩余 2天03:20:10
        """.trimIndent()

        val draft = AssignmentOcrParser.parse(text, emptyList(), now)
        assertNotNull(draft)
        assertEquals("第三章习题", draft!!.title)
        assertEquals("线性代数", draft.courseName)
        assertEquals("学习通", draft.sourcePlatform)
    }

    @Test
    fun `returns null when no date or countdown exists`() {
        assertEquals(
            null,
            AssignmentOcrParser.parse("作业名称：第三章习题\n课程：高等数学", listOf(math), now)
        )
    }
}
