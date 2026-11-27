package com.example.lumen.domain

import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.temporal.TemporalAdjusters
import kotlin.math.max

data class ParsedReminder(
    val title: String,
    val summary: String,
    val date: LocalDate,
    val minute: Int,
    val matchedText: String = ""
)

/**
 * Deterministic, on-device notification text parser. No AI/network involved.
 *
 * It looks for explicit dates, relative Chinese dates ("明天中午", "下周一"),
 * weekday expressions, and date/time ranges. When a range describes a deadline
 * it picks the end; when it describes an exam/start it picks the start.
 */
object ReminderTextParser {

    private val fullDate = Regex(
        """(20\d{2})\s*[年./-]\s*(\d{1,2})\s*[月./-]\s*(\d{1,2})\s*日?"""
    )
    private val monthDay = Regex(
        """(?<!\d)(\d{1,2})\s*月\s*(\d{1,2})\s*日"""
    )
    private val slashDate = Regex(
        """(?<!\d)(\d{1,2})[/.](\d{1,2})(?!\d)"""
    )
    private val relativeDate = Regex("""(大后天|后天|明晚|今晚|明天|明日|今天|今日)""")
    private val weekDate = Regex("""(本周|这周|下周)([一二三四五六日天])""")
    private val timeRange = Regex(
        """(\d{1,2})\s*[:：]\s*(\d{2})\s*[-~至到—]\s*(\d{1,2})\s*[:：]\s*(\d{2})"""
    )
    private val singleTime = Regex("""(\d{1,2})\s*[:：]\s*(\d{2})""")
    private val pointTime = Regex("""(\d{1,2})\s*点(?:\s*(半|(\d{1,2})\s*分?))?""")
    private val periodWord = Regex("""上午|下午|晚上|中午|凌晨|傍晚""")
    private val deadlineWords = Regex("""截止|截至|提交|报名|选课|缴费|结束|前完成|之前|deadline|ddl""", RegexOption.IGNORE_CASE)
    private val examWords = Regex("""考试|测试|考核|开考|笔试|面试""")
    private val genericTitles = setOf(
        "通知", "提醒", "各位同学", "同学们", "时间", "地点", "注意事项",
        "选课时间", "考试时间", "截止时间", "报名时间", "截止日期"
    )

    fun parse(text: String, now: LocalDateTime = LocalDateTime.now()): List<ParsedReminder> {
        if (text.isBlank()) return emptyList()
        val normalized = normalize(text)
        val blocks = normalized.split(Regex("""\n\s*\n+""")).filter { it.isNotBlank() }
        val results = mutableListOf<ParsedReminder>()

        blocks.forEach { block ->
            val lines = block.lines().map { it.trim() }.filter { it.isNotBlank() }
            if (lines.isEmpty()) return@forEach
            val firstLine = lines.first()
            val headerTitle = if (isHeaderLine(firstLine)) {
                extractTitle(firstLine, "")
            } else {
                ""
            }
            val candidates = buildCandidates(lines)
            val blockSummary = block.replace(Regex("""\s+"""), " ").trim().take(600)
            candidates.forEach { candidate ->
                val matches = findDateTimes(candidate, now)
                if (matches.isEmpty()) return@forEach
                val chosen = chooseDateTime(matches, candidate)
                val title = extractTitle(candidate, headerTitle)
                val summary = if (candidates.size > 1) {
                    candidate.replace(Regex("""\s+"""), " ").trim().take(600)
                } else {
                    blockSummary
                }
                results += ParsedReminder(
                    title = title,
                    summary = summary,
                    date = chosen.date,
                    minute = chosen.minute,
                    matchedText = chosen.raw
                )
            }
        }

        return results
            .distinctBy { Triple(it.title, it.date, it.minute) }
            .sortedWith(compareBy({ it.date }, { it.minute }))
    }

    private fun normalize(text: String): String = text
        .replace('\u3000', ' ')
        .replace("：", ":")
        .replace("；", ";")
        .replace("，", ",")
        .replace("～", "~")
        .replace("—", "-")
        .replace("–", "-")
        .replace(Regex("""[ \t]+"""), " ")

    private fun buildCandidates(lines: List<String>): List<String> {
        val candidates = mutableListOf<String>()
        var index = 0
        while (index < lines.size) {
            val line = lines[index]
            val next = lines.getOrNull(index + 1)
            val combinesNext = !hasDateLike(line) && next != null && hasDateLike(next) &&
                (line.length <= 30 || line.contains("时间") || line.endsWith(":"))
            val combined = if (combinesNext) "$line $next" else line
            combined.split(Regex("""(?<=[。；;])"""))
                .map { it.trim().trim('。', ';', ' ') }
                .filter { it.isNotBlank() }
                .forEach { sentence ->
                    if (hasDateLike(sentence) || hasTimeLike(sentence)) {
                        candidates += sentence
                    }
                }
            index += if (combinesNext) 2 else 1
        }
        return candidates
    }

