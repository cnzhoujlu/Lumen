package com.example.lumen.ui.resources

import android.content.Intent
import android.net.Uri
import android.widget.Toast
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
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Icon
import androidx.compose.material3.Slider
import androidx.compose.material3.SliderDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.StudyResource
import com.example.lumen.ui.components.ChoicePill
import com.example.lumen.ui.components.DetailTopBar
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.FormTextField
import com.example.lumen.ui.components.SectionCard
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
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
fun ResourceLibraryScreen(
    data: LumenData,
    onBack: () -> Unit,
    onImport: (Uri) -> Unit,
    onOpen: (StudyResource) -> Unit
) {
    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.OpenDocument()
    ) { uri ->
        if (uri != null) onImport(uri)
    }
    val resources = data.resources.sortedByDescending { it.addedAt }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "资料库",
            subtitle = "${resources.size} 份资料 · 只保存文件地址",
            onBack = onBack,
            trailing = {
                Text(
                    text = "导入资料",
                    color = Color.White,
                    fontSize = 10.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowAccent)
                        .clickable { picker.launch(arrayOf("*/*")) }
                        .padding(horizontal = 11.dp, vertical = 7.dp)
                )
            }
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            item {
                SectionCard {
                    Column(Modifier.padding(16.dp)) {
                        Text(
                            text = "从微信、QQ、WPS、Workbuddy 或豆包选择「用 Lumen 打开」，资料会自动进入这里。",
                            color = FlowInkSecondary,
                            fontSize = 10.sp,
                            lineHeight = 15.sp
                        )
                    }
                }
            }
            if (resources.isEmpty()) {
                item {
                    SectionCard {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp, vertical = 36.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.ic_folder),
                                contentDescription = null,
                                tint = FlowAccentDeep,
                                modifier = Modifier.size(40.dp)
                            )
                            Spacer(Modifier.height(12.dp))
                            Text(
                                text = "资料库还是空的",
                                color = FlowInk,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = "导入 PDF、文档或图片，绑定课程后就能记录进度与便签。",
                                color = FlowInkSecondary,
                                fontSize = 11.sp,
                                lineHeight = 16.sp
                            )
                        }
                    }
                }
            } else {
                items(resources, key = { it.id }) { resource ->
                    ResourceRow(resource = resource, onClick = { onOpen(resource) })
                }
            }
        }
    }
}

