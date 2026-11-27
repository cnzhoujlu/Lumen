package com.example.lumen.domain

import com.example.lumen.data.model.Course
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime

data class AssignmentOcrDraft(
    val title: String,
    val courseId: String?,
    val courseName: String,
    val dueDate: LocalDate,
    val dueMinute: Int,
    val dueSecond: Int,
    val sourcePlatform: String,
    val sourcePackage: String,
    val rawText: String,
    val usedCountdown: Boolean,
    val confidence: Int
)

object AssignmentOcrParser {

    private data class SourceInfo(val label: String, val packageName: String, val keywords: List<String>)

    private val sources = listOf(
        SourceInfo("学习通", "com.chaoxing.mobile", listOf("学习通", "超星", "chaoxing")),
        SourceInfo("雨课堂", "com.yuketang.yuketang", listOf("雨课堂", "yuketang")),
        SourceInfo("微信", "com.tencent.mm", listOf("微信", "wechat")),
        SourceInfo("QQ", "com.tencent.mobileqq", listOf("QQ", "腾讯QQ")),
        SourceInfo("钉钉", "com.alibaba.android.rimet", listOf("钉钉", "dingtalk")),
        SourceInfo("企业微信", "com.tencent.wework", listOf("企业微信", "wework")),
        SourceInfo("WPS", "cn.wps.moffice_eng", listOf("WPS", "wps")),
        SourceInfo("豆包", "com.larus.nova", listOf("豆包", "doubao")),
        SourceInfo("Workbuddy", "", listOf("Workbuddy", "workbuddy")),
        SourceInfo("Pace", "", listOf("Pace", "pace"))
    )

    private val countdownDay = Regex(
        """(?:剩余|还剩|倒计时|距离截止)[^\d]{0,8}(\d+)\s*天\s*(\d{1,2})\s*(?:小时|时|[:：])\s*(\d{1,2})\s*(?:分钟|分|[:：])?\s*(\d{1,2})?\s*秒?""",
        RegexOption.IGNORE_CASE
    )
    private val countdownClock = Regex(
        """(?:剩余|还剩|倒计时|距离截止)[^\d]{0,8}(\d{1,2})\s*[:：]\s*(\d{2})\s*[:：]\s*(\d{2})""",
        RegexOption.IGNORE_CASE
    )
    private val countdownWords = Regex(
        """(?:剩余|还剩|倒计时|距离截止)[^\d]{0,8}(?:(\d+)\s*天)?\s*(?:(\d{1,2})\s*小时)?\s*(?:(\d{1,2})\s*分)?\s*(?:(\d{1,2})\s*秒)?""",
        RegexOption.IGNORE_CASE
    )
    private val labelledLine = Regex("""^(?:作业名称|作业标题|任务名称|标题|作业)[:：]\s*(.+)$""")
    private val courseLine = Regex("""(?:所属课程|课程名称|课程)[:：]\s*(.+)$""")
    private val titleLabels = listOf("作业名称", "作业标题", "任务名称", "标题")
    private val courseLabels = listOf("课程", "课程名称", "所属课程")
    private val metadataLabels = titleLabels + courseLabels + listOf("截止时间", "剩余", "倒计时")
    private val deadlineWord = Regex("""截止|提交|截止时间|DDL|ddl|due""")
    private val dateHint = Regex(
        """20\d{2}\s*[年./-]|\d{1,2}\s*月\s*\d{1,2}\s*日?|\d{1,2}\s*[/.]\s*\d{1,2}|今天|明天|后天|本周|下周"""
    )

