package com.example.lumen.notifications

import android.Manifest
import android.annotation.SuppressLint
import android.app.AlarmManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.ContextCompat
import com.example.lumen.MainActivity
import com.example.lumen.R
import com.example.lumen.data.LumenRepository
import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.NotificationSettings
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.ScheduleItem
import com.example.lumen.domain.ReminderType
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.domain.effectiveReminderOffsets
import com.example.lumen.domain.enabled
import java.time.DayOfWeek
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.LocalTime
import java.time.ZoneId
import java.time.format.DateTimeFormatter
import java.util.Locale

object NotificationScheduler {
    const val ACTION_REMIND = "com.example.lumen.action.REMIND"
    const val ACTION_COMPLETE_ASSIGNMENT = "com.example.lumen.action.COMPLETE_ASSIGNMENT"
    const val ACTION_MARK_NOTICE_READ = "com.example.lumen.action.MARK_NOTICE_READ"
    const val EXTRA_TYPE = "extra_type"
    const val EXTRA_ITEM_ID = "extra_item_id"
    const val EXTRA_TITLE = "extra_title"
    const val EXTRA_BODY = "extra_body"
    const val EXTRA_TARGET_AT = "extra_target_at"
    const val EXTRA_NOTIFICATION_ID = "extra_notification_id"
    const val EXTRA_OFFSET_MINUTES = "extra_offset_minutes"
    const val EXTRA_FULL_SCREEN = "extra_full_screen"
    const val EXTRA_PERSISTENT = "extra_persistent"
    const val EXTRA_QUIET = "extra_quiet"

    private const val PREFS = "lumen_notification_scheduler"
    private const val KEY_ALARMS = "scheduled_alarm_codes"
    private const val KEY_ACTIVE = "active_notification_ids"
    private val timeFormatter = DateTimeFormatter.ofPattern("M月d日 HH:mm", Locale.CHINA)

    private data class ReminderSpec(
        val type: ReminderType,
        val itemId: String,
        val title: String,
        val body: String,
        val targetAt: LocalDateTime,
        val offsetMinutes: Int,
        val triggerAtMillis: Long,
        val notificationId: Int,
        val requestCode: Int,
        val fullScreen: Boolean,
        val persistent: Boolean
    )

    fun sync(context: Context, data: LumenData, now: LocalDateTime = LocalDateTime.now()) {
        val appContext = context.applicationContext
        val settings = data.prefs.notifications
        NotificationChannels.create(appContext)
        cancelStoredAlarms(appContext)

        if (!settings.enabled) {
            cancelStoredNotifications(appContext)
            ReminderType.entries.forEach { cancelNotification(appContext, groupCode(it)) }
            return
        }

        val specs = buildSpecs(data, settings, now)
        val codes = mutableSetOf<String>()
        specs.forEach { spec ->
            scheduleAlarm(appContext, spec, settings)
            codes += spec.requestCode.toString()
        }
        prefs(appContext).edit().putStringSet(KEY_ALARMS, codes).apply()

        cancelInactiveNotifications(appContext, activeNotificationIds(data, settings, now))
        ReminderType.entries.forEach { type ->
            if (!hasActiveType(data, settings, type, now)) {
                cancelNotification(appContext, groupCode(type))
            }
        }
    }

    fun scheduleSnooze(context: Context, source: Intent, minutes: Int) {
        val appContext = context.applicationContext
        val data = runCatching { LumenRepository(appContext).snapshot() }.getOrNull() ?: return
        val settings = data.prefs.notifications
        if (!settings.enabled) return
        val trigger = System.currentTimeMillis() + minutes * 60_000L
        val type = runCatching {
            ReminderType.valueOf(source.getStringExtra(EXTRA_TYPE).orEmpty())
        }.getOrNull() ?: return
        val itemId = source.getStringExtra(EXTRA_ITEM_ID).orEmpty()
        val notificationId = source.getIntExtra(EXTRA_NOTIFICATION_ID, 0)
        val intent = Intent(appContext, ReminderReceiver::class.java).apply {
            action = ACTION_REMIND
            putExtra(EXTRA_TYPE, type.name)
            putExtra(EXTRA_ITEM_ID, itemId)
            putExtra(EXTRA_TITLE, source.getStringExtra(EXTRA_TITLE))
            putExtra(EXTRA_BODY, source.getStringExtra(EXTRA_BODY))
            putExtra(EXTRA_TARGET_AT, source.getLongExtra(EXTRA_TARGET_AT, System.currentTimeMillis()))
            putExtra(EXTRA_NOTIFICATION_ID, notificationId)
            putExtra(EXTRA_OFFSET_MINUTES, 0)
            putExtra(EXTRA_FULL_SCREEN, source.getBooleanExtra(EXTRA_FULL_SCREEN, false))
            putExtra(EXTRA_PERSISTENT, source.getBooleanExtra(EXTRA_PERSISTENT, false))
        }
        val code = stableCode("snooze", type.name, itemId, System.currentTimeMillis().toString())
        schedulePendingIntent(
            appContext,
            PendingIntent.getBroadcast(
                appContext,
                code,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            ),
            trigger,
            settings
        )
        cancelNotification(appContext, notificationId)
    }

