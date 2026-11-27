package com.example.lumen.domain

data class ParsedMistake(
    val type: String,
    val stem: String,
    val options: List<String>,
    val answer: String
)

object MistakeParser {
    private val optionLine = Regex("""^\s*([A-Fa-f])[.、:：)]\s*(.+)$""")
    private val answerLine = Regex(
        """(?:正确答案|答案|Answer|answer)[:：]\s*(.+)$""",
        RegexOption.MULTILINE
    )

    fun parse(text: String): ParsedMistake {
        val normalized = text
            .replace('\u3000', ' ')
            .replace("：", ":")
            .trim()
        if (normalized.isBlank()) return ParsedMistake("OTHER", "", emptyList(), "")

        val lines = normalized.lines().map { it.trim() }.filter { it.isNotBlank() }
        val options = lines.mapNotNull { line ->
            optionLine.find(line)?.let { match ->
                "${match.groupValues[1].uppercase()}. ${match.groupValues[2].trim()}"
            }
        }.distinct()
        val answer = answerLine.find(normalized)?.groupValues?.get(1)
            ?.lineSequence()?.firstOrNull()?.trim()
            ?.take(80)
            .orEmpty()

        val firstOptionIndex = lines.indexOfFirst { optionLine.matches(it) }
        val stemEnd = if (firstOptionIndex > 0) firstOptionIndex else lines.size
        val stem = lines.take(stemEnd)
            .filterNot { answerLine.containsMatchIn(it) }
            .joinToString("\n")
            .trim()
            .take(1200)

        val type = when {
            options.size >= 2 -> "CHOICE"
            stem.contains("判断") || normalized.contains("判断题") -> "JUDGE"
            stem.contains("填空") || stem.contains("____") || stem.contains("＿＿") ||
                stem.contains("（ ）") || stem.contains("( )") -> "FILL"
            else -> "OTHER"
        }
        return ParsedMistake(type, stem, options, answer)
    }

    fun typeLabel(type: String): String = when (type) {
        "CHOICE" -> "选择题"
        "FILL" -> "填空题"
        "JUDGE" -> "判断题"
        else -> "其他"
    }

    fun isCorrect(type: String, correctAnswer: String, givenAnswer: String): Boolean {
        if (type == "JUDGE") {
            val correctRaw = correctAnswer.trim().lowercase()
            val givenRaw = givenAnswer.trim().lowercase()
            if (correctRaw.isBlank() || givenRaw.isBlank()) return false
            val trueWords = setOf("对", "正确", "√", "t", "true", "是", "yes")
            val falseWords = setOf("错", "错误", "×", "x", "f", "false", "否", "no")
            val correctTrue = correctRaw in trueWords || trueWords.any { correctRaw.contains(it) }
            val givenTrue = givenRaw in trueWords || trueWords.any { givenRaw.contains(it) }
            val correctFalse = correctRaw in falseWords || falseWords.any { correctRaw.contains(it) }
            val givenFalse = givenRaw in falseWords || falseWords.any { givenRaw.contains(it) }
            return (correctTrue && givenTrue) || (correctFalse && givenFalse)
        }
        val correct = normalize(correctAnswer)
        val given = normalize(givenAnswer)
        if (correct.isBlank() || given.isBlank()) return false
        return when (type) {
            "CHOICE" -> {
                val correctLetter = correct.firstOrNull { it in 'a'..'z' || it in 'A'..'Z' }
                    ?.uppercaseChar()
                val givenLetter = given.firstOrNull { it in 'a'..'z' || it in 'A'..'Z' }
                    ?.uppercaseChar()
                correctLetter != null && correctLetter == givenLetter
            }
            else -> correct == given
        }
    }

    private fun normalize(value: String): String =
        value.lowercase()
            .replace(Regex("""[\s\p{Punct}，。；：、！？（）【】《》“”‘’]"""), "")
            .trim()
}