    fun parse(
        text: String,
        courses: List<Course>,
        now: LocalDateTime = LocalDateTime.now()
    ): AssignmentOcrDraft? {
        val normalized = text
            .replace('\u3000', ' ')
            .replace("：", ":")
            .replace(Regex("""[ \t]+"""), " ")
            .trim()
        if (normalized.isBlank()) return null

        val lines = normalized.lines().map { it.trim() }.filter { it.isNotBlank() }
        val source = detectSource(normalized)
        val course = detectCourse(normalized, courses)
        val counted = detectCountdown(normalized, now)
        val directDeadline = detectDeadline(normalized, now)
        val deadline = directDeadline ?: counted?.first
        if (deadline == null) return null

        val title = detectTitle(lines, course?.name.orEmpty())
        val courseName = course?.name ?: detectCourseName(lines)
        val confidence = listOf(
            title.isNotBlank() && title != "截图作业",
            course != null || courseName.isNotBlank(),
            counted != null || directDeadline != null,
            source.label != "截图"
        ).count { it } * 25

        return AssignmentOcrDraft(
            title = title.ifBlank { "截图作业" },
            courseId = course?.id,
            courseName = courseName,
            dueDate = deadline.toLocalDate(),
            dueMinute = deadline.hour * 60 + deadline.minute,
            dueSecond = deadline.second,
            sourcePlatform = source.label,
            sourcePackage = source.packageName,
            rawText = normalized,
            usedCountdown = directDeadline == null,
            confidence = confidence
        )
    }

    private fun detectSource(text: String): SourceInfo =
        sources.firstOrNull { source -> source.keywords.any { text.contains(it, ignoreCase = true) } }
            ?: SourceInfo("截图", "", emptyList())

    private fun detectCourse(text: String, courses: List<Course>): Course? =
        courses
            .filter { it.name.isNotBlank() && text.contains(it.name, ignoreCase = true) }
            .maxByOrNull { it.name.length }

    private fun detectCourseName(lines: List<String>): String {
        valueAfterLabel(lines, courseLabels)?.let { return cleanTitle(it, "") }
        return lines
            .mapNotNull { line -> courseLine.find(line.trim())?.groupValues?.get(1) }
            .firstOrNull()
            ?.trim()
            ?.trim('-', '·', ':', ' ', '，', ',')
            ?.take(40)
            .orEmpty()
    }

    private fun detectCountdown(text: String, now: LocalDateTime): Pair<LocalDateTime, Boolean>? {
        countdownDay.find(text)?.let { match ->
            val days = match.groupValues[1].toLongOrNull() ?: 0L
            val hours = match.groupValues[2].toLongOrNull() ?: 0L
            val minutes = match.groupValues[3].toLongOrNull() ?: 0L
            val seconds = match.groupValues[4].toLongOrNull() ?: 0L
            return now.plusDays(days).plusHours(hours).plusMinutes(minutes).plusSeconds(seconds) to true
        }
        countdownClock.find(text)?.let { match ->
            val hours = match.groupValues[1].toLongOrNull() ?: 0L
            val minutes = match.groupValues[2].toLongOrNull() ?: 0L
            val seconds = match.groupValues[3].toLongOrNull() ?: 0L
            return now.plusHours(hours).plusMinutes(minutes).plusSeconds(seconds) to true
        }
        countdownWords.find(text)?.let { match ->
            val groups = match.groupValues.drop(1)
            if (groups.any { it.isNotBlank() }) {
                val days = groups.getOrNull(0)?.toLongOrNull() ?: 0L
                val hours = groups.getOrNull(1)?.toLongOrNull() ?: 0L
                val minutes = groups.getOrNull(2)?.toLongOrNull() ?: 0L
                val seconds = groups.getOrNull(3)?.toLongOrNull() ?: 0L
                if (days + hours + minutes + seconds > 0) {
                    return now.plusDays(days).plusHours(hours).plusMinutes(minutes)
                        .plusSeconds(seconds) to true
                }
            }
        }
        return null
    }

