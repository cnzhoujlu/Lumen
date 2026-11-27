package com.example.lumen.ui.forms

import android.content.ClipboardManager
import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.domain.ReminderTextParser
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.domain.scheduleCategories
import com.example.lumen.ui.components.ChoicePill
import com.example.lumen.ui.components.DateInput
import com.example.lumen.ui.components.DropdownInput
import com.example.lumen.ui.components.FormSaveButton
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.FormTextField
import com.example.lumen.ui.components.ReminderOffsetsEditor
import com.example.lumen.ui.components.TimeInput
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import java.time.LocalDate
import java.time.LocalDateTime
import java.util.UUID

private data class CourseChoice(val id: String?, val name: String)

@Composable
private fun courseChoices(data: LumenData): List<CourseChoice> = buildList {
    add(CourseChoice(null, "不关联课程"))
    data.courses.sortedBy { it.name }.forEach { add(CourseChoice(it.id, it.name)) }
}

@Composable
fun AssignmentFormScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (String, String?, String, LocalDate, Int, String, List<Int>?) -> Unit
) {
    val choices = courseChoices(data)
    var title by rememberSaveable { mutableStateOf("") }
    var courseId by rememberSaveable { mutableStateOf<String?>(null) }
    var dueDate by rememberSaveable { mutableStateOf(LocalDate.now().plusDays(1)) }
    var dueMinute by rememberSaveable { mutableStateOf(23 * 60 + 59) }
    var notes by rememberSaveable { mutableStateOf("") }
    var reminderOffsets by rememberSaveable { mutableStateOf<List<Int>?>(null) }

    val selectedCourse = choices.firstOrNull { it.id == courseId } ?: choices.first()
    val valid = title.isNotBlank()

    FormScaffold(
        title = "新建作业",
        subtitle = "截止时间会同步到主页倒计时与时间线",
        onBack = onBack,
        onSave = {
            if (valid) {
                onSave(
                    title.trim(),
                    selectedCourse.id,
                    if (selectedCourse.id == null) "" else selectedCourse.name,
                    dueDate,
                    dueMinute,
                    notes,
                    reminderOffsets
                )
            }
        },
        saveEnabled = valid
    ) {
        FormSection(
            title = "作业信息",
            subtitle = "只记录任务本身，不读取或保存任何题目正文"
        ) {
            FormTextField(
                label = "作业名称",
                value = title,
                onValueChange = { title = it },
                placeholder = "例如：计算机组成原理实验"
            )
            DropdownInput(
                label = "所属课程",
                value = selectedCourse,
                options = choices,
                optionLabel = { it.name },
                onSelect = { courseId = it.id }
            )
            if (data.courses.isEmpty()) {
                Text(
                    text = "还没有本地课程。可先在课程设置中添加，或暂时不关联课程。",
                    color = FlowInkTertiary,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
        }

        FormSection(title = "截止时间") {
            DateInput(label = "截止日期", date = dueDate, onDateChange = { dueDate = it })
            TimeInput(label = "截止时间", minute = dueMinute, onMinuteChange = { dueMinute = it })
        }

        FormSection(title = "系统提醒") {
            ReminderOffsetsEditor(
                value = reminderOffsets,
                defaultOffsets = data.prefs.notifications.assignmentTemplateMinutes,
                onChange = { reminderOffsets = it }
            )
        }

        FormSection(title = "备注", subtitle = "可选") {
            FormTextField(
                label = "备注",
                value = notes,
                onValueChange = { notes = it },
                placeholder = "提交方式、实验要求摘要等",
                singleLine = false,
                minLines = 3
            )
        }

        Text(
            text = if (valid) "保存后会立即出现在作业模块。" else "请填写作业名称后保存。",
            color = if (valid) FlowInkSecondary else FlowInkTertiary,
            fontSize = 11.sp,
            lineHeight = 16.sp,
            modifier = Modifier.padding(horizontal = 4.dp)
        )
    }
}

@Composable
fun ExamFormScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (String, String?, String, LocalDate, Int, Int, String, String, Boolean?, String, String, String, List<Int>?) -> Unit
) {
    val choices = courseChoices(data)
    var title by rememberSaveable { mutableStateOf("") }
    var courseId by rememberSaveable { mutableStateOf<String?>(null) }
    var date by rememberSaveable { mutableStateOf(LocalDate.now().plusDays(7)) }
    var startMinute by rememberSaveable { mutableStateOf(9 * 60) }
    var endMinute by rememberSaveable { mutableStateOf(11 * 60) }
    var location by rememberSaveable { mutableStateOf("") }
    var notes by rememberSaveable { mutableStateOf("") }
    var openBook by rememberSaveable { mutableStateOf<Boolean?>(null) }
    var deliveryMode by rememberSaveable { mutableStateOf("OFFLINE") }
    var scoreType by rememberSaveable { mutableStateOf("RAW") }
    var scoreNote by rememberSaveable { mutableStateOf("") }
    var reminderOffsets by rememberSaveable { mutableStateOf<List<Int>?>(null) }

    val selectedCourse = choices.firstOrNull { it.id == courseId } ?: choices.first()
    val valid = title.isNotBlank() && endMinute > startMinute

    FormScaffold(
        title = "新建考试",
        subtitle = "考试会以块状显示在时间线上",
        onBack = onBack,
        onSave = {
            if (valid) {
                onSave(
                    title.trim(),
                    selectedCourse.id,
                    if (selectedCourse.id == null) "" else selectedCourse.name,
                    date,
                    startMinute,
                    endMinute,
                    location,
                    notes,
                    openBook,
                    deliveryMode,
                    scoreType,
                    scoreNote,
                    reminderOffsets
                )
            }
        },
        saveEnabled = valid
    ) {
        FormSection(title = "考试信息") {
            FormTextField(
                label = "考试名称",
                value = title,
                onValueChange = { title = it },
                placeholder = "例如：线性代数 · 期中测试"
            )
            DropdownInput(
                label = "所属课程",
                value = selectedCourse,
                options = choices,
                optionLabel = { it.name },
                onSelect = { courseId = it.id }
            )
            FormTextField(
                label = "考场",
                value = location,
                onValueChange = { location = it },
                placeholder = "例如：教三 201"
            )
        }

        FormSection(title = "考试时间") {
            DateInput(label = "考试日期", date = date, onDateChange = { date = it })
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f)) {
                    TimeInput(label = "开始", minute = startMinute, onMinuteChange = { startMinute = it })
                }
                Column(Modifier.weight(1f)) {
                    TimeInput(label = "结束", minute = endMinute, onMinuteChange = { endMinute = it })
                }
            }
            if (endMinute <= startMinute) {
                Text(
                    text = "结束时间需晚于开始时间",
                    color = androidx.compose.ui.graphics.Color(0xFFC93737),
                    fontSize = 10.sp
                )
            }
        }

        FormSection(title = "考试形式") {
            Text("开闭卷", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf(null to "未设置", true to "开卷", false to "闭卷").forEach { (value, label) ->
                    ChoicePill(
                        text = label,
                        selected = openBook == value,
                        onClick = { openBook = value }
                    )
                }
            }
            Spacer(Modifier.height(7.dp))
            Text("考试方式", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf("OFFLINE" to "线下", "ONLINE" to "线上", "HYBRID" to "混合")
                    .forEach { (key, label) ->
                        ChoicePill(
                            text = label,
                            selected = deliveryMode == key,
                            onClick = { deliveryMode = key }
                        )
                    }
            }
            Spacer(Modifier.height(7.dp))
            Text("计分方式", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf("RAW" to "原始分", "WEIGHTED" to "折合分", "SCALED" to "赋分", "OTHER" to "其他")
                    .forEach { (key, label) ->
                        ChoicePill(
                            text = label,
                            selected = scoreType == key,
                            onClick = { scoreType = key }
                        )
                    }
            }
            FormTextField(
                label = "计分说明",
                value = scoreNote,
                onValueChange = { scoreNote = it },
                placeholder = "例如：平时 30% + 期末 70%，或按赋分换算"
            )
        }
        FormSection(title = "系统提醒") {
            ReminderOffsetsEditor(
                value = reminderOffsets,
                defaultOffsets = data.prefs.notifications.examTemplateMinutes,
                onChange = { reminderOffsets = it }
            )
        }

        FormSection(title = "备注", subtitle = "可选") {
            FormTextField(
                label = "备注",
                value = notes,
                onValueChange = { notes = it },
                placeholder = "座位号、允许携带的物品等",
                singleLine = false,
                minLines = 3
            )
        }

        Text(
            text = if (valid) "保存后会立即出现在考试模块与时间线。" else "填写名称并确认时间后即可保存。",
            color = if (valid) FlowInkSecondary else FlowInkTertiary,
            fontSize = 11.sp,
            lineHeight = 16.sp,
            modifier = Modifier.padding(horizontal = 4.dp)
        )
    }
}

