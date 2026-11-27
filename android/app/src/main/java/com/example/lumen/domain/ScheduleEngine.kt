package com.example.lumen.domain

import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.EntryKind
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.PeriodSlot
import com.example.lumen.data.model.ScheduleItem
import com.example.lumen.data.model.SemesterConfig
import com.example.lumen.data.model.WeekParity
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.format.DateTimeFormatter
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters
import java.util.Locale
import kotlin.math.abs

data class TimelineBlock(
    val id: String,
    val title: String,
    val subtitle: String,
    val startMinute: Int,
    val endMinute: Int,
    val kind: EntryKind,
    val accentKey: String,
    val sourceLabel: String
)

enum class UrgentModule { ASSIGNMENT, EXAM, NOTICE }

data class UrgentItem(
    val module: UrgentModule,
    val target: LocalDateTime,
    val rank: Int,
    val noticeLevel: Int = 0
)

data class CountdownDisplay(
    val value: String,
    val unitLabel: String
)

data class TimelineDeadline(
    val id: String,
    val title: String,
    val minute: Int,
    val kind: String,
    val sourceLabel: String
)

data class DayAgenda(
    val date: LocalDate,
    val blocks: List<TimelineBlock>,
    val deadlines: List<TimelineDeadline>
) {
    val isEmpty: Boolean get() = blocks.isEmpty() && deadlines.isEmpty()
}

data class HomeAgendaItem(
    val key: String,
    val title: String,
    val detail: String,
    val timeLabel: String,
    val startMinute: Int,
    val endMinute: Int,
    val date: LocalDate,
    val isCurrent: Boolean,
    val kind: EntryKind
) {
    val startsAt: LocalDateTime get() = date.atTime(startMinute / 60, startMinute % 60)
    val endsAt: LocalDateTime get() = date.atTime(endMinute / 60, endMinute % 60)
}

object ScheduleEngine {

    private val weekdayShort = mapOf(
        DayOfWeek.MONDAY to "周一",
        DayOfWeek.TUESDAY to "周二",
        DayOfWeek.WEDNESDAY to "周三",
        DayOfWeek.THURSDAY to "周四",
        DayOfWeek.FRIDAY to "周五",
        DayOfWeek.SATURDAY to "周六",
        DayOfWeek.SUNDAY to "周日"
    )

    fun weekdayZh(day: DayOfWeek): String = weekdayShort[day] ?: ""

    fun weekdayZh(weekday: Int): String = weekdayZh(DayOfWeek.of(weekday.coerceIn(1, 7)))

    fun dateLabel(date: LocalDate): String =
        "${date.monthValue} 月 ${date.dayOfMonth} 日 · ${weekdayZh(date.dayOfWeek)}"

    fun shortDateLabel(date: LocalDate): String =
        "${date.monthValue}/${date.dayOfMonth}"

    fun timeLabel(minute: Int, clock24h: Boolean = true): String {
        val h = (minute / 60).coerceIn(0, 23)
        val m = (minute % 60).coerceIn(0, 59)
        return if (clock24h) {
            "%02d:%02d".format(h, m)
        } else {
            val suffix = if (h < 12) "AM" else "PM"
            val display = when {
                h == 0 -> 12
                h > 12 -> h - 12
                else -> h
            }
            "%d:%02d %s".format(display, m, suffix)
        }
    }

    fun timeRange(startMinute: Int, endMinute: Int, clock24h: Boolean = true): String =
        "${timeLabel(startMinute, clock24h)} – ${timeLabel(endMinute, clock24h)}"

    fun weekNumber(data: LumenData, date: LocalDate): Int? = data.semester?.weekOf(date)

    fun weekLabel(data: LumenData, date: LocalDate): String =
        weekNumber(data, date)?.let { "第 $it 周" } ?: "学期未设置"

    fun weekRangeLabel(data: LumenData, dates: List<LocalDate>): String {
        val weeks = dates.mapNotNull { weekNumber(data, it) }.distinct().sorted()
        return when {
            weeks.isEmpty() -> "学期未设置"
            weeks.size == 1 -> "第 ${weeks.first()} 周"
            else -> "第 ${weeks.first()}–${weeks.last()} 周"
        }
    }

    fun period(data: LumenData, index: Int): PeriodSlot? =
        data.periods.firstOrNull { it.index == index }

    fun periodRangeLabel(data: LumenData, startPeriod: Int, endPeriod: Int): String =
        if (data.periods.isEmpty()) {
            "第 $startPeriod–$endPeriod 节"
        } else {
            "第 $startPeriod–$endPeriod 节"
        }

