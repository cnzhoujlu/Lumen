package com.example.lumen.data.model

import kotlinx.serialization.Serializable
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.temporal.ChronoUnit
import java.time.temporal.TemporalAdjusters

@Serializable
enum class WeekParity(val label: String) {
    ALL("每周"),
    ODD("单周"),
    EVEN("双周")
}

@Serializable
enum class EntrySource(val label: String) {
    MANUAL("手动"),
    XUEXITONG("学习通")
}

@Serializable
enum class EntryKind(val label: String) {
    COURSE("课程"),
    SCHEDULE("日程"),
    EXAM("考试")
}

@Serializable
data class SemesterConfig(
    val startDateIso: String,
    val totalWeeks: Int
) {
    val startDate: LocalDate get() = LocalDate.parse(startDateIso)

    /** Semester weeks always advance on Monday, regardless of the selected start weekday. */
    val firstMonday: LocalDate
        get() = startDate.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))

    fun weekOf(date: LocalDate): Int? {
        val monday = date.with(TemporalAdjusters.previousOrSame(DayOfWeek.MONDAY))
        val week = ChronoUnit.WEEKS.between(firstMonday, monday).toInt() + 1
        return week.takeIf { it in 1..totalWeeks }
    }

    fun mondayOfWeek(week: Int): LocalDate = firstMonday.plusWeeks((week - 1).toLong())
}

@Serializable
data class PeriodSlot(
    val index: Int,
    val startMinute: Int,
    val endMinute: Int
) {
    val durationMinutes: Int get() = (endMinute - startMinute).coerceAtLeast(0)
}

@Serializable
data class CourseSlot(
    val id: String = "",
    val weekdays: List<Int> = emptyList(),
    val startPeriod: Int = 1,
    val endPeriod: Int = 1,
    val startWeek: Int = 1,
    val endWeek: Int = 16,
    val parity: WeekParity = WeekParity.ALL,
    val room: String = "",
    /** Optional override; blank falls back to the course's default teacher. */
    val teacher: String = ""
)

@Serializable
data class Course(
    val id: String,
    val name: String,
    val teacher: String = "",
    /**
     * One course can meet multiple times, in different rooms, week ranges and
     * parity patterns. The legacy fields below are kept only to migrate data
     * created before [slots] was introduced.
     */
    val slots: List<CourseSlot> = emptyList(),
    val room: String = "",
    val weekdays: List<Int> = emptyList(),
    val startPeriod: Int = 1,
    val endPeriod: Int = 1,
    val startWeek: Int = 1,
    val endWeek: Int = 16,
    val parity: WeekParity = WeekParity.ALL,
    val colorKey: String = "blue",
    val source: EntrySource = EntrySource.MANUAL,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis()
) {
    val normalizedSlots: List<CourseSlot>
        get() = if (slots.isNotEmpty()) {
            slots
        } else if (weekdays.isNotEmpty()) {
            listOf(
                CourseSlot(
                    id = "legacy-$id",
                    weekdays = weekdays,
                    startPeriod = startPeriod,
                    endPeriod = endPeriod,
                    startWeek = startWeek,
                    endWeek = endWeek,
                    parity = parity,
                    room = room
                )
            )
        } else {
            emptyList()
        }
}

/** True if two meeting slots can occur in the same real-world time window. */
fun Course.hasOverlappingSlots(): Boolean = normalizedSlots.hasOverlappingSlots()

fun List<CourseSlot>.hasOverlappingSlots(): Boolean {
    for (i in indices) {
        for (j in i + 1 until size) {
            if (slotsOverlap(this[i], this[j])) return true
        }
    }
    return false
}

private fun slotsOverlap(a: CourseSlot, b: CourseSlot): Boolean {
    if (a.weekdays.intersect(b.weekdays.toSet()).isEmpty()) return false
    if (a.endPeriod < b.startPeriod || b.endPeriod < a.startPeriod) return false
    if (a.endWeek < b.startWeek || b.endWeek < a.startWeek) return false
    return when {
        a.parity == WeekParity.ALL || b.parity == WeekParity.ALL -> true
        else -> a.parity == b.parity
    }
}

@Serializable
data class ScheduleItem(
    val id: String,
    val title: String,
    val dateIso: String,
    val startMinute: Int,
    val endMinute: Int,
    val location: String = "",
    val notes: String = "",
    val category: String = "STUDY",
    val source: EntrySource = EntrySource.MANUAL,
    val reminderOffsetsMinutes: List<Int>? = null,
    val createdAt: Long = System.currentTimeMillis()
) {
    val date: LocalDate get() = LocalDate.parse(dateIso)
}

@Serializable
data class Assignment(
    val id: String,
    val title: String,
    val courseId: String? = null,
    val courseName: String = "",
    val dueDateIso: String,
    val dueMinute: Int,
    val dueSecond: Int = 0,
    val notes: String = "",
    val source: EntrySource = EntrySource.MANUAL,
    val externalKey: String? = null,
    val done: Boolean = false,
    val reminderOffsetsMinutes: List<Int>? = null,
    val sourcePlatform: String = "",
    val sourcePackage: String = "",
    val importedFromScreenshot: Boolean = false,
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis()
) {
    val dueDate: LocalDate get() = LocalDate.parse(dueDateIso)
}

