package com.example.lumen.ui.timeline

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.pager.HorizontalPager
import androidx.compose.foundation.pager.PagerState
import androidx.compose.foundation.pager.rememberPagerState
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.Icon
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.key
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.domain.DayAgenda
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.domain.TimelineBlock
import com.example.lumen.domain.TimelineDeadline
import com.example.lumen.ui.components.rememberNow
import com.example.lumen.ui.theme.CourseAccent
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowHairline
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowSurface
import com.example.lumen.ui.theme.courseAccent
import kotlinx.coroutines.launch
import java.time.LocalDate
import java.time.LocalDateTime
import java.time.temporal.ChronoUnit

private const val START_HOUR = 6
private const val END_HOUR = 24
private const val PAGE_CENTER = 500
private const val PAGE_COUNT = 1001
private val HOUR_HEIGHT = 60.dp
private val GUTTER_WIDTH = 40.dp
private val TOTAL_HEIGHT = HOUR_HEIGHT * (END_HOUR - START_HOUR).toFloat()

private const val MODE_THREE = "THREE_DAY"
private const val MODE_ONE = "DAY"

@Composable
fun TimelineScreen(
    data: LumenData,
    onOpenCourseSettings: () -> Unit
) {
    val now = rememberNow()
    val today = now.toLocalDate()
    var mode by rememberSaveable { mutableStateOf(data.prefs.defaultTimelineMode) }
    var selectedEpoch by rememberSaveable { mutableLongStateOf(today.toEpochDay()) }
    var navigationEpoch by rememberSaveable { mutableIntStateOf(0) }
    val selectedDate = LocalDate.ofEpochDay(selectedEpoch)

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        TimelineTopBar(
            mode = mode,
            onModeChange = {
                if (mode != it) {
                    mode = it
                    navigationEpoch++
                }
            }
        )

        if (mode == MODE_ONE) {
            key(navigationEpoch) {
                SingleDayTimeline(
                    data = data,
                    today = today,
                    now = now,
                    initialDate = selectedDate,
                    onDateChanged = { selectedEpoch = it.toEpochDay() },
                    onOpenCourseSettings = onOpenCourseSettings
                )
            }
        } else {
            key(navigationEpoch) {
                ThreeDayTimeline(
                    data = data,
                    today = today,
                    now = now,
                    initialDate = selectedDate,
                    onDateChanged = { selectedEpoch = it.toEpochDay() },
                    onOpenDay = {
                        selectedEpoch = it.toEpochDay()
                        mode = MODE_ONE
                        navigationEpoch++
                    },
                    onOpenCourseSettings = onOpenCourseSettings
                )
            }
        }
    }
}

@Composable
private fun TimelineTopBar(mode: String, onModeChange: (String) -> Unit) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .statusBarsPadding()
            .padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                text = "时间线",
                color = FlowInk,
                fontSize = 22.sp,
                lineHeight = 28.sp,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = "左右滑动翻页 · 点击日期放大",
                color = FlowInkSecondary,
                fontSize = 10.sp,
                lineHeight = 14.sp
            )
        }
        Row(
            modifier = Modifier
                .clip(CircleShape)
                .background(FlowAccentSoft)
                .padding(3.dp),
            horizontalArrangement = Arrangement.spacedBy(2.dp)
        ) {
            ModePill("3 天", mode == MODE_THREE) { onModeChange(MODE_THREE) }
            ModePill("1 天", mode == MODE_ONE) { onModeChange(MODE_ONE) }
        }
    }
}