    fun courseSlotOccursOn(slot: com.example.lumen.data.model.CourseSlot, date: LocalDate, semester: SemesterConfig): Boolean {
        val week = semester.weekOf(date) ?: return false
        if (week !in slot.startWeek..slot.endWeek) return false
        if (slot.weekdays.none { it == date.dayOfWeek.value }) return false
        return when (slot.parity) {
            WeekParity.ALL -> true
            WeekParity.ODD -> week % 2 == 1
            WeekParity.EVEN -> week % 2 == 0
        }
    }

    fun agendaFor(data: LumenData, date: LocalDate): DayAgenda {
        val semester = data.semester
        val blocks = mutableListOf<TimelineBlock>()

        if (semester != null) {
            data.courses.forEach { course ->
                course.normalizedSlots.forEach { slot ->
                    if (!courseSlotOccursOn(slot, date, semester)) return@forEach
                    val start = period(data, slot.startPeriod)?.startMinute ?: return@forEach
                    val end = period(data, slot.endPeriod)?.endMinute ?: return@forEach
                    val detail = listOf(slot.room, slot.teacher.ifBlank { course.teacher })
                        .filter { it.isNotBlank() }
                        .joinToString(" · ")
                    blocks += TimelineBlock(
                        id = "course-${course.id}-${slot.id}-${date}",
                        title = course.name,
                        subtitle = detail.ifBlank { "课程" },
                        startMinute = start,
                        endMinute = end,
                        kind = EntryKind.COURSE,
                        accentKey = course.colorKey,
                        sourceLabel = course.source.label
                    )
                }
            }
        }

        data.schedules.filter { it.date == date }.forEach { item ->
            blocks += item.toBlock()
        }

        data.exams.filter { it.date == date && !it.done }.forEach { exam ->
            blocks += TimelineBlock(
                id = "exam-${exam.id}",
                title = exam.title,
                subtitle = listOf(
                    exam.location,
                    exam.courseName,
                    examFormatLabel(exam)
                )
                    .filter { it.isNotBlank() }
                    .joinToString(" · ")
                    .ifBlank { "考试" },
                startMinute = exam.startMinute,
                endMinute = exam.endMinute,
                kind = EntryKind.EXAM,
                accentKey = "coral",
                sourceLabel = exam.source.label
            )
        }

        val deadlines = mutableListOf<TimelineDeadline>()
        data.assignments.filter { it.dueDate == date && !it.done }.forEach { assignment ->
            deadlines += TimelineDeadline(
                id = "assignment-${assignment.id}",
                title = assignment.title,
                minute = assignment.dueMinute,
                kind = "作业截止",
                sourceLabel = assignment.source.label
            )
        }
        data.notices.filter { it.deadlineDate == date }.forEach { notice ->
            deadlines += TimelineDeadline(
                id = "notice-${notice.id}",
                title = notice.title,
                minute = notice.deadlineMinute ?: (23 * 60 + 59),
                kind = "通知截止",
                sourceLabel = "通知"
            )
        }

        return DayAgenda(
            date = date,
            blocks = blocks.sortedWith(compareBy({ it.startMinute }, { it.endMinute })),
            deadlines = deadlines.sortedBy { it.minute }
        )
    }

    private fun ScheduleItem.toBlock(): TimelineBlock = TimelineBlock(
        id = "schedule-$id",
        title = title,
        subtitle = listOf(scheduleCategory(category).label, location, notes)
            .filter { it.isNotBlank() }
            .joinToString(" · ")
            .ifBlank { "日程" },
        startMinute = startMinute,
        endMinute = endMinute,
        kind = EntryKind.SCHEDULE,
        accentKey = scheduleCategory(category).accentKey,
        sourceLabel = source.label
    )

    /**
     * Home shows exactly two things at most: what is happening now and what is next.
     * It never invents a course or schedule just to fill the card.
     */
    fun homeAgenda(data: LumenData, now: LocalDateTime): List<HomeAgendaItem> {
        if (data.semester == null && data.schedules.isEmpty()) return emptyList()
        val today = now.toLocalDate()
        val candidates = mutableListOf<HomeAgendaItem>()

        for (offset in 0..13) {
            val date = today.plusDays(offset.toLong())
            val agenda = agendaFor(data, date)
            agenda.blocks
                .filter { it.kind != EntryKind.EXAM }
                .forEach { block ->
                    candidates += HomeAgendaItem(
                        key = block.id,
                        title = block.title,
                        detail = block.subtitle,
                        timeLabel = timeRange(block.startMinute, block.endMinute),
                        startMinute = block.startMinute,
                        endMinute = block.endMinute,
                        date = date,
                        isCurrent = false,
                        kind = block.kind
                    )
                }
        }

        val nowMinute = now.hour * 60 + now.minute + now.second / 60f
        val todayItems = candidates.filter { it.date == today }
        val current = todayItems
            .filter { nowMinute >= it.startMinute && nowMinute < it.endMinute }
            .minByOrNull { it.startMinute }
        val next = candidates
            .filter { it.date > today || (it.date == today && it.startMinute > nowMinute) }
            .minWithOrNull(compareBy({ it.date }, { it.startMinute }))

        return buildList {
            if (current != null) add(current.copy(isCurrent = true))
            if (next != null) add(next.copy(isCurrent = false))
        }
    }