@Composable
fun ScheduleFormScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (String, LocalDate, Int, Int, String, String, String, List<Int>?) -> Unit
) {
    val now = remember { LocalDateTime.now() }
    var title by rememberSaveable { mutableStateOf("") }
    var date by rememberSaveable { mutableStateOf(now.toLocalDate()) }
    var startMinute by rememberSaveable {
        mutableStateOf(((now.hour + 1).coerceAtMost(22) * 60))
    }
    var endMinute by rememberSaveable {
        mutableStateOf(((now.hour + 2).coerceAtMost(23) * 60))
    }
    var location by rememberSaveable { mutableStateOf("") }
    var notes by rememberSaveable { mutableStateOf("") }
    var category by rememberSaveable { mutableStateOf("STUDY") }
    var reminderOffsets by rememberSaveable { mutableStateOf<List<Int>?>(null) }
    val valid = title.isNotBlank() && endMinute > startMinute

    FormScaffold(
        title = "新建日程",
        subtitle = "一次性事项，不受课程周次约束",
        onBack = onBack,
        onSave = {
            if (valid) {
                onSave(
                    title.trim(),
                    date,
                    startMinute,
                    endMinute,
                    location,
                    notes,
                    category,
                    reminderOffsets
                )
            }
        },
        saveEnabled = valid
    ) {
        FormSection(title = "日程信息") {
            FormTextField(
                label = "名称",
                value = title,
                onValueChange = { title = it },
                placeholder = "例如：图书馆自习"
            )
            FormTextField(
                label = "地点",
                value = location,
                onValueChange = { location = it },
                placeholder = "可选，例如：图书馆 3F"
            )
        }

        FormSection(title = "时间") {
            DateInput(label = "日期", date = date, onDateChange = { date = it })
            Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                Column(Modifier.weight(1f)) {
                    TimeInput(label = "开始", minute = startMinute, onMinuteChange = { startMinute = it })
                }
                Column(Modifier.weight(1f)) {
                    TimeInput(label = "结束", minute = endMinute, onMinuteChange = { endMinute = it })
                }
            }
            if (endMinute <= startMinute) {
                Text(
                    text = "结束时间需晚于开始时间",
                    color = androidx.compose.ui.graphics.Color(0xFFC93737),
                    fontSize = 10.sp
                )
            }
        }

        FormSection(title = "日程类型") {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                items(scheduleCategories) { item ->
                    ChoicePill(
                        text = item.label,
                        selected = category == item.key,
                        onClick = { category = item.key }
                    )
                }
            }
            Text(
                text = "学习、讲座、缴费、聚会与用餐会在时间线上用不同颜色区分。",
                color = FlowInkTertiary,
                fontSize = 9.sp,
                lineHeight = 14.sp
            )
        }
        FormSection(title = "系统提醒") {
            ReminderOffsetsEditor(
                value = reminderOffsets,
                defaultOffsets = data.prefs.notifications.scheduleTemplateMinutes,
                onChange = { reminderOffsets = it }
            )
        }

        FormSection(title = "备注", subtitle = "可选") {
            FormTextField(
                label = "备注",
                value = notes,
                onValueChange = { notes = it },
                placeholder = "需要带的东西、目标等",
                singleLine = false,
                minLines = 3
            )
        }
    }
}

