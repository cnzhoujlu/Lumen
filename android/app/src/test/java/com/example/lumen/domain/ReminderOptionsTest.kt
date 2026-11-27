package com.example.lumen.domain

import com.example.lumen.data.model.NotificationSettings
import com.example.lumen.notifications.NotificationScheduler
import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test
import java.time.LocalDateTime

class ReminderOptionsTest {

    private val settings = NotificationSettings()

    @Test
    fun `standard templates are the selected defaults`() {
        assertEquals(listOf(4320, 1440, 360, 60), settings.assignmentTemplateMinutes)
        assertEquals(listOf(10080, 2880, 120, 30), settings.examTemplateMinutes)
        assertEquals(listOf(1440, 60, 15), settings.scheduleTemplateMinutes)
        assertEquals(listOf(1440, 60, 10), settings.noticeTemplateMinutes)
    }

    @Test
    fun `an item override replaces the global template`() {
        assertEquals(
            listOf(60, 15, 5),
            effectiveReminderOffsets(listOf(5, 15, 60), ReminderType.ASSIGNMENT, settings)
        )
        assertEquals(
            emptyList<Int>(),
            effectiveReminderOffsets(emptyList(), ReminderType.EXAM, settings)
        )
        assertEquals(
            settings.noticeTemplateMinutes.sortedDescending(),
            effectiveReminderOffsets(null, ReminderType.NOTICE, settings)
        )
    }

    @Test
    fun `quiet hours support overnight ranges and weekends`() {
        val overnight = settings.copy(
            quietHoursEnabled = true,
            quietStartMinute = 23 * 60,
            quietEndMinute = 7 * 60
        )
        assertTrue(
            NotificationScheduler.isQuietNow(
                overnight,
                LocalDateTime.parse("2026-11-26T23:30:00")
            )
        )
        assertTrue(
            NotificationScheduler.isQuietNow(
                overnight,
                LocalDateTime.parse("2026-11-27T06:30:00")
            )
        )
        assertFalse(
            NotificationScheduler.isQuietNow(
                overnight,
                LocalDateTime.parse("2026-11-27T12:00:00")
            )
        )
        val weekend = settings.copy(weekendQuiet = true)
        assertTrue(
            NotificationScheduler.isQuietNow(
                weekend,
                LocalDateTime.parse("2026-11-28T12:00:00")
            )
        )
        assertFalse(
            NotificationScheduler.isQuietNow(
                weekend,
                LocalDateTime.parse("2026-11-30T12:00:00")
            )
        )
    }
}