    fun nextAssignment(data: LumenData, now: LocalDateTime): Assignment? =
        data.assignments
            .asSequence()
            .filter { !it.done }
            .filter { LocalDateTime.of(it.dueDate, LocalTime.of(it.dueMinute / 60, it.dueMinute % 60)).isAfter(now) }
            .minByOrNull {
                LocalDateTime.of(it.dueDate, LocalTime.of(it.dueMinute / 60, it.dueMinute % 60))
            }

    fun pendingAssignments(data: LumenData, now: LocalDateTime): List<Assignment> {
        val all = data.assignments.filter { !it.done }
        val upcoming = all
            .filter { dueDateTime(it).isAfter(now) || dueDateTime(it) == now }
            .sortedBy { dueDateTime(it) }
        val overdue = all
            .filter { dueDateTime(it).isBefore(now) }
            .sortedByDescending { dueDateTime(it) }
        return upcoming + overdue
    }

    fun nextExam(data: LumenData, now: LocalDateTime): Exam? =
        pendingExams(data, now).firstOrNull()

    fun pendingExams(data: LumenData, now: LocalDateTime): List<Exam> =
        data.exams
            .filter { !it.done }
            .filter { examDateTime(it) >= now }
            .sortedBy { examDateTime(it) }

    fun isAssignmentUrgent(assignment: Assignment, now: LocalDateTime, hours: Int): Boolean =
        !assignment.done && !dueDateTime(assignment).isAfter(now.plusHours(hours.toLong()))

    fun isExamUrgent(exam: Exam, now: LocalDateTime, hours: Int): Boolean =
        !exam.done &&
            examDateTime(exam) >= now &&
            !examDateTime(exam).isAfter(now.plusHours(hours.toLong()))

    fun noticeDateTime(notice: Notice): LocalDateTime? {
        val date = notice.deadlineDate ?: return null
        val minute = notice.deadlineMinute ?: return null
        return LocalDateTime.of(date, LocalTime.of(minute / 60, minute % 60))
    }

    fun upcomingNotices(data: LumenData, now: LocalDateTime): List<Notice> =
        data.notices
            .mapNotNull { notice ->
                noticeDateTime(notice)?.let { deadline -> notice to deadline }
            }
            .filter { (_, deadline) -> deadline >= now }
            .sortedWith(
                compareBy<Pair<Notice, LocalDateTime>> { it.second }
                    .thenByDescending { noticeUrgencyRank(it.first.urgencyLevel) }
            )
            .map { it.first }

    fun noticeUrgencyRank(level: Int): Int = when (level.coerceIn(1, 3)) {
        1 -> 1
        2 -> 3
        else -> 5
    }

    fun noticeUrgencyLabel(level: Int): String = when (level.coerceIn(1, 3)) {
        1 -> "普通"
        2 -> "重要"
        else -> "紧急"
    }

    /**
     * Time is the primary key. When deadlines are exactly equal, urgency
     * breaks the tie: normal notice < assignment < important notice < exam <
     * critical notice.
     */
    fun mostUrgentItem(data: LumenData, now: LocalDateTime): UrgentItem? {
        val candidates = mutableListOf<UrgentItem>()
        pendingAssignments(data, now).firstOrNull()?.let {
            candidates += UrgentItem(UrgentModule.ASSIGNMENT, dueDateTime(it), rank = 2)
        }
        pendingExams(data, now).firstOrNull()?.let {
            candidates += UrgentItem(UrgentModule.EXAM, examDateTime(it), rank = 4)
        }
        upcomingNotices(data, now).firstOrNull()?.let {
            candidates += UrgentItem(
                module = UrgentModule.NOTICE,
                target = noticeDateTime(it) ?: return@let,
                rank = noticeUrgencyRank(it.urgencyLevel),
                noticeLevel = it.urgencyLevel.coerceIn(1, 3)
            )
        }
        return candidates.minWithOrNull(
            compareBy<UrgentItem> { it.target }.thenByDescending { it.rank }
        )
    }

