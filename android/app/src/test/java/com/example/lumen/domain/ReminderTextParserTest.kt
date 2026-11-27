package com.example.lumen.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

class ReminderTextParserTest {

    private val now = LocalDateTime.parse("2026-11-26T10:00:00")

    @Test
    fun `parses multiple notices from paragraphs`() {
        val text = """
            【教务处】关于2026-2027学年第一学期选课的通知
            选课时间：2026年11月27日12:00至11月30日18:00。请按时选课。

            各位同学：
            《高等数学》期中考试定于11月28日（周五）上午9:00-11:00在教三201举行。
            作业提交截止时间为11月27日23:59。
        """.trimIndent()

        val items = ReminderTextParser.parse(text, now)
        println("MULTI=$items")

        assertEquals(3, items.size)
        assertTrue(items.any { it.date.toString() == "2026-11-30" && it.minute == 18 * 60 })
        assertTrue(items.any { it.date.toString() == "2026-11-28" && it.minute == 9 * 60 })
        assertTrue(items.any { it.date.toString() == "2026-11-27" && it.minute == 23 * 60 + 59 })
        assertTrue(items.any { it.title.contains("选课") })
    }

    @Test
    fun `parses relative date and next week`() {
        val text = """
            明天中午12:00前完成英语六级报名。
            下周一上午9点 计算机组成原理考试。
        """.trimIndent()

        val items = ReminderTextParser.parse(text, now)
        println("RELATIVE=$items")

        assertEquals(2, items.size)
        assertTrue(items.any { it.date.toString() == "2026-11-27" && it.minute == 12 * 60 })
        assertTrue(items.any { it.date.toString() == "2026-11-30" && it.minute == 9 * 60 })
    }

    @Test
    fun `parses a labelled deadline split across lines`() {
        val text = """
            截止时间：
            11月27日 23:59
        """.trimIndent()

        val items = ReminderTextParser.parse(text, now)
        println("SPLIT=$items")

        assertEquals(1, items.size)
        assertEquals("2026-11-27", items.single().date.toString())
        assertEquals(23 * 60 + 59, items.single().minute)
    }

    @Test
    fun `parses slash date and full width punctuation`() {
        val text = "请于12/01 18:00前完成翻译作业。"
        val items = ReminderTextParser.parse(text, now)
        assertEquals(1, items.size)
        assertEquals("2026-12-01", items.single().date.toString())
        assertEquals(18 * 60, items.single().minute)
    }

    @Test
    fun `returns empty when there is no recognizable date`() {
        assertTrue(ReminderTextParser.parse("请大家注意查看教务通知。", now).isEmpty())
    }
}
