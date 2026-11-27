package com.example.lumen.ui.developer

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.OutlinedTextFieldDefaults
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.clickable
import com.example.lumen.data.model.LumenData
import com.example.lumen.domain.DeveloperPreviewData
import com.example.lumen.domain.DeveloperPreviewOptions
import com.example.lumen.domain.DeveloperPreviewState
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowBackground
import com.example.lumen.ui.theme.FlowCoral
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft

@Composable
fun DeveloperPasswordScreen(
    onBack: () -> Unit,
    onUnlock: (String) -> Boolean,
    onUnlocked: () -> Unit
) {
    var password by remember { mutableStateOf("") }
    var error by remember { mutableStateOf<String?>(null) }

    FormScaffold(
        title = "开发者预览",
        subtitle = "受密码保护的临时演示模式",
        onBack = onBack,
        onSave = {
            if (onUnlock(password)) {
                password = ""
                onUnlocked()
            } else {
                error = "密码不正确，请重试"
            }
        },
        saveEnabled = password.length == 6,
        saveLabel = "验证并进入"
    ) {
        FormSection(title = "访问密码", subtitle = "输入 6 位数字密码") {
            OutlinedTextField(
                value = password,
                onValueChange = { value ->
                    password = value.filter(Char::isDigit).take(6)
                    error = null
                },
                modifier = Modifier.fillMaxWidth(),
                singleLine = true,
                placeholder = { Text("请输入 6 位数字", color = FlowInkTertiary) },
                visualTransformation = PasswordVisualTransformation(),
                keyboardOptions = KeyboardOptions(
                    keyboardType = KeyboardType.NumberPassword,
                    imeAction = ImeAction.Done
                ),
                shape = RoundedCornerShape(14.dp),
                colors = OutlinedTextFieldDefaults.colors(
                    focusedBorderColor = FlowAccent,
                    unfocusedBorderColor = Color(0xFFDDE2EE),
                    cursorColor = FlowAccent,
                    focusedContainerColor = Color.White,
                    unfocusedContainerColor = Color.White
                )
            )
            if (error != null) {
                Text(
                    text = error.orEmpty(),
                    color = FlowCoralDeep,
                    fontSize = 10.sp
                )
            }
        }

        FormSection(title = "这是做什么的？") {
            Text(
                text = "开发者预览只在本次运行中生效，用于检查教室、课程和界面在完整数据下的表现。关闭 Lumen 后会自动退出，原始数据不会被修改。",
                color = FlowInkSecondary,
                fontSize = 11.sp,
                lineHeight = 17.sp
            )
        }

        FormSection(title = "安全说明") {
            Text(
                text = "密码只在本机校验；不会上传，也不会写入日志。开发者预览中的所有演示数据都不会保存到本地 JSON。",
                color = FlowInkTertiary,
                fontSize = 10.sp,
                lineHeight = 15.sp
            )
        }
    }
}

