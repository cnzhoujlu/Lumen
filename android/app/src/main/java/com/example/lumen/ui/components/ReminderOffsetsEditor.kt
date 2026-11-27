package com.example.lumen.ui.components

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.domain.reminderOffsetLabel
import com.example.lumen.domain.standardReminderOffsets
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary

@Composable
fun ReminderOffsetsEditor(
    value: List<Int>?,
    defaultOffsets: List<Int>,
    onChange: (List<Int>?) -> Unit,
    title: String = "提醒时间"
) {
    val usingDefault = value == null
    val selected = value ?: defaultOffsets
    Column(verticalArrangement = Arrangement.spacedBy(8.dp)) {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clip(RoundedCornerShape(12.dp))
                .background(FlowBackground)
                .padding(horizontal = 12.dp, vertical = 10.dp),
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
                    text = if (usingDefault) "使用全局模板" else "单独设置本项目",
                    color = FlowInkSecondary,
                    fontSize = 10.sp
                )
            }
            Switch(
                checked = usingDefault,
                onCheckedChange = { useDefault ->
                    onChange(if (useDefault) null else defaultOffsets)
                },
                colors = SwitchDefaults.colors(
                    checkedThumbColor = Color.White,
                    checkedTrackColor = FlowAccent
                )
            )
        }
        if (usingDefault) {
            Text(
                text = if (defaultOffsets.isEmpty()) {
                    "全局模板当前没有启用提醒点"
                } else {
                    "默认：" + defaultOffsets.sortedDescending()
                        .joinToString("、") { reminderOffsetLabel(it) }
                },
                color = FlowInkTertiary,
                fontSize = 10.sp,
                lineHeight = 15.sp
            )
        } else {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                items(standardReminderOffsets) { minutes ->
                    ChoicePill(
                        text = reminderOffsetLabel(minutes),
                        selected = minutes in selected,
                        onClick = {
                            val next = if (minutes in selected) {
                                selected - minutes
                            } else {
                                selected + minutes
                            }
                            onChange(next.distinct().sortedDescending())
                        }
                    )
                }
            }
            Text(
                text = if (selected.isEmpty()) {
                    "没有勾选提醒点，本项目不会发送系统通知"
                } else {
                    "已选：" + selected.sortedDescending()
                        .joinToString("、") { reminderOffsetLabel(it) }
                },
                color = if (selected.isEmpty()) FlowInkSecondary else FlowAccent,
                fontSize = 10.sp,
                lineHeight = 15.sp
            )
        }
    }
}

@Composable
fun ReminderOffsetTemplateEditor(
    offsets: List<Int>,
    onChange: (List<Int>) -> Unit
) {
    Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
        LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
            items(standardReminderOffsets) { minutes ->
                ChoicePill(
                    text = reminderOffsetLabel(minutes),
                    selected = minutes in offsets,
                    onClick = {
                        val next = if (minutes in offsets) offsets - minutes else offsets + minutes
                        onChange(next.distinct().sortedDescending())
                    }
                )
            }
        }
        Text(
            text = if (offsets.isEmpty()) {
                "未启用提醒点"
            } else {
                offsets.sortedDescending().joinToString("、") { reminderOffsetLabel(it) }
            },
            color = if (offsets.isEmpty()) FlowInkTertiary else FlowAccent,
            fontSize = 10.sp,
            lineHeight = 15.sp
        )
    }
}
