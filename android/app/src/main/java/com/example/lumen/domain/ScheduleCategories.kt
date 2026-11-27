package com.example.lumen.domain

data class ScheduleCategory(
    val key: String,
    val label: String,
    val accentKey: String
)

val scheduleCategories = listOf(
    ScheduleCategory("STUDY", "学习", "blue"),
    ScheduleCategory("LECTURE", "讲座", "violet"),
    ScheduleCategory("PAYMENT", "缴费", "amber"),
    ScheduleCategory("SOCIAL", "聚会", "mint"),
    ScheduleCategory("MEAL", "用餐", "coral"),
    ScheduleCategory("OTHER", "其他", "blue")
)

fun scheduleCategory(key: String): ScheduleCategory =
    scheduleCategories.firstOrNull { it.key == key } ?: scheduleCategories.first()
