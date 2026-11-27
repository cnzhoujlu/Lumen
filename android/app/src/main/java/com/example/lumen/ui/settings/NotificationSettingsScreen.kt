package com.example.lumen.ui.settings

import android.Manifest
import android.content.pm.PackageManager
import android.os.Build
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalLifecycleOwner
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.ContextCompat
import androidx.lifecycle.Lifecycle
import androidx.lifecycle.LifecycleEventObserver
import com.example.lumen.data.model.AppPrefs
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.NotificationSettings
import com.example.lumen.domain.ReminderType
import com.example.lumen.domain.enabled
import com.example.lumen.domain.template
import com.example.lumen.notifications.NotificationChannels
import com.example.lumen.notifications.NotificationRuntime
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.ReminderOffsetTemplateEditor
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.components.SectionTitleRow
import com.example.lumen.ui.components.TimeInput
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowSurface

@Composable
fun NotificationSettingsScreen(
    data: LumenData,
    onBack: () -> Unit,
    onUpdatePrefs: ((AppPrefs) -> AppPrefs) -> Unit
) {
    val context = LocalContext.current
    val settings = data.prefs.notifications
    var statusTick by remember { mutableIntStateOf(0) }
    val lifecycleOwner = LocalLifecycleOwner.current

    DisposableEffect(lifecycleOwner) {
        val observer = LifecycleEventObserver { _, event ->
            if (event == Lifecycle.Event.ON_RESUME) statusTick++
        }
        lifecycleOwner.lifecycle.addObserver(observer)
        onDispose { lifecycleOwner.lifecycle.removeObserver(observer) }
    }

    val notificationPermission = if (Build.VERSION.SDK_INT >= 33) {
        rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) {
            statusTick++
        }
    } else {
        null
    }

    fun update(block: (NotificationSettings) -> NotificationSettings) {
        onUpdatePrefs { it.copy(notifications = block(it.notifications)) }
    }

    fun requestNotifications() {
        val granted = NotificationRuntime.notificationsEnabled(context)
        if (granted) {
            NotificationRuntime.openAppNotificationSettings(context)
        } else if (Build.VERSION.SDK_INT >= 33 &&
            ContextCompat.checkSelfPermission(
                context,
                Manifest.permission.POST_NOTIFICATIONS
            ) != PackageManager.PERMISSION_GRANTED
        ) {
            notificationPermission?.launch(Manifest.permission.POST_NOTIFICATIONS)
        } else {
            NotificationRuntime.openAppNotificationSettings(context)
        }
    }

    val notificationsAllowed = remember(statusTick) {
        NotificationRuntime.notificationsEnabled(context)
    }
    val exactAllowed = remember(statusTick) {
        NotificationRuntime.exactAlarmAllowed(context)
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "系统通知",
            subtitle = "四大类型 · 全局模板 · 免打扰 · 精确提醒",
            onBack = onBack
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(14.dp)
        ) {
            item {
                SectionCard {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(16.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = "启用系统通知",
                                color = FlowInk,
                                fontSize = 15.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Text(
                                text = "关闭后所有本地提醒都会取消",
                                color = FlowInkSecondary,
                                fontSize = 10.sp
                            )
                        }
                        Switch(
                            checked = settings.enabled,
                            onCheckedChange = { enabled -> update { it.copy(enabled = enabled) } },
                            colors = SwitchDefaults.colors(
                                checkedThumbColor = Color.White,
                                checkedTrackColor = FlowAccent
                            )
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "系统状态")
                Spacer(Modifier.height(10.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        StatusRow(
                            title = "通知权限",
                            value = if (notificationsAllowed) "已开启" else "未开启",
                            good = notificationsAllowed,
                            action = if (notificationsAllowed) "系统设置" else "去开启",
                            onAction = ::requestNotifications
                        )
                        StatusRow(
                            title = "精确闹钟",
                            value = if (exactAllowed) "可用" else "未授权",
                            good = exactAllowed,
                            action = if (exactAllowed) null else "去授权",
                            onAction = { NotificationRuntime.openExactAlarmSettings(context) }
                        )
                        StatusRow(
                            title = "后台与电池",
                            value = "建议设为不限制",
                            good = true,
                            action = "去设置",
                            onAction = { NotificationRuntime.openBatteryOptimizationSettings(context) }
                        )
                        Text(
                            text = "系统状态刷新于每次回到本页。不同品牌手机的后台限制入口可能不同。",
                            color = FlowInkTertiary,
                            fontSize = 9.sp,
                            lineHeight = 14.sp,
                            modifier = Modifier.padding(top = 8.dp)
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "默认提醒模板")
                Spacer(Modifier.height(10.dp))
                Column(verticalArrangement = Arrangement.spacedBy(10.dp)) {
                    ReminderTemplateCard(
                        type = ReminderType.ASSIGNMENT,
                        title = "作业截止",
                        settings = settings,
                        onEnabled = { enabled -> update { it.copy(assignmentEnabled = enabled) } },
                        onOffsets = { offsets ->
                            update { it.copy(assignmentTemplateMinutes = offsets) }
                        }
                    )
                    ReminderTemplateCard(
                        type = ReminderType.EXAM,
                        title = "考试开考",
                        settings = settings,
                        onEnabled = { enabled -> update { it.copy(examEnabled = enabled) } },
                        onOffsets = { offsets ->
                            update { it.copy(examTemplateMinutes = offsets) }
                        }
                    )
                    ReminderTemplateCard(
                        type = ReminderType.SCHEDULE,
                        title = "日程与课程",
                        settings = settings,
                        onEnabled = { enabled -> update { it.copy(scheduleEnabled = enabled) } },
                        onOffsets = { offsets ->
                            update { it.copy(scheduleTemplateMinutes = offsets) }
                        }
                    )
                    ReminderTemplateCard(
                        type = ReminderType.NOTICE,
                        title = "通知截止",
                        settings = settings,
                        onEnabled = { enabled -> update { it.copy(noticeEnabled = enabled) } },
                        onOffsets = { offsets ->
                            update { it.copy(noticeTemplateMinutes = offsets) }
                        }
                    )
                }
            }

            item {
                SectionTitleRow(title = "免打扰")
                Spacer(Modifier.height(10.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        ToggleRow(
                            title = "全局勿扰时段",
                            subtitle = "时段内提醒静音，仍保留通知",
                            checked = settings.quietHoursEnabled,
                            onCheckedChange = { enabled ->
                                update { it.copy(quietHoursEnabled = enabled) }
                            }
                        )
                        if (settings.quietHoursEnabled) {
                            Spacer(Modifier.height(8.dp))
                            TimeInput(
                                label = "开始",
                                minute = settings.quietStartMinute,
                                onMinuteChange = { minute ->
                                    update { it.copy(quietStartMinute = minute) }
                                }
                            )
                            Spacer(Modifier.height(8.dp))
                            TimeInput(
                                label = "结束",
                                minute = settings.quietEndMinute,
                                onMinuteChange = { minute ->
                                    update { it.copy(quietEndMinute = minute) }
                                }
                            )
                        }
                        ToggleRow(
                            title = "周末免打扰",
                            subtitle = "周六、周日默认静音",
                            checked = settings.weekendQuiet,
                            onCheckedChange = { enabled -> update { it.copy(weekendQuiet = enabled) } }
                        )
                        ToggleRow(
                            title = "考试强提醒 / 全屏",
                            subtitle = "考试提醒使用高优先级；免打扰时不强制全屏",
                            checked = settings.examFullScreen,
                            onCheckedChange = { enabled -> update { it.copy(examFullScreen = enabled) } }
                        )
                        ToggleRow(
                            title = "锁屏隐藏具体内容",
                            subtitle = "锁屏只显示通用提醒，避免暴露课程名",
                            checked = settings.hideCourseOnLockScreen,
                            onCheckedChange = { enabled ->
                                update { it.copy(hideCourseOnLockScreen = enabled) }
                            }
                        )
                    }
                }
            }

            item {
                SectionTitleRow(title = "行为与可靠性")
                Spacer(Modifier.height(10.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        ToggleRow(
                            title = "精确闹钟",
                            subtitle = "考试、课程尽量按精确时间触发",
                            checked = settings.exactAlarms,
                            onCheckedChange = { enabled -> update { it.copy(exactAlarms = enabled) } }
                        )
                        ToggleRow(
                            title = "重启后恢复提醒",
                            subtitle = "设备重启后重新注册未来提醒",
                            checked = settings.restoreAfterBoot,
                            onCheckedChange = { enabled -> update { it.copy(restoreAfterBoot = enabled) } }
                        )
                        ToggleRow(
                            title = "同类通知折叠",
                            subtitle = "作业、考试、日程、通知分别分组",
                            checked = settings.groupNotifications,
                            onCheckedChange = { enabled ->
                                update { it.copy(groupNotifications = enabled) }
                            }
                        )
                        Spacer(Modifier.height(10.dp))
                        Text(
                            text = "默认稍后提醒时长",
                            color = FlowInk,
                            fontSize = 12.sp,
                            fontWeight = FontWeight.Medium
                        )
                        Spacer(Modifier.height(6.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                            listOf(10, 30, 60).forEach { minutes ->
                                val selected = settings.defaultSnoozeMinutes == minutes
                                Text(
                                    text = "$minutes 分钟",
                                    color = if (selected) FlowAccentDeep else FlowInkSecondary,
                                    fontSize = 10.sp,
                                    fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
                                    modifier = Modifier
                                        .clip(CircleShape)
                                        .background(if (selected) FlowAccentSoft else FlowSurface)
                                        .clickable {
                                            update { it.copy(defaultSnoozeMinutes = minutes) }
                                        }
                                        .padding(horizontal = 11.dp, vertical = 7.dp)
                                )
                            }
                        }
                    }
                }
            }

            item {
                SectionTitleRow(title = "独立通知渠道")
                Spacer(Modifier.height(10.dp))
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            text = "作业、考试、日程、通知各自使用独立渠道。声音与振动可在系统通知设置里逐类调整。",
                            color = FlowInkSecondary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                        Spacer(Modifier.height(10.dp))
                        ReminderType.entries.forEach { type ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    Modifier
                                        .size(6.dp)
                                        .background(FlowAccent, CircleShape)
                                )
                                Spacer(Modifier.width(8.dp))
                                Text(
                                    text = NotificationChannels.channelLabel(type),
                                    color = FlowInk,
                                    fontSize = 12.sp,
                                    modifier = Modifier.weight(1f)
                                )
                                Text(
                                    text = "渠道设置 >",
                                    color = FlowAccentDeep,
                                    fontSize = 10.sp,
                                    modifier = Modifier
                                        .clip(RoundedCornerShape(6.dp))
                                        .clickable {
                                            NotificationRuntime.openChannelSettings(context, type)
                                        }
                                        .padding(horizontal = 4.dp, vertical = 4.dp)
                                )
                            }
                        }
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = "打开应用通知设置",
                            color = FlowAccentDeep,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier
                                .clip(RoundedCornerShape(7.dp))
                                .clickable { NotificationRuntime.openAppNotificationSettings(context) }
                                .padding(vertical = 6.dp)
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun ReminderTemplateCard(
    type: ReminderType,
    title: String,
    settings: NotificationSettings,
    onEnabled: (Boolean) -> Unit,
    onOffsets: (List<Int>) -> Unit
) {
    SectionCard {
        Column(Modifier.padding(16.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = title,
                        color = FlowInk,
                        fontSize = 14.sp,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = if (type.enabled(settings)) "已启用" else "已静音",
                        color = if (type.enabled(settings)) FlowMintDeep else FlowInkTertiary,
                        fontSize = 9.sp
                    )
                }
                Switch(
                    checked = type.enabled(settings),
                    onCheckedChange = onEnabled,
                    colors = SwitchDefaults.colors(
                        checkedThumbColor = Color.White,
                        checkedTrackColor = FlowAccent
                    )
                )
            }
            Spacer(Modifier.height(8.dp))
            ReminderOffsetTemplateEditor(
                offsets = type.template(settings),
                onChange = onOffsets
            )
        }
    }
}

@Composable
private fun ToggleRow(
    title: String,
    subtitle: String,
    checked: Boolean,
    onCheckedChange: (Boolean) -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                text = title,
                color = FlowInk,
                fontSize = 13.sp,
                fontWeight = FontWeight.Medium
            )
            Text(
                text = subtitle,
                color = FlowInkSecondary,
                fontSize = 10.sp,
                lineHeight = 14.sp
            )
        }
        Switch(
            checked = checked,
            onCheckedChange = onCheckedChange,
            colors = SwitchDefaults.colors(
                checkedThumbColor = Color.White,
                checkedTrackColor = FlowAccent
            )
        )
    }
}

@Composable
private fun StatusRow(
    title: String,
    value: String,
    good: Boolean,
    action: String?,
    onAction: () -> Unit
) {
    Row(
        modifier = Modifier
            .fillMaxWidth()
            .padding(vertical = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(
                text = title,
                color = FlowInk,
                fontSize = 12.sp,
                fontWeight = FontWeight.Medium
            )
            Text(
                text = value,
                color = if (good) FlowMintDeep else FlowCoralDeep,
                fontSize = 10.sp
            )
        }
        if (action != null) {
            Text(
                text = action,
                color = FlowAccentDeep,
                fontSize = 10.sp,
                fontWeight = FontWeight.Medium,
                modifier = Modifier
                    .clip(RoundedCornerShape(7.dp))
                    .clickable(onClick = onAction)
                    .padding(horizontal = 6.dp, vertical = 5.dp)
            )
        }
    }
}
