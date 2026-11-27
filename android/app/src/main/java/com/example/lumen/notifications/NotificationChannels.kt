package com.example.lumen.notifications

import android.app.NotificationChannel
import android.app.NotificationManager
import android.content.Context
import android.media.AudioAttributes
import android.media.RingtoneManager
import android.os.Build
import com.example.lumen.R
import com.example.lumen.domain.ReminderType

object NotificationChannels {
    const val ASSIGNMENT = "lumen_assignments"
    const val EXAM = "lumen_exams"
    const val SCHEDULE = "lumen_schedules"
    const val NOTICE = "lumen_notices"

    fun forType(type: ReminderType): String = when (type) {
        ReminderType.ASSIGNMENT -> ASSIGNMENT
        ReminderType.EXAM -> EXAM
        ReminderType.SCHEDULE -> SCHEDULE
        ReminderType.NOTICE -> NOTICE
    }

    fun create(context: Context) {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.O) return
        val manager = context.getSystemService(NotificationManager::class.java) ?: return
        val notificationSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_NOTIFICATION)
        val alarmSound = RingtoneManager.getDefaultUri(RingtoneManager.TYPE_ALARM)
            ?: RingtoneManager.getDefaultUri(RingtoneManager.TYPE_RINGTONE)
        val audio = AudioAttributes.Builder()
            .setUsage(AudioAttributes.USAGE_NOTIFICATION)
            .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
            .build()

        val assignment = NotificationChannel(
            ASSIGNMENT,
            "作业提醒",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "作业截止前的系统提醒"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 180, 120, 180)
            setSound(notificationSound, audio)
            setShowBadge(true)
        }
        val exam = NotificationChannel(
            EXAM,
            "考试提醒",
            NotificationManager.IMPORTANCE_HIGH
        ).apply {
            description = "考试开考前的系统提醒"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 400, 160, 400, 160, 400)
            setSound(alarmSound, audio)
            setShowBadge(true)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PRIVATE
        }
        val schedule = NotificationChannel(
            SCHEDULE,
            "日程与课程",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "课程和自定义日程开始前的提醒"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 120)
            setSound(notificationSound, audio)
            setShowBadge(true)
        }
        val notice = NotificationChannel(
            NOTICE,
            "通知截止",
            NotificationManager.IMPORTANCE_DEFAULT
        ).apply {
            description = "提醒事项截止前的系统通知"
            enableVibration(true)
            vibrationPattern = longArrayOf(0, 180, 100, 180)
            setSound(notificationSound, audio)
            setShowBadge(true)
        }
        manager.createNotificationChannels(listOf(assignment, exam, schedule, notice))
    }

    fun channelLabel(type: ReminderType): String = when (type) {
        ReminderType.ASSIGNMENT -> "作业提醒"
        ReminderType.EXAM -> "考试提醒"
        ReminderType.SCHEDULE -> "日程与课程"
        ReminderType.NOTICE -> "通知截止"
    }

    fun smallIcon(): Int = R.drawable.ic_notification
}