@Serializable
data class Exam(
    val id: String,
    val title: String,
    val courseId: String? = null,
    val courseName: String = "",
    val dateIso: String,
    val startMinute: Int,
    val endMinute: Int,
    val location: String = "",
    val notes: String = "",
    val source: EntrySource = EntrySource.MANUAL,
    val externalKey: String? = null,
    val done: Boolean = false,
    val reminderOffsetsMinutes: List<Int>? = null,
    val openBook: Boolean? = null,
    val deliveryMode: String = "OFFLINE",
    val scoreType: String = "RAW",
    val scoreNote: String = "",
    val createdAt: Long = System.currentTimeMillis(),
    val updatedAt: Long = System.currentTimeMillis()
) {
    val date: LocalDate get() = LocalDate.parse(dateIso)
}

@Serializable
data class Notice(
    val id: String,
    val title: String,
    val summary: String,
    val createdAt: Long = System.currentTimeMillis(),
    val read: Boolean = false,
    val deadlineDateIso: String? = null,
    val deadlineMinute: Int? = null,
    /** 1 = normal, 2 = important, 3 = critical. */
    val urgencyLevel: Int = 1,
    val reminderOffsetsMinutes: List<Int>? = null,
    val source: EntrySource = EntrySource.MANUAL
) {
    val deadlineDate: LocalDate? get() = deadlineDateIso?.let(LocalDate::parse)
}

@Serializable
data class ResourceNote(
    val id: String,
    val content: String,
    val createdAt: Long = System.currentTimeMillis()
)

@Serializable
data class StudyResource(
    val id: String,
    val title: String,
    val uri: String,
    val displayName: String = "",
    val mimeType: String = "",
    val sizeBytes: Long = 0L,
    val courseId: String? = null,
    val courseName: String = "",
    val progressPercent: Int = 0,
    val lastPosition: String = "",
    val notes: List<ResourceNote> = emptyList(),
    val addedAt: Long = System.currentTimeMillis(),
    val lastOpenedAt: Long = 0L
)

@Serializable
data class Mistake(
    val id: String,
    val courseId: String? = null,
    val courseName: String = "",
    val questionType: String = "OTHER",
    val stem: String = "",
    val options: List<String> = emptyList(),
    val answer: String = "",
    val explanation: String = "",
    val imagePaths: List<String> = emptyList(),
    val createdAt: Long = System.currentTimeMillis(),
    val reviewCount: Int = 0,
    val correctCount: Int = 0,
    val lastReviewedAt: Long = 0L
)

@Serializable
data class XuexitongState(
    val loggedIn: Boolean = false,
    val nickname: String = "",
    val uid: String = "",
    val savedAt: Long = 0L,
    val lastSyncAt: Long = 0L,
    val importedAssignments: Int = 0,
    val importedExams: Int = 0,
    val lastWarning: String = ""
)

@Serializable
data class NotificationSettings(
    val enabled: Boolean = true,
    val assignmentEnabled: Boolean = true,
    val examEnabled: Boolean = true,
    val scheduleEnabled: Boolean = true,
    val noticeEnabled: Boolean = true,
    val assignmentTemplateMinutes: List<Int> = listOf(4320, 1440, 360, 60),
    val examTemplateMinutes: List<Int> = listOf(10080, 2880, 120, 30),
    val scheduleTemplateMinutes: List<Int> = listOf(1440, 60, 15),
    val noticeTemplateMinutes: List<Int> = listOf(1440, 60, 10),
    val quietHoursEnabled: Boolean = false,
    val quietStartMinute: Int = 23 * 60,
    val quietEndMinute: Int = 7 * 60,
    val weekendQuiet: Boolean = false,
    val examFullScreen: Boolean = false,
    val hideCourseOnLockScreen: Boolean = false,
    val exactAlarms: Boolean = true,
    val restoreAfterBoot: Boolean = true,
    val groupNotifications: Boolean = true,
    val defaultSnoozeMinutes: Int = 10,
    val setupGuideSeen: Boolean = false
)

@Serializable
data class AppPrefs(
    val clock24h: Boolean = true,
    val defaultTimelineMode: String = "THREE_DAY",
    val xuexitongRiskAcceptedAt: Long = 0L,
    val showCompletedAssignments: Boolean = false,
    /** Highlight assignments whose deadline is within this many hours. */
    val assignmentUrgentHours: Int = 12,
    /** Highlight exams whose start is within this many hours (36 h = 1.5 days). */
    val examUrgentHours: Int = 36,
    /** VERTICAL or HORIZONTAL */
    val assignmentLayout: String = "VERTICAL",
    val examLayout: String = "VERTICAL",
    /** Also show seconds when a countdown is longer than one day. */
    val showSecondsForLongCountdowns: Boolean = false,
    /** Use Chinese unit characters below 24 hours instead of colons. */
    val useChineseCountdownUnits: Boolean = false,
    val notifications: NotificationSettings = NotificationSettings()
)

@Serializable
data class LumenData(
    val schemaVersion: Int = 2,
    val semester: SemesterConfig? = null,
    val periods: List<PeriodSlot> = emptyList(),
    val courses: List<Course> = emptyList(),
    val schedules: List<ScheduleItem> = emptyList(),
    val assignments: List<Assignment> = emptyList(),
    val exams: List<Exam> = emptyList(),
    val notices: List<Notice> = emptyList(),
    val resources: List<StudyResource> = emptyList(),
    val mistakes: List<Mistake> = emptyList(),
    val prefs: AppPrefs = AppPrefs(),
    val xuexitong: XuexitongState = XuexitongState()
) {
    val sortedPeriods: List<PeriodSlot>
        get() = periods.sortedBy { it.index }

    fun effectiveCourseName(assignment: Assignment): String =
        assignment.courseId?.let { id -> courses.firstOrNull { it.id == id }?.name }
            ?: assignment.courseName

    fun effectiveCourseName(exam: Exam): String =
        exam.courseId?.let { id -> courses.firstOrNull { it.id == id }?.name }
            ?: exam.courseName
}