    fun cancelNotification(context: Context, notificationId: Int) {
        runCatching { NotificationManagerCompat.from(context).cancel(notificationId) }
    }

    fun canScheduleExact(context: Context): Boolean {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return true
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return false
        return alarmManager.canScheduleExactAlarms()
    }

    fun isQuietNow(settings: NotificationSettings, now: LocalDateTime = LocalDateTime.now()): Boolean {
        val weekend = now.dayOfWeek == DayOfWeek.SATURDAY || now.dayOfWeek == DayOfWeek.SUNDAY
        if (settings.weekendQuiet && weekend) return true
        if (!settings.quietHoursEnabled) return false
        val minute = now.hour * 60 + now.minute
        return if (settings.quietStartMinute <= settings.quietEndMinute) {
            minute in settings.quietStartMinute..settings.quietEndMinute
        } else {
            minute >= settings.quietStartMinute || minute <= settings.quietEndMinute
        }
    }

    private fun buildSpecs(
        data: LumenData,
        settings: NotificationSettings,
        now: LocalDateTime
    ): List<ReminderSpec> {
        val specs = mutableListOf<ReminderSpec>()

        fun add(
            type: ReminderType,
            itemId: String,
            itemTitle: String,
            detail: String,
            target: LocalDateTime,
            override: List<Int>?,
            fullScreen: Boolean,
            persistent: Boolean
        ) {
            if (!type.enabled(settings)) return
            val offsets = effectiveReminderOffsets(override, type, settings)
            offsets.forEach { offset ->
                val trigger = target.minusMinutes(offset.toLong())
                if (!trigger.isAfter(now.plusSeconds(2))) return@forEach
                val generic = settings.hideCourseOnLockScreen
                val title = when {
                    generic -> "Lumen 学习提醒"
                    type == ReminderType.ASSIGNMENT -> "作业 · $itemTitle"
                    type == ReminderType.EXAM -> "考试 · $itemTitle"
                    type == ReminderType.SCHEDULE -> "日程 · $itemTitle"
                    else -> "通知 · $itemTitle"
                }
                val body = if (generic) {
                    when (type) {
                        ReminderType.ASSIGNMENT -> "有一项作业即将截止，点击查看详情。"
                        ReminderType.EXAM -> "有一场考试即将开始，点击查看详情。"
                        ReminderType.SCHEDULE -> "有一节日程即将开始，点击查看详情。"
                        ReminderType.NOTICE -> "有一条提醒即将截止，点击查看详情。"
                    }
                } else {
                    buildString {
                        append(detail)
                        if (detail.isNotBlank()) append(" · ")
                        append(
                            when (type) {
                                ReminderType.ASSIGNMENT -> "截止 "
                                ReminderType.EXAM -> "开考 "
                                ReminderType.SCHEDULE -> "开始 "
                                ReminderType.NOTICE -> "截止 "
                            }
                        )
                        append(target.format(timeFormatter))
                    }
                }
                val id = stableCode("notification", type.name, itemId)
                val requestCode = stableCode(
                    "alarm",
                    type.name,
                    itemId,
                    offset.toString(),
                    target.toString()
                )
                specs += ReminderSpec(
                    type = type,
                    itemId = itemId,
                    title = title,
                    body = body,
                    targetAt = target,
                    offsetMinutes = offset,
                    triggerAtMillis = trigger.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli(),
                    notificationId = id,
                    requestCode = requestCode,
                    fullScreen = fullScreen,
                    persistent = persistent
                )
            }
        }

        data.assignments.filter { !it.done }.forEach { assignment ->
            val target = ScheduleEngine.dueDateTime(assignment)
            add(
                ReminderType.ASSIGNMENT,
                assignment.id,
                assignment.title,
                buildString {
                    if (assignment.courseName.isNotBlank()) append(assignment.courseName)
                },
                target,
                assignment.reminderOffsetsMinutes,
                fullScreen = false,
                persistent = true
            )
        }
        data.exams.filter { !it.done }.forEach { exam ->
            val target = ScheduleEngine.examDateTime(exam)
            add(
                ReminderType.EXAM,
                exam.id,
                exam.title,
                listOf(exam.location, exam.courseName).filter { it.isNotBlank() }.joinToString(" · "),
                target,
                exam.reminderOffsetsMinutes,
                fullScreen = settings.examFullScreen,
                persistent = false
            )
        }
        data.schedules.forEach { schedule ->
            val target = schedule.date.atTime(
                LocalTime.of(schedule.startMinute / 60, schedule.startMinute % 60)
            )
            add(
                ReminderType.SCHEDULE,
                schedule.id,
                schedule.title,
                listOf(schedule.location, schedule.notes).filter { it.isNotBlank() }.joinToString(" · "),
                target,
                schedule.reminderOffsetsMinutes,
                fullScreen = false,
                persistent = false
            )
        }
        data.notices.filter { !it.read }.forEach { notice ->
            val target = ScheduleEngine.noticeDateTime(notice) ?: return@forEach
            add(
                ReminderType.NOTICE,
                notice.id,
                notice.title,
                notice.summary.replace(Regex("""\s+"""), " ").take(90),
                target,
                notice.reminderOffsetsMinutes,
                fullScreen = false,
                persistent = true
            )
        }

        // Course occurrences are recurring; keep a rolling 14-day horizon.
        val today = now.toLocalDate()
        for (dayOffset in 0..13) {
            val date = today.plusDays(dayOffset.toLong())
            ScheduleEngine.agendaFor(data, date).blocks
                .filter { it.kind == com.example.lumen.data.model.EntryKind.COURSE }
                .forEach { block ->
                    val target = date.atTime(LocalTime.of(block.startMinute / 60, block.startMinute % 60))
                    add(
                        ReminderType.SCHEDULE,
                        block.id,
                        block.title,
                        block.subtitle,
                        target,
                        override = null,
                        fullScreen = false,
                        persistent = false
                    )
                }
        }

        return specs.sortedBy { it.triggerAtMillis }
    }