@Composable
private fun ModePill(label: String, selected: Boolean, onClick: () -> Unit) {
    Text(
        text = label,
        color = if (selected) FlowAccentDeep else FlowInkSecondary,
        fontSize = 10.sp,
        lineHeight = 14.sp,
        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
        modifier = Modifier
            .clip(CircleShape)
            .background(if (selected) FlowSurface else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(horizontal = 10.dp, vertical = 6.dp)
    )
}

@Composable
private fun ThreeDayTimeline(
    data: LumenData,
    today: LocalDate,
    now: LocalDateTime,
    initialDate: LocalDate,
    onDateChanged: (LocalDate) -> Unit,
    onOpenDay: (LocalDate) -> Unit,
    onOpenCourseSettings: () -> Unit
) {
    val base = today.minusDays(1)
    val initialPage = pageForDate(base, initialDate, stepDays = 3)
    val pagerState = rememberPagerState(initialPage = initialPage) { PAGE_COUNT }
    val scope = rememberCoroutineScope()
    val currentPage by remember { derivedStateOf { pagerState.currentPage } }
    val startDate = base.plusDays(((currentPage - PAGE_CENTER) * 3).toLong())
    val days = remember(startDate) { (0L..2L).map { startDate.plusDays(it) } }
    val weekLabel = ScheduleEngine.weekRangeLabel(data, days)

    LaunchedEffect(currentPage) {
        onDateChanged(days[1])
    }

    Column(Modifier.fillMaxSize()) {
        WeekNavigator(
            weekLabel = weekLabel,
            dateLabel = "${days.first().monthValue}/${days.first().dayOfMonth} – " +
                "${days.last().monthValue}/${days.last().dayOfMonth}",
            semesterReady = data.semester != null,
            onPrevious = {
                scope.launch { pagerState.animateScrollToPage((currentPage - 1).coerceAtLeast(0)) }
            },
            onNext = {
                scope.launch { pagerState.animateScrollToPage((currentPage + 1).coerceAtMost(PAGE_COUNT - 1)) }
            },
            onToday = {
                scope.launch { pagerState.animateScrollToPage(pageForDate(base, today, stepDays = 3)) }
            },
            onOpenCourseSettings = onOpenCourseSettings
        )

        HorizontalPager(
            state = pagerState,
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f),
            pageSpacing = 0.dp
        ) { page ->
            val pageStart = base.plusDays(((page - PAGE_CENTER) * 3).toLong())
            val pageDays = (0L..2L).map { pageStart.plusDays(it) }
            ThreeDayPage(
                data = data,
                days = pageDays,
                today = today,
                now = now,
                onOpenDay = onOpenDay
            )
        }
    }
}

@Composable
private fun SingleDayTimeline(
    data: LumenData,
    today: LocalDate,
    now: LocalDateTime,
    initialDate: LocalDate,
    onDateChanged: (LocalDate) -> Unit,
    onOpenCourseSettings: () -> Unit
) {
    val initialPage = (PAGE_CENTER + ChronoUnit.DAYS.between(today, initialDate).toInt())
        .coerceIn(0, PAGE_COUNT - 1)
    val pagerState = rememberPagerState(initialPage = initialPage) { PAGE_COUNT }
    val scope = rememberCoroutineScope()
    val currentPage by remember { derivedStateOf { pagerState.currentPage } }
    val date = today.plusDays((currentPage - PAGE_CENTER).toLong())
    val weekLabel = ScheduleEngine.weekLabel(data, date)

    LaunchedEffect(currentPage) { onDateChanged(date) }

    Column(Modifier.fillMaxSize()) {
        WeekNavigator(
            weekLabel = weekLabel,
            dateLabel = ScheduleEngine.dateLabel(date),
            semesterReady = data.semester != null,
            onPrevious = {
                scope.launch { pagerState.animateScrollToPage((currentPage - 1).coerceAtLeast(0)) }
            },
            onNext = {
                scope.launch { pagerState.animateScrollToPage((currentPage + 1).coerceAtMost(PAGE_COUNT - 1)) }
            },
            onToday = {
                scope.launch { pagerState.animateScrollToPage(PAGE_CENTER) }
            },
            onOpenCourseSettings = onOpenCourseSettings
        )

        HorizontalPager(
            state = pagerState,
            modifier = Modifier
                .fillMaxWidth()
                .weight(1f)
        ) { page ->
            val pageDate = today.plusDays((page - PAGE_CENTER).toLong())
            SingleDayPage(data = data, date = pageDate, today = today, now = now)
        }
    }
}

@Composable
private fun WeekNavigator(
    weekLabel: String,
    dateLabel: String,
    semesterReady: Boolean,
    onPrevious: () -> Unit,
    onNext: () -> Unit,
    onToday: () -> Unit,
    onOpenCourseSettings: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = 16.dp, vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        NavArrow(R.drawable.ic_chevron_left, "上一页", onPrevious)
        Spacer(Modifier.width(8.dp))
        Column(
            modifier = Modifier.weight(1f),
            horizontalAlignment = Alignment.CenterHorizontally
        ) {
            Text(
                text = weekLabel,
                color = if (semesterReady) FlowInk else FlowCoralDeep,
                fontSize = 18.sp,
                lineHeight = 23.sp,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = dateLabel,
                color = FlowInkSecondary,
                fontSize = 10.sp,
                lineHeight = 14.sp
            )
            if (!semesterReady) {
                Text(
                    text = "点此设置学期",
                    color = FlowAccentDeep,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(6.dp))
                        .clickable(role = Role.Button, onClick = onOpenCourseSettings)
                        .padding(horizontal = 5.dp, vertical = 2.dp)
                )
            }
        }
        Spacer(Modifier.width(8.dp))
        Text(
            text = "今天",
            color = FlowAccentDeep,
            fontSize = 10.sp,
            fontWeight = FontWeight.SemiBold,
            modifier = Modifier
                .clip(CircleShape)
                .background(FlowAccentSoft)
                .clickable(role = Role.Button, onClick = onToday)
                .padding(horizontal = 10.dp, vertical = 7.dp)
        )
        Spacer(Modifier.width(6.dp))
        NavArrow(R.drawable.ic_chevron_right, "下一页", onNext)
    }
}

