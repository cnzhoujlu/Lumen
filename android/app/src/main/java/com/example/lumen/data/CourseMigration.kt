package com.example.lumen.data

import com.example.lumen.data.model.Course
import com.example.lumen.data.model.CourseSlot
import com.example.lumen.data.model.LumenData
import java.util.Locale

/**
 * Converts legacy one-slot courses to [CourseSlot]s and folds courses with the
 * same name into one course with multiple meeting slots.
 *
 * The merge is deliberately conservative:
 *  - only exact names (trimmed, case-insensitive) are merged;
 *  - distinct weekday/period/week/parity/room combinations are all preserved;
 *  - duplicate slot combinations are removed;
 *  - assignments and exams are re-pointed at the surviving course id.
 */
object CourseMigration {

    fun migrate(data: LumenData): LumenData {
        val needsNormalization = data.schemaVersion < 2 ||
            data.courses.any { it.slots.isEmpty() && it.weekdays.isNotEmpty() }
        if (!needsNormalization && data.courses.groupBy(::key).size == data.courses.size) {
            return data
        }

        val groups = data.courses.groupBy(::key)
        val idMap = mutableMapOf<String, String>()
        val merged = groups.values.map { group ->
            val primary = group.minByOrNull { it.createdAt } ?: group.first()
            group.forEach { idMap[it.id] = primary.id }
            val slots = group
                .flatMap { course ->
                    course.normalizedSlots.mapIndexed { index, slot ->
                        slot.copy(
                            id = slot.id.ifBlank { "slot-${course.id}-$index" },
                            weekdays = slot.weekdays.distinct().sorted(),
                            room = slot.room.trim(),
                            teacher = slot.teacher.ifBlank { course.teacher.trim() }
                        )
                    }
                }
                .distinctBy(::slotKey)
            primary.copy(
                name = primary.name.trim(),
                teacher = group.firstOrNull { it.teacher.isNotBlank() }?.teacher?.trim()
                    ?: primary.teacher.trim(),
                slots = slots,
                // Legacy fields are cleared after migration.
                room = "",
                weekdays = emptyList(),
                startPeriod = 1,
                endPeriod = 1,
                startWeek = 1,
                endWeek = 16,
                createdAt = group.minOfOrNull { it.createdAt } ?: primary.createdAt,
                updatedAt = group.maxOfOrNull { it.updatedAt } ?: primary.updatedAt
            )
        }

        val assignments = data.assignments.map { assignment ->
            assignment.copy(
                courseId = assignment.courseId?.let { idMap[it] ?: it }
            )
        }
        val exams = data.exams.map { exam ->
            exam.copy(courseId = exam.courseId?.let { idMap[it] ?: it })
        }

        return data.copy(
            schemaVersion = 2,
            courses = merged,
            assignments = assignments,
            exams = exams
        )
    }

    private fun key(course: Course): String =
        if (course.name.isBlank()) {
            "__blank_${course.id}"
        } else {
            course.name.trim().lowercase(Locale.ROOT)
        }

    private fun slotKey(slot: CourseSlot): String = buildString {
        append(slot.weekdays.sorted().joinToString(","))
        append('|')
        append(slot.startPeriod)
        append('-')
        append(slot.endPeriod)
        append('|')
        append(slot.startWeek)
        append('-')
        append(slot.endWeek)
        append('|')
        append(slot.parity.name)
        append('|')
        append(slot.room.trim())
        append('|')
        append(slot.teacher.trim())
    }
}