    private fun scheduleAlarm(context: Context, spec: ReminderSpec, settings: NotificationSettings) {
        val intent = Intent(context, ReminderReceiver::class.java).apply {
            action = ACTION_REMIND
            putExtra(EXTRA_TYPE, spec.type.name)
            putExtra(EXTRA_ITEM_ID, spec.itemId)
            putExtra(EXTRA_TITLE, spec.title)
            putExtra(EXTRA_BODY, spec.body)
            putExtra(EXTRA_TARGET_AT, spec.targetAt.atZone(ZoneId.systemDefault()).toInstant().toEpochMilli())
            putExtra(EXTRA_NOTIFICATION_ID, spec.notificationId)
            putExtra(EXTRA_OFFSET_MINUTES, spec.offsetMinutes)
            putExtra(EXTRA_FULL_SCREEN, spec.fullScreen)
            putExtra(EXTRA_PERSISTENT, spec.persistent)
        }
        val pendingIntent = PendingIntent.getBroadcast(
            context,
            spec.requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )
        schedulePendingIntent(context, pendingIntent, spec.triggerAtMillis, settings)
    }

    private fun schedulePendingIntent(
        context: Context,
        pendingIntent: PendingIntent,
        triggerAtMillis: Long,
        settings: NotificationSettings
    ) {
        val alarmManager = context.getSystemService(AlarmManager::class.java) ?: return
        val exact = settings.exactAlarms && canScheduleExact(context)
        runCatching {
            if (exact) {
                alarmManager.setExactAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )
            } else {
                alarmManager.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    triggerAtMillis,
                    pendingIntent
                )
            }
        }
    }

    private fun cancelStoredAlarms(context: Context) {
        val saved = prefs(context).getStringSet(KEY_ALARMS, emptySet()).orEmpty()
        saved.forEach { raw ->
            val code = raw.toIntOrNull() ?: return@forEach
            val intent = Intent(context, ReminderReceiver::class.java).apply {
                action = ACTION_REMIND
            }
            val pending = PendingIntent.getBroadcast(
                context,
                code,
                intent,
                PendingIntent.FLAG_NO_CREATE or PendingIntent.FLAG_IMMUTABLE
            )
            if (pending != null) {
                context.getSystemService(AlarmManager::class.java)?.cancel(pending)
                pending.cancel()
            }
        }
        prefs(context).edit().remove(KEY_ALARMS).apply()
    }

    private fun cancelStoredNotifications(context: Context) {
        val ids = prefs(context).getStringSet(KEY_ACTIVE, emptySet()).orEmpty()
        ids.forEach { raw -> raw.toIntOrNull()?.let { cancelNotification(context, it) } }
        prefs(context).edit().remove(KEY_ACTIVE).apply()
    }

    private fun cancelInactiveNotifications(
        context: Context,
        active: Set<Int>
    ) {
        val previous = prefs(context).getStringSet(KEY_ACTIVE, emptySet()).orEmpty()
            .mapNotNull { it.toIntOrNull() }
            .toSet()
        (previous - active).forEach { cancelNotification(context, it) }
        prefs(context).edit()
            .putStringSet(KEY_ACTIVE, active.map { it.toString() }.toSet())
            .apply()
    }

    private fun activeNotificationIds(
        data: LumenData,
        settings: NotificationSettings,
        now: LocalDateTime
    ): Set<Int> {
        val ids = mutableSetOf<Int>()
        fun add(type: ReminderType, id: String) {
            if (!type.enabled(settings)) return
            ids += stableCode("notification", type.name, id)
        }
        data.assignments.filter { !it.done }.forEach { add(ReminderType.ASSIGNMENT, it.id) }
        data.exams.filter { !it.done }.forEach { add(ReminderType.EXAM, it.id) }
        data.schedules
            .filter { it.date.atTime(LocalTime.of(it.startMinute / 60, it.startMinute % 60)) > now }
            .forEach { add(ReminderType.SCHEDULE, it.id) }
        data.notices.filter { !it.read && it.deadlineDateIso != null }
            .forEach { add(ReminderType.NOTICE, it.id) }
        val today = now.toLocalDate()
        for (offset in 0..13) {
            val date = today.plusDays(offset.toLong())
            ScheduleEngine.agendaFor(data, date).blocks
                .filter { it.kind == com.example.lumen.data.model.EntryKind.COURSE }
                .forEach { add(ReminderType.SCHEDULE, it.id) }
        }
        return ids
    }

    private fun hasActiveType(
        data: LumenData,
        settings: NotificationSettings,
        type: ReminderType,
        now: LocalDateTime
    ): Boolean {
        if (!type.enabled(settings)) return false
        return when (type) {
            ReminderType.ASSIGNMENT -> data.assignments.any { !it.done }
            ReminderType.EXAM -> data.exams.any { !it.done }
            ReminderType.NOTICE -> data.notices.any { !it.read && it.deadlineDateIso != null }
            ReminderType.SCHEDULE -> {
                data.schedules.any {
                    it.date.atTime(LocalTime.of(it.startMinute / 60, it.startMinute % 60)) > now
                } || (0..13).any { offset ->
                    val date = now.toLocalDate().plusDays(offset.toLong())
                    ScheduleEngine.agendaFor(data, date).blocks.any {
                        it.kind == com.example.lumen.data.model.EntryKind.COURSE
                    }
                }
            }
        }
    }

    @SuppressLint("MissingPermission")
    fun postNotification(context: Context, intent: Intent) {
        val appContext = context.applicationContext
        NotificationChannels.create(appContext)
        if (!canPostNotifications(appContext)) return
        val data = runCatching { LumenRepository(appContext).snapshot() }.getOrNull() ?: return
        val settings = data.prefs.notifications
        if (!settings.enabled) return
        val type = runCatching {
            ReminderType.valueOf(intent.getStringExtra(EXTRA_TYPE).orEmpty())
        }.getOrNull() ?: return
        if (!type.enabled(settings)) return
        val itemId = intent.getStringExtra(EXTRA_ITEM_ID).orEmpty()
        if (!isStillActive(data, type, itemId)) return

        val notificationId = intent.getIntExtra(
            EXTRA_NOTIFICATION_ID,
            stableCode("notification", type.name, itemId)
        )
        val title = intent.getStringExtra(EXTRA_TITLE).orEmpty()
        val body = intent.getStringExtra(EXTRA_BODY).orEmpty()
        val targetAt = intent.getLongExtra(EXTRA_TARGET_AT, System.currentTimeMillis())
        val quiet = isQuietNow(settings)
        val fullScreen = intent.getBooleanExtra(EXTRA_FULL_SCREEN, false) && !quiet
        val persistent = intent.getBooleanExtra(EXTRA_PERSISTENT, false)
        val channelId = NotificationChannels.forType(type)

        val openIntent = Intent(appContext, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val openPending = PendingIntent.getActivity(
            appContext,
            stableCode("open", type.name, itemId),
            openIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        )

        val builder = NotificationCompat.Builder(appContext, channelId)
            .setSmallIcon(NotificationChannels.smallIcon())
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setContentIntent(openPending)
            .setWhen(targetAt)
            .setShowWhen(true)
            .setAutoCancel(!persistent)
            .setOngoing(persistent)
            .setOnlyAlertOnce(false)
            .setCategory(
                if (type == ReminderType.EXAM) NotificationCompat.CATEGORY_ALARM
                else NotificationCompat.CATEGORY_REMINDER
            )
            .setPriority(
                if (type == ReminderType.EXAM) NotificationCompat.PRIORITY_HIGH
                else NotificationCompat.PRIORITY_DEFAULT
            )
            .setVisibility(
                if (settings.hideCourseOnLockScreen) NotificationCompat.VISIBILITY_SECRET
                else NotificationCompat.VISIBILITY_PRIVATE
            )

        if (quiet) {
            builder.setSilent(true)
        }
        if (fullScreen) {
            builder.setFullScreenIntent(openPending, true)
        }
        if (settings.groupNotifications) {
            builder.setGroup(groupKey(type))
            builder.setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
        }

        if (type == ReminderType.ASSIGNMENT) {
            val complete = Intent(appContext, ReminderActionReceiver::class.java).apply {
                action = ACTION_COMPLETE_ASSIGNMENT
                putExtra(EXTRA_TYPE, type.name)
                putExtra(EXTRA_ITEM_ID, itemId)
                putExtra(EXTRA_NOTIFICATION_ID, notificationId)
            }
            builder.addAction(
                0,
                "完成",
                PendingIntent.getBroadcast(
                    appContext,
                    stableCode("complete", type.name, itemId),
                    complete,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
        } else if (type == ReminderType.NOTICE) {
            val read = Intent(appContext, ReminderActionReceiver::class.java).apply {
                action = ACTION_MARK_NOTICE_READ
                putExtra(EXTRA_TYPE, type.name)
                putExtra(EXTRA_ITEM_ID, itemId)
                putExtra(EXTRA_NOTIFICATION_ID, notificationId)
            }
            builder.addAction(
                0,
                "已读",
                PendingIntent.getBroadcast(
                    appContext,
                    stableCode("read", type.name, itemId),
                    read,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )
            )
        }

        val snoozeIntent = Intent(appContext, SnoozeActivity::class.java).apply {
            putExtras(intent)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        builder.addAction(
            0,
            "稍后",
            PendingIntent.getActivity(
                appContext,
                stableCode("snooze", type.name, itemId),
                snoozeIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            )
        )
        builder.addAction(0, "打开", openPending)

        runCatching {
            NotificationManagerCompat.from(appContext).notify(notificationId, builder.build())
        }
        if (settings.groupNotifications) {
            postGroupSummary(appContext, type, quiet)
        }
    }

    @SuppressLint("MissingPermission")
    private fun postGroupSummary(context: Context, type: ReminderType, quiet: Boolean) {
        if (!canPostNotifications(context)) return
        val group = groupKey(type)
        val builder = NotificationCompat.Builder(context, NotificationChannels.forType(type))
            .setSmallIcon(NotificationChannels.smallIcon())
            .setContentTitle("Lumen · ${NotificationChannels.channelLabel(type)}")
            .setContentText("有新的学习提醒")
            .setGroup(group)
            .setGroupSummary(true)
            .setGroupAlertBehavior(NotificationCompat.GROUP_ALERT_CHILDREN)
            .setAutoCancel(true)
            .setOnlyAlertOnce(true)
            .setPriority(NotificationCompat.PRIORITY_LOW)
        if (quiet) builder.setSilent(true)
        runCatching {
            NotificationManagerCompat.from(context).notify(groupCode(type), builder.build())
        }
    }

    private fun isStillActive(data: LumenData, type: ReminderType, itemId: String): Boolean =
        when (type) {
            ReminderType.ASSIGNMENT -> data.assignments.any { it.id == itemId && !it.done }
            ReminderType.EXAM -> data.exams.any { it.id == itemId && !it.done }
            ReminderType.NOTICE -> data.notices.any { it.id == itemId && !it.read }
            ReminderType.SCHEDULE -> data.schedules.any { it.id == itemId } ||
                itemId.startsWith("course-")
        }

    private fun groupKey(type: ReminderType) = "lumen_group_${type.name.lowercase(Locale.ROOT)}"
    private fun groupCode(type: ReminderType) = stableCode("group", type.name)

    private fun stableCode(vararg parts: String): Int =
        parts.joinToString("|").hashCode()

    private fun canPostNotifications(context: Context): Boolean =
        Build.VERSION.SDK_INT < 33 ||
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) == PackageManager.PERMISSION_GRANTED

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
}
