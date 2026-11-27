package com.example.lumen.ui.mistakes

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyRow
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Mistake
import com.example.lumen.domain.MistakeParser
import com.example.lumen.mistakes.MistakeImageProcessor
import com.example.lumen.ui.components.ChoicePill
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.FormTextField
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
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import java.util.UUID

@Composable
fun MistakeEditorScreen(
    data: LumenData,
    onBack: () -> Unit,
    onSave: (Mistake) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var imagePaths by remember { mutableStateOf<List<String>>(emptyList()) }
    var stem by remember { mutableStateOf("") }
    var optionsText by remember { mutableStateOf("") }
    var answer by remember { mutableStateOf("") }
    var explanation by remember { mutableStateOf("") }
    var type by remember { mutableStateOf("OTHER") }
    var courseId by remember { mutableStateOf<String?>(null) }
    var processing by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var rawText by remember { mutableStateOf("") }
    val valid = stem.isNotBlank() || imagePaths.isNotEmpty()

    fun process(uris: List<Uri>) {
        if (uris.isEmpty()) return
        val remaining = (9 - imagePaths.size).coerceAtLeast(0)
        if (remaining == 0) {
            message = "最多添加 9 张图片。"
            return
        }
        scope.launch {
            processing = true
            message = null
            val selected = uris.take(remaining)
            val directory = File(
                context.filesDir,
                "mistakes/pending-${UUID.randomUUID()}"
            )
            val results = withContext(Dispatchers.IO) {
                selected.mapIndexedNotNull { index, uri ->
                    MistakeImageProcessor.process(context, uri, directory, index)
                }
            }
            imagePaths = imagePaths + results.map { it.path }
            val text = results.joinToString("\n\n") { it.ocrText }.trim()
            if (text.isNotBlank()) {
                rawText = text
                val parsed = MistakeParser.parse(text)
                if (stem.isBlank()) stem = parsed.stem
                if (optionsText.isBlank()) optionsText = parsed.options.joinToString("\n")
                if (answer.isBlank()) answer = parsed.answer
                if (type == "OTHER") type = parsed.type
                message = "本地 OCR 完成，已识别 ${results.size} 张题图；可手动修正题目和答案。"
            } else {
                message = if (results.isEmpty()) {
                    "图片处理失败，请换一张更清晰的图片。"
                } else {
                    "图片已增强裁切，但未识别到文字，可手动输入题目。"
                }
            }
            processing = false
        }
    }

    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.GetMultipleContents()
    ) { uris -> process(uris) }

    FormScaffold(
        title = "录入错题",
        subtitle = "本地 OCR · 自动增强裁切 · 最多 9 张",
        onBack = onBack,
        onSave = {
            if (valid) {
                val course = data.courses.firstOrNull { it.id == courseId }
                onSave(
                    Mistake(
                        id = "mistake-${UUID.randomUUID()}",
                        courseId = course?.id,
                        courseName = course?.name.orEmpty(),
                        questionType = type,
                        stem = stem.trim(),
                        options = optionsText.lines()
                            .map { it.trim() }
                            .filter { it.isNotBlank() },
                        answer = answer.trim(),
                        explanation = explanation.trim(),
                        imagePaths = imagePaths
                    )
                )
            }
        },
        saveEnabled = valid && !processing,
        saveLabel = "保存错题"
    ) {
        FormSection(
            title = "题目图片",
            subtitle = "支持一次最多 9 张；自动增亮、裁切并本地识别"
        ) {
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = when {
                        imagePaths.size >= 9 -> "已达 9 张上限"
                        imagePaths.isEmpty() -> "选择错题图片"
                        else -> "继续添加图片"
                    },
                    color = androidx.compose.ui.graphics.Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(RoundedCornerShape(20.dp))
                        .background(FlowAccent)
                        .clickable(enabled = !processing && imagePaths.size < 9) {
                            picker.launch("image/*")
                        }
                        .padding(horizontal = 14.dp, vertical = 9.dp)
                )
                if (imagePaths.isNotEmpty()) {
                    Text(
                        text = "清空图片",
                        color = FlowInkTertiary,
                        fontSize = 10.sp,
                        modifier = Modifier
                            .clip(RoundedCornerShape(20.dp))
                            .clickable(enabled = !processing) { imagePaths = emptyList() }
                            .padding(horizontal = 9.dp, vertical = 9.dp)
                    )
                }
            }
            if (processing) {
                Row(
                    modifier = Modifier
                        .fillMaxWidth()
                        .clip(RoundedCornerShape(12.dp))
                        .background(FlowBackground)
                        .padding(14.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    CircularProgressIndicator(
                        modifier = Modifier.size(18.dp),
                        color = FlowAccent,
                        strokeWidth = 2.dp
                    )
                    Spacer(Modifier.width(10.dp))
                    Text("正在增强、裁切并识别题图…", color = FlowInkSecondary, fontSize = 10.sp)
                }
            }
            if (imagePaths.isNotEmpty()) {
                LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    items(imagePaths) { path ->
                        val bitmap = remember(path) {
                            MistakeImageProcessor.loadThumbnail(path, 500)
                        }
                        if (bitmap != null) {
                            Image(
                                bitmap = bitmap.asImageBitmap(),
                                contentDescription = null,
                                contentScale = ContentScale.Fit,
                                modifier = Modifier
                                    .width(100.dp)
                                    .height(100.dp)
                                    .clip(RoundedCornerShape(12.dp))
                                    .background(FlowBackground)
                            )
                        }
                    }
                }
                Text(
                    text = "已添加 ${imagePaths.size} 张图片",
                    color = FlowInkSecondary,
                    fontSize = 10.sp
                )
            }
            message?.let {
                Text(
                    text = it,
                    color = if (imagePaths.isEmpty()) FlowCoral else FlowMintDeep,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
            Text(
                text = "图片仅保存在本机 Lumen 数据目录，不会上传。",
                color = FlowInkTertiary,
                fontSize = 9.sp
            )
        }

        FormSection(title = "题目内容") {
            Text("题型", color = FlowInk, fontSize = 12.sp, fontWeight = FontWeight.Medium)
            Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                listOf(
                    "CHOICE" to "选择题",
                    "FILL" to "填空题",
                    "JUDGE" to "判断题",
                    "OTHER" to "其他"
                ).forEach { (key, label) ->
                    ChoicePill(
                        text = label,
                        selected = type == key,
                        onClick = { type = key }
                    )
                }
            }
            FormTextField(
                label = "题目",
                value = stem,
                onValueChange = { stem = it },
                placeholder = "OCR 文本不准确时可直接修改",
                singleLine = false,
                minLines = 4
            )
            if (type == "CHOICE") {
                FormTextField(
                    label = "选项",
                    value = optionsText,
                    onValueChange = { optionsText = it },
                    placeholder = "A. 选项一\nB. 选项二",
                    singleLine = false,
                    minLines = 4
                )
            }
            FormTextField(
                label = "正确答案",
                value = answer,
                onValueChange = { answer = it },
                placeholder = "选择题填 A；判断题填 对/错；填空题填答案"
            )
            FormTextField(
                label = "解析 / 易错点",
                value = explanation,
                onValueChange = { explanation = it },
                placeholder = "可选，复习时很有用",
                singleLine = false,
                minLines = 2
            )
        }

        FormSection(title = "绑定课程") {
            LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                item {
                    ChoicePill(
                        text = "不绑定",
                        selected = courseId == null,
                        onClick = { courseId = null }
                    )
                }
                items(data.courses.sortedBy { it.name }) { course ->
                    ChoicePill(
                        text = course.name,
                        selected = courseId == course.id,
                        onClick = { courseId = course.id }
                    )
                }
            }
        }
    }
}
