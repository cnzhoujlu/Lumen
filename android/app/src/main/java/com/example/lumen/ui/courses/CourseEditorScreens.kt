package com.example.lumen.ui.courses

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.PeriodSlot
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ui.components.ChoicePill
import com.example.lumen.ui.components.DropdownInput
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.FormTextField
import com.example.lumen.ui.components.FlowTimePickerDialog
import com.example.lumen.ui.components.NumberStepper
import com.example.lumen.ui.components.WeekdayPicker
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowHairline
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMint
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowSurface
import com.example.lumen.ui.theme.FlowViolet
import com.example.lumen.ui.theme.FlowVioletSoft
import com.example.lumen.ui.theme.courseAccent
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.CourseSlot
import com.example.lumen.data.model.WeekParity
import com.example.lumen.data.model.hasOverlappingSlots
import java.util.UUID

private fun periodTemplate(count: Int): List<PeriodSlot> {
    val base = listOf(
        8 * 60 to 8 * 60 + 45,
        8 * 60 + 55 to 9 * 60 + 40,
        10 * 60 to 10 * 60 + 45,
        10 * 60 + 55 to 11 * 60 + 40,
        14 * 60 to 14 * 60 + 45,
        14 * 60 + 55 to 15 * 60 + 40,
        16 * 60 to 16 * 60 + 45,
        16 * 60 + 55 to 17 * 60 + 40,
        19 * 60 to 19 * 60 + 45,
        19 * 60 + 55 to 20 * 60 + 40,
        20 * 60 + 50 to 21 * 60 + 35,
        21 * 60 + 45 to 22 * 60 + 30
    )
    return (1..count.coerceAtLeast(1)).mapIndexed { index, i ->
        val pair = base.getOrNull(index) ?: (8 * 60 + index * 55 to 8 * 60 + index * 55 + 45)
        PeriodSlot(index = i, startMinute = pair.first, endMinute = pair.second)
    }
}

@Composable
fun PeriodEditorScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (List<PeriodSlot>) -> Unit
) {
    var periods by remember {
        mutableStateOf(
            if (data.periods.isEmpty()) periodTemplate(12)
            else data.periods.sortedBy { it.index }
        )
    }
    var editing by remember { mutableStateOf<Pair<Int, Boolean>?>(null) }
    val count = periods.size
    val hasOverlap = periods.sortedBy { it.startMinute }.zipWithNext().any { (a, b) ->
        b.startMinute < a.endMinute
    }
    val hasInvalidRange = periods.any { it.endMinute <= it.startMinute }
    val valid = !hasOverlap && !hasInvalidRange && periods.isNotEmpty()

    fun resize(newCount: Int) {
        periods = when {
            newCount > periods.size -> periods + periodTemplate(newCount).drop(periods.size)
            newCount < periods.size -> periods.take(newCount)
            else -> periods
        }
    }

    FormScaffold(
        title = "课节时间",
        subtitle = "先定义一节课有多长，课程再选择课节范围",
        onBack = onBack,
        onSave = { if (valid) onSave(periods) },
        saveEnabled = valid
    ) {
        FormSection(
            title = "课节数量",
            subtitle = "共 $count 节 · 可单独修改每一节的上课时间"
        ) {
            NumberStepper(
                label = "课节数",
                value = count,
                onValueChange = { resize(it) },
                range = 1..20,
                suffix = " 节"
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ChoicePill(
                    text = "恢复 12 节模板",
                    selected = false,
                    onClick = { periods = periodTemplate(12) }
                )
            }
        }

        FormSection(
            title = "第 1–$count 节",
            subtitle = "点击开始或结束时间进行调整"
        ) {
            periods.forEachIndexed { index, slot ->
                PeriodRow(
                    slot = slot,
                    onEditStart = { editing = index to true },
                    onEditEnd = { editing = index to false }
                )
                if (index != periods.lastIndex) {
                    Spacer(Modifier.height(8.dp))
                }
            }
            if (hasInvalidRange) {
                Text(
                    text = "存在结束时间早于开始时间的课节",
                    color = FlowCoral,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium
                )
            } else if (hasOverlap) {
                Text(
                    text = "课节时间存在重叠，请调整后再保存",
                    color = FlowCoral,
                    fontSize = 11.sp,
                    fontWeight = FontWeight.Medium
                )
            }
        }
    }

    editing?.let { (index, isStart) ->
        val slot = periods.getOrNull(index) ?: return@let
        FlowTimePickerDialog(
            initialMinute = if (isStart) slot.startMinute else slot.endMinute,
            onDismiss = { editing = null },
            onConfirm = { minute ->
                periods = periods.mapIndexed { i, item ->
                    if (i == index) {
                        if (isStart) item.copy(startMinute = minute) else item.copy(endMinute = minute)
                    } else {
                        item
                    }
                }
                editing = null
            }
        )
    }
}

