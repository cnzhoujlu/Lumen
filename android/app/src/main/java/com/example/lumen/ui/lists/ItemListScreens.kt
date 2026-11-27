package com.example.lumen.ui.lists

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
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.NoticeUrgencyPill
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SourcePlatformPill
import com.example.lumen.ui.components.rememberNow
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowAmberDeep
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowSurface

@Composable
fun AssignmentListScreen(
    data: LumenData,
    onBack: () -> Unit,
    onToggle: (String) -> Unit,
    onDelete: (String) -> Unit,
    onAdd: () -> Unit
) {
    val now = rememberNow()
    val items = data.assignments.sortedBy { ScheduleEngine.dueDateTime(it) }
    ListScaffold(
        title = "全部作业",
        subtitle = "${items.count { !it.done }} 项待完成 · ${items.size} 条记录",
        onBack = onBack,
        onAdd = onAdd,
        addLabel = "新建作业"
    ) {
        if (items.isEmpty()) {
            item { EmptyListCard("还没有作业", "新建后会自动出现在主页与时间线。", onAdd) }
        }
        items.forEach { assignment ->
            item {
                AssignmentListRow(
                    assignment = assignment,
                    now = now,
                    showSecondsForLong = data.prefs.showSecondsForLongCountdowns,
                    useChineseUnits = data.prefs.useChineseCountdownUnits,
                    onToggle = onToggle,
                    onDelete = onDelete
                )
            }
        }
    }
}

@Composable
fun ExamListScreen(
    data: LumenData,
    onBack: () -> Unit,
    onToggle: (String) -> Unit,
    onDelete: (String) -> Unit,
    onAdd: () -> Unit
) {
    val now = rememberNow()
    val items = data.exams.sortedBy { ScheduleEngine.examDateTime(it) }
    ListScaffold(
        title = "全部考试",
        subtitle = "${items.count { !it.done }} 场未完成 · ${items.size} 条记录",
        onBack = onBack,
        onAdd = onAdd,
        addLabel = "新建考试"
    ) {
        if (items.isEmpty()) {
            item { EmptyListCard("还没有考试", "添加后，考试会以块状显示在时间线。", onAdd) }
        }
        items.forEach { exam ->
            item {
                ExamListRow(
                    exam = exam,
                    now = now,
                    showSecondsForLong = data.prefs.showSecondsForLongCountdowns,
                    useChineseUnits = data.prefs.useChineseCountdownUnits,
                    onToggle = onToggle,
                    onDelete = onDelete
                )
            }
        }
    }
}

@Composable
fun NoticeListScreen(
    data: LumenData,
    onBack: () -> Unit,
    onMarkRead: (String) -> Unit,
    onAdd: () -> Unit
) {
    val now = rememberNow()
    val nowMillis = System.currentTimeMillis()
    val items = data.notices.sortedByDescending { it.createdAt }
    ListScaffold(
        title = "全部通知",
        subtitle = "${items.count { !it.read }} 条未读 · ${items.size} 条记录",
        onBack = onBack,
        onAdd = onAdd,
        addLabel = "新建提醒"
    ) {
        if (items.isEmpty()) {
            item { EmptyListCard("还没有通知", "新建带截止时间的提醒后，它会在时间线上高亮。", onAdd) }
        }
        items.forEach { notice ->
            item {
                NoticeListRow(
                    notice = notice,
                    now = now,
                    nowMillis = nowMillis,
                    showSecondsForLong = data.prefs.showSecondsForLongCountdowns,
                    useChineseUnits = data.prefs.useChineseCountdownUnits,
                    onMarkRead = onMarkRead
                )
            }
        }
    }
}

@Composable
private fun ListScaffold(
    title: String,
    subtitle: String,
    onBack: () -> Unit,
    onAdd: () -> Unit,
    addLabel: String,
    content: androidx.compose.foundation.lazy.LazyListScope.() -> Unit
) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = title,
            subtitle = subtitle,
            onBack = onBack,
            trailing = {
                Text(
                    text = addLabel,
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowAccent)
                        .clickable(role = Role.Button, onClick = onAdd)
                        .padding(horizontal = 11.dp, vertical = 7.dp)
                )
            }
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp),
            content = content
        )
    }
}

@Composable
private fun EmptyListCard(title: String, body: String, onAdd: () -> Unit) {
    SectionCard {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .padding(22.dp),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(title, color = FlowInk, fontSize = 16.sp, fontWeight = FontWeight.SemiBold)
            Spacer(Modifier.height(4.dp))
            Text(body, color = FlowInkSecondary, fontSize = 11.sp)
            Spacer(Modifier.height(12.dp))
            Text(
                text = "添加",
                color = Color.White,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(FlowAccent)
                    .clickable(role = Role.Button, onClick = onAdd)
                    .padding(horizontal = 16.dp, vertical = 8.dp)
            )
        }
    }
}

