package com.example.lumen.ui.courses

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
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
import com.example.lumen.data.model.Course
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.hasOverlappingSlots
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ui.components.DateInput
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.NumberStepper
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SectionTitleRow
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowHairline
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.courseAccent
import java.time.LocalDate

@Composable
fun CourseSettingsScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSaveSemester: (LocalDate, Int) -> Unit,
    onEditPeriods: () -> Unit,
    onAddCourse: () -> Unit,
    onEditCourse: (String) -> Unit,
    onDeleteCourse: (String) -> Unit
) {
    var startDate by remember(data.semester?.startDateIso) {
        mutableStateOf(data.semester?.startDate ?: LocalDate.now())
    }
    var totalWeeks by remember(data.semester?.totalWeeks) {
        mutableStateOf(data.semester?.totalWeeks ?: 18)
    }
    var pendingDelete by remember { mutableStateOf<Course?>(null) }
    val readyForCourses = data.semester != null && data.periods.isNotEmpty()
    val currentWeek = data.semester?.weekOf(LocalDate.now())

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "课程设置",
            subtitle = "学期、课节与课程的唯一入口",
            onBack = onBack
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(16.dp)
        ) {
            item {
                SectionCard {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .background(FlowAccentSoft, RoundedCornerShape(14.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.ic_event),
                                contentDescription = null,
                                tint = FlowAccentDeep,
                                modifier = Modifier.size(21.dp)
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = if (data.semester == null) "还没有设置学期" else "第 ${currentWeek ?: "—"} 周",
                                color = FlowInk,
                                fontSize = 18.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = if (data.semester == null) {
                                    "设置学期后，课程才能按周生成"
                                } else {
                                    "学期开始于 ${data.semester.startDate} · 共 ${data.semester.totalWeeks} 周"
                                },
                                color = FlowInkSecondary,
                                fontSize = 11.sp,
                                lineHeight = 16.sp
                            )
                        }
                    }
                }
            }

            item {
                SectionTitleRow(title = "学期")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        DateInput(
                            label = "学期开始日期",
                            date = startDate,
                            onDateChange = { startDate = it }
                        )
                        Spacer(Modifier.height(10.dp))
                        NumberStepper(
                            label = "总周数",
                            value = totalWeeks,
                            onValueChange = { totalWeeks = it },
                            range = 1..30,
                            suffix = " 周"
                        )
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = "周次从所选日期所在周的周一开始计算。",
                            color = FlowInkTertiary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                        Spacer(Modifier.height(12.dp))
                        Text(
                            text = "保存学期设置",
                            color = Color.White,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(12.dp))
                                .background(FlowAccent)
                                .clickable(role = Role.Button) {
                                    onSaveSemester(startDate, totalWeeks)
                                }
                                .padding(vertical = 11.dp),
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "课节时间")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(38.dp)
                                    .background(FlowAccentSoft, RoundedCornerShape(12.dp)),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    painter = painterResource(R.drawable.ic_clock),
                                    contentDescription = null,
                                    tint = FlowAccentDeep,
                                    modifier = Modifier.size(19.dp)
                                )
                            }
                            Spacer(Modifier.width(10.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = if (data.periods.isEmpty()) "尚未设置课节" else "共 ${data.periods.size} 节课",
                                    color = FlowInk,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Text(
                                    text = if (data.periods.isEmpty()) {
                                        "请先定义每节课的开始与结束时间"
                                    } else {
                                        val first = data.periods.minByOrNull { it.index }
                                        val last = data.periods.maxByOrNull { it.index }
                                        if (first != null && last != null) {
                                            "第 1 节 ${ScheduleEngine.timeLabel(first.startMinute)} · " +
                                                "第 ${last.index} 节 ${ScheduleEngine.timeLabel(last.endMinute)} 结束"
                                        } else {
                                            ""
                                        }
                                    },
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp,
                                    lineHeight = 15.sp
                                )
                            }
                            Text(
                                text = if (data.periods.isEmpty()) "去设置" else "编辑",
                                color = FlowAccentDeep,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .clickable(role = Role.Button, onClick = onEditPeriods)
                                    .padding(horizontal = 6.dp, vertical = 6.dp)
                            )
                        }
                    }
                }
            }

            item {
                SectionTitleRow(title = "我的课程", trailing = "${data.courses.size} 门")
            }
            item {
                if (data.courses.isEmpty()) {
                    SectionCard {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(20.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Text(
                                text = "还没有课程",
                                color = FlowInk,
                                fontSize = 16.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = if (readyForCourses) {
                                    "添加课程后，它会按周出现在首页和时间线。"
                                } else {
                                    "先完成学期与课节设置，再添加课程。"
                                },
                                color = FlowInkSecondary,
                                fontSize = 11.sp,
                                textAlign = androidx.compose.ui.text.style.TextAlign.Center
                            )
                            Spacer(Modifier.height(14.dp))
                            Text(
                                text = "添加课程",
                                color = if (readyForCourses) Color.White else FlowInkTertiary,
                                fontSize = 12.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(if (readyForCourses) FlowAccent else FlowDivider)
                                    .clickable(enabled = readyForCourses, role = Role.Button, onClick = onAddCourse)
                                    .padding(horizontal = 18.dp, vertical = 10.dp)
                            )
                        }
                    }
                } else {
                    Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                        data.courses.sortedBy { it.name }.forEach { course ->
                            CourseRow(
                                course = course,
                                onClick = { onEditCourse(course.id) },
                                onDelete = { pendingDelete = course }
                            )
                        }
                        Text(
                            text = "+ 添加课程",
                            color = if (readyForCourses) FlowAccentDeep else FlowInkTertiary,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(14.dp))
                                .border(1.dp, FlowHairline, RoundedCornerShape(14.dp))
                                .clickable(enabled = readyForCourses, role = Role.Button, onClick = onAddCourse)
                                .padding(vertical = 12.dp),
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center
                        )
                    }
                }
            }
        }
    }

    pendingDelete?.let { course ->
        AlertDialog(
            onDismissRequest = { pendingDelete = null },
            title = { Text("删除课程？", fontWeight = FontWeight.Bold) },
            text = { Text("“${course.name}”的课表块会从时间线移除，已添加的作业与考试会保留。") },
            confirmButton = {
                TextButton(onClick = {
                    onDeleteCourse(course.id)
                    pendingDelete = null
                }) { Text("删除", color = FlowCoral) }
            },
            dismissButton = {
                TextButton(onClick = { pendingDelete = null }) { Text("取消") }
            }
        )
    }
}