@Composable
private fun PeriodRow(
    slot: PeriodSlot,
    onEditStart: () -> Unit,
    onEditEnd: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(FlowSurface)
            .border(1.dp, FlowHairline, RoundedCornerShape(12.dp))
            .padding(horizontal = 10.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(30.dp)
                .background(FlowAccentSoft, RoundedCornerShape(9.dp)),
            contentAlignment = Alignment.Center
        ) {
            Text(
                text = "${slot.index}",
                color = FlowAccentDeep,
                fontSize = 11.sp,
                fontWeight = FontWeight.Bold
            )
        }
        Spacer(Modifier.width(8.dp))
        Text(
            text = "第 ${slot.index} 节",
            color = FlowInk,
            fontSize = 12.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.weight(1f)
        )
        PeriodTimeChip(
            label = ScheduleEngine.timeLabel(slot.startMinute),
            onClick = onEditStart
        )
        Text(
            text = "–",
            color = FlowInkTertiary,
            fontSize = 10.sp,
            modifier = Modifier.padding(horizontal = 3.dp)
        )
        PeriodTimeChip(
            label = ScheduleEngine.timeLabel(slot.endMinute),
            onClick = onEditEnd
        )
    }
}

@Composable
private fun PeriodTimeChip(label: String, onClick: () -> Unit) {
    Text(
        text = label,
        color = FlowInk,
        fontSize = 11.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier
            .clip(RoundedCornerShape(7.dp))
            .background(FlowAccentSoft.copy(alpha = 0.65f))
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 6.dp, vertical = 5.dp)
    )
}

