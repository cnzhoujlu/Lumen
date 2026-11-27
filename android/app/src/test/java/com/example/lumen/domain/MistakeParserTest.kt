package com.example.lumen.domain

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

class MistakeParserTest {

    @Test
    fun `parses choice questions and options`() {
        val parsed = MistakeParser.parse(
            """
            1. 下列哪个是质数？
            A. 4
            B. 6
            C. 7
            D. 9
            答案：C
            """.trimIndent()
        )
        assertEquals("CHOICE", parsed.type)
        assertEquals(4, parsed.options.size)
        assertEquals("C", parsed.answer)
        assertTrue(MistakeParser.isCorrect("CHOICE", "C", "C"))
        assertFalse(MistakeParser.isCorrect("CHOICE", "C", "A"))
    }

    @Test
    fun `parses OCR text with compact answer and options`() {
        val parsed = MistakeParser.parse(
            "1.下列哪个是质数?\nA. 4\nB. 6\nC.7\nD. 9\n答案:C\n解析:7只能被1和它本身整除。"
        )
        assertEquals("CHOICE", parsed.type)
        assertEquals("C", parsed.answer)
        assertEquals(4, parsed.options.size)
    }

    @Test
    fun `parses judgment and fill questions`() {
        val judge = MistakeParser.parse("判断题：地球是圆的。\n答案：正确")
        assertEquals("JUDGE", judge.type)
        assertTrue(MistakeParser.isCorrect("JUDGE", "正确", "对"))
        assertFalse(MistakeParser.isCorrect("JUDGE", "正确", "错误"))

        val fill = MistakeParser.parse("填空题：水的化学式是____。\n答案：H2O")
        assertEquals("FILL", fill.type)
        assertTrue(MistakeParser.isCorrect("FILL", "H2O", "h2o"))
        assertFalse(MistakeParser.isCorrect("FILL", "H2O", "CO2"))
    }
}
