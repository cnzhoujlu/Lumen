package com.example.lumen.ui.modules

import androidx.compose.foundation.background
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
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SectionTitleRow
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMint
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowViolet
import com.example.lumen.ui.theme.FlowVioletDeep
import com.example.lumen.ui.theme.FlowVioletSoft
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft

@Composable
fun ModulesScreen(
    data: LumenData,
    onOpenTimeline: () -> Unit,
    onCourseSettings: () -> Unit,
    onOpenAssignments: () -> Unit,
    onOpenExams: () -> Unit,
    onOpenNotices: () -> Unit,
    onAddAssignment: () -> Unit,
    onAddExam: () -> Unit,
    onAddSchedule: () -> Unit,
    onAddNotice: () -> Unit
) {
    val pendingAssignments = data.assignments.count { !it.done }
    val upcomingExams = data.exams.count { !it.done }
    val unreadNotices = data.notices.count { !it.read }
    val week = ScheduleEngine.weekLabel(data, java.time.LocalDate.now())

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .statusBarsPadding()
                .padding(start = 16.dp, end = 16.dp, top = 10.dp, bottom = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Column(Modifier.weight(1f)) {
                Text(
                    text = "模块",
                    color = FlowInk,
                    fontSize = 22.sp,
                    lineHeight = 28.sp,
                    fontWeight = FontWeight.Bold
                )
                Text(
                    text = "$week · 所有模块的真实数据",
                    color = FlowInkSecondary,
                    fontSize = 10.sp
                )
            }
            Text(
                text = "打开时间线",
                color = FlowAccentDeep,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .background(FlowAccentSoft, RoundedCornerShape(9.dp))
                    .clickable(role = Role.Button, onClick = onOpenTimeline)
                    .padding(horizontal = 10.dp, vertical = 7.dp)
            )
        }

        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 116.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            item {
                SectionTitleRow(title = "学习模块")
                Spacer(Modifier.height(12.dp))
                ModuleCard(
                    iconRes = R.drawable.ic_assignment,
                    color = FlowAccent,
                    soft = FlowAccentSoft,
                    deep = FlowAccentDeep,
                    title = "作业",
                    countText = "$pendingAssignments 项待完成",
                    body = "按截止时间排序，支持学习通导入",
                    action = "查看全部",
                    onAction = onOpenAssignments,
                    onAdd = onAddAssignment
                )
            }
            item {
                ModuleCard(
                    iconRes = R.drawable.ic_exam,
                    color = FlowMint,
                    soft = FlowMintSoft,
                    deep = FlowMintDeep,
                    title = "考试",
                    countText = "$upcomingExams 场未完成",
                    body = "以时间块出现在时间线，倒计时到开考",
                    action = "查看全部",
                    onAction = onOpenExams,
                    onAdd = onAddExam
                )
            }
            item {
                ModuleCard(
                    iconRes = R.drawable.ic_event,
                    color = FlowViolet,
                    soft = FlowVioletSoft,
                    deep = FlowVioletDeep,
                    title = "日程",
                    countText = "${data.schedules.size} 项一次性日程",
                    body = "添加后进入今日概览与时间线",
                    action = "时间线",
                    onAction = onOpenTimeline,
                    onAdd = onAddSchedule
                )
            }
            item {
                ModuleCard(
                    iconRes = R.drawable.ic_notification,
                    color = FlowCoral,
                    soft = FlowCoralSoft,
                    deep = FlowCoralDeep,
                    title = "通知与提醒",
                    countText = "$unreadNotices 条未读",
                    body = "带截止时间的提醒会显示为高亮线",
                    action = "查看全部",
                    onAction = onOpenNotices,
                    onAdd = onAddNotice
                )
            }
            item {
                SectionTitleRow(title = "课程与设置")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button, onClick = onCourseSettings)
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(40.dp)
                                .background(FlowAccentSoft, RoundedCornerShape(12.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.ic_event),
                                contentDescription = null,
                                tint = FlowAccentDeep,
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        Spacer(Modifier.width(10.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = "课程设置",
                                color = FlowInk,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = "学期、课节模板与课程都只能在这里维护",
                                color = FlowInkSecondary,
                                fontSize = 10.sp
                            )
                        }
                        Text(
                            text = "进入",
                            color = FlowAccentDeep,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .background(FlowAccentSoft, RoundedCornerShape(8.dp))
                                .padding(horizontal = 9.dp, vertical = 6.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ModuleCard(
    iconRes: Int,
    color: Color,
    soft: Color,
    deep: Color,
    title: String,
    countText: String,
    body: String,
    action: String,
    onAction: () -> Unit,
    onAdd: () -> Unit
) {
    SectionCard {
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .background(soft, RoundedCornerShape(12.dp)),
                    contentAlignment = Alignment.Center
                ) {
                    Icon(
                        painter = painterResource(iconRes),
                        contentDescription = null,
                        tint = deep,
                        modifier = Modifier.size(20.dp)
                    )
                }
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(
                        text = title,
                        color = FlowInk,
                        fontSize = 17.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Text(
                        text = countText,
                        color = FlowInkSecondary,
                        fontSize = 10.sp
                    )
                }
                Text(
                    text = "添加",
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .background(color, RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button, onClick = onAdd)
                        .padding(horizontal = 9.dp, vertical = 6.dp)
                )
            }
            Spacer(Modifier.height(10.dp))
            Text(
                text = body,
                color = FlowInkSecondary,
                fontSize = 11.sp,
                lineHeight = 16.sp
            )
            Spacer(Modifier.height(8.dp))
            Text(
                text = "$action >",
                color = deep,
                fontSize = 10.sp,
                fontWeight = FontWeight.SemiBold,
                modifier = Modifier
                    .background(soft, RoundedCornerShape(7.dp))
                    .clickable(role = Role.Button, onClick = onAction)
                    .padding(horizontal = 8.dp, vertical = 5.dp)
            )
        }
    }
}