@Composable
fun CourseFormScreen(
    data: LumenData,
    courseId: String?,
    onBack: () -> Unit,
    onSave: (Course) -> Unit,
    onDelete: ((String) -> Unit)? = null
) {
    val existing = data.courses.firstOrNull { it.id == courseId }
    val semester = data.semester
    val periods = data.periods.sortedBy { it.index }
    val maxWeek = semester?.totalWeeks ?: 30
    var name by rememberSaveable(courseId) { mutableStateOf(existing?.name.orEmpty()) }
    var teacher by rememberSaveable(courseId) { mutableStateOf(existing?.teacher.orEmpty()) }
    var colorKey by rememberSaveable(courseId) { mutableStateOf(existing?.colorKey ?: "blue") }
    var slots by remember(courseId) {
        mutableStateOf(
            existing?.normalizedSlots?.takeIf { it.isNotEmpty() }
                ?: listOf(newSlot(periods, maxWeek))
        )
    }
    var showDelete by remember { mutableStateOf(false) }
    var multiSlot by remember(courseId) {
        mutableStateOf((existing?.normalizedSlots?.size ?: 0) > 1)
    }
    var showCollapseConfirm by remember { mutableStateOf(false) }

    val slotsValid = slots.isNotEmpty() && slots.all { slot ->
        slot.weekdays.isNotEmpty() &&
            slot.endWeek >= slot.startWeek &&
            slot.endPeriod >= slot.startPeriod &&
            slot.startPeriod >= 1
    }
    val duplicateName = if (name.isBlank()) {
        null
    } else {
        data.courses.firstOrNull {
            it.id != existing?.id && it.name.trim().equals(name.trim(), ignoreCase = true)
        }
    }
    val valid = name.isNotBlank() &&
        duplicateName == null &&
        semester != null &&
        periods.isNotEmpty() &&
        slotsValid
    val accent = courseAccent(colorKey)

    fun updateSlot(index: Int, updated: CourseSlot) {
        slots = slots.mapIndexed { i, slot -> if (i == index) updated else slot }
    }

    FormScaffold(
        title = if (existing == null) "添加课程" else "编辑课程",
        subtitle = "默认单时段；需要时勾选“多个上课时段”",
        onBack = onBack,
        onSave = {
            if (valid) {
                val id = existing?.id ?: "course-${UUID.randomUUID()}"
                val slotsToSave = if (multiSlot) {
                    slots
                } else {
                    slots.take(1).map { it.copy(teacher = "") }
                }
                onSave(
                    Course(
                        id = id,
                        name = name.trim(),
                        teacher = teacher.trim(),
                        slots = slotsToSave.map { slot ->
                            slot.copy(
                                id = slot.id.ifBlank { "slot-${UUID.randomUUID()}" },
                                weekdays = slot.weekdays.distinct().sorted(),
                                room = slot.room.trim(),
                                teacher = slot.teacher.trim()
                            )
                        },
                        colorKey = colorKey,
                        createdAt = existing?.createdAt ?: System.currentTimeMillis(),
                        updatedAt = System.currentTimeMillis()
                    )
                )
            }
        },
        saveEnabled = valid
    ) {
        if (semester == null) {
            FormSection(title = "尚未设置学期") {
                Text(
                    text = "请先返回课程设置，填写学期开始日期与总周数。",
                    color = FlowCoral,
                    fontSize = 12.sp
                )
            }
        }
        if (periods.isEmpty()) {
            FormSection(title = "尚未设置课节") {
                Text(
                    text = "请先返回课程设置，编辑课节时间。",
                    color = FlowCoral,
                    fontSize = 12.sp
                )
            }
        }

        FormSection(title = "课程信息") {
            FormTextField(
                label = "课程名称",
                value = name,
                onValueChange = { name = it },
                placeholder = "例如：高等数学"
            )
            FormTextField(
                label = if (multiSlot) "默认老师" else "老师",
                value = teacher,
                onValueChange = { teacher = it },
                placeholder = "可选"
            )
            if (multiSlot) {
                Text(
                    text = "每个时段可以单独填写老师；留空则使用这里的默认老师。",
                    color = FlowInkTertiary,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
            if (duplicateName != null) {
                Text(
                    text = "已存在同名课程。请返回课程设置，直接编辑该课程并添加上课时段。",
                    color = FlowCoral,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
        }

        FormSection(
            title = "上课安排",
            subtitle = "默认为单时段；可勾选“多个上课时段”来分别设置星期、周次、节次、教室和老师"
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .clip(RoundedCornerShape(13.dp))
                    .background(FlowAccentSoft.copy(alpha = 0.55f))
                    .padding(horizontal = 12.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "多个上课时段",
                        color = FlowInk,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = "适合不同星期、周次、教室或老师",
                        color = FlowInkSecondary,
                        fontSize = 10.sp
                    )
                }
                Checkbox(
                    checked = multiSlot,
                    onCheckedChange = { checked ->
                        if (!checked && slots.size > 1) {
                            showCollapseConfirm = true
                        } else {
                            multiSlot = checked
                            if (!checked) {
                                slots = slots.take(1).map { it.copy(teacher = "") }
                            }
                        }
                    },
                    colors = CheckboxDefaults.colors(
                        checkedColor = FlowAccent,
                        uncheckedColor = FlowInkTertiary
                    )
                )
            }

            if (multiSlot) {
                slots.forEachIndexed { index, slot ->
                    CourseSlotEditor(
                        index = index,
                        slot = slot,
                        periods = periods,
                        maxWeek = maxWeek,
                        canDelete = slots.size > 1,
                        showHeader = true,
                        showTeacher = true,
                        defaultTeacher = teacher,
                        onChange = { updateSlot(index, it) },
                        onDelete = {
                            slots = slots.filterIndexed { i, _ -> i != index }
                        }
                    )
                    if (index != slots.lastIndex) {
                        Spacer(Modifier.height(10.dp))
                    }
                }
                Spacer(Modifier.height(2.dp))
                Surface(
                    onClick = { slots = slots + newSlot(periods, maxWeek) },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(12.dp),
                    color = FlowAccentSoft.copy(alpha = 0.75f)
                ) {
                    Text(
                        text = "+ 添加上课时段",
                        color = FlowAccentDeep,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier.padding(vertical = 11.dp),
                        textAlign = androidx.compose.ui.text.style.TextAlign.Center
                    )
                }
            } else {
                CourseSlotEditor(
                    index = 0,
                    slot = slots.first(),
                    periods = periods,
                    maxWeek = maxWeek,
                    canDelete = false,
                    showHeader = false,
                    showTeacher = false,
                    defaultTeacher = teacher,
                    onChange = { slots = listOf(it) },
                    onDelete = {}
                )
            }

            if (!slotsValid) {
                Text(
                    text = "请至少选择一个上课日，结束周/节次不能早于开始。",
                    color = FlowCoral,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
            if (multiSlot && slots.hasOverlappingSlots()) {
                Text(
                    text = "当前时段存在时间重叠。若这是不同周次/教室的安排，请确认单双周与周次是否冲突。",
                    color = FlowCoral,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
        }

        FormSection(title = "课程颜色", subtitle = "用于首页与时间线区分课程") {
            Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                listOf("blue" to FlowAccent, "mint" to FlowMint, "violet" to FlowViolet).forEach { (key, color) ->
                    Box(
                        modifier = Modifier
                            .size(34.dp)
                            .clip(CircleShape)
                            .background(if (key == colorKey) color else color.copy(alpha = 0.14f))
                            .border(
                                2.dp,
                                if (key == colorKey) Color.White else Color.Transparent,
                                CircleShape
                            )
                            .clickable(role = Role.Button) { colorKey = key }
                    )
                }
            }
        }

        if (existing != null && onDelete != null) {
            Text(
                text = "删除这门课程",
                color = FlowCoral,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(9.dp))
                    .background(FlowCoralSoft.copy(alpha = 0.7f))
                    .clickable(role = Role.Button) { showDelete = true }
                    .padding(horizontal = 12.dp, vertical = 9.dp)
            )
        }
    }

    if (showCollapseConfirm) {
        AlertDialog(
            onDismissRequest = { showCollapseConfirm = false },
            title = { Text("关闭多时段？", fontWeight = FontWeight.Bold) },
            text = { Text("只会保留第一个时段，其他时段的星期、周次、教室和老师设置会被删除。") },
            confirmButton = {
                TextButton(onClick = {
                    slots = slots.take(1).map { it.copy(teacher = "") }
                    multiSlot = false
                    showCollapseConfirm = false
                }) { Text("只保留第一个", color = FlowCoral) }
            },
            dismissButton = {
                TextButton(onClick = { showCollapseConfirm = false }) { Text("取消") }
            }
        )
    }

    if (showDelete && existing != null && onDelete != null) {
        AlertDialog(
            onDismissRequest = { showDelete = false },
            title = { Text("删除课程？", fontWeight = FontWeight.Bold) },
            text = { Text("删除后，这门课程的全部上课时段会从时间线移除。已添加的作业与考试会保留。") },
            confirmButton = {
                TextButton(onClick = {
                    showDelete = false
                    onDelete(existing.id)
                }) { Text("删除", color = FlowCoral) }
            },
            dismissButton = {
                TextButton(onClick = { showDelete = false }) { Text("取消") }
            }
        )
    }
}

@Composable
private fun CourseSlotEditor(
    index: Int,
    slot: CourseSlot,
    periods: List<PeriodSlot>,
    maxWeek: Int,
    canDelete: Boolean,
    showHeader: Boolean,
    showTeacher: Boolean,
    defaultTeacher: String,
    onChange: (CourseSlot) -> Unit,
    onDelete: () -> Unit
) {
    val startSlot = periods.firstOrNull { it.index == slot.startPeriod }
    val endSlot = periods.firstOrNull { it.index == slot.endPeriod }
    Column(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(14.dp))
            .background(FlowSurface)
            .border(1.dp, FlowHairline, RoundedCornerShape(14.dp))
            .padding(12.dp),
        verticalArrangement = Arrangement.spacedBy(10.dp)
    ) {
        if (showHeader) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(28.dp)
                        .background(FlowAccentSoft, RoundedCornerShape(9.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = "${index + 1}",
                        color = FlowAccentDeep,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
                Spacer(Modifier.width(8.dp))
                Text(
                    text = "时段 ${index + 1}",
                    color = FlowInk,
                    fontSize = 13.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier.weight(1f)
                )
                if (canDelete) {
                    Text(
                        text = "删除",
                        color = FlowCoral,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(RoundedCornerShape(7.dp))
                            .background(FlowCoralSoft.copy(alpha = 0.65f))
                            .clickable(role = Role.Button, onClick = onDelete)
                            .padding(horizontal = 7.dp, vertical = 5.dp)
                    )
                }
            }
        }

        WeekdayPicker(
            selected = slot.weekdays,
            onToggle = { day ->
                onChange(
                    slot.copy(
                        weekdays = if (day in slot.weekdays) slot.weekdays - day else slot.weekdays + day
                    )
                )
            }
        )

        if (showTeacher) {
            FormTextField(
                label = "该时段老师",
                value = slot.teacher,
                onValueChange = { onChange(slot.copy(teacher = it)) },
                placeholder = if (defaultTeacher.isBlank()) {
                    "可选；留空则不显示老师"
                } else {
                    "可选；留空使用默认老师：$defaultTeacher"
                }
            )
        }

        NumberStepper(
            label = "起始周",
            value = slot.startWeek,
            onValueChange = { newStart ->
                onChange(
                    slot.copy(
                        startWeek = newStart,
                        endWeek = if (slot.endWeek < newStart) newStart else slot.endWeek
                    )
                )
            },
            range = 1..maxWeek,
            suffix = " 周"
        )
        NumberStepper(
            label = "结束周",
            value = slot.endWeek,
            onValueChange = { onChange(slot.copy(endWeek = it)) },
            range = slot.startWeek..maxWeek,
            suffix = " 周"
        )

        Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
            WeekParity.entries.forEach { option ->
                ChoicePill(
                    text = option.label,
                    selected = slot.parity == option,
                    onClick = { onChange(slot.copy(parity = option)) }
                )
            }
        }

        DropdownInput(
            label = "开始节次",
            value = startSlot,
            options = periods,
            optionLabel = { "第 ${it.index} 节 · ${ScheduleEngine.timeLabel(it.startMinute)}" },
            onSelect = {
                onChange(
                    slot.copy(
                        startPeriod = it.index,
                        endPeriod = if (slot.endPeriod < it.index) it.index else slot.endPeriod
                    )
                )
            }
        )
        DropdownInput(
            label = "结束节次",
            value = endSlot,
            options = periods.filter { it.index >= slot.startPeriod },
            optionLabel = { "第 ${it.index} 节 · ${ScheduleEngine.timeLabel(it.endMinute)} 结束" },
            onSelect = { onChange(slot.copy(endPeriod = it.index)) }
        )
        if (startSlot != null && endSlot != null) {
            Text(
                text = "${ScheduleEngine.timeLabel(startSlot.startMinute)} – " +
                    ScheduleEngine.timeLabel(endSlot.endMinute),
                color = FlowInkSecondary,
                fontSize = 10.sp
            )
        }

        FormTextField(
            label = "教室",
            value = slot.room,
            onValueChange = { onChange(slot.copy(room = it)) },
            placeholder = "该时段的教室，可留空"
        )
    }
}

private fun newSlot(periods: List<PeriodSlot>, maxWeek: Int): CourseSlot {
    val start = periods.firstOrNull()?.index ?: 1
    val end = periods.getOrNull(1)?.index ?: start
    return CourseSlot(
        id = "slot-${UUID.randomUUID()}",
        weekdays = emptyList(),
        startPeriod = start,
        endPeriod = end,
        startWeek = 1,
        endWeek = maxWeek,
        parity = WeekParity.ALL,
        room = ""
    )
}
