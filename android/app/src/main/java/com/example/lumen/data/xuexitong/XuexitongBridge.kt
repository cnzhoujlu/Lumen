package com.example.lumen.data.xuexitong

import android.content.Context
import com.example.lumen.data.LumenRepository
import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.EntrySource
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.XuexitongState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.time.LocalDate
import java.util.UUID

data class XuexitongReport(
    val courseCount: Int,
    val homeworkFetched: Int,
    val examsFetched: Int,
    val newAssignments: Int,
    val newExams: Int,
    val skippedWithoutDeadline: Int,
    val warnings: List<String>
)

/**
 * Maps the read-only Chaoxing payload into LUMEN's local data.
 *
 * Important: courses are never created here. A course is only created from the
 * course-settings screen; imported items either link by exact course name or keep
 * the course name as metadata.
 */
class XuexitongBridge(
    context: Context,
    private val repository: LumenRepository
) {
    private val appContext = context.applicationContext
    val store = XuexitongStore(appContext)
    private val client = ChaoxingClient(store)

    val isLoggedIn: Boolean get() = store.loggedIn

    fun onWebLoginSuccess(): XuexitongState {
        store.exportFromWebView()
        if (store.nickname.isBlank()) store.nickname = "学习通用户"
        store.uid = store.cookiesFor("i.chaoxing.com")
            .firstOrNull { it.name == "_uid" }?.value.orEmpty()
        return XuexitongState(
            loggedIn = true,
            nickname = store.nickname,
            uid = store.uid,
            savedAt = store.savedAt
        )
    }

    fun signOut() {
        store.clear()
    }

    suspend fun sync(): Result<XuexitongReport> {
        if (!store.loggedIn) {
            return Result.failure(ChaoxingException("请先在应用内登录学习通"))
        }
        return runCatching {
            withContext(Dispatchers.IO) {
                val warnings = mutableListOf<String>()
                val courses = client.fetchCourses()
                val exams = runCatching { client.fetchExams() }
                    .onFailure { warnings += "考试列表：${it.message}" }
                    .getOrDefault(emptyList())
                val homework = runCatching { client.fetchHomework(courses) }
                    .onFailure { warnings += "作业列表：${it.message}" }
                    .getOrDefault(emptyList())

                val localCourses = repository.snapshot().courses
                val missingDeadline = homework.count { it.deadlineIso == null }
                if (missingDeadline > 0) {
                    warnings += "$missingDeadline 条作业未解析到截止时间，已跳过"
                }
                val missingExamTime = exams.count { it.dateIso == null || it.startMinute == null }
                if (missingExamTime > 0) {
                    warnings += "$missingExamTime 场考试未解析到时间，已跳过"
                }

                val importedAssignments = homework.mapNotNull { item ->
                    val dueDate = item.deadlineIso?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
                        ?: return@mapNotNull null
                    val dueMinute = item.deadlineMinute ?: (23 * 60 + 59)
                    val matchedCourse = localCourses.firstOrNull {
                        it.name.equals(item.courseName, ignoreCase = true)
                    }
                    val key = "xuexitong:homework:${item.courseName}:${item.title}:$dueDate:$dueMinute"
                    Assignment(
                        id = "assignment-xt-${UUID.randomUUID()}",
                        title = item.title,
                        courseId = matchedCourse?.id,
                        courseName = item.courseName,
                        dueDateIso = dueDate.toString(),
                        dueMinute = dueMinute,
                        notes = "",
                        source = EntrySource.XUEXITONG,
                        externalKey = key,
                        done = item.status.contains("已完成") || item.status.contains("已交")
                    )
                }

                val importedExams = exams.mapNotNull { item ->
                    val date = item.dateIso?.let { runCatching { LocalDate.parse(it) }.getOrNull() }
                        ?: return@mapNotNull null
                    val start = item.startMinute ?: return@mapNotNull null
                    val end = item.endMinute ?: (start + 120)
                    val key = "xuexitong:exam:${item.name}:$date:$start"
                    Exam(
                        id = "exam-xt-${UUID.randomUUID()}",
                        title = item.name,
                        courseName = "",
                        dateIso = date.toString(),
                        startMinute = start,
                        endMinute = end,
                        location = item.location.orEmpty(),
                        notes = "学习通 · ${item.status}".trim(),
                        source = EntrySource.XUEXITONG,
                        externalKey = key
                    )
                }

                var addedAssignments = 0
                var addedExams = 0
                val now = System.currentTimeMillis()
                repository.update { current ->
                    val assignmentKeys = current.assignments.mapNotNull { it.externalKey }.toSet()
                    val examKeys = current.exams.mapNotNull { it.externalKey }.toSet()
                    val newAssignments = importedAssignments.filter {
                        it.externalKey == null || it.externalKey !in assignmentKeys
                    }
                    val newExams = importedExams.filter {
                        it.externalKey == null || it.externalKey !in examKeys
                    }
                    addedAssignments = newAssignments.size
                    addedExams = newExams.size
                    val summary = if (newAssignments.isEmpty() && newExams.isEmpty()) {
                        "本次没有新的作业或考试。课程与截止时间已核对。"
                    } else {
                        "新增 ${newAssignments.size} 项作业、${newExams.size} 场考试。仅同步标题、课程与截止时间。"
                    }
                    current.copy(
                        assignments = current.assignments + newAssignments,
                        exams = current.exams + newExams,
                        notices = current.notices + Notice(
                            id = "notice-xt-${UUID.randomUUID()}",
                            title = "学习通同步完成",
                            summary = summary,
                            createdAt = now,
                            source = EntrySource.XUEXITONG
                        ),
                        xuexitong = current.xuexitong.copy(
                            loggedIn = true,
                            nickname = store.nickname.ifBlank { "学习通用户" },
                            uid = store.uid,
                            savedAt = store.savedAt,
                            lastSyncAt = now,
                            importedAssignments = newAssignments.size,
                            importedExams = newExams.size,
                            lastWarning = warnings.joinToString("\n")
                        )
                    )
                }

                XuexitongReport(
                    courseCount = courses.size,
                    homeworkFetched = homework.size,
                    examsFetched = exams.size,
                    newAssignments = addedAssignments,
                    newExams = addedExams,
                    skippedWithoutDeadline = missingDeadline + missingExamTime,
                    warnings = warnings
                )
            }
        }
    }
}