    private fun hasDateLike(text: String): Boolean =
        fullDate.containsMatchIn(text) ||
            monthDay.containsMatchIn(text) ||
            slashDate.containsMatchIn(text) ||
            relativeDate.containsMatchIn(text) ||
            weekDate.containsMatchIn(text)

    private fun hasTimeLike(text: String): Boolean =
        timeRange.containsMatchIn(text) ||
            singleTime.containsMatchIn(text) ||
            pointTime.containsMatchIn(text) ||
            periodWord.containsMatchIn(text)

    private data class DateMatch(
        val date: LocalDate,
        val minute: Int,
        val index: Int,
        val raw: String
    )

    private fun findDateTimes(text: String, now: LocalDateTime): List<DateMatch> {
        val today = now.toLocalDate()
        val matches = mutableListOf<DateMatch>()
        val occupied = mutableListOf<IntRange>()

        fun add(date: LocalDate, start: Int, end: Int) {
            if (occupied.any { start <= it.last && end >= it.first }) return
            occupied += start..end
            val time = chooseTime(text, start, end)
            matches += DateMatch(date, time.first, start, time.second)
        }

        fullDate.findAll(text).forEach { m ->
            val date = runCatching {
                LocalDate.of(
                    m.groupValues[1].toInt(),
                    m.groupValues[2].toInt(),
                    m.groupValues[3].toInt()
                )
            }.getOrNull() ?: return@forEach
            add(date, m.range.first, m.range.last)
        }
        monthDay.findAll(text).forEach { m ->
            val date = inferMonthDay(today, m.groupValues[1].toInt(), m.groupValues[2].toInt())
                ?: return@forEach
            add(date, m.range.first, m.range.last)
        }
        slashDate.findAll(text).forEach { m ->
            val date = inferMonthDay(today, m.groupValues[1].toInt(), m.groupValues[2].toInt())
                ?: return@forEach
            add(date, m.range.first, m.range.last)
        }
        relativeDate.findAll(text).forEach { m ->
            val offset = when (m.groupValues[1]) {
                "今天", "今日", "今晚" -> 0L
                "明天", "明日", "明晚" -> 1L
                "后天" -> 2L
                "大后天" -> 3L
                else -> 0L
            }
            add(today.plusDays(offset), m.range.first, m.range.last)
        }
        weekDate.findAll(text).forEach { m ->
            val day = when (m.groupValues[2]) {
                "一" -> DayOfWeek.MONDAY
                "二" -> DayOfWeek.TUESDAY
                "三" -> DayOfWeek.WEDNESDAY
                "四" -> DayOfWeek.THURSDAY
                "五" -> DayOfWeek.FRIDAY
                "六" -> DayOfWeek.SATURDAY
                else -> DayOfWeek.SUNDAY
            }
            val date = if (m.groupValues[1] == "下周") {
                val next = today.with(TemporalAdjusters.nextOrSame(day))
                if (next.isAfter(today)) next else next.plusWeeks(1)
            } else {
                today.with(TemporalAdjusters.previousOrSame(day))
            }
            add(date, m.range.first, m.range.last)
        }

        // A time-only deadline such as "截止时间为 23:59" belongs to today.
        if (matches.isEmpty() && hasTimeLike(text) && deadlineWords.containsMatchIn(text)) {
            val time = chooseTime(text, 0, text.length)
            matches += DateMatch(today, time.first, 0, "")
        }

        return matches
    }

    private fun chooseDateTime(matches: List<DateMatch>, text: String): DateMatch {
        val deadline = deadlineWords.containsMatchIn(text)
        val exam = examWords.containsMatchIn(text)
        return when {
            deadline -> matches.maxWithOrNull(
                compareBy<DateMatch> { it.date }.thenBy { it.minute }
            ) ?: matches.first()
            exam -> matches.minWithOrNull(
                compareBy<DateMatch> { it.date }.thenBy { it.minute }
            ) ?: matches.first()
            else -> matches.first()
        }
    }