private data class RecognizedDraft(
    val id: String,
    val title: String,
    val summary: String,
    val date: LocalDate,
    val minute: Int,
    val selected: Boolean = true
)

@Composable
fun NoticeFormScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (String, String, LocalDate?, Int?, Int, List<Int>?) -> Unit,
    onSaveMany: (List<Notice>) -> Unit
) {
    val context = LocalContext.current
    var title by rememberSaveable { mutableStateOf("") }
    var summary by rememberSaveable { mutableStateOf("") }
    var urgencyLevel by rememberSaveable { mutableStateOf(1) }
    var batchUrgency by rememberSaveable { mutableStateOf(1) }
    var reminderOffsets by rememberSaveable { mutableStateOf<List<Int>?>(null) }
    var hasDeadline by rememberSaveable { mutableStateOf(true) }
    var deadlineDate by rememberSaveable { mutableStateOf(LocalDate.now().plusDays(1)) }
    var deadlineMinute by rememberSaveable { mutableStateOf(12 * 60) }
    var sourceText by rememberSaveable { mutableStateOf("") }
    var recognized by remember { mutableStateOf<List<RecognizedDraft>>(emptyList()) }
    var parseMessage by remember { mutableStateOf<String?>(null) }
    val valid = title.isNotBlank() && summary.isNotBlank()
    val selectedCount = recognized.count { it.selected }

    fun recognize(text: String) {
        val items = ReminderTextParser.parse(text)
        recognized = items.mapIndexed { index, item ->
            RecognizedDraft(
                id = "recognized-$index-${item.date}-${item.minute}",
                title = item.title,
                summary = item.summary,
                date = item.date,
                minute = item.minute
            )
        }
        parseMessage = if (items.isEmpty()) {
            "未识别到明确的日期和截止时间。可以补充“11月27日 23:59”等信息后重试。"
        } else {
            "已识别 ${items.size} 条提醒。多段文字会分别生成候选，取消勾选即可排除。"
        }
    }

    fun pasteAndRecognize() {
        val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
        val text = clipboard?.primaryClip
            ?.takeIf { it.itemCount > 0 }
            ?.getItemAt(0)
            ?.coerceToText(context)
            ?.toString()
            .orEmpty()
        if (text.isBlank()) {
            parseMessage = "剪贴板里没有可识别的文字。"
            return
        }
        sourceText = text
        recognize(text)
    }

    FormScaffold(
        title = "新建提醒",
        subtitle = "可手动输入，也可粘贴通知全文批量识别",
        onBack = onBack,
        onSave = {
            if (valid) {
                onSave(
                    title.trim(),
                    summary.trim(),
                    if (hasDeadline) deadlineDate else null,
                    if (hasDeadline) deadlineMinute else null,
                    urgencyLevel,
                    if (hasDeadline) reminderOffsets else null
                )
            }
        },
        saveEnabled = valid
    ) {
        FormSection(
            title = "从通知全文识别",
            subtitle = "支持多段文字同时粘贴；本地日期/关键词规则，不联网、不调用 AI"
        ) {
            FormTextField(
                label = "通知原文",
                value = sourceText,
                onValueChange = { sourceText = it },
                placeholder = "粘贴完整通知，可包含多段文字…",
                singleLine = false,
                minLines = 6
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = "粘贴并识别",
                    color = androidx.compose.ui.graphics.Color.White,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowAccent)
                        .clickable(role = androidx.compose.ui.semantics.Role.Button, onClick = ::pasteAndRecognize)
                        .padding(horizontal = 12.dp, vertical = 8.dp)
                )
                Text(
                    text = "识别当前文字",
                    color = FlowAccentDeep,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowAccentSoft)
                        .clickable(role = androidx.compose.ui.semantics.Role.Button) {
                            if (sourceText.isBlank()) {
                                parseMessage = "请先粘贴或输入通知全文。"
                            } else {
                                recognize(sourceText)
                            }
                        }
                        .padding(horizontal = 12.dp, vertical = 8.dp)
                )
                if (sourceText.isNotBlank() || recognized.isNotEmpty()) {
                    Text(
                        text = "清空",
                        color = FlowInkTertiary,
                        fontSize = 10.sp,
                        modifier = Modifier
                            .clip(CircleShape)
                            .clickable(role = androidx.compose.ui.semantics.Role.Button) {
                                sourceText = ""
                                recognized = emptyList()
                                parseMessage = null
                            }
                            .padding(horizontal = 8.dp, vertical = 8.dp)
                    )
                }
            }

            parseMessage?.let { message ->
                Text(
                    text = message,
                    color = if (recognized.isEmpty()) FlowCoral else FlowInkSecondary,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }

            if (recognized.isNotEmpty()) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = "识别结果 · $selectedCount/${recognized.size}",
                        color = FlowInk,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.weight(1f)
                    )
                    Text(
                        text = if (recognized.all { it.selected }) "取消全选" else "全选",
                        color = FlowAccentDeep,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(RoundedCornerShape(7.dp))
                            .clickable(role = androidx.compose.ui.semantics.Role.Button) {
                                val selectAll = !recognized.all { it.selected }
                                recognized = recognized.map { it.copy(selected = selectAll) }
                            }
                            .padding(horizontal = 6.dp, vertical = 4.dp)
                    )
                }
                recognized.forEachIndexed { index, item ->
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(12.dp))
                            .background(FlowBackground)
                            .padding(horizontal = 8.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.Top
                    ) {
                        Checkbox(
                            checked = item.selected,
                            onCheckedChange = { checked ->
                                recognized = recognized.mapIndexed { i, draft ->
                                    if (i == index) draft.copy(selected = checked) else draft
                                }
                            },
                            colors = CheckboxDefaults.colors(checkedColor = FlowAccent)
                        )
                        Spacer(Modifier.width(5.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = item.title,
                                color = if (item.selected) FlowInk else FlowInkTertiary,
                                fontSize = 13.sp,
                                fontWeight = FontWeight.SemiBold,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(
                                text = "提醒时间 ${item.date.monthValue}/${item.date.dayOfMonth} " +
                                    ScheduleEngine.timeLabel(item.minute),
                                color = if (item.selected) FlowCoralDeep else FlowInkTertiary,
                                fontSize = 10.sp,
                                fontWeight = FontWeight.Medium
                            )
                            Text(
                                text = item.summary,
                                color = FlowInkSecondary,
                                fontSize = 9.sp,
                                lineHeight = 13.sp,
                                maxLines = 2,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                    if (index != recognized.lastIndex) {
                        Spacer(Modifier.height(6.dp))
                    }
                }
                Spacer(Modifier.height(2.dp))
                NoticeUrgencySelector(
                    selected = batchUrgency,
                    onSelect = { batchUrgency = it },
                    title = "这批提醒的紧迫度"
                )
                Spacer(Modifier.height(2.dp))
                FormSaveButton(
                    text = "保存选中的 $selectedCount 条提醒",
                    enabled = selectedCount > 0,
                    onClick = {
                        val notices = recognized.asSequence()
                            .filter { it.selected }
                            .map { item ->
                                Notice(
                                    id = "notice-${UUID.randomUUID()}",
                                    title = item.title,
                                    summary = item.summary,
                                    deadlineDateIso = item.date.toString(),
                                    deadlineMinute = item.minute,
                                    urgencyLevel = batchUrgency,
                                    reminderOffsetsMinutes = null
                                )
                            }
                            .toList()
                        onSaveMany(notices)
                    }
                )
            }
        }

        FormSection(
            title = "手动填写单条提醒",
            subtitle = "适合只记录一条提醒；识别结果请使用上方批量保存"
        ) {
            FormTextField(
                label = "标题",
                value = title,
                onValueChange = { title = it },
                placeholder = "例如：选课系统开放"
            )
            FormTextField(
                label = "摘要",
                value = summary,
                onValueChange = { summary = it },
                placeholder = "一句话说明要做什么",
                singleLine = false,
                minLines = 2
            )
            NoticeUrgencySelector(
                selected = urgencyLevel,
                onSelect = { urgencyLevel = it },
                title = "紧迫度"
            )
        }

        FormSection(title = "截止时间") {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(12.dp))
                    .background(FlowAccentSoft.copy(alpha = 0.55f))
                    .padding(horizontal = 12.dp, vertical = 10.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "设置截止时间",
                        color = FlowInk,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium
                    )
                    Text(
                        text = "关闭后只在通知模块显示",
                        color = FlowInkSecondary,
                        fontSize = 10.sp
                    )
                }
                Switch(
                    checked = hasDeadline,
                    onCheckedChange = { hasDeadline = it },
                    colors = SwitchDefaults.colors(
                        checkedThumbColor = androidx.compose.ui.graphics.Color.White,
                        checkedTrackColor = FlowAccent
                    )
                )
            }
            if (hasDeadline) {
                DateInput(label = "截止日期", date = deadlineDate, onDateChange = { deadlineDate = it })
                TimeInput(label = "截止时间", minute = deadlineMinute, onMinuteChange = { deadlineMinute = it })
            }
        }

        FormSection(title = "系统提醒") {
            ReminderOffsetsEditor(
                value = reminderOffsets,
                defaultOffsets = data.prefs.notifications.noticeTemplateMinutes,
                onChange = { reminderOffsets = it }
            )
        }
    }
}

@Composable
private fun NoticeUrgencySelector(
    selected: Int,
    onSelect: (Int) -> Unit,
    title: String
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        Text(
            text = title,
            color = FlowInk,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium
        )
        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            listOf(1 to "普通", 2 to "重要", 3 to "紧急").forEach { (level, label) ->
                ChoicePill(
                    text = "$level · $label",
                    selected = selected == level,
                    onClick = { onSelect(level) }
                )
            }
        }
        Text(
            text = "相同截止时间下：普通 < 作业 < 重要 < 考试 < 紧急",
            color = FlowInkTertiary,
            fontSize = 9.sp,
            lineHeight = 14.sp
        )
    }
}