    fun nextExamOrToday(data: LumenData, now: LocalDateTime): Exam? =
        data.exams
            .filter { !it.done }
            .minByOrNull {
                LocalDateTime.of(it.date, LocalTime.of(it.startMinute / 60, it.startMinute % 60))
            }

    fun dueDateTime(assignment: Assignment): LocalDateTime =
        LocalDateTime.of(
            assignment.dueDate,
            LocalTime.of(
                assignment.dueMinute / 60,
                assignment.dueMinute % 60,
                assignment.dueSecond.coerceIn(0, 59)
            )
        )

    fun examDateTime(exam: Exam): LocalDateTime =
        LocalDateTime.of(exam.date, LocalTime.of(exam.startMinute / 60, exam.startMinute % 60))

    fun examFormatLabel(exam: Exam): String = buildList {
        exam.openBook?.let { add(if (it) "开卷" else "闭卷") }
        when (exam.deliveryMode) {
            "ONLINE" -> add("线上")
            "HYBRID" -> add("混合")
        }
        when (exam.scoreType) {
            "WEIGHTED" -> add("折合分")
            "SCALED" -> add("赋分")
            "OTHER" -> add("自定义计分")
        }
        if (exam.scoreNote.isNotBlank()) add(exam.scoreNote.take(18))
    }.joinToString(" · ")

    fun formatCountdown(
        target: LocalDateTime,
        now: LocalDateTime,
        showSecondsForLong: Boolean = false,
        useChineseUnits: Boolean = false
    ): String = countdownDisplay(target, now, showSecondsForLong, useChineseUnits).value

    fun formatDayCountdown(
        target: LocalDateTime,
        now: LocalDateTime,
        showSecondsForLong: Boolean = false,
        useChineseUnits: Boolean = false
    ): String = countdownDisplay(target, now, showSecondsForLong, useChineseUnits).value

    fun countdownUnitLabel(
        target: LocalDateTime,
        now: LocalDateTime,
        showSecondsForLong: Boolean = false,
        useChineseUnits: Boolean = false
    ): String = countdownDisplay(target, now, showSecondsForLong, useChineseUnits).unitLabel

    /**
     * Under one day: HH:MM:SS by default, or Chinese units when enabled.
     * One day or more: always Chinese units, e.g. 03天01时28分; seconds are
     * added only when the long-countdown seconds option is enabled.
     */
    fun countdownDisplay(
        target: LocalDateTime,
        now: LocalDateTime,
        showSecondsForLong: Boolean = false,
        useChineseUnits: Boolean = false
    ): CountdownDisplay {
        val totalSeconds = ChronoUnit.SECONDS.between(now, target).coerceAtLeast(0)
        val days = totalSeconds / 86_400
        val hours = (totalSeconds % 86_400) / 3600
        val minutes = (totalSeconds % 3600) / 60
        val seconds = totalSeconds % 60

        if (totalSeconds >= 86_400) {
            return if (showSecondsForLong) {
                CountdownDisplay(
                    value = String.format(
                        Locale.ROOT,
                        "%02d天%02d时%02d分%02d秒",
                        days, hours, minutes, seconds
                    ),
                    unitLabel = ""
                )
            } else {
                CountdownDisplay(
                    value = String.format(
                        Locale.ROOT,
                        "%02d天%02d时%02d分",
                        days, hours, minutes
                    ),
                    unitLabel = ""
                )
            }
        }

        return if (useChineseUnits) {
            CountdownDisplay(
                value = String.format(
                    Locale.ROOT,
                    "%02d时%02d分%02d秒",
                    hours, minutes, seconds
                ),
                unitLabel = ""
            )
        } else {
            CountdownDisplay(
                value = String.format(Locale.ROOT, "%02d:%02d:%02d", hours, minutes, seconds),
                unitLabel = "时 : 分 : 秒"
            )
        }
    }

    fun relativeTime(timestamp: Long, nowMillis: Long): String {
        val diff = (nowMillis - timestamp).coerceAtLeast(0)
        val minutes = diff / 60_000
        return when {
            minutes < 1 -> "刚刚"
            minutes < 60 -> "$minutes 分钟前"
            minutes < 24 * 60 -> "${minutes / 60} 小时前"
            else -> "${minutes / (24 * 60)} 天前"
        }
    }

    fun formatDateForInput(date: LocalDate): String =
        date.format(DateTimeFormatter.ofPattern("yyyy-MM-dd", Locale.CHINA))

    fun formatTimeForInput(minute: Int): String = timeLabel(minute, clock24h = true)

    fun weekStart(date: LocalDate): LocalDate =
        date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

    fun dayDistance(a: LocalDate, b: LocalDate): Int = abs(ChronoUnit.DAYS.between(a, b).toInt())
}
