package com.example.lumen.domain

import com.example.lumen.data.model.NotificationSettings

enum class ReminderType {
    ASSIGNMENT,
    EXAM,
    SCHEDULE,
    NOTICE
}

val standardReminderOffsets = listOf(
    5, 10, 15, 30, 60, 120, 360, 720, 1440, 2880, 4320, 10080
)

fun reminderOffsetLabel(minutes: Int): String = when {
    minutes < 60 -> "$minutes 分钟"
    minutes % 1440 == 0 -> "${minutes / 1440} 天"
    minutes % 60 == 0 -> "${minutes / 60} 小时"
    else -> "$minutes 分钟"
}

fun ReminderType.template(settings: NotificationSettings): List<Int> = when (this) {
    ReminderType.ASSIGNMENT -> settings.assignmentTemplateMinutes
    ReminderType.EXAM -> settings.examTemplateMinutes
    ReminderType.SCHEDULE -> settings.scheduleTemplateMinutes
    ReminderType.NOTICE -> settings.noticeTemplateMinutes
}

fun ReminderType.enabled(settings: NotificationSettings): Boolean = when (this) {
    ReminderType.ASSIGNMENT -> settings.assignmentEnabled
    ReminderType.EXAM -> settings.examEnabled
    ReminderType.SCHEDULE -> settings.scheduleEnabled
    ReminderType.NOTICE -> settings.noticeEnabled
}

fun effectiveReminderOffsets(
    override: List<Int>?,
    type: ReminderType,
    settings: NotificationSettings
): List<Int> = (override ?: type.template(settings))
    .filter { it > 0 }
    .distinct()
    .sortedDescending()
