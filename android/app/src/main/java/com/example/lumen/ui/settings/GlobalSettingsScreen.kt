package com.example.lumen.ui.settings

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
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Icon
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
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
import com.example.lumen.data.model.AppPrefs
import com.example.lumen.data.model.LumenData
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
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@Composable
fun GlobalSettingsScreen(
    data: LumenData,
    onBack: () -> Unit,
    onCourseSettings: () -> Unit,
    onXuexitong: () -> Unit,
    onNotificationSettings: () -> Unit,
    onDeveloperPreview: () -> Unit,
    developerPreviewActive: Boolean,
    onUpdatePrefs: ((AppPrefs) -> AppPrefs) -> Unit,
    onClearData: () -> Unit
) {
    var showClearConfirm by remember { mutableStateOf(false) }
    val xuexitong = data.xuexitong

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "全局设置",
            subtitle = "LUMEN · 本地学习工作台",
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
                SectionTitleRow(title = "学习通 MCP 桥接", trailing = "仅本地")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button, onClick = onXuexitong)
                            .padding(16.dp)
                    ) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Box(
                                modifier = Modifier
                                    .size(42.dp)
                                    .background(
                                        if (xuexitong.loggedIn) FlowMintSoft else FlowAccentSoft,
                                        RoundedCornerShape(14.dp)
                                    ),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    painter = painterResource(R.drawable.ic_sync),
                                    contentDescription = null,
                                    tint = if (xuexitong.loggedIn) FlowMintDeep else FlowAccentDeep,
                                    modifier = Modifier.size(21.dp)
                                )
                            }
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = if (xuexitong.loggedIn) "已连接学习通" else "未连接学习通",
                                    color = FlowInk,
                                    fontSize = 15.sp,
                                    fontWeight = FontWeight.SemiBold
                                )
                                Text(
                                    text = if (xuexitong.loggedIn) {
                                        val sync = if (xuexitong.lastSyncAt > 0) {
                                            SimpleDateFormat("MM-dd HH:mm", Locale.CHINA)
                                                .format(Date(xuexitong.lastSyncAt))
                                        } else {
                                            "尚未同步"
                                        }
                                        "上次同步 $sync · 仅抓取标题、课程与截止时间"
                                    } else {
                                        "从 Pace 移植的本地桥接；只读，不上传数据"
                                    },
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp,
                                    lineHeight = 15.sp
                                )
                            }
                            Text(
                                text = if (xuexitong.loggedIn) "管理" else "连接",
                                color = FlowAccentDeep,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(RoundedCornerShape(8.dp))
                                    .background(FlowAccentSoft)
                                    .padding(horizontal = 9.dp, vertical = 6.dp)
                            )
                        }
                        Spacer(Modifier.height(12.dp))
                        Text(
                            text = "只读取考试/作业名称、课程名与截止时间，不抓取题目正文，也不生成 PDF。登录在应用内 WebView 完成，密码不落地。",
                            color = FlowInkTertiary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "学期与课程")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    SettingsRow(
                        iconRes = R.drawable.ic_event,
                        title = "课程设置",
                        subtitle = if (data.semester == null) {
                            "尚未设置学期与课节"
                        } else {
                            "共 ${data.semester.totalWeeks} 周 · ${data.courses.size} 门课程"
                        },
                        onClick = onCourseSettings
                    )
                }
            }

            item {
                SectionTitleRow(title = "显示偏好")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(Modifier.padding(horizontal = 16.dp, vertical = 4.dp)) {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = "时间线默认视图",
                                    color = FlowInk,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium
                                )
                                Text(
                                    text = "仍然可以在时间线页面随时切换",
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp
                                )
                            }
                            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                listOf("THREE_DAY" to "3 天", "DAY" to "1 天").forEach { (key, label) ->
                                    val selected = data.prefs.defaultTimelineMode == key
                                    Text(
                                        text = label,
                                        color = if (selected) FlowAccentDeep else FlowInkSecondary,
                                        fontSize = 10.sp,
                                        fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                        modifier = Modifier
                                            .clip(RoundedCornerShape(8.dp))
                                            .background(if (selected) FlowAccentSoft else FlowBackground)
                                            .clickable(role = Role.Button) {
                                                onUpdatePrefs { it.copy(defaultTimelineMode = key) }
                                            }
                                            .padding(horizontal = 9.dp, vertical = 6.dp)
                                    )
                                }
                            }
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = "超过 1 天的倒计时显示秒数",
                                    color = FlowInk,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium
                                )
                                Text(
                                    text = "1 天内的倒计时始终显示秒数",
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp
                                )
                            }
                            Switch(
                                checked = data.prefs.showSecondsForLongCountdowns,
                                onCheckedChange = { enabled ->
                                    onUpdatePrefs { it.copy(showSecondsForLongCountdowns = enabled) }
                                },
                                colors = SwitchDefaults.colors(
                                    checkedThumbColor = Color.White,
                                    checkedTrackColor = FlowAccent
                                )
                            )
                        }
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = "24 小时内倒计时使用汉字显示",
                                    color = FlowInk,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.Medium
                                )
                                Text(
                                    text = "关闭时显示 13:30:40，打开后显示 13时30分40秒",
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp
                                )
                            }
                            Switch(
                                checked = data.prefs.useChineseCountdownUnits,
                                onCheckedChange = { enabled ->
                                    onUpdatePrefs { it.copy(useChineseCountdownUnits = enabled) }
                                },
                                colors = SwitchDefaults.colors(
                                    checkedThumbColor = Color.White,
                                    checkedTrackColor = FlowAccent
                                )
                            )
                        }
                    }
                }
            }

            item {
                SectionTitleRow(title = "系统通知")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clickable(role = Role.Button, onClick = onNotificationSettings)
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
                                painter = painterResource(R.drawable.ic_notification),
                                contentDescription = null,
                                tint = FlowAccentDeep,
                                modifier = Modifier.size(21.dp)
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = "提醒与免打扰",
                                color = FlowInk,
                                fontSize = 14.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = "四大类型模板、精确闹钟、通知权限与渠道",
                                color = FlowInkSecondary,
                                fontSize = 10.sp,
                                lineHeight = 15.sp
                            )
                        }
                        Icon(
                            painter = painterResource(R.drawable.ic_chevron_right),
                            contentDescription = null,
                            tint = FlowInkTertiary,
                            modifier = Modifier.size(18.dp)
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "紧迫提醒")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            text = "作业截止前多少小时开始高亮",
                            color = FlowInk,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium
                        )
                        Spacer(Modifier.height(8.dp))
                        NumberStepper(
                            label = "作业提前",
                            value = data.prefs.assignmentUrgentHours,
                            onValueChange = { hours ->
                                onUpdatePrefs { it.copy(assignmentUrgentHours = hours) }
                            },
                            range = 1..168,
                            suffix = " 小时"
                        )
                        Spacer(Modifier.height(14.dp))
                        Text(
                            text = "考试开考前多少小时开始高亮",
                            color = FlowInk,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium
                        )
                        Spacer(Modifier.height(8.dp))
                        NumberStepper(
                            label = "考试提前",
                            value = data.prefs.examUrgentHours,
                            onValueChange = { hours ->
                                onUpdatePrefs { it.copy(examUrgentHours = hours) }
                            },
                            range = 1..168,
                            suffix = " 小时"
                        )
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = "默认作业 12 小时、考试 36 小时（1.5 天）。距离下一节日程/课程超过 2 小时时，最紧迫的作业、考试或通知会自动置顶。通知第 2 档高于作业、低于考试；第 3 档高于作业和考试。",
                            color = FlowInkTertiary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "本地数据")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            text = "${data.courses.size} 门课程 · ${data.assignments.size} 项作业 · ${data.exams.size} 场考试",
                            color = FlowInk,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.Medium
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = "全部数据保存在本机；学习通 Cookie 单独加密保存。",
                            color = FlowInkSecondary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                        Spacer(Modifier.height(12.dp))
                        Text(
                            text = "清空学习数据",
                            color = FlowCoral,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(RoundedCornerShape(9.dp))
                                .background(Color(0xFFFFEEEE))
                                .clickable(role = Role.Button) { showClearConfirm = true }
                                .padding(horizontal = 12.dp, vertical = 8.dp)
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "高级")
                Spacer(Modifier.height(12.dp))
                SectionCard {
                    SettingsRow(
                        iconRes = R.drawable.ic_lock,
                        title = "开发者预览",
                        subtitle = if (developerPreviewActive) {
                            "临时预览中 · 关闭应用后自动恢复"
                        } else {
                            "受密码保护 · 临时脱敏与数据填充"
                        },
                        onClick = onDeveloperPreview
                    )
                }
            }

            item {
                Text(
                    text = "LUMEN 1.0 · 课程、作业、考试与时间线全部本地运行\n学习通桥接来自 Pace 项目的只读实现，不是官方产品。",
                    color = FlowInkTertiary,
                    fontSize = 10.sp,
                    lineHeight = 15.sp,
                    modifier = Modifier.padding(horizontal = 4.dp)
                )
            }
            item { Spacer(Modifier.height(80.dp)) }
        }
    }

    if (showClearConfirm) {
        AlertDialog(
            onDismissRequest = { showClearConfirm = false },
            title = { Text("清空学习数据？", fontWeight = FontWeight.Bold) },
            text = { Text("课程、日程、作业、考试与通知会被删除。此操作无法撤销。") },
            confirmButton = {
                TextButton(onClick = {
                    showClearConfirm = false
                    onClearData()
                }) { Text("清空", color = FlowCoral) }
            },
            dismissButton = {
                TextButton(onClick = { showClearConfirm = false }) { Text("取消") }
            }
        )
    }
}

@Composable
private fun SettingsRow(
    iconRes: Int,
    title: String,
    subtitle: String,
    onClick: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .clickable(role = Role.Button, onClick = onClick)
            .padding(16.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Box(
            modifier = Modifier
                .size(38.dp)
                .background(FlowAccentSoft, RoundedCornerShape(12.dp)),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painter = painterResource(iconRes),
                contentDescription = null,
                tint = FlowAccentDeep,
                modifier = Modifier.size(19.dp)
            )
        }
        Spacer(Modifier.width(10.dp))
        Column(Modifier.weight(1f)) {
            Text(
                text = title,
                color = FlowInk,
                fontSize = 14.sp,
                fontWeight = FontWeight.SemiBold
            )
            Text(
                text = subtitle,
                color = FlowInkSecondary,
                fontSize = 10.sp,
                lineHeight = 15.sp
            )
        }
        Icon(
            painter = painterResource(R.drawable.ic_chevron_right),
            contentDescription = null,
            tint = FlowInkTertiary,
            modifier = Modifier.size(18.dp)
        )
    }
}