@Composable
private fun NavArrow(iconRes: Int, description: String, onClick: () -> Unit) {
    Box(
        modifier = Modifier
            .size(32.dp)
            .clip(CircleShape)
            .background(FlowSurface)
            .border(1.dp, FlowDivider, CircleShape)
            .clickable(role = Role.Button, onClick = onClick),
        contentAlignment = Alignment.Center
    ) {
        Icon(
            painter = painterResource(iconRes),
            contentDescription = description,
            tint = FlowInkSecondary,
            modifier = Modifier.size(17.dp)
        )
    }
}

@Composable
private fun ThreeDayPage(
    data: LumenData,
    days: List<LocalDate>,
    today: LocalDate,
    now: LocalDateTime,
    onOpenDay: (LocalDate) -> Unit
) {
    val agendas = remember(data, days) { days.map { ScheduleEngine.agendaFor(data, it) } }
    val density = LocalDensity.current
    val autoHour = if (today in days) (now.hour - 2).coerceIn(START_HOUR, END_HOUR - 4) else 7
    val initialScroll = with(density) {
        (HOUR_HEIGHT * (autoHour - START_HOUR).toFloat() - 10.dp)
            .coerceAtLeast(0.dp)
            .roundToPx()
    }
    val scrollState = rememberScrollState(initial = initialScroll)
    val semester = data.semester

    LaunchedEffect(Unit) {
        scrollState.scrollTo(initialScroll)
    }

    Column(Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 4.dp),
            verticalAlignment = Alignment.Bottom
        ) {
            Spacer(Modifier.width(GUTTER_WIDTH))
            days.forEach { day ->
                DayHeaderThree(
                    day = day,
                    isToday = day == today,
                    week = semester?.weekOf(day),
                    modifier = Modifier.weight(1f),
                    onClick = { onOpenDay(day) }
                )
            }
        }

        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(scrollState)
                .navigationBarsPadding()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(TOTAL_HEIGHT)
                    .padding(horizontal = 16.dp)
            ) {
                TimeGutter()
                days.forEachIndexed { index, day ->
                    DayColumn(
                        agenda = agendas[index],
                        isToday = day == today,
                        now = now,
                        isSingle = false,
                        modifier = Modifier.weight(1f)
                    )
                }
            }
            Spacer(Modifier.height(96.dp))
        }
    }
}

@Composable
private fun SingleDayPage(
    data: LumenData,
    date: LocalDate,
    today: LocalDate,
    now: LocalDateTime
) {
    val agenda = remember(data, date) { ScheduleEngine.agendaFor(data, date) }
    val density = LocalDensity.current
    val autoHour = if (date == today) (now.hour - 2).coerceIn(START_HOUR, END_HOUR - 4) else 7
    val initialScroll = with(density) {
        (HOUR_HEIGHT * (autoHour - START_HOUR).toFloat() - 10.dp)
            .coerceAtLeast(0.dp)
            .roundToPx()
    }
    val scrollState = rememberScrollState(initial = initialScroll)

    LaunchedEffect(Unit) {
        scrollState.scrollTo(initialScroll)
    }

    Column(Modifier.fillMaxSize()) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .padding(horizontal = 16.dp, vertical = 4.dp),
            verticalAlignment = Alignment.Bottom
        ) {
            Spacer(Modifier.width(GUTTER_WIDTH))
            Box(Modifier.weight(1f)) {
                DayHeaderOne(date = date, isToday = date == today)
            }
        }
        Column(
            modifier = Modifier
                .weight(1f)
                .fillMaxWidth()
                .verticalScroll(scrollState)
                .navigationBarsPadding()
        ) {
            Row(
                modifier = Modifier
                    .fillMaxWidth()
                    .height(TOTAL_HEIGHT)
                    .padding(horizontal = 16.dp)
            ) {
                TimeGutter()
                DayColumn(
                    agenda = agenda,
                    isToday = date == today,
                    now = now,
                    isSingle = true,
                    modifier = Modifier.weight(1f)
                )
            }
            Spacer(Modifier.height(96.dp))
        }
    }
}