    /** Returns minute-of-day and the matched time text. */
    private fun chooseTime(text: String, dateStart: Int, dateEnd: Int): Pair<Int, String> {
        val deadline = deadlineWords.containsMatchIn(text)
        val exam = examWords.containsMatchIn(text)
        // Prefer a time immediately after the date ("11月30日18:00"), falling
        // back to a preceding time for formats like "18:00 11月30日".
        val after = text.substring(dateEnd, minOf(text.length, dateEnd + 36))
        val before = text.substring(max(0, dateStart - 24), dateStart)
        val window = if (hasTimeLike(after)) after else before.ifBlank { after }

        timeRange.find(window)?.let { m ->
            val start = toMinute(m.groupValues[1].toInt(), m.groupValues[2].toInt(), window, m.range.first)
            val end = toMinute(m.groupValues[3].toInt(), m.groupValues[4].toInt(), window, m.range.first)
            val chosen = when {
                deadline -> end
                exam -> start
                else -> start
            }
            return chosen to m.value
        }
        singleTime.find(window)?.let { m ->
            return toMinute(m.groupValues[1].toInt(), m.groupValues[2].toInt(), window, m.range.first) to m.value
        }
        pointTime.find(window)?.let { m ->
            val hour = m.groupValues[1].toInt()
            val minute = when {
                m.groupValues[2] == "半" -> 30
                m.groupValues[2].isNotBlank() -> m.groupValues[2].toIntOrNull() ?: 0
                else -> 0
            }
            return toMinute(hour, minute, window, m.range.first) to m.value
        }
        val period = periodWord.find(window)?.value
        val defaultMinute = when {
            window.contains("今晚") || window.contains("明晚") -> 20 * 60
            period == "上午" -> 9 * 60
            period == "中午" -> 12 * 60
            period == "下午" -> 14 * 60
            period == "晚上" || period == "傍晚" -> 19 * 60
            period == "凌晨" -> 0
            else -> 23 * 60 + 59
        }
        return defaultMinute to (period ?: "")
    }

    private fun toMinute(hour: Int, minute: Int, text: String, position: Int): Int {
        var h = hour.coerceIn(0, 23)
        val m = minute.coerceIn(0, 59)
        val period = periodWord.find(text.substring(max(0, position - 8), minOf(text.length, position + 12)))?.value
        when (period) {
            "下午", "晚上", "傍晚" -> if (h in 1..11) h += 12
            "中午" -> if (h in 1..10) h += 12
            "上午", "凌晨" -> if (h == 12) h = 0
        }
        return h * 60 + m
    }

    private fun inferMonthDay(today: LocalDate, month: Int, day: Int): LocalDate? {
        if (month !in 1..12 || day !in 1..31) return null
        var date = runCatching { LocalDate.of(today.year, month, day) }.getOrNull() ?: return null
        if (date.isBefore(today.minusMonths(6))) {
            date = runCatching { LocalDate.of(today.year + 1, month, day) }.getOrNull() ?: date
        }
        return date
    }

    private fun isHeaderLine(line: String): Boolean =
        !hasDateLike(line) && !hasTimeLike(line) && line.length <= 40 &&
            (line.contains("关于") || line.contains("通知") || line.endsWith(":") ||
                line.startsWith("【") || line.startsWith("["))

    private fun extractTitle(text: String, contextTitle: String): String {
        val about = Regex("""关于(.{2,50}?)(?:的)?通知""").find(text)?.groupValues?.get(1)
        if (!about.isNullOrBlank()) return cleanTitle(about) + "通知"

        Regex("""《([^》]{2,30})》""").find(text)?.groupValues?.get(1)?.let {
            return cleanTitle(it)
        }

        val firstLine = text.replace(Regex("""\s+"""), " ").trim()
        val colonIndex = firstLine.indexOf(':')
        if (colonIndex in 2..18) {
            val prefix = firstLine.substring(0, colonIndex).trim()
            val beforeColonIsDigit = prefix.lastOrNull()?.isDigit() == true
            if (!beforeColonIsDigit && prefix.length in 2..18 && prefix !in genericTitles &&
                !prefix.contains("时间") && !prefix.contains("地点")
            ) {
                return cleanTitle(prefix)
            }
        }

        val fromContext = cleanTitle(contextTitle)
        if (fromContext.isNotBlank() && fromContext !in genericTitles) {
            return fromContext.take(32)
        }

        val withoutDates = firstLine
            .replace(fullDate, "")
            .replace(monthDay, "")
            .replace(Regex("""(今天|今日|明天|明日|后天|大后天|今晚|明晚)"""), "")
            .replace(Regex("""(本周|这周|下周)[一二三四五六日天]"""), "")
            .replace(Regex("""\d{1,2}[:：]\d{2}"""), "")
            .replace(Regex("""\d{1,2}\s*点(半|\d{1,2}分?)?"""), "")
            .replace(periodWord, "")
            .replace(Regex("""^[前先，,。；;:\s]+"""), "")
            .replace(Regex("""^完成"""), "")
            .replace(Regex("""[，,。；;:]+"""), " ")
            .trim()
            .replace(Regex("""(?:的)?(?:截止时间为|截止日期为|截止时间|截止日期|截止|时间为|日期为|为)$"""), "")
            .trim()
        return cleanTitle(withoutDates).take(32).ifBlank { "提醒" }
    }

    private fun cleanTitle(text: String): String = text
        .replace(Regex("""^[【\[（(]\s*|\s*[】\]）)]$"""), "")
        .replace(Regex("""^20\d{2}[-—–]20\d{2}学年"""), "")
        .replace(Regex("""^(各位同学|同学们|通知|提醒)[:：\s]*"""), "")
        .replace(Regex("""\s+"""), " ")
        .trim()
}
