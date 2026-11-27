package com.example.lumen.ui

import android.app.Application
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.example.lumen.data.LumenRepository
import com.example.lumen.data.model.AppPrefs
import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.EntrySource
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Mistake
import com.example.lumen.data.model.Notice
import com.example.lumen.data.model.PeriodSlot
import com.example.lumen.data.model.ResourceNote
import com.example.lumen.data.model.ScheduleItem
import com.example.lumen.data.model.SemesterConfig
import com.example.lumen.data.model.StudyResource
import com.example.lumen.data.model.XuexitongState
import com.example.lumen.data.xuexitong.XuexitongBridge
import com.example.lumen.data.xuexitong.XuexitongReport
import com.example.lumen.domain.AssignmentOcrDraft
import com.example.lumen.domain.DEVELOPER_PASSWORD
import com.example.lumen.domain.DeveloperPreviewData
import com.example.lumen.domain.DeveloperPreviewOptions
import com.example.lumen.domain.DeveloperPreviewState
import kotlinx.coroutines.flow.MutableSharedFlow
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.SharingStarted
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asSharedFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.stateIn
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.util.UUID

class LumenViewModel(application: Application) : AndroidViewModel(application) {

    private val repository = LumenRepository(application)
    private val xuexitongBridge by lazy { XuexitongBridge(application, repository) }

    val isXuexitongLoggedIn: Boolean get() = xuexitongBridge.isLoggedIn

    val data: StateFlow<LumenData> = repository.data.stateIn(
        scope = viewModelScope,
        started = SharingStarted.WhileSubscribed(5_000),
        initialValue = repository.snapshot()
    )

    private val _messages = MutableSharedFlow<String>(extraBufferCapacity = 8)
    val messages = _messages.asSharedFlow()

    private val _developerPreview = MutableStateFlow(DeveloperPreviewState())
    val developerPreview = _developerPreview.asStateFlow()

    private fun message(text: String) {
        _messages.tryEmit(text)
    }

    fun enterDeveloperPreview(password: String): Boolean {
        if (password != DEVELOPER_PASSWORD) return false
        _developerPreview.value = _developerPreview.value.copy(unlocked = true)
        return true
    }

    fun updateDeveloperOptions(
        transform: (DeveloperPreviewOptions) -> DeveloperPreviewOptions
    ) {
        val next = _developerPreview.value.copy(
            options = transform(_developerPreview.value.options)
        )
        _developerPreview.value = next
        applyDeveloperPreview(next)
    }

    fun exitDeveloperPreview() {
        viewModelScope.launch {
            repository.setPreview(null)
            _developerPreview.value = DeveloperPreviewState()
            message("已退出开发者预览，真实数据已恢复")
        }
    }

    private fun applyDeveloperPreview(state: DeveloperPreviewState) {
        viewModelScope.launch {
            if (!state.active) {
                repository.setPreview(null)
            } else {
                repository.setPreview(
                    DeveloperPreviewData.build(
                        base = repository.baseSnapshot(),
                        options = state.options
                    )
                )
            }
        }
    }

    fun saveSemester(startDate: LocalDate, totalWeeks: Int) {
        if (totalWeeks !in 1..30) {
            message("周数需在 1–30 之间")
            return
        }
        viewModelScope.launch {
            repository.update { current ->
                current.copy(semester = SemesterConfig(startDate.toString(), totalWeeks))
            }
            message("学期设置已保存")
        }
    }

    fun savePeriods(periods: List<PeriodSlot>) {
        if (periods.isEmpty()) {
            message("至少需要一节课")
            return
        }
        viewModelScope.launch {
            repository.update { it.copy(periods = periods.sortedBy { slot -> slot.index }) }
            message("课节时间已保存")
        }
    }