    private fun detectDeadline(text: String, now: LocalDateTime): LocalDateTime? {
        if (!dateHint.containsMatchIn(text)) return null
        val parsed = ReminderTextParser.parse(text, now)
            .filter { it.date >= now.toLocalDate().minusDays(1) }
            .minByOrNull { it.date.atTime(it.minute / 60, it.minute % 60) }
        if (parsed != null) {
            return parsed.date.atTime(parsed.minute / 60, parsed.minute % 60)
        }

        val fullDate = Regex(
            """(20\d{2})\s*[年./-]\s*(\d{1,2})\s*[月./-]\s*(\d{1,2})\s*日?\s*(\d{1,2})?\s*[:：]\s*(\d{2})?"""
        ).find(text)
        if (fullDate != null) {
            return runCatching {
                val date = LocalDate.of(
                    fullDate.groupValues[1].toInt(),
                    fullDate.groupValues[2].toInt(),
                    fullDate.groupValues[3].toInt()
                )
                val hour = fullDate.groupValues[4].toIntOrNull() ?: 23
                val minute = fullDate.groupValues[5].toIntOrNull() ?: 59
                LocalDateTime.of(date, LocalTime.of(hour.coerceIn(0, 23), minute.coerceIn(0, 59)))
            }.getOrNull()
        }
        return null
    }

    private fun detectTitle(lines: List<String>, courseName: String): String {
        val cleaned = lines.map { it.trim().trim('•', '·', '-', '—') }.filter { it.isNotBlank() }
        valueAfterLabel(cleaned, titleLabels)?.let { return cleanTitle(it, courseName) }
        cleaned.firstNotNullOfOrNull { line ->
            labelledLine.find(line)?.groupValues?.get(1)
        }?.let { value ->
            return cleanTitle(value, courseName)
        }
        val deadlineIndex = cleaned.indexOfFirst { deadlineWord.containsMatchIn(it) }
        val beforeDeadline = if (deadlineIndex > 0) cleaned.subList(0, deadlineIndex) else cleaned
        for (line in beforeDeadline.asReversed()) {
            if (isMetadata(line, courseName)) continue
            val candidate = cleanTitle(
                line.replace(Regex("""^(?:作业|任务|提交)[:：\s]*"""), ""),
                courseName
            )
            if (candidate.length in 2..60) return candidate
        }
        for (line in cleaned) {
            if (isMetadata(line, courseName)) continue
            val candidate = cleanTitle(line, courseName)
            if (candidate.length in 2..60) return candidate
        }
        return ""
    }

    private fun valueAfterLabel(lines: List<String>, labels: List<String>): String? {
        lines.forEachIndexed { index, raw ->
            val line = raw.trim()
            val colon = line.indexOfFirst { it == ':' || it == '：' }
            val label = if (colon >= 0) line.substring(0, colon).trim() else line.trim()
            if (label in labels) {
                val sameLine = if (colon >= 0) line.substring(colon + 1).trim() else ""
                if (sameLine.isNotBlank()) return sameLine
                val next = lines.getOrNull(index + 1)?.trim()
                if (!next.isNullOrBlank() && next !in metadataLabels) return next
            }
        }
        return null
    }

    private fun isMetadata(line: String, courseName: String): Boolean {
        if (line.length > 70) return false
        if (line.trim().trim(':', '：') in metadataLabels) return true
        if (courseName.isNotBlank() && line.contains(courseName)) return true
        if (deadlineWord.containsMatchIn(line)) return true
        if (line.matches(Regex("""^[\d\s:./年月日天小时分秒剩余]+$"""))) return true
        if (line.contains("已提交") || line.contains("未提交") || line.contains("已交")) return true
        if (line.contains("附件") || line.contains("字数") || line.contains("要求")) return true
        if (sources.any { source -> source.keywords.any { line.contains(it, ignoreCase = true) } }) return true
        if (line.contains("第 ") && line.contains("周")) return true
        if (line.length < 2) return true
        return false
    }

    private fun cleanTitle(raw: String, courseName: String): String {
        var title = raw
            .replace(Regex("""\s+"""), " ")
            .replace(Regex("""^(?:作业名称|作业标题|任务名称|标题|课程名称|课程|所属课程)[:：\s]*"""), "")
            .trim()
            .trim(':', '：', '-', '—', '·', ' ', '，', ',')
        if (courseName.isNotBlank() && title.startsWith(courseName)) {
            title = title.removePrefix(courseName).trim(':', '：', '-', ' ', '·')
        }
        title = title.replace(Regex("""\s*(?:截止|提交|剩余|倒计时).*$"""), "").trim()
        return title.take(80)
    }
}