@Composable
private fun CourseRow(
    course: Course,
    onClick: () -> Unit,
    onDelete: () -> Unit
) {
    val accent = courseAccent(course.colorKey)
    val slots = course.normalizedSlots
    SectionCard {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(role = Role.Button, onClick = onClick)
                .padding(14.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .background(accent.soft, RoundedCornerShape(12.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Text(
                        text = course.name.take(1),
                        color = accent.deep,
                        fontSize = 16.sp,
                        fontWeight = FontWeight.Bold
                    )
                }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = course.name,
                        color = FlowInk,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                    )
                    Spacer(Modifier.height(2.dp))
                    Text(
                        text = buildString {
                            if (course.teacher.isNotBlank()) append("${course.teacher} · ")
                            append("${slots.size} 个时段")
                        },
                        color = FlowInkSecondary,
                        fontSize = 10.sp,
                        lineHeight = 14.sp,
                        maxLines = 1
                    )
                    if (course.hasOverlappingSlots()) {
                        Text(
                            text = "时段重叠，请检查",
                            color = FlowCoral,
                            fontSize = 9.sp,
                            lineHeight = 13.sp,
                            fontWeight = FontWeight.Medium
                        )
                    }
                }
                Text(
                    text = "编辑",
                    color = accent.deep,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(7.dp))
                        .background(accent.soft)
                        .clickable(role = Role.Button, onClick = onClick)
                        .padding(horizontal = 7.dp, vertical = 5.dp)
                )
                Spacer(Modifier.width(4.dp))
                Box(
                    modifier = Modifier
                        .size(30.dp)
                        .clip(CircleShape)
                        .clickable(role = Role.Button, onClick = onDelete),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        painter = painterResource(R.drawable.ic_delete),
                        contentDescription = "删除课程",
                        tint = FlowInkTertiary,
                        modifier = Modifier.size(16.dp)
                    )
                }
            }
            Spacer(Modifier.height(8.dp))
            if (slots.isEmpty()) {
                Text(
                    text = "尚未设置上课时段",
                    color = FlowInkTertiary,
                    fontSize = 10.sp
                )
            } else {
                slots.forEachIndexed { index, slot ->
                    Row(
                        modifier = Modifier.padding(vertical = 2.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            Modifier
                                .size(5.dp)
                                .background(accent.main, CircleShape)
                        )
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = slotSummary(slot, course.teacher),
                            color = FlowInkSecondary,
                            fontSize = 10.sp,
                            lineHeight = 14.sp,
                            maxLines = 1,
                            modifier = Modifier.weight(1f),
                            overflow = androidx.compose.ui.text.style.TextOverflow.Ellipsis
                        )
                    }
                    if (index != slots.lastIndex) {
                        Spacer(Modifier.height(2.dp))
                    }
                }
            }
        }
    }
}

private fun slotSummary(slot: com.example.lumen.data.model.CourseSlot, defaultTeacher: String): String {
    val days = slot.weekdays.sorted()
        .joinToString("、") { ScheduleEngine.weekdayZh(it) }
        .ifBlank { "未选星期" }
    val parity = if (slot.parity == com.example.lumen.data.model.WeekParity.ALL) {
        ""
    } else {
        " · ${slot.parity.label}"
    }
    val room = slot.room.ifBlank { "教室未填" }
    val teacher = slot.teacher.ifBlank { defaultTeacher }
    val teacherText = if (teacher.isNotBlank() && teacher != defaultTeacher) " · 老师：$teacher" else ""
    return "$days · 第 ${slot.startPeriod}–${slot.endPeriod} 节 · " +
        "第 ${slot.startWeek}–${slot.endWeek} 周$parity · $room$teacherText"
}