    fun saveCourse(course: Course) {
        viewModelScope.launch {
            var isNew = false
            repository.update { current ->
                val now = System.currentTimeMillis()
                val clean = course.copy(updatedAt = now)
                isNew = current.courses.none { it.id == course.id }
                if (!isNew) {
                    current.copy(courses = current.courses.map { if (it.id == course.id) clean else it })
                } else {
                    current.copy(courses = current.courses + clean.copy(createdAt = now))
                }
            }
            message(if (isNew) "课程已添加" else "课程已保存")
        }
    }

    fun deleteCourse(courseId: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    courses = current.courses.filterNot { it.id == courseId },
                    assignments = current.assignments.map {
                        if (it.courseId == courseId) it.copy(courseId = null) else it
                    },
                    exams = current.exams.map {
                        if (it.courseId == courseId) it.copy(courseId = null) else it
                    }
                )
            }
            message("课程已删除")
        }
    }

    fun addSchedule(
        title: String,
        date: LocalDate,
        startMinute: Int,
        endMinute: Int,
        location: String,
        notes: String,
        category: String = "STUDY",
        reminderOffsetsMinutes: List<Int>? = null
    ) {
        if (endMinute <= startMinute) {
            message("结束时间需晚于开始时间")
            return
        }
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    schedules = current.schedules + ScheduleItem(
                        id = "schedule-${UUID.randomUUID()}",
                        title = title.trim(),
                        dateIso = date.toString(),
                        startMinute = startMinute,
                        endMinute = endMinute,
                        location = location.trim(),
                        notes = notes.trim(),
                        category = category,
                        reminderOffsetsMinutes = reminderOffsetsMinutes
                    )
                )
            }
            message("日程已添加")
        }
    }

    fun importOcrAssignments(drafts: List<AssignmentOcrDraft>) {
        if (drafts.isEmpty()) return
        viewModelScope.launch {
            var added = 0
            var merged = 0
            repository.update { current ->
                val next = current.assignments.toMutableList()
                drafts.forEach { draft ->
                    val normalizedTitle = dedupeKey(draft.title)
                    val normalizedCourse = dedupeKey(draft.courseName)
                    val index = next.indexOfFirst { existing ->
                        !existing.done &&
                            dedupeKey(existing.title) == normalizedTitle &&
                            (normalizedCourse.isBlank() ||
                                dedupeKey(existing.courseName) == normalizedCourse ||
                                existing.courseId == draft.courseId)
                    }
                    if (index >= 0) {
                        val old = next[index]
                        next[index] = old.copy(
                            courseId = draft.courseId ?: old.courseId,
                            courseName = draft.courseName.ifBlank { old.courseName },
                            dueDateIso = draft.dueDate.toString(),
                            dueMinute = draft.dueMinute,
                            dueSecond = draft.dueSecond,
                            sourcePlatform = draft.sourcePlatform.ifBlank { old.sourcePlatform },
                            sourcePackage = draft.sourcePackage.ifBlank { old.sourcePackage },
                            importedFromScreenshot = true,
                            updatedAt = System.currentTimeMillis()
                        )
                        merged++
                    } else {
                        next += Assignment(
                            id = "assignment-${UUID.randomUUID()}",
                            title = draft.title,
                            courseId = draft.courseId,
                            courseName = draft.courseName,
                            dueDateIso = draft.dueDate.toString(),
                            dueMinute = draft.dueMinute,
                            dueSecond = draft.dueSecond,
                            sourcePlatform = draft.sourcePlatform,
                            sourcePackage = draft.sourcePackage,
                            importedFromScreenshot = true
                        )
                        added++
                    }
                }
                current.copy(assignments = next)
            }
            message(
                buildString {
                    append("已导入 $added 项")
                    if (merged > 0) append("，合并 $merged 项")
                }
            )
        }
    }

    private fun dedupeKey(value: String): String =
        value.lowercase()
            .replace(Regex("""[\s\p{Punct}，。；：、！？（）【】《》“”‘’]"""), "")
            .trim()

    fun addAssignment(
        title: String,
        courseId: String?,
        courseName: String,
        dueDate: LocalDate,
        dueMinute: Int,
        notes: String,
        reminderOffsetsMinutes: List<Int>? = null
    ) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    assignments = current.assignments + Assignment(
                        id = "assignment-${UUID.randomUUID()}",
                        title = title.trim(),
                        courseId = courseId,
                        courseName = courseName.trim(),
                        dueDateIso = dueDate.toString(),
                        dueMinute = dueMinute,
                        notes = notes.trim(),
                        reminderOffsetsMinutes = reminderOffsetsMinutes
                    )
                )
            }
            message("作业已添加")
        }
    }

    fun addExam(
        title: String,
        courseId: String?,
        courseName: String,
        date: LocalDate,
        startMinute: Int,
        endMinute: Int,
        location: String,
        notes: String,
        openBook: Boolean? = null,
        deliveryMode: String = "OFFLINE",
        scoreType: String = "RAW",
        scoreNote: String = "",
        reminderOffsetsMinutes: List<Int>? = null
    ) {
        if (endMinute <= startMinute) {
            message("结束时间需晚于开始时间")
            return
        }
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    exams = current.exams + Exam(
                        id = "exam-${UUID.randomUUID()}",
                        title = title.trim(),
                        courseId = courseId,
                        courseName = courseName.trim(),
                        dateIso = date.toString(),
                        startMinute = startMinute,
                        endMinute = endMinute,
                        location = location.trim(),
                        notes = notes.trim(),
                        openBook = openBook,
                        deliveryMode = deliveryMode,
                        scoreType = scoreType,
                        scoreNote = scoreNote.trim(),
                        reminderOffsetsMinutes = reminderOffsetsMinutes
                    )
                )
            }
            message("考试已添加")
        }
    }

    fun addNotice(
        title: String,
        summary: String,
        deadlineDate: LocalDate?,
        deadlineMinute: Int?,
        urgencyLevel: Int = 1,
        reminderOffsetsMinutes: List<Int>? = null
    ) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    notices = current.notices + Notice(
                        id = "notice-${UUID.randomUUID()}",
                        title = title.trim(),
                        summary = summary.trim(),
                        deadlineDateIso = deadlineDate?.toString(),
                        deadlineMinute = deadlineMinute,
                        urgencyLevel = urgencyLevel.coerceIn(1, 3),
                        reminderOffsetsMinutes = reminderOffsetsMinutes
                    )
                )
            }
            message("通知已添加")
        }
    }

    fun addNotices(notices: List<Notice>) {
        if (notices.isEmpty()) return
        viewModelScope.launch {
            repository.update { current ->
                current.copy(notices = current.notices + notices)
            }
            message("已添加 ${notices.size} 条提醒")
        }
    }

    fun toggleAssignmentDone(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    assignments = current.assignments.map {
                        if (it.id == id) it.copy(done = !it.done, updatedAt = System.currentTimeMillis()) else it
                    }
                )
            }
        }
    }

    fun toggleExamDone(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    exams = current.exams.map {
                        if (it.id == id) it.copy(done = !it.done, updatedAt = System.currentTimeMillis()) else it
                    }
                )
            }
        }
    }

    fun markNoticeRead(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    notices = current.notices.map {
                        if (it.id == id) it.copy(read = true) else it
                    }
                )
            }
        }
    }

    fun deleteAssignment(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(assignments = current.assignments.filterNot { it.id == id })
            }
        }
    }

    fun deleteExam(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(exams = current.exams.filterNot { it.id == id })
            }
        }
    }

    fun deleteSchedule(id: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(schedules = current.schedules.filterNot { it.id == id })
            }
        }
    }

    fun updatePrefs(transform: (AppPrefs) -> AppPrefs) {
        viewModelScope.launch {
            repository.update { it.copy(prefs = transform(it.prefs)) }
        }
    }

    fun acceptXuexitongRisk() {
        updatePrefs { it.copy(xuexitongRiskAcceptedAt = System.currentTimeMillis()) }
    }

    fun updateXuexitongState(transform: (XuexitongState) -> XuexitongState) {
        viewModelScope.launch {
            repository.update { it.copy(xuexitong = transform(it.xuexitong)) }
        }
    }

    fun addImportedAssignments(items: List<Assignment>, notices: List<Notice> = emptyList()) {
        if (items.isEmpty() && notices.isEmpty()) return
        viewModelScope.launch {
            repository.update { current ->
                val existingKeys = current.assignments.mapNotNull { it.externalKey }.toSet()
                val newItems = items.filter { it.externalKey == null || it.externalKey !in existingKeys }
                current.copy(
                    assignments = current.assignments + newItems,
                    notices = current.notices + notices
                )
            }
        }
    }

    fun addImportedExams(items: List<Exam>, notices: List<Notice> = emptyList()) {
        if (items.isEmpty() && notices.isEmpty()) return
        viewModelScope.launch {
            repository.update { current ->
                val existingKeys = current.exams.mapNotNull { it.externalKey }.toSet()
                val newItems = items.filter { it.externalKey == null || it.externalKey !in existingKeys }
                current.copy(
                    exams = current.exams + newItems,
                    notices = current.notices + notices
                )
            }
        }
    }

    fun replaceXuexitongData(xuexitong: XuexitongState, newAssignments: List<Assignment>, newExams: List<Exam>, notices: List<Notice>) {
        viewModelScope.launch {
            repository.update { current ->
                val assignmentKeys = current.assignments.mapNotNull { it.externalKey }.toSet()
                val examKeys = current.exams.mapNotNull { it.externalKey }.toSet()
                current.copy(
                    assignments = current.assignments + newAssignments.filter {
                        it.externalKey == null || it.externalKey !in assignmentKeys
                    },
                    exams = current.exams + newExams.filter {
                        it.externalKey == null || it.externalKey !in examKeys
                    },
                    notices = current.notices + notices,
                    xuexitong = xuexitong
                )
            }
        }
    }

    fun addSyncNotice(title: String, summary: String, warnings: String = "") {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    notices = current.notices + Notice(
                        id = "notice-${UUID.randomUUID()}",
                        title = title,
                        summary = summary,
                        source = EntrySource.XUEXITONG
                    )
                )
            }
        }
    }

    fun addResourceNote(resourceId: String, content: String) {
        if (content.isBlank()) return
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    resources = current.resources.map { resource ->
                        if (resource.id == resourceId) {
                            resource.copy(
                                notes = resource.notes + ResourceNote(
                                    id = "note-${UUID.randomUUID()}",
                                    content = content.trim()
                                )
                            )
                        } else {
                            resource
                        }
                    }
                )
            }
        }
    }

    fun updateResource(
        resourceId: String,
        title: String? = null,
        courseId: String? = null,
        courseName: String? = null,
        progressPercent: Int? = null,
        lastPosition: String? = null,
        markOpened: Boolean = false
    ) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    resources = current.resources.map { resource ->
                        if (resource.id != resourceId) return@map resource
                        resource.copy(
                            title = title?.trim()?.takeIf { it.isNotBlank() } ?: resource.title,
                            courseId = courseId ?: resource.courseId,
                            courseName = courseName ?: resource.courseName,
                            progressPercent = progressPercent?.coerceIn(0, 100)
                                ?: resource.progressPercent,
                            lastPosition = lastPosition ?: resource.lastPosition,
                            lastOpenedAt = if (markOpened) {
                                System.currentTimeMillis()
                            } else {
                                resource.lastOpenedAt
                            }
                        )
                    }
                )
            }
        }
    }

    fun bindResourceCourse(resourceId: String, courseId: String?, courseName: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    resources = current.resources.map {
                        if (it.id == resourceId) {
                            it.copy(courseId = courseId, courseName = courseName)
                        } else {
                            it
                        }
                    }
                )
            }
        }
    }

    fun deleteResource(resourceId: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(resources = current.resources.filterNot { it.id == resourceId })
            }
        }
    }

    fun addMistake(mistake: Mistake) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(mistakes = current.mistakes + mistake)
            }
            message("错题已保存")
        }
    }

    fun updateMistake(
        mistakeId: String,
        transform: (Mistake) -> Mistake
    ) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    mistakes = current.mistakes.map {
                        if (it.id == mistakeId) transform(it) else it
                    }
                )
            }
        }
    }

    fun deleteMistake(mistakeId: String) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(mistakes = current.mistakes.filterNot { it.id == mistakeId })
            }
        }
    }

    fun recordMistakeReview(mistakeId: String, correct: Boolean) {
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    mistakes = current.mistakes.map {
                        if (it.id == mistakeId) {
                            it.copy(
                                reviewCount = it.reviewCount + 1,
                                correctCount = it.correctCount + if (correct) 1 else 0,
                                lastReviewedAt = System.currentTimeMillis()
                            )
                        } else {
                            it
                        }
                    }
                )
            }
        }
    }

    fun importResourceFromUri(
        uri: Uri,
        courseId: String? = null,
        takePersistablePermission: Boolean = true
    ) {
        val app = getApplication<Application>()
        val resolver = app.contentResolver
        var displayName = ""
        var size = 0L
        runCatching {
            resolver.query(uri, null, null, null, null)?.use { cursor ->
                if (cursor.moveToFirst()) {
                    val nameIndex = cursor.getColumnIndex(OpenableColumns.DISPLAY_NAME)
                    val sizeIndex = cursor.getColumnIndex(OpenableColumns.SIZE)
                    if (nameIndex >= 0) displayName = cursor.getString(nameIndex).orEmpty()
                    if (sizeIndex >= 0) size = cursor.getLong(sizeIndex)
                }
            }
        }
        if (displayName.isBlank()) displayName = uri.lastPathSegment.orEmpty().substringAfterLast('/')
        val mime = resolver.getType(uri).orEmpty()
        val course = courseId?.let { id -> repository.snapshot().courses.firstOrNull { it.id == id } }
        if (takePersistablePermission) {
            runCatching {
                resolver.takePersistableUriPermission(
                    uri,
                    Intent.FLAG_GRANT_READ_URI_PERMISSION
                )
            }
        }
        val title = displayName.substringBeforeLast('.').ifBlank { "未命名资料" }
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    resources = current.resources + StudyResource(
                        id = "resource-${UUID.randomUUID()}",
                        title = title,
                        uri = uri.toString(),
                        displayName = displayName,
                        mimeType = mime,
                        sizeBytes = size,
                        courseId = course?.id,
                        courseName = course?.name.orEmpty()
                    )
                )
            }
            message("资料已导入资料库")
        }
    }

    fun importExternalResource(intent: Intent?) {
        val uri = intent?.data ?: intent?.getParcelableExtra(Intent.EXTRA_STREAM) as? Uri
        if (uri == null) return
        importResourceFromUri(uri, takePersistablePermission = true)
    }

    fun clearAllData() {
        viewModelScope.launch {
            val current = repository.snapshot()
            repository.replace(
                LumenData(
                    prefs = current.prefs.copy(xuexitongRiskAcceptedAt = current.prefs.xuexitongRiskAcceptedAt),
                    xuexitong = current.xuexitong
                )
            )
            message("本地学习数据已清空")
        }
    }

    fun onXuexitongLoginSuccess() {
        val login = xuexitongBridge.onWebLoginSuccess()
        viewModelScope.launch {
            repository.update { current ->
                current.copy(
                    xuexitong = current.xuexitong.copy(
                        loggedIn = true,
                        nickname = login.nickname,
                        uid = login.uid,
                        savedAt = login.savedAt
                    )
                )
            }
        }
    }

    suspend fun syncXuexitong(): Result<XuexitongReport> = xuexitongBridge.sync()

    fun signOutXuexitong() {
        xuexitongBridge.signOut()
        viewModelScope.launch {
            repository.update { it.copy(xuexitong = XuexitongState()) }
            message("学习通连接已断开")
        }
    }

    fun debugSeed(data: LumenData) {
        viewModelScope.launch {
            repository.replace(data)
        }
    }
}