@Composable
private fun DayHeaderThree(
    day: LocalDate,
    isToday: Boolean,
    week: Int?,
    modifier: Modifier = Modifier,
    onClick: () -> Unit
) {
    Column(
        modifier = modifier
            .padding(horizontal = 2.dp)
            .clip(RoundedCornerShape(12.dp))
            .background(if (isToday) FlowAccentSoft else Color.Transparent)
            .clickable(role = Role.Button, onClick = onClick)
            .padding(vertical = 6.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Text(
            text = ScheduleEngine.weekdayZh(day.dayOfWeek),
            color = if (isToday) FlowAccentDeep else FlowInkSecondary,
            fontSize = 9.sp,
            lineHeight = 12.sp,
            fontWeight = FontWeight.Medium
        )
        Text(
            text = "${day.dayOfMonth}",
            color = if (isToday) FlowAccentDeep else FlowInk,
            fontSize = 18.sp,
            lineHeight = 22.sp,
            fontWeight = FontWeight.Bold
        )
        Text(
            text = if (week != null) "W$week" else "—",
            color = if (isToday) FlowAccentDeep else FlowInkTertiary,
            fontSize = 8.sp,
            lineHeight = 11.sp,
            fontWeight = FontWeight.SemiBold
        )
    }
}

@Composable
private fun DayHeaderOne(date: LocalDate, isToday: Boolean) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clip(RoundedCornerShape(13.dp))
            .background(if (isToday) FlowAccentSoft else FlowSurface)
            .border(
                1.dp,
                if (isToday) FlowAccent.copy(alpha = 0.2f) else FlowDivider,
                RoundedCornerShape(13.dp)
            )
            .padding(horizontal = 14.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                text = ScheduleEngine.dateLabel(date),
                color = if (isToday) FlowAccentDeep else FlowInk,
                fontSize = 15.sp,
                fontWeight = FontWeight.Bold
            )
            Text(
                text = if (isToday) "今天 · 单日视图" else "单日视图",
                color = FlowInkSecondary,
                fontSize = 9.sp
            )
        }
        if (isToday) {
            Text(
                text = "NOW",
                color = FlowCoralDeep,
                fontSize = 8.sp,
                fontWeight = FontWeight.Bold,
                modifier = Modifier
                    .clip(CircleShape)
                    .background(FlowCoralSoft)
                    .padding(horizontal = 7.dp, vertical = 3.dp)
            )
        }
    }
}

@Composable
private fun TimeGutter() {
    Box(
        modifier = Modifier
            .width(GUTTER_WIDTH)
            .height(TOTAL_HEIGHT)
    ) {
        for (hour in START_HOUR until END_HOUR) {
            Text(
                text = "%02d:00".format(hour),
                color = FlowInkTertiary,
                fontSize = 8.sp,
                lineHeight = 10.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .offset(y = HOUR_HEIGHT * (hour - START_HOUR).toFloat() - 5.dp)
                    .align(Alignment.TopEnd)
                    .padding(end = 7.dp)
            )
        }
    }
}

@Composable
private fun DayColumn(
    agenda: DayAgenda,
    isToday: Boolean,
    now: LocalDateTime,
    isSingle: Boolean,
    modifier: Modifier = Modifier
) {
    val nowMinute = now.hour * 60 + now.minute + now.second / 60f
    Box(
        modifier = modifier
            .fillMaxHeight()
            .background(if (isToday) FlowAccent.copy(alpha = 0.015f) else Color.Transparent)
    ) {
        Canvas(Modifier.fillMaxSize()) {
            for (hour in START_HOUR..END_HOUR) {
                val y = (hour - START_HOUR) * HOUR_HEIGHT.toPx()
                drawLine(
                    color = FlowDivider.copy(alpha = 0.85f),
                    start = Offset(0f, y),
                    end = Offset(size.width, y),
                    strokeWidth = 1f
                )
            }
            drawLine(
                color = FlowDivider,
                start = Offset(size.width - 1f, 0f),
                end = Offset(size.width - 1f, size.height),
                strokeWidth = 1f
            )
        }

        agenda.blocks.forEach { block ->
            TimelineBlockCard(
                block = block,
                isSingle = isSingle
            )
        }

        agenda.deadlines.forEach { deadline ->
            DeadlineMark(
                deadline = deadline,
                isSingle = isSingle
            )
        }

        if (isToday) {
            val y = HOUR_HEIGHT * ((nowMinute - START_HOUR * 60f) / 60f)
            if (y > 0.dp && y < TOTAL_HEIGHT) {
                Box(
                    modifier = Modifier
                        .fillMaxWidth()
                        .offset(y = y)
                        .height(1.5.dp)
                        .background(FlowCoralDeep)
                )
                Box(
                    modifier = Modifier
                        .offset(x = 0.dp, y = y - 3.dp)
                        .size(7.dp)
                        .background(FlowCoralDeep, CircleShape)
                )
            }
        }
    }
}

