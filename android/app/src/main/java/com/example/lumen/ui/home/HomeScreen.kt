package com.example.lumen.ui.home

import android.widget.Toast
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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.drawBehind
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.Assignment
import com.example.lumen.data.model.AppPrefs
import com.example.lumen.data.model.EntrySource
import com.example.lumen.data.model.Exam
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Notice
import com.example.lumen.domain.HomeAgendaItem
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.domain.UrgentModule
import com.example.lumen.ui.components.AccentPill
import com.example.lumen.ui.components.EmptyModuleCard
import com.example.lumen.ui.components.HomeTopBar
import com.example.lumen.ui.components.NoticeUrgencyPill
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SectionTitleRow
import com.example.lumen.ui.components.SourcePlatformPill
import com.example.lumen.ui.components.rememberNow
import com.example.lumen.ui.components.rememberNowMillis
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowAmber
import com.example.lumen.ui.theme.FlowAmberDeep
import com.example.lumen.ui.theme.FlowAmberSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMint
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowShadowAmbient
import com.example.lumen.ui.theme.FlowShadowSpot
import com.example.lumen.ui.theme.FlowSurface
import com.example.lumen.ui.theme.FlowViolet
import com.example.lumen.ui.theme.FlowVioletDeep
import com.example.lumen.ui.theme.FlowVioletSoft
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit
import kotlin.math.abs

private const val LAYOUT_VERTICAL = "VERTICAL"
private const val LAYOUT_HORIZONTAL = "HORIZONTAL"

@Composable
fun HomeScreen(
    data: LumenData,
    onCourseSettings: () -> Unit,
    onGlobalSettings: () -> Unit,
    onOpenTimeline: () -> Unit,
    onAddAssignment: () -> Unit,
    onAddExam: () -> Unit,
    onAddSchedule: () -> Unit,
    onAddNotice: () -> Unit,
    onViewAllAssignments: () -> Unit,
    onViewAllExams: () -> Unit,
    onViewAllNotices: () -> Unit,
    onMarkNoticeRead: (String) -> Unit,
    onUpdatePrefs: ((AppPrefs) -> AppPrefs) -> Unit
) {
    val context = LocalContext.current
    val now = rememberNow()
    val nowMillis = rememberNowMillis()
    val today = now.toLocalDate()
    val agenda = remember(data, now) { ScheduleEngine.homeAgenda(data, now) }
    val assignments = remember(data, now) { ScheduleEngine.pendingAssignments(data, now) }
    val exams = remember(data, now) { ScheduleEngine.pendingExams(data, now) }
    val upcomingNotices = remember(data, now) { ScheduleEngine.upcomingNotices(data, now) }
    val notices = remember(data) { data.notices.sortedByDescending { it.createdAt }.take(3) }
    val unreadCount = data.notices.count { !it.read }
    val showSecondsForLong = data.prefs.showSecondsForLongCountdowns
    val useChineseUnits = data.prefs.useChineseCountdownUnits

    val nextScheduleGapMinutes = remember(data, agenda, now) {
        if (agenda.any { it.isCurrent }) {
            0L
        } else {
            agenda.minOfOrNull { ChronoUnit.MINUTES.between(now, it.startsAt) } ?: Long.MAX_VALUE
        }
    }
    val mostUrgent = remember(data, now, nextScheduleGapMinutes) {
        if (nextScheduleGapMinutes > 120) {
            ScheduleEngine.mostUrgentItem(data, now)
        } else {
            null
        }
    }
    val promotedModule = mostUrgent?.module
    val visibleAssignments = assignments.take(2)
    val visibleExams = exams.take(2)
    val visibleNotices = upcomingNotices.take(2)

    Box(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
            .drawBehind {
                drawRect(FlowBackground)
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(FlowAccent.copy(alpha = 0.055f), Color.Transparent),
                        center = Offset(size.width * 0.92f, 0f),
                        radius = size.width * 0.78f
                    ),
                    radius = size.width * 0.78f,
                    center = Offset(size.width * 0.92f, 0f)
                )
                drawCircle(
                    brush = Brush.radialGradient(
                        colors = listOf(FlowMint.copy(alpha = 0.032f), Color.Transparent),
                        center = Offset(0f, size.height * 0.62f),
                        radius = size.width * 0.72f
                    ),
                    radius = size.width * 0.72f,
                    center = Offset(0f, size.height * 0.62f)
                )
            }
    ) {
        Column(Modifier.fillMaxSize()) {
            HomeTopBar(
                onCourseSettings = onCourseSettings,
                onGlobalSettings = onGlobalSettings,
                onProfile = {
                    Toast.makeText(context, "个人中心 · 即将开放", Toast.LENGTH_SHORT).show()
                }
            )

            LazyColumn(
                modifier = Modifier
                    .fillMaxSize()
                    .navigationBarsPadding(),
                contentPadding = PaddingValues(
                    start = 16.dp,
                    end = 16.dp,
                    top = 4.dp,
                    bottom = 20.dp
                ),
                verticalArrangement = Arrangement.spacedBy(16.dp)
            ) {
                if (promotedModule == UrgentModule.ASSIGNMENT) {
                    item {
                        PromotedAssignmentCard(
                            assignments = visibleAssignments,
                            now = now,
                            urgentHours = data.prefs.assignmentUrgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onViewAll = onViewAllAssignments
                        )
                    }
                }
                if (promotedModule == UrgentModule.EXAM) {
                    item {
                        PromotedExamCard(
                            exams = visibleExams,
                            now = now,
                            urgentHours = data.prefs.examUrgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onViewAll = onViewAllExams
                        )
                    }
                }
                if (promotedModule == UrgentModule.NOTICE) {
                    item {
                        PromotedNoticeCard(
                            notices = visibleNotices,
                            now = now,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onViewAll = onViewAllNotices
                        )
                    }
                }

                item {
                    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
                        SectionTitleRow(
                            title = "今日日程",
                            trailing = "${today.monthValue}/${today.dayOfMonth} · ${ScheduleEngine.weekLabel(data, today)}"
                        )
                        if (agenda.isEmpty()) {
                            EmptyScheduleCard(
                                semesterReady = data.semester != null && data.periods.isNotEmpty(),
                                onCourseSettings = onCourseSettings,
                                onAddSchedule = onAddSchedule
                            )
                        } else {
                            ScheduleHero(
                                agenda = agenda,
                                now = now,
                                showSecondsForLong = showSecondsForLong,
                                useChineseUnits = useChineseUnits,
                                onOpenTimeline = onOpenTimeline
                            )
                        }
                    }
                }

                if (promotedModule != UrgentModule.ASSIGNMENT) {
                    item {
                        AssignmentsCard(
                            assignments = visibleAssignments,
                            totalCount = assignments.size,
                            now = now,
                            layout = data.prefs.assignmentLayout,
                            urgentHours = data.prefs.assignmentUrgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onLayoutChange = { mode ->
                                onUpdatePrefs { it.copy(assignmentLayout = mode) }
                            },
                            onViewAll = onViewAllAssignments,
                            onAdd = onAddAssignment
                        )
                    }
                }

                if (promotedModule != UrgentModule.EXAM) {
                    item {
                        ExamsCard(
                            exams = visibleExams,
                            totalCount = exams.size,
                            now = now,
                            layout = data.prefs.examLayout,
                            urgentHours = data.prefs.examUrgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onLayoutChange = { mode ->
                                onUpdatePrefs { it.copy(examLayout = mode) }
                            },
                            onViewAll = onViewAllExams,
                            onAdd = onAddExam
                        )
                    }
                }

                if (promotedModule != UrgentModule.NOTICE) {
                    item {
                        NotificationsCard(
                            notices = notices,
                            unreadCount = unreadCount,
                            now = now,
                            nowMillis = nowMillis,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onViewAll = onViewAllNotices,
                            onAdd = onAddNotice,
                            onNoticeClick = { notice ->
                                onMarkNoticeRead(notice.id)
                                Toast.makeText(context, "通知 · ${notice.title}", Toast.LENGTH_SHORT).show()
                            }
                        )
                    }
                }

                item { Spacer(Modifier.height(80.dp)) }
            }
        }
    }
}