@Composable
fun DeveloperPreviewPanelScreen(
    data: LumenData,
    state: DeveloperPreviewState,
    onBack: () -> Unit,
    onUpdateOptions: ((DeveloperPreviewOptions) -> DeveloperPreviewOptions) -> Unit,
    onExit: () -> Unit
) {
    val options = state.options
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "开发者预览",
            subtitle = if (state.active) "临时预览中 · 关闭应用自动恢复" else "已解锁 · 所有开关均未开启",
            onBack = onBack
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            item {
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Column(Modifier.weight(1f)) {
                                Text(
                                    text = "临时演示数据",
                                    color = FlowInk,
                                    fontSize = 16.sp,
                                    fontWeight = FontWeight.Bold
                                )
                                Text(
                                    text = "真实数据不会被覆盖；关闭 Lumen 后自动恢复。",
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp,
                                    lineHeight = 15.sp
                                )
                            }
                            Text(
                                text = if (state.active) "预览中" else "未开启",
                                color = if (state.active) FlowMintDeep else FlowInkTertiary,
                                fontSize = 9.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(
                                        if (state.active) FlowMintSoft else FlowBackground
                                    )
                                    .padding(horizontal = 8.dp, vertical = 4.dp)
                            )
                        }
                        Spacer(Modifier.height(12.dp))
                        Row(horizontalArrangement = Arrangement.spacedBy(16.dp)) {
                            CountBlock(
                                value = data.courses.size.toString(),
                                label = "课程"
                            )
                            CountBlock(
                                value = data.assignments.size.toString(),
                                label = "作业"
                            )
                            CountBlock(
                                value = data.exams.size.toString(),
                                label = "考试"
                            )
                            CountBlock(
                                value = data.notices.size.toString(),
                                label = "通知"
                            )
                        }
                    }
                }
            }

            item {
                FormSection(
                    title = "开发者脱敏数据补全",
                    subtitle = "只替换教师姓名，课程、教室、上课时间保持原样"
                ) {
                    PreviewToggleRow(
                        title = "教师姓名化名",
                        subtitle = "所有课程与课程时段中的老师字段替换为虚构姓名",
                        checked = options.anonymizeTeachers,
                        onCheckedChange = { enabled ->
                            onUpdateOptions { it.copy(anonymizeTeachers = enabled) }
                        }
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(10.dp))
                            .background(FlowBackground)
                            .padding(horizontal = 10.dp, vertical = 8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text(
                            text = "化名池",
                            color = FlowInkSecondary,
                            fontSize = 10.sp
                        )
                        Spacer(Modifier.weight(1f))
                        Text(
                            text = "${DeveloperPreviewData.pseudonyms.size} 个虚构姓名",
                            color = FlowAccentDeep,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium
                        )
                    }
                    if (options.anonymizeTeachers) {
                        Spacer(Modifier.height(8.dp))
                        data.courses.take(4).forEach { course ->
                            Row(
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .padding(vertical = 3.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Text(
                                    text = course.name,
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp,
                                    modifier = Modifier.weight(1f),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Text(
                                    text = course.teacher.ifBlank { "未填写" },
                                    color = FlowInk,
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium
                                )
                            }
                        }
                    }
                }
            }

            item {
                FormSection(
                    title = "填充预览",
                    subtitle = "可以单独开启；关闭后立刻恢复真实数据"
                ) {
                    PreviewToggleRow(
                        title = "日程填充",
                        subtitle = "添加讲座、缴费、聚餐等生活日程",
                        checked = options.fillSchedules,
                        onCheckedChange = { enabled ->
                            onUpdateOptions { it.copy(fillSchedules = enabled) }
                        }
                    )
                    PreviewToggleRow(
                        title = "作业填充",
                        subtitle = "添加带 DDL、课程和来源平台的作业",
                        checked = options.fillAssignments,
                        onCheckedChange = { enabled ->
                            onUpdateOptions { it.copy(fillAssignments = enabled) }
                        }
                    )
                    PreviewToggleRow(
                        title = "考试填充",
                        subtitle = "添加考试时间、考场、开闭卷与计分方式",
                        checked = options.fillExams,
                        onCheckedChange = { enabled ->
                            onUpdateOptions { it.copy(fillExams = enabled) }
                        }
                    )
                    PreviewToggleRow(
                        title = "通知填充",
                        subtitle = "添加不同紧迫程度的未读通知与截止时间",
                        checked = options.fillNotices,
                        onCheckedChange = { enabled ->
                            onUpdateOptions { it.copy(fillNotices = enabled) }
                        }
                    )
                }
            }

            item {
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            text = "预览是内存中的临时副本",
                            color = FlowInk,
                            fontSize = 13.sp,
                            fontWeight = FontWeight.SemiBold
                        )
                        Spacer(Modifier.height(4.dp))
                        Text(
                            text = "无论是否在预览中编辑内容，都不会写入真实 JSON。关闭应用或点击下方按钮后，所有原始课程、教室、作业、考试和通知都会恢复。",
                            color = FlowInkSecondary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                        Spacer(Modifier.height(12.dp))
                        Text(
                            text = "立即退出开发者预览",
                            color = FlowCoralDeep,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.SemiBold,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(FlowCoralSoft)
                                .clickable(onClick = onExit)
                                .padding(horizontal = 13.dp, vertical = 8.dp)
                        )
                    }
                }
            }

            item {
                Text(
                    text = "密码：仅本机校验 · 演示数据不落盘 · 关闭应用自动退出",
                    color = FlowInkTertiary,
                    fontSize = 9.sp,
                    lineHeight = 14.sp,
                    modifier = Modifier.padding(horizontal = 4.dp)
                )
            }
        }
    }
}

@Composable
private fun PreviewToggleRow(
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
private fun CountBlock(value: String, label: String) {
    Column(horizontalAlignment = Alignment.CenterHorizontally) {
        Text(
            text = value,
            color = FlowInk,
            fontSize = 18.sp,
            fontWeight = FontWeight.Bold
        )
        Text(
            text = label,
            color = FlowInkTertiary,
            fontSize = 9.sp
        )
    }
}