@Composable
private fun TimelineBlockCard(block: TimelineBlock, isSingle: Boolean) {
    val accent = accentFor(block.accentKey)
    val startY = HOUR_HEIGHT * ((block.startMinute - START_HOUR * 60) / 60f)
    val height = (HOUR_HEIGHT * ((block.endMinute - block.startMinute) / 60f))
        .coerceAtLeast(if (isSingle) 42.dp else 30.dp)
    val shape = RoundedCornerShape(if (isSingle) 10.dp else 7.dp)

    Box(
        modifier = Modifier
            .fillMaxWidth()
            .padding(horizontal = if (isSingle) 4.dp else 2.dp)
            .offset(y = startY)
            .height(height)
            .clip(shape)
            .background(accent.soft)
            .border(1.dp, accent.main.copy(alpha = 0.28f), shape)
    ) {
        Box(
            Modifier
                .fillMaxHeight()
                .width(3.dp)
                .background(accent.main)
        )
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(
                    start = if (isSingle) 10.dp else 6.dp,
                    end = if (isSingle) 8.dp else 4.dp,
                    top = if (isSingle) 6.dp else 4.dp,
                    bottom = 3.dp
                )
        ) {
            Text(
                text = block.title,
                color = accent.deep,
                fontSize = if (isSingle) 12.sp else 9.sp,
                lineHeight = if (isSingle) 15.sp else 11.sp,
                fontWeight = FontWeight.Bold,
                maxLines = if (isSingle) 3 else 2,
                overflow = TextOverflow.Ellipsis
            )
            if (isSingle) {
                Spacer(Modifier.height(2.dp))
                Text(
                    text = block.subtitle,
                    color = FlowInkSecondary,
                    fontSize = 9.sp,
                    lineHeight = 12.sp,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
            }
            Spacer(Modifier.weight(1f))
            Text(
                text = "${ScheduleEngine.timeLabel(block.startMinute)}–${ScheduleEngine.timeLabel(block.endMinute)}",
                color = accent.deep.copy(alpha = 0.78f),
                fontSize = if (isSingle) 8.sp else 7.sp,
                lineHeight = 10.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 1
            )
        }
    }
}

@Composable
private fun DeadlineMark(deadline: TimelineDeadline, isSingle: Boolean) {
    val y = HOUR_HEIGHT * ((deadline.minute - START_HOUR * 60) / 60f)
    Box(
        modifier = Modifier
            .fillMaxWidth()
            .offset(y = y - 1.dp)
            .height(2.dp)
            .background(FlowCoral)
    )
    Box(
        modifier = Modifier
            .offset(y = (y - 16.dp).coerceAtLeast(0.dp))
            .padding(horizontal = if (isSingle) 5.dp else 2.dp)
    ) {
        Row(
            modifier = Modifier
                .clip(RoundedCornerShape(5.dp))
                .background(FlowCoral)
                .padding(horizontal = 4.dp, vertical = 2.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Text(
                text = if (isSingle) {
                    "${deadline.kind} · ${deadline.title} · ${ScheduleEngine.timeLabel(deadline.minute)}"
                } else {
                    "截止 ${ScheduleEngine.timeLabel(deadline.minute)}"
                },
                color = Color.White,
                fontSize = if (isSingle) 8.sp else 7.sp,
                lineHeight = 10.sp,
                fontWeight = FontWeight.SemiBold,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}

private fun accentFor(key: String): CourseAccent = when (key) {
    "coral" -> CourseAccent(FlowCoral, FlowCoralDeep, FlowCoralSoft)
    "amber" -> courseAccent("amber")
    "mint" -> courseAccent("mint")
    "violet" -> courseAccent("violet")
    else -> courseAccent("blue")
}

private fun pageForDate(base: LocalDate, date: LocalDate, stepDays: Int): Int {
    val diff = ChronoUnit.DAYS.between(base, date).toInt()
    val step = Math.floorDiv(diff, stepDays)
    return (PAGE_CENTER + step).coerceIn(0, PAGE_COUNT - 1)
}