@Composable
private fun EmptyScheduleCard(
    semesterReady: Boolean,
    onCourseSettings: () -> Unit,
    onAddSchedule: () -> Unit
) {
    SectionCard {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .height(176.dp)
                .padding(20.dp),
            verticalArrangement = Arrangement.Center
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(42.dp)
                        .background(FlowAccentSoft, RoundedCornerShape(14.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        painter = painterResource(R.drawable.ic_timeline),
                        contentDescription = null,
                        tint = FlowAccentDeep,
                        modifier = Modifier.size(21.dp)
                    )
                }
                Spacer(Modifier.width(12.dp))
                Column {
                    Text(
                        text = if (semesterReady) "今天还没有安排" else "还没设置学期与课程",
                        color = FlowInk,
                        fontSize = 17.sp,
                        lineHeight = 22.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Spacer(Modifier.height(3.dp))
                    Text(
                        text = if (semesterReady) {
                            "添加日程后，这里会自动显示当前与下一项。"
                        } else {
                            "课程只能从课程设置添加；设置课后会按周自动出现在这里。"
                        },
                        color = FlowInkSecondary,
                        fontSize = 12.sp,
                        lineHeight = 17.sp
                    )
                }
            }
            Spacer(Modifier.height(16.dp))
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                ActionPill(
                    text = if (semesterReady) "添加日程" else "打开课程设置",
                    onClick = if (semesterReady) onAddSchedule else onCourseSettings,
                    primary = true
                )
                if (semesterReady) {
                    ActionPill(text = "课程设置", onClick = onCourseSettings, primary = false)
                }
            }
        }
    }
}

@Composable
private fun ActionPill(text: String, onClick: () -> Unit, primary: Boolean) {
    Text(
        text = text,
        color = if (primary) Color.White else FlowAccentDeep,
        fontSize = 11.sp,
        lineHeight = 15.sp,
        fontWeight = FontWeight.SemiBold,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (primary) FlowAccent else FlowAccentSoft)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 13.dp, vertical = 8.dp)
    )
}