@Composable
private fun ResourceRow(resource: StudyResource, onClick: () -> Unit) {
    SectionCard {
        Row(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(14.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Box(
                modifier = Modifier
                    .size(44.dp)
                    .clip(RoundedCornerShape(13.dp))
                    .background(FlowAccentSoft),
                contentAlignment = Alignment.Center
            ) {
                Icon(
                    painter = painterResource(resourceIcon(resource)),
                    contentDescription = null,
                    tint = FlowAccentDeep,
                    modifier = Modifier.size(22.dp)
                )
            }
            Spacer(Modifier.width(11.dp))
            Column(Modifier.weight(1f)) {
                Text(
                    text = resource.title,
                    color = FlowInk,
                    fontSize = 14.sp,
                    fontWeight = FontWeight.SemiBold,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
                Spacer(Modifier.height(2.dp))
                Text(
                    text = buildString {
                        append(resource.courseName.ifBlank { "未绑定课程" })
                        if (resource.progressPercent > 0) {
                            append(" · 进度 ")
                            append(resource.progressPercent)
                            append("%")
                        }
                        if (resource.notes.isNotEmpty()) {
                            append(" · ")
                            append(resource.notes.size)
                            append(" 条便签")
                        }
                    },
                    color = FlowInkSecondary,
                    fontSize = 10.sp,
                    lineHeight = 14.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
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

@Composable
fun ResourceDetailScreen(
    data: LumenData,
    resourceId: String,
    onBack: () -> Unit,
    onBindCourse: (String?, String) -> Unit,
    onUpdateProgress: (Int) -> Unit,
    onUpdatePosition: (String) -> Unit,
    onMarkOpened: () -> Unit,
    onAddNote: (String) -> Unit,
    onDelete: () -> Unit
) {
    val resource = data.resources.firstOrNull { it.id == resourceId }
    val context = LocalContext.current
    if (resource == null) {
        Column(Modifier.fillMaxSize().background(FlowBackground)) {
            DetailTopBar(title = "资料详情", onBack = onBack)
            Text("资料不存在", color = FlowInk, modifier = Modifier.padding(20.dp))
        }
        return
    }
    var progress by remember(resource.progressPercent) {
        mutableFloatStateOf(resource.progressPercent.toFloat())
    }
    var position by remember(resource.lastPosition) {
        androidx.compose.runtime.mutableStateOf(resource.lastPosition)
    }
    var note by remember { androidx.compose.runtime.mutableStateOf("") }

    fun open() {
        val base = Uri.parse(resource.uri)
        val page = resource.lastPosition.trim().toIntOrNull()
        val uri = if (page != null) base.buildUpon().fragment("page=$page").build() else base
        val intent = Intent(Intent.ACTION_VIEW)
            .setDataAndType(uri, resource.mimeType.ifBlank { "*/*" })
            .addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        runCatching {
            context.startActivity(intent)
            onMarkOpened()
        }.onFailure {
            Toast.makeText(context, "没有可以打开此资料的 App", Toast.LENGTH_SHORT).show()
        }
    }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = resource.title,
            subtitle = resource.displayName.ifBlank { resource.uri },
            onBack = onBack,
            trailing = {
                Text(
                    text = "删除",
                    color = FlowCoralDeep,
                    fontSize = 10.sp,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowCoralSoft)
                        .clickable { onDelete() }
                        .padding(horizontal = 10.dp, vertical = 7.dp)
                )
            }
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
                                    text = resource.mimeType.ifBlank { "未知文件类型" },
                                    color = FlowInkSecondary,
                                    fontSize = 10.sp
                                )
                                Text(
                                    text = formatSize(resource.sizeBytes),
                                    color = FlowInkTertiary,
                                    fontSize = 10.sp
                                )
                            }
                            Text(
                                text = "打开资料",
                                color = Color.White,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(FlowAccent)
                                    .clickable { open() }
                                    .padding(horizontal = 13.dp, vertical = 8.dp)
                            )
                        }
                    }
                }
            }

            item {
                FormSection(title = "绑定课程") {
                    LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                        item {
                            ChoicePill(
                                text = "未绑定",
                                selected = resource.courseId == null,
                                onClick = { onBindCourse(null, "") }
                            )
                        }
                        items(data.courses.sortedBy { it.name }) { course ->
                            ChoicePill(
                                text = course.name,
                                selected = resource.courseId == course.id,
                                onClick = { onBindCourse(course.id, course.name) }
                            )
                        }
                    }
                }
            }

            item {
                FormSection(title = "学习进度", subtitle = "下次打开会尝试带上当前页码/位置") {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(
                            text = "${progress.toInt()}%",
                            color = FlowAccentDeep,
                            fontSize = 20.sp,
                            fontWeight = FontWeight.Bold
                        )
                        Spacer(Modifier.width(8.dp))
                        Slider(
                            value = progress,
                            onValueChange = { progress = it },
                            onValueChangeFinished = { onUpdateProgress(progress.toInt()) },
                            valueRange = 0f..100f,
                            colors = SliderDefaults.colors(
                                thumbColor = FlowAccent,
                                activeTrackColor = FlowAccent
                            ),
                            modifier = Modifier.weight(1f)
                        )
                    }
                    FormTextField(
                        label = "当前位置",
                        value = position,
                        onValueChange = { position = it },
                        placeholder = "例如：第 12 页 / 第三章第 2 节"
                    )
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        Text(
                            text = "保存位置",
                            color = FlowAccentDeep,
                            fontSize = 10.sp,
                            fontWeight = FontWeight.Medium,
                            modifier = Modifier
                                .clip(CircleShape)
                                .background(FlowAccentSoft)
                                .clickable { onUpdatePosition(position.trim()) }
                                .padding(horizontal = 11.dp, vertical = 7.dp)
                        )
                        if (resource.lastPosition.isNotBlank()) {
                            Text(
                                text = "上次：${resource.lastPosition}",
                                color = FlowInkTertiary,
                                fontSize = 9.sp,
                                modifier = Modifier.align(Alignment.CenterVertically)
                            )
                        }
                    }
                }
            }

            item {
                FormSection(title = "复习便签", subtitle = "记录问题和想法，随时回看") {
                    resource.notes.sortedByDescending { it.createdAt }.forEach { item ->
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .clip(RoundedCornerShape(10.dp))
                                .background(FlowBackground)
                                .padding(10.dp),
                            verticalAlignment = Alignment.Top
                        ) {
                            Box(
                                Modifier
                                    .padding(top = 3.dp)
                                    .size(5.dp)
                                    .background(FlowAccent, CircleShape)
                            )
                            Spacer(Modifier.width(7.dp))
                            Text(
                                text = item.content,
                                color = FlowInkSecondary,
                                fontSize = 11.sp,
                                lineHeight = 16.sp
                            )
                        }
                        Spacer(Modifier.height(6.dp))
                    }
                    FormTextField(
                        label = "新便签",
                        value = note,
                        onValueChange = { note = it },
                        placeholder = "哪里不懂？问老师或 AI 前先记下来",
                        singleLine = false,
                        minLines = 2
                    )
                    Text(
                        text = "添加便签",
                        color = FlowAccentDeep,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(FlowAccentSoft)
                            .clickable {
                                if (note.isNotBlank()) {
                                    onAddNote(note.trim())
                                    note = ""
                                }
                            }
                            .padding(horizontal = 12.dp, vertical = 7.dp)
                    )
                }
            }
        }
    }
}

private fun resourceIcon(resource: StudyResource): Int = when {
    resource.mimeType.startsWith("image") -> R.drawable.ic_photo
    resource.mimeType == "application/pdf" -> R.drawable.ic_file
    else -> R.drawable.ic_folder
}

private fun formatSize(bytes: Long): String = when {
    bytes <= 0 -> "大小未知"
    bytes < 1024 -> "$bytes B"
    bytes < 1024 * 1024 -> "${bytes / 1024} KB"
    else -> String.format("%.1f MB", bytes / 1024.0 / 1024.0)
}