@Composable
private fun AssignmentListRow(
    assignment: Assignment,
    now: java.time.LocalDateTime,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onToggle: (String) -> Unit,
    onDelete: (String) -> Unit
) {
    val due = ScheduleEngine.dueDateTime(assignment)
    val overdue = due.isBefore(now)
    val countdown = ScheduleEngine.countdownDisplay(due, now, showSecondsForLong, useChineseUnits)
    SectionCard {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CheckCircle(
                checked = assignment.done,
                tint = if (overdue) FlowCoral else FlowAccent,
                onClick = { onToggle(assignment.id) }
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = assignment.title,
                        color = if (assignment.done) FlowInkTertiary else FlowInk,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f)
                    )
                    if (assignment.sourcePlatform.isNotBlank()) {
                        Spacer(Modifier.width(5.dp))
                        SourcePlatformPill(
                            label = assignment.sourcePlatform,
                            packageName = assignment.sourcePackage
                        )
                    }
                }
                Spacer(Modifier.height(2.dp))
                Text(
                    text = buildString {
                        if (assignment.courseName.isNotBlank()) {
                            append(assignment.courseName)
                            append(" · ")
                        }
                        append("截止 ${assignment.dueDate.monthValue}/${assignment.dueDate.dayOfMonth} ")
                        append(ScheduleEngine.timeLabel(assignment.dueMinute))
                    },
                    color = FlowInkSecondary,
                    fontSize = 10.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = if (assignment.done) "已完成" else if (overdue) "已截止" else
                        "剩余 ${countdown.value}",
                    color = if (assignment.done) FlowInkTertiary else if (overdue) FlowCoralDeep else FlowAccentDeep,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium
                )
            }
            Icon(
                painter = painterResource(R.drawable.ic_delete),
                contentDescription = "删除作业",
                tint = FlowInkTertiary,
                modifier = Modifier
                    .size(34.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button) { onDelete(assignment.id) }
                    .padding(9.dp)
            )
        }
    }
}

@Composable
private fun ExamListRow(
    exam: Exam,
    now: java.time.LocalDateTime,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onToggle: (String) -> Unit,
    onDelete: (String) -> Unit
) {
    val start = ScheduleEngine.examDateTime(exam)
    val countdown = ScheduleEngine.countdownDisplay(start, now, showSecondsForLong, useChineseUnits)
    SectionCard {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            CheckCircle(
                checked = exam.done,
                tint = FlowMintDeep,
                onClick = { onToggle(exam.id) }
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = exam.title,
                    color = if (exam.done) FlowInkTertiary else FlowInk,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = buildString {
                        append("${exam.date.monthValue}/${exam.date.dayOfMonth} ")
                        append(ScheduleEngine.timeRange(exam.startMinute, exam.endMinute))
                        if (exam.location.isNotBlank()) {
                            append(" · ")
                            append(exam.location)
                        }
                        val meta = ScheduleEngine.examFormatLabel(exam)
                        if (meta.isNotBlank()) {
                            append(" · ")
                            append(meta)
                        }
                    },
                    color = FlowInkSecondary,
                    fontSize = 10.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Text(
                    text = if (exam.done) "已完成" else "剩余 ${countdown.value}",
                    color = if (exam.done) FlowInkTertiary else FlowMintDeep,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium
                )
            }
            Icon(
                painter = painterResource(R.drawable.ic_delete),
                contentDescription = "删除考试",
                tint = FlowInkTertiary,
                modifier = Modifier
                    .size(34.dp)
                    .clip(CircleShape)
                    .clickable(role = Role.Button) { onDelete(exam.id) }
                    .padding(9.dp)
            )
        }
    }
}

@Composable
private fun NoticeListRow(
    notice: Notice,
    now: java.time.LocalDateTime,
    nowMillis: Long,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onMarkRead: (String) -> Unit
) {
    val level = notice.urgencyLevel.coerceIn(1, 3)
    val deadline = ScheduleEngine.noticeDateTime(notice)
    val countdown = deadline?.let {
        ScheduleEngine.countdownDisplay(it, now, showSecondsForLong, useChineseUnits)
    }
    SectionCard {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(14.dp),
            verticalAlignment = Alignment.Top
        ) {
            Box(
                Modifier
                    .padding(top = 5.dp)
                    .size(7.dp)
                    .background(if (notice.read) FlowDivider else FlowAccent, CircleShape)
            )
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        text = notice.title,
                        color = FlowInk,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold,
                        maxLines = 1,
                        modifier = Modifier.weight(1f)
                    )
                    if (level > 1) {
                        Spacer(Modifier.width(5.dp))
                        NoticeUrgencyPill(level)
                    }
                    Text(
                        text = ScheduleEngine.relativeTime(notice.createdAt, nowMillis),
                        color = FlowInkTertiary,
                        fontSize = 9.sp,
                        modifier = Modifier.padding(start = 5.dp)
                    )
                }
                Text(
                    text = notice.summary,
                    color = FlowInkSecondary,
                    fontSize = 11.sp,
                    maxLines = 2
                )
                notice.deadlineDate?.let { date ->
                    Text(
                        text = "截止 ${date.monthValue}/${date.dayOfMonth} " +
                            ScheduleEngine.timeLabel(notice.deadlineMinute ?: 1439),
                        color = FlowCoralDeep,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium
                    )
                    if (countdown != null) {
                        Text(
                            text = buildString {
                                append("剩余 ")
                                append(countdown.value)
                                if (countdown.unitLabel.isNotBlank()) {
                                    append("  ")
                                    append(countdown.unitLabel)
                                }
                            },
                            color = when (level) {
                                3 -> FlowCoralDeep
                                2 -> FlowAmberDeep
                                else -> FlowAccentDeep
                            },
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                    }
                }
                if (!notice.read) {
                    Text(
                        text = "标记为已读",
                        color = FlowAccentDeep,
                        fontSize = 9.sp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(6.dp))
                            .clickable(role = Role.Button) { onMarkRead(notice.id) }
                            .padding(vertical = 4.dp)
                    )
                }
            }
        }
    }
}

@Composable
private fun CheckCircle(checked: Boolean, tint: Color, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(28.dp)
            .clip(CircleShape)
            .background(if (checked) tint else FlowSurface)
            .border(1.5.dp, if (checked) tint else FlowDivider, CircleShape)
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        if (checked) {
            Icon(
                painter = painterResource(R.drawable.ic_check),
                contentDescription = "已完成",
                tint = Color.White,
                modifier = Modifier.size(15.dp)
            )
        }
    }
}