@Composable
private fun ScheduleHero(
    agenda: List<HomeAgendaItem>,
    now: LocalDateTime,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onOpenTimeline: () -> Unit
) {
    val pagerState = rememberPagerState(initialPage = 0) { agenda.size }
    val scope = rememberCoroutineScope()
    val fontScale = LocalDensity.current.fontScale.coerceIn(1f, 1.25f)
    val cardHeight = 184.dp * fontScale
    val shape = RoundedCornerShape(20.dp)

    LaunchedEffect(agenda.map { it.key }) {
        if (pagerState.currentPage != 0) {
            pagerState.scrollToPage(0)
        }
    }

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .height(cardHeight)
            .shadow(
                elevation = 12.dp,
                shape = shape,
                clip = false,
                ambientColor = FlowShadowAmbient,
                spotColor = FlowShadowSpot
            )
            .clip(shape)
            .background(FlowSurface)
            .border(1.dp, FlowDivider.copy(alpha = 0.9f), shape)
    ) {
        Box(
            Modifier
                .fillMaxSize()
                .drawBehind {
                    drawRect(
                        brush = Brush.linearGradient(
                            colors = listOf(Color.White, Color(0xFFF9FBFF)),
                            start = Offset.Zero,
                            end = Offset(size.width, size.height)
                        )
                    )
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(FlowAccent.copy(alpha = 0.10f), Color.Transparent),
                            center = Offset(size.width * 0.94f, -size.height * 0.12f),
                            radius = size.width * 0.62f
                        ),
                        radius = size.width * 0.62f,
                        center = Offset(size.width * 0.94f, -size.height * 0.12f)
                    )
                    drawCircle(
                        brush = Brush.radialGradient(
                            colors = listOf(FlowMint.copy(alpha = 0.045f), Color.Transparent),
                            center = Offset(size.width * 0.05f, size.height * 1.1f),
                            radius = size.width * 0.55f
                        ),
                        radius = size.width * 0.55f,
                        center = Offset(size.width * 0.05f, size.height * 1.1f)
                    )
                }
        ) {
            HorizontalPager(
                state = pagerState,
                modifier = Modifier.fillMaxSize()
            ) { page ->
                val item = agenda[page]
                val status = if (item.isCurrent) "正在进行" else "下一项"
                val accent = if (item.isCurrent) FlowAccent else FlowMint
                val accentDeep = if (item.isCurrent) FlowAccentDeep else FlowMintDeep
                val accentSoft = if (item.isCurrent) FlowAccentSoft else FlowMintSoft
                val target = if (item.isCurrent) item.endsAt else item.startsAt
                val countdown = ScheduleEngine.formatCountdown(target, now, showSecondsForLong, useChineseUnits)

                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(horizontal = 16.dp, vertical = 16.dp)
                ) {
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Row(
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(accentSoft)
                                .padding(horizontal = 9.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Box(
                                Modifier
                                    .size(6.dp)
                                    .background(accent, CircleShape)
                            )
                            Spacer(Modifier.width(6.dp))
                            Text(
                                text = status,
                                color = accentDeep,
                                fontSize = 11.sp,
                                lineHeight = 14.sp,
                                fontWeight = FontWeight.Bold,
                                letterSpacing = 0.2.sp
                            )
                        }
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = item.timeLabel,
                            color = FlowInkTertiary,
                            fontSize = 11.sp,
                            lineHeight = 16.sp,
                            fontWeight = FontWeight.Medium
                        )
                    }

                    Spacer(Modifier.height(6.dp))
                    Text(
                        text = countdown,
                        style = TextStyle(
                            color = accent,
                            fontSize = 32.sp,
                            lineHeight = 38.sp,
                            fontWeight = FontWeight.Bold,
                            letterSpacing = (-0.8).sp,
                            fontFeatureSettings = "tnum"
                        )
                    )
                    Spacer(Modifier.height(4.dp))

                    Column(
                        modifier = Modifier
                            .weight(1f)
                            .fillMaxWidth(),
                        verticalArrangement = Arrangement.Bottom
                    ) {
                        Text(
                            text = item.title,
                            color = FlowInk,
                            fontSize = 18.sp,
                            lineHeight = 24.sp,
                            fontWeight = FontWeight.Bold,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                        Spacer(Modifier.height(3.dp))
                        Text(
                            text = item.detail,
                            color = FlowInkSecondary,
                            fontSize = 14.sp,
                            lineHeight = 19.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis
                        )
                    }

                    if (agenda.size > 1) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(top = 6.dp),
                            horizontalArrangement = Arrangement.Center,
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            SwipeHint(
                                label = "< 上一项",
                                enabled = page > 0,
                                onClick = {
                                    scope.launch { pagerState.animateScrollToPage(page - 1) }
                                }
                            )
                            Text(
                                text = "|",
                                color = FlowDivider,
                                fontSize = 10.sp,
                                modifier = Modifier.padding(horizontal = 7.dp)
                            )
                            SwipeHint(
                                label = "下一项 >",
                                enabled = page < agenda.lastIndex,
                                onClick = {
                                    scope.launch { pagerState.animateScrollToPage(page + 1) }
                                }
                            )
                        }
                    } else {
                        Row(
                            modifier = Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.Center
                        ) {
                            Text(
                                text = "查看时间线 >",
                                color = FlowAccentDeep,
                                fontSize = 10.sp,
                                lineHeight = 14.sp,
                                fontWeight = FontWeight.Medium,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(6.dp))
                                    .clickable(role = Role.Button, onClick = onOpenTimeline)
                                    .padding(horizontal = 5.dp, vertical = 3.dp)
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun SwipeHint(
    label: String,
    enabled: Boolean,
    onClick: () -> Unit
) {
    Text(
        text = label,
        color = if (enabled) FlowAccentDeep else FlowInkTertiary.copy(alpha = 0.45f),
        fontSize = 10.sp,
        lineHeight = 14.sp,
        fontWeight = FontWeight.Medium,
        modifier = Modifier
            .clip(RoundedCornerShape(6.dp))
            .clickable(enabled = enabled, role = Role.Button, onClick = onClick)
            .padding(horizontal = 5.dp, vertical = 3.dp)
    )
}

@Composable
private fun AssignmentsCard(
    assignments: List<Assignment>,
    totalCount: Int,
    now: LocalDateTime,
    layout: String,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onLayoutChange: (String) -> Unit,
    onViewAll: () -> Unit,
    onAdd: () -> Unit
) {
    val visible = assignments.take(2)
    SectionCard {
        Column(Modifier.padding(16.dp)) {
            ModuleHeader(
                iconRes = R.drawable.ic_assignment,
                accent = FlowAccentDeep,
                softAccent = FlowAccentSoft,
                title = "作业",
                subtitle = when {
                    totalCount == 0 -> "暂无待完成作业"
                    totalCount == 1 -> "1 项待完成"
                    else -> "$totalCount 项待完成"
                },
                actionLabel = if (totalCount == 0) "" else "查看全部 >",
                onAction = onViewAll,
                layout = if (visible.isEmpty()) null else layout,
                onLayoutChange = onLayoutChange
            )
            Spacer(Modifier.height(14.dp))

            if (visible.isEmpty()) {
                EmptyInlineRow(
                    text = "添加作业后会在这里显示最近截止倒计时",
                    actionLabel = "新建作业",
                    onAction = onAdd
                )
            } else if (layout == LAYOUT_HORIZONTAL) {
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(end = 6.dp)
                ) {
                    items(visible, key = { it.id }) { assignment ->
                        AssignmentMiniCard(
                            assignment = assignment,
                            now = now,
                            urgentHours = urgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits
                        )
                    }
                }
            } else {
                visible.forEachIndexed { index, assignment ->
                    AssignmentRow(
                        assignment = assignment,
                        now = now,
                        urgentHours = urgentHours,
                        showSecondsForLong = showSecondsForLong,
                        useChineseUnits = useChineseUnits
                    )
                    if (index != visible.lastIndex) {
                        HorizontalDivider(
                            modifier = Modifier.padding(vertical = 12.dp),
                            thickness = 1.dp,
                            color = FlowDivider
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun AssignmentRow(
    assignment: Assignment,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean
) {
    val due = ScheduleEngine.dueDateTime(assignment)
    val overdue = due.isBefore(now)
    val urgent = ScheduleEngine.isAssignmentUrgent(assignment, now, urgentHours)
    val display = ScheduleEngine.countdownDisplay(due, now, showSecondsForLong, useChineseUnits)
    val accent = if (urgent || overdue) FlowCoral else FlowAccentDeep
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (urgent) {
                    Modifier
                        .clip(shape)
                        .background(FlowCoralSoft.copy(alpha = 0.52f))
                        .padding(horizontal = 8.dp, vertical = 7.dp)
                } else {
                    Modifier
                }
            ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = assignment.title,
                    color = FlowInk,
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (assignment.source == EntrySource.XUEXITONG && assignment.sourcePlatform.isBlank()) {
                    Spacer(Modifier.width(5.dp))
                    AccentPill("学习通", contentColor = FlowMintDeep, background = FlowMintSoft)
                }
                if (assignment.sourcePlatform.isNotBlank()) {
                    Spacer(Modifier.width(5.dp))
                    SourcePlatformPill(
                        label = assignment.sourcePlatform,
                        packageName = assignment.sourcePackage
                    )
                }
                if (urgent) {
                    Spacer(Modifier.width(5.dp))
                    AccentPill(
                        text = if (overdue) "已截止" else "紧急",
                        contentColor = FlowCoralDeep,
                        background = FlowCoralSoft
                    )
                }
            }
            Spacer(Modifier.height(3.dp))
            Text(
                text = buildString {
                    if (assignment.courseName.isNotBlank()) {
                        append(assignment.courseName)
                        append(" · ")
                    }
                    append("截止 ")
                    append(assignment.dueDate.monthValue)
                    append("/")
                    append(assignment.dueDate.dayOfMonth)
                    append(" ")
                    append(ScheduleEngine.timeLabel(assignment.dueMinute))
                },
                color = FlowInkSecondary,
                fontSize = 11.5.sp,
                lineHeight = 16.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(Modifier.width(10.dp))
        CountdownBlock(
            value = display.value,
            accent = accent,
            caption = when {
                overdue -> "已截止"
                urgent -> "紧急剩余"
                else -> "剩余"
            },
            unitLabel = display.unitLabel
        )
    }
}

@Composable
private fun AssignmentMiniCard(
    assignment: Assignment,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean
) {
    val due = ScheduleEngine.dueDateTime(assignment)
    val overdue = due.isBefore(now)
    val urgent = ScheduleEngine.isAssignmentUrgent(assignment, now, urgentHours)
    val display = ScheduleEngine.countdownDisplay(due, now, showSecondsForLong, useChineseUnits)
    val accent = if (urgent || overdue) FlowCoral else FlowAccentDeep
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier = Modifier
            .width(282.dp)
            .clip(shape)
            .background(
                if (urgent) FlowCoralSoft.copy(alpha = 0.62f) else FlowBackground
            )
            .border(
                1.dp,
                if (urgent) FlowCoral.copy(alpha = 0.35f) else FlowDivider,
                shape
            )
            .padding(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text(
                text = "作业",
                color = accent,
                fontSize = 10.sp,
                fontWeight = FontWeight.Bold
            )
            if (urgent) {
                Spacer(Modifier.width(5.dp))
                AccentPill(
                    text = if (overdue) "已截止" else "紧急",
                    contentColor = FlowCoralDeep,
                    background = FlowCoralSoft
                )
            }
            Spacer(Modifier.weight(1f))
            if (assignment.sourcePlatform.isNotBlank()) {
                SourcePlatformPill(
                    label = assignment.sourcePlatform,
                    packageName = assignment.sourcePackage
                )
            } else if (assignment.source == EntrySource.XUEXITONG) {
                Text("学习通", color = FlowMintDeep, fontSize = 9.sp)
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            text = assignment.title,
            color = FlowInk,
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(3.dp))
        Text(
            text = buildString {
                if (assignment.courseName.isNotBlank()) {
                    append(assignment.courseName)
                    append(" · ")
                }
                append("截止 ")
                append(assignment.dueDate.monthValue)
                append("/")
                append(assignment.dueDate.dayOfMonth)
                append(" ")
                append(ScheduleEngine.timeLabel(assignment.dueMinute))
            },
            color = FlowInkSecondary,
            fontSize = 10.sp,
            lineHeight = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(9.dp))
        Text(
            text = display.value,
            style = TextStyle(
                color = accent,
                fontSize = 24.sp,
                lineHeight = 28.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.3).sp,
                fontFeatureSettings = "tnum"
            )
        )
        if (display.unitLabel.isNotBlank()) {
            Text(
                text = display.unitLabel,
                color = FlowInkTertiary,
                fontSize = 8.sp,
                lineHeight = 11.sp,
                letterSpacing = 0.2.sp
            )
        }
    }
}

@Composable
private fun ExamsCard(
    exams: List<Exam>,
    totalCount: Int,
    now: LocalDateTime,
    layout: String,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onLayoutChange: (String) -> Unit,
    onViewAll: () -> Unit,
    onAdd: () -> Unit
) {
    val visible = exams.take(2)
    SectionCard {
        Column(Modifier.padding(16.dp)) {
            ModuleHeader(
                iconRes = R.drawable.ic_exam,
                accent = FlowMintDeep,
                softAccent = FlowMintSoft,
                title = "考试",
                subtitle = when {
                    totalCount == 0 -> "暂无即将到来的考试"
                    totalCount == 1 -> "1 场即将到来"
                    else -> "$totalCount 场即将到来"
                },
                actionLabel = if (totalCount == 0) "" else "查看全部 >",
                onAction = onViewAll,
                layout = if (visible.isEmpty()) null else layout,
                onLayoutChange = onLayoutChange
            )
            Spacer(Modifier.height(14.dp))
            if (visible.isEmpty()) {
                EmptyInlineRow(
                    text = "添加考试后会显示日期、考场与倒计时",
                    actionLabel = "新建考试",
                    onAction = onAdd
                )
            } else if (layout == LAYOUT_HORIZONTAL) {
                LazyRow(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    contentPadding = PaddingValues(end = 6.dp)
                ) {
                    items(visible, key = { it.id }) { exam ->
                        ExamMiniCard(
                            exam = exam,
                            now = now,
                            urgentHours = urgentHours,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits
                        )
                    }
                }
            } else {
                visible.forEachIndexed { index, exam ->
                    ExamRow(
                        exam = exam,
                        now = now,
                        urgentHours = urgentHours,
                        showSecondsForLong = showSecondsForLong,
                        useChineseUnits = useChineseUnits
                    )
                    if (index != visible.lastIndex) {
                        HorizontalDivider(
                            modifier = Modifier.padding(vertical = 12.dp),
                            thickness = 1.dp,
                            color = FlowDivider
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ExamRow(
    exam: Exam,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean
) {
    val start = ScheduleEngine.examDateTime(exam)
    val urgent = ScheduleEngine.isExamUrgent(exam, now, urgentHours)
    val display = ScheduleEngine.countdownDisplay(start, now, showSecondsForLong, useChineseUnits)
    val accent = if (urgent) FlowCoral else FlowMintDeep
    val shape = RoundedCornerShape(10.dp)
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .then(
                if (urgent) {
                    Modifier
                        .clip(shape)
                        .background(FlowCoralSoft.copy(alpha = 0.52f))
                        .padding(horizontal = 8.dp, vertical = 7.dp)
                } else {
                    Modifier
                }
            ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = exam.title,
                    color = FlowInk,
                    fontSize = 15.sp,
                    lineHeight = 20.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (urgent) {
                    Spacer(Modifier.width(5.dp))
                    AccentPill(
                        text = "紧急",
                        contentColor = FlowCoralDeep,
                        background = FlowCoralSoft
                    )
                }
            }
            Spacer(Modifier.height(3.dp))
            Text(
                text = buildString {
                    append("${exam.date.monthValue} 月 ${exam.date.dayOfMonth} 日 ")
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
                fontSize = 11.5.sp,
                lineHeight = 16.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(Modifier.width(10.dp))
        CountdownBlock(
            value = display.value,
            accent = accent,
            caption = if (urgent) "紧急" else "剩余",
            unitLabel = display.unitLabel
        )
    }
}

@Composable
private fun ExamMiniCard(
    exam: Exam,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean
) {
    val start = ScheduleEngine.examDateTime(exam)
    val urgent = ScheduleEngine.isExamUrgent(exam, now, urgentHours)
    val display = ScheduleEngine.countdownDisplay(start, now, showSecondsForLong, useChineseUnits)
    val accent = if (urgent) FlowCoral else FlowMintDeep
    val shape = RoundedCornerShape(16.dp)
    Column(
        modifier = Modifier
            .width(282.dp)
            .clip(shape)
            .background(
                if (urgent) FlowCoralSoft.copy(alpha = 0.62f) else FlowBackground
            )
            .border(
                1.dp,
                if (urgent) FlowCoral.copy(alpha = 0.35f) else FlowDivider,
                shape
            )
            .padding(14.dp)
    ) {
        Row(verticalAlignment = Alignment.CenterVertically) {
            Text("考试", color = accent, fontSize = 10.sp, fontWeight = FontWeight.Bold)
            if (urgent) {
                Spacer(Modifier.width(5.dp))
                AccentPill("紧急", contentColor = FlowCoralDeep, background = FlowCoralSoft)
            }
        }
        Spacer(Modifier.height(8.dp))
        Text(
            text = exam.title,
            color = FlowInk,
            fontSize = 15.sp,
            lineHeight = 20.sp,
            fontWeight = FontWeight.SemiBold,
            maxLines = 2,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(3.dp))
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
            lineHeight = 14.sp,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis
        )
        Spacer(Modifier.height(9.dp))
        Text(
            text = display.value,
            style = TextStyle(
                color = accent,
                fontSize = 24.sp,
                lineHeight = 28.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.3).sp,
                fontFeatureSettings = "tnum"
            )
        )
        if (display.unitLabel.isNotBlank()) {
            Text(
                text = display.unitLabel,
                color = FlowInkTertiary,
                fontSize = 8.sp,
                lineHeight = 11.sp,
                letterSpacing = 0.2.sp
            )
        }
    }
}

@Composable
private fun PromotedAssignmentCard(
    assignments: List<Assignment>,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onViewAll: () -> Unit
) {
    val first = assignments.firstOrNull() ?: return
    val urgent = ScheduleEngine.isAssignmentUrgent(first, now, urgentHours)
    val second = assignments.getOrNull(1)
    val firstDisplay = ScheduleEngine.countdownDisplay(
        ScheduleEngine.dueDateTime(first),
        now,
        showSecondsForLong,
        useChineseUnits
    )
    PromotedDeadlineCard(
        iconRes = R.drawable.ic_assignment,
        label = "作业",
        urgent = urgent,
        urgentLabel = "${urgentHours}h 内截止",
        accent = if (urgent) FlowCoral else FlowAccent,
        accentDeep = if (urgent) FlowCoralDeep else FlowAccentDeep,
        soft = if (urgent) FlowCoralSoft else FlowAccentSoft,
        countdown = firstDisplay.value,
        unitLabel = firstDisplay.unitLabel,
        countdownLabel = "距离截止",
        title = first.title,
        detail = buildString {
            if (first.courseName.isNotBlank()) {
                append(first.courseName)
                append(" · ")
            }
            append("截止 ${first.dueDate.monthValue}/${first.dueDate.dayOfMonth} ")
            append(ScheduleEngine.timeLabel(first.dueMinute))
            if (first.sourcePlatform.isNotBlank()) {
                append(" · ")
                append(first.sourcePlatform)
            }
        },
        nextLine = second?.let {
            val display = ScheduleEngine.countdownDisplay(
                ScheduleEngine.dueDateTime(it),
                now,
                showSecondsForLong,
                useChineseUnits
            )
            "${it.title} · ${display.value}"
        },
        onViewAll = onViewAll
    )
}

@Composable
private fun PromotedExamCard(
    exams: List<Exam>,
    now: LocalDateTime,
    urgentHours: Int,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onViewAll: () -> Unit
) {
    val first = exams.firstOrNull() ?: return
    val urgent = ScheduleEngine.isExamUrgent(first, now, urgentHours)
    val second = exams.getOrNull(1)
    val firstDisplay = ScheduleEngine.countdownDisplay(
        ScheduleEngine.examDateTime(first),
        now,
        showSecondsForLong,
        useChineseUnits
    )
    PromotedDeadlineCard(
        iconRes = R.drawable.ic_exam,
        label = "考试",
        urgent = urgent,
        urgentLabel = "${urgentHours}h 内开考",
        accent = if (urgent) FlowCoral else FlowMintDeep,
        accentDeep = if (urgent) FlowCoralDeep else FlowMintDeep,
        soft = if (urgent) FlowCoralSoft else FlowMintSoft,
        countdown = firstDisplay.value,
        unitLabel = firstDisplay.unitLabel,
        countdownLabel = "距离开考",
        title = first.title,
        detail = buildString {
            append("${first.date.monthValue}/${first.date.dayOfMonth} ")
            append(ScheduleEngine.timeRange(first.startMinute, first.endMinute))
            if (first.location.isNotBlank()) {
                append(" · ")
                append(first.location)
            }
        },
        nextLine = second?.let {
            val display = ScheduleEngine.countdownDisplay(
                ScheduleEngine.examDateTime(it),
                now,
                showSecondsForLong,
                useChineseUnits
            )
            "${it.title} · ${display.value}"
        },
        onViewAll = onViewAll
    )
}

@Composable
private fun PromotedNoticeCard(
    notices: List<Notice>,
    now: LocalDateTime,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onViewAll: () -> Unit
) {
    val first = notices.firstOrNull() ?: return
    val firstDeadline = ScheduleEngine.noticeDateTime(first) ?: return
    val level = first.urgencyLevel.coerceIn(1, 3)
    val second = notices.getOrNull(1)
    val firstDisplay = ScheduleEngine.countdownDisplay(firstDeadline, now, showSecondsForLong, useChineseUnits)
    val accent = when (level) {
        2 -> FlowAmber
        3 -> FlowCoral
        else -> FlowViolet
    }
    val accentDeep = when (level) {
        2 -> FlowAmberDeep
        3 -> FlowCoralDeep
        else -> FlowVioletDeep
    }
    val soft = when (level) {
        2 -> FlowAmberSoft
        3 -> FlowCoralSoft
        else -> FlowVioletSoft
    }
    PromotedDeadlineCard(
        iconRes = R.drawable.ic_notification,
        label = "通知",
        urgent = level > 1,
        urgentLabel = "第 $level 档 · ${ScheduleEngine.noticeUrgencyLabel(level)}",
        accent = accent,
        accentDeep = accentDeep,
        soft = soft,
        countdown = firstDisplay.value,
        unitLabel = firstDisplay.unitLabel,
        countdownLabel = "距离截止",
        title = first.title,
        detail = buildString {
            append("截止 ${first.deadlineDate?.monthValue}/${first.deadlineDate?.dayOfMonth} ")
            append(ScheduleEngine.timeLabel(first.deadlineMinute ?: 1439))
            if (first.summary.isNotBlank()) {
                append(" · ")
                append(first.summary.replace(Regex("""\s+"""), " ").take(48))
            }
        },
        nextLine = second?.let {
            val deadline = ScheduleEngine.noticeDateTime(it) ?: return@let null
            val display = ScheduleEngine.countdownDisplay(deadline, now, showSecondsForLong, useChineseUnits)
            "${it.title} · ${display.value}"
        },
        alertAccent = when (level) {
            2 -> FlowAmber
            3 -> FlowCoral
            else -> FlowViolet
        },
        alertContent = accentDeep,
        alertSoft = soft,
        onViewAll = onViewAll
    )
}

@Composable
private fun PromotedDeadlineCard(
    iconRes: Int,
    label: String,
    urgent: Boolean,
    urgentLabel: String,
    accent: Color,
    accentDeep: Color,
    soft: Color,
    countdown: String,
    unitLabel: String,
    countdownLabel: String,
    title: String,
    detail: String,
    nextLine: String?,
    onViewAll: () -> Unit,
    alertAccent: Color = FlowCoral,
    alertContent: Color = FlowCoralDeep,
    alertSoft: Color = FlowCoralSoft
) {
    val shape = RoundedCornerShape(20.dp)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .shadow(
                elevation = 12.dp,
                shape = shape,
                clip = false,
                ambientColor = FlowShadowAmbient,
                spotColor = FlowShadowSpot
            )
            .clip(shape)
            .background(
                Brush.linearGradient(
                    listOf(FlowSurface, soft.copy(alpha = 0.78f))
                )
            )
            .border(
                1.dp,
                if (urgent) alertAccent.copy(alpha = 0.35f) else soft.copy(alpha = 0.8f),
                shape
            )
    ) {
        Column(Modifier.padding(horizontal = 18.dp, vertical = 16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(36.dp)
                        .background(soft, RoundedCornerShape(11.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        painter = painterResource(iconRes),
                        contentDescription = null,
                        tint = accentDeep,
                        modifier = Modifier.size(19.dp)
                    )
                }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "$label · 最紧迫",
                        color = FlowInk,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = if (urgent) "已进入提醒阈值，优先展示" else "未来 2 小时内没有日程，优先展示",
                        color = FlowInkSecondary,
                        fontSize = 9.sp,
                        lineHeight = 13.sp
                    )
                }
                Text(
                    text = "查看全部 >",
                    color = FlowAccentDeep,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(7.dp))
                        .clickable(role = Role.Button, onClick = onViewAll)
                        .padding(horizontal = 4.dp, vertical = 5.dp)
                )
            }
            Spacer(Modifier.height(10.dp))
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = countdownLabel,
                    color = FlowInkSecondary,
                    fontSize = 10.sp,
                    letterSpacing = 0.3.sp
                )
                Spacer(Modifier.width(6.dp))
                if (urgent) {
                    AccentPill(
                        text = urgentLabel,
                        contentColor = alertContent,
                        background = alertSoft
                    )
                }
            }
            Spacer(Modifier.height(2.dp))
            Text(
                text = countdown,
                style = TextStyle(
                    color = accent,
                    fontSize = 34.sp,
                    lineHeight = 40.sp,
                    fontWeight = FontWeight.Bold,
                    letterSpacing = (-0.8).sp,
                    fontFeatureSettings = "tnum"
                )
            )
            Text(
                text = unitLabel,
                color = FlowInkTertiary,
                fontSize = 8.5.sp,
                lineHeight = 11.sp,
                letterSpacing = 0.2.sp
            )
            Spacer(Modifier.height(6.dp))
            Text(
                text = title,
                color = FlowInk,
                fontSize = 19.sp,
                lineHeight = 24.sp,
                fontWeight = FontWeight.Bold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            Spacer(Modifier.height(2.dp))
            Text(
                text = detail,
                color = FlowInkSecondary,
                fontSize = 13.sp,
                lineHeight = 18.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            if (nextLine != null) {
                Spacer(Modifier.height(8.dp))
                Text(
                    text = "下一项 · $nextLine",
                    color = FlowInkSecondary,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
private fun ModuleHeader(
    iconRes: Int,
    accent: Color,
    softAccent: Color,
    title: String,
    subtitle: String,
    actionLabel: String,
    onAction: () -> Unit,
    layout: String? = null,
    onLayoutChange: ((String) -> Unit)? = null
) {
    Row(
        modifier = Modifier.fillMaxWidth(),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(38.dp)
                .background(softAccent, RoundedCornerShape(12.dp)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painter = painterResource(iconRes),
                contentDescription = null,
                tint = accent,
                modifier = Modifier.size(20.dp)
            )
        }
        Spacer(Modifier.width(10.dp))
        Column {
            Text(
                text = title,
                color = FlowInk,
                fontSize = 18.sp,
                lineHeight = 22.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.height(2.dp))
            Text(
                text = subtitle,
                color = FlowInkSecondary,
                fontSize = 11.sp,
                lineHeight = 14.sp
            )
        }
        Spacer(Modifier.weight(1f))
        if (layout != null && onLayoutChange != null) {
            LayoutToggle(layout = layout, onLayoutChange = onLayoutChange)
            Spacer(Modifier.width(4.dp))
        }
        if (actionLabel.isNotBlank()) {
            Text(
                text = actionLabel,
                color = FlowAccentDeep,
                fontSize = 11.sp,
                lineHeight = 15.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = onAction)
                    .padding(horizontal = 5.dp, vertical = 6.dp)
            )
        }
    }
}

@Composable
private fun LayoutToggle(layout: String, onLayoutChange: (String) -> Unit) {
    Row(
        modifier = Modifier
            .clip(CircleShape)
            .background(FlowBackground)
            .padding(2.dp),
        horizontalArrangement = Arrangement.spacedBy(1.dp)
    ) {
        listOf(
            LAYOUT_VERTICAL to "纵向",
            LAYOUT_HORIZONTAL to "横向"
        ).forEach { (key, label) ->
            val selected = layout == key
            Text(
                text = label,
                color = if (selected) FlowAccentDeep else FlowInkTertiary,
                fontSize = 8.sp,
                lineHeight = 11.sp,
                fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(if (selected) FlowSurface else Color.Transparent)
                    .clickable(role = Role.Button) { onLayoutChange(key) }
                    .padding(horizontal = 6.dp, vertical = 4.dp)
            )
        }
    }
}

@Composable
private fun EmptyInlineRow(text: String, actionLabel: String?, onAction: (() -> Unit)?) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(12.dp))
            .background(FlowBackground.copy(alpha = 0.7f))
            .padding(horizontal = 12.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(
            text = text,
            color = FlowInkSecondary,
            fontSize = 11.sp,
            lineHeight = 15.sp,
            modifier = Modifier.weight(1f)
        )
        if (actionLabel != null && onAction != null) {
            Spacer(Modifier.width(8.dp))
            Text(
                text = actionLabel,
                color = FlowAccentDeep,
                fontSize = 11.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .clip(RoundedCornerShape(7.dp))
                    .clickable(role = Role.Button, onClick = onAction)
                    .padding(horizontal = 4.dp, vertical = 4.dp)
            )
        }
    }
}

@Composable
private fun CountdownBlock(
    value: String,
    accent: Color,
    caption: String,
    unitLabel: String
) {
    Column(horizontalAlignment = Alignment.End) {
        Text(
            text = caption,
            color = FlowInkSecondary,
            fontSize = 9.sp,
            lineHeight = 11.sp,
            fontWeight = FontWeight.Medium,
            letterSpacing = 0.4.sp
        )
        Text(
            text = value,
            style = TextStyle(
                color = accent,
                fontSize = 21.sp,
                lineHeight = 25.sp,
                fontWeight = FontWeight.Bold,
                letterSpacing = (-0.2).sp,
                fontFeatureSettings = "tnum"
            )
        )
        if (unitLabel.isNotBlank()) {
            Text(
                text = unitLabel,
                color = FlowInkTertiary,
                fontSize = 8.5.sp,
                lineHeight = 11.sp,
                fontWeight = FontWeight.Medium,
                letterSpacing = 0.2.sp
            )
        }
    }
}

@Composable
private fun NotificationsCard(
    notices: List<Notice>,
    unreadCount: Int,
    now: LocalDateTime,
    nowMillis: Long,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onViewAll: () -> Unit,
    onAdd: () -> Unit,
    onNoticeClick: (Notice) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(12.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 4.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = "通知",
                color = FlowInk,
                fontSize = 18.sp,
                lineHeight = 24.sp,
                fontWeight = FontWeight.Bold
            )
            Spacer(Modifier.width(8.dp))
            if (unreadCount > 0) {
                AccentPill("$unreadCount 条未读")
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = "新建提醒",
                color = FlowAccentDeep,
                fontSize = 11.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(8.dp))
                    .clickable(role = Role.Button, onClick = onAdd)
                    .padding(horizontal = 5.dp, vertical = 6.dp)
            )
        }

        SectionCard {
            if (notices.isEmpty()) {
                Column(Modifier.padding(16.dp)) {
                    EmptyInlineRow(
                        text = "暂无通知。可以新建带截止时间的提醒。",
                        actionLabel = null,
                        onAction = null
                    )
                }
            } else {
                Column {
                    notices.forEachIndexed { index, notice ->
                        NoticeRow(
                            notice = notice,
                            now = now,
                            nowMillis = nowMillis,
                            showSecondsForLong = showSecondsForLong,
                            useChineseUnits = useChineseUnits,
                            onClick = { onNoticeClick(notice) }
                        )
                        if (index != notices.lastIndex) {
                            HorizontalDivider(
                                modifier = Modifier.padding(start = 39.dp, end = 16.dp),
                                thickness = 1.dp,
                                color = FlowDivider
                            )
                        }
                    }
                    if (notices.isNotEmpty()) {
                        HorizontalDivider(
                            modifier = Modifier.padding(start = 16.dp, end = 16.dp),
                            thickness = 1.dp,
                            color = FlowDivider
                        )
                        Text(
                            text = "查看全部通知 >",
                            color = FlowAccentDeep,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier
                                .align(Alignment.End)
                                .clickable(role = Role.Button, onClick = onViewAll)
                                .padding(horizontal = 16.dp, vertical = 10.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun NoticeRow(
    notice: Notice,
    now: LocalDateTime,
    nowMillis: Long,
    showSecondsForLong: Boolean,
    useChineseUnits: Boolean,
    onClick: () -> Unit
) {
    val level = notice.urgencyLevel.coerceIn(1, 3)
    val deadline = ScheduleEngine.noticeDateTime(notice)
    val countdown = deadline?.let {
        ScheduleEngine.countdownDisplay(it, now, showSecondsForLong, useChineseUnits)
    }
    val accent = when (level) {
        2 -> FlowAmberDeep
        3 -> FlowCoralDeep
        else -> FlowAccentDeep
    }
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 14.dp),
        verticalAlignment = Alignment.Top
    ) {
        Box(
            modifier = Modifier
                .padding(top = 5.dp)
                .size(7.dp)
                .then(
                    if (!notice.read) {
                        Modifier.background(FlowAccent, CircleShape)
                    } else {
                        Modifier.border(1.dp, FlowInkSecondary.copy(alpha = 0.4f), CircleShape)
                    }
                )
        )
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = notice.title,
                    color = FlowInk,
                    fontSize = 14.sp,
                    lineHeight = 19.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                if (notice.deadlineDateIso != null) {
                    Spacer(Modifier.width(6.dp))
                    Text(
                        text = "截止提醒",
                        color = FlowCoralDeep,
                        fontSize = 9.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(FlowCoralSoft)
                            .padding(horizontal = 6.dp, vertical = 2.dp)
                    )
                }
                if (level > 1) {
                    Spacer(Modifier.width(5.dp))
                    NoticeUrgencyPill(level)
                }
            }
            Spacer(Modifier.height(3.dp))
            Text(
                text = notice.summary,
                color = FlowInkSecondary,
                fontSize = 12.sp,
                lineHeight = 17.sp,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
            notice.deadlineDate?.let { date ->
                Spacer(Modifier.height(3.dp))
                Text(
                    text = "截止 ${date.monthValue}/${date.dayOfMonth} " +
                        ScheduleEngine.timeLabel(notice.deadlineMinute ?: 1439),
                    color = FlowCoralDeep,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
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
                        color = accent,
                        fontSize = 10.sp,
                        lineHeight = 14.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                }
            }
        }
        Spacer(Modifier.width(10.dp))
        Text(
            text = ScheduleEngine.relativeTime(notice.createdAt, nowMillis),
            color = FlowInkTertiary,
            fontSize = 10.sp,
            lineHeight = 14.sp,
            fontWeight = FontWeight.Medium,
            modifier = Modifier.padding(top = 2.dp)
        )
    }
}
