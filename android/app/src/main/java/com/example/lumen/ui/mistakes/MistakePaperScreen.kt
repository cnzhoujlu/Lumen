package com.example.lumen.ui.mistakes

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.Switch
import androidx.compose.material3.SwitchDefaults
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.core.content.FileProvider
import com.example.lumen.data.model.Mistake
import com.example.lumen.domain.MistakeParser
import com.example.lumen.mistakes.MistakePaperGenerator
import com.example.lumen.ui.components.ChoicePill
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

@Composable
fun MistakePaperScreen(
    mistakes: List<Mistake>,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var courseFilter by remember { mutableStateOf<String?>(null) }
    var typeFilter by remember { mutableStateOf("ALL") }
    var countLimit by remember { mutableStateOf(0) }
    var includeAnswers by remember { mutableStateOf(false) }
    var processing by remember { mutableStateOf(false) }

    val courses = mistakes.mapNotNull { it.courseName.takeIf { name -> name.isNotBlank() } }
        .distinct()
        .sorted()
    val filtered = mistakes.filter { mistake ->
        (courseFilter == null || mistake.courseName == courseFilter) &&
            (typeFilter == "ALL" || mistake.questionType == typeFilter)
    }.let { list ->
        if (countLimit > 0) list.take(countLimit) else list
    }

    fun share(file: File) {
        val uri = FileProvider.getUriForFile(
            context,
            "${context.packageName}.fileprovider",
            file
        )
        val intent = Intent(Intent.ACTION_SEND).apply {
            type = "application/pdf"
            putExtra(Intent.EXTRA_STREAM, uri)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
        context.startActivity(Intent.createChooser(intent, "分享错题卷 PDF"))
    }

    FormScaffold(
        title = "错题组卷",
        subtitle = "按课程、题型和数量自定义，导出可打印 PDF",
        onBack = onBack,
        onSave = {
            if (filtered.isNotEmpty() && !processing) {
                processing = true
                scope.launch {
                    val file = withContext(Dispatchers.IO) {
                        MistakePaperGenerator.generate(context, filtered, includeAnswers)
                    }
                    processing = false
                    runCatching { share(file) }.onFailure {
                        Toast.makeText(
                            context,
                            "生成成功，但分享失败：${it.message}",
                            Toast.LENGTH_SHORT
                        ).show()
                    }
                }
            }
        },
        saveEnabled = filtered.isNotEmpty() && !processing,
        saveLabel = if (processing) "生成中…" else "生成 PDF"
    ) {
        FormSection(title = "筛选范围", subtitle = "当前将导出 ${filtered.size} 道题") {
            Text("课程", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                item {
                    ChoicePill(
                        text = "全部课程",
                        selected = courseFilter == null,
                        onClick = { courseFilter = null }
                    )
                }
                items(courses) { course ->
                    ChoicePill(
                        text = course,
                        selected = courseFilter == course,
                        onClick = { courseFilter = course }
                    )
                }
            }
            Spacer(Modifier.height(7.dp))
            Text("题型", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf(
                    "ALL" to "全部",
                    "CHOICE" to "选择题",
                    "FILL" to "填空题",
                    "JUDGE" to "判断题",
                    "OTHER" to "其他"
                ).forEach { (key, label) ->
                    item {
                        ChoicePill(
                            text = label,
                            selected = typeFilter == key,
                            onClick = { typeFilter = key }
                        )
                    }
                }
            }
            Spacer(Modifier.height(7.dp))
            Text("题量", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf(0 to "全部", 5 to "5 题", 10 to "10 题", 20 to "20 题")
                    .forEach { (limit, label) ->
                        ChoicePill(
                            text = label,
                            selected = countLimit == limit,
                            onClick = { countLimit = limit }
                        )
                    }
            }
        }

        FormSection(title = "卷面设置") {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "包含答案",
                        color = FlowInk,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium
                    )
                    Text(
                        text = "答案与解析会排在每道题下方",
                        color = FlowInkSecondary,
                        fontSize = 10.sp
                    )
                }
                Switch(
                    checked = includeAnswers,
                    onCheckedChange = { includeAnswers = it },
                    colors = SwitchDefaults.colors(
                        checkedThumbColor = Color.White,
                        checkedTrackColor = FlowAccent
                    )
                )
            }
            Spacer(Modifier.height(8.dp))
            Text(
                text = "PDF 会包含题图、题干、选项与自定义答案，可直接分享到 WPS、打印或发给同学。",
                color = FlowInkTertiary,
                fontSize = 10.sp,
                lineHeight = 15.sp
            )
        }

        FormSection(title = "导出预览") {
            filtered.take(8).forEachIndexed { index, mistake ->
                Row(
                    modifier = Modifier.padding(vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text(
                        text = "${index + 1}",
                        color = FlowAccent,
                        fontSize = 12.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Spacer(Modifier.width(8.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            text = mistake.stem.ifBlank { "（仅图片错题）" },
                            color = FlowInk,
                            fontSize = 11.sp,
                            maxLines = 1
                        )
                        Text(
                            text = "${MistakeParser.typeLabel(mistake.questionType)} · " +
                                mistake.courseName.ifBlank { "未绑定课程" },
                            color = FlowInkTertiary,
                            fontSize = 9.sp
                        )
                    }
                }
            }
            if (filtered.size > 8) {
                Text(
                    text = "另有 ${filtered.size - 8} 道题不会在此预览中展开",
                    color = FlowInkTertiary,
                    fontSize = 9.sp
                )
            }
        }
    }
}
