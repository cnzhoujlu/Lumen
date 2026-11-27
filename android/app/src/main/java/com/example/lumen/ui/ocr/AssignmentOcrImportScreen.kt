package com.example.lumen.ui.ocr

import android.net.Uri
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.Checkbox
import androidx.compose.material3.CheckboxDefaults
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
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.data.model.LumenData
import com.example.lumen.domain.AssignmentOcrDraft
import com.example.lumen.domain.AssignmentOcrParser
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ocr.OcrService
import com.example.lumen.ui.components.FormScaffold
import com.example.lumen.ui.components.FormSection
import com.example.lumen.ui.components.rememberNow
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
import kotlinx.coroutines.launch
import java.time.LocalDate

private data class DraftItem(
    val id: String,
    val draft: AssignmentOcrDraft,
    val selected: Boolean = true
)

@Composable
fun AssignmentOcrImportScreen(
    data: LumenData,
    onBack: () -> Unit,
    onImport: (List<AssignmentOcrDraft>) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val now = rememberNow()
    var drafts by remember { mutableStateOf<List<DraftItem>>(emptyList()) }
    var processing by remember { mutableStateOf(false) }
    var message by remember { mutableStateOf<String?>(null) }
    var skipped by remember { mutableStateOf(0) }
    val selectedCount = drafts.count { it.selected }

    fun process(uris: List<Uri>) {
        if (uris.isEmpty()) return
        scope.launch {
            processing = true
            message = null
            skipped = 0
            val found = mutableListOf<AssignmentOcrDraft>()
            uris.take(9).forEach { uri ->
                runCatching { OcrService.recognize(context, uri) }
                    .getOrNull()
                    ?.takeIf { it.isNotBlank() }
                    ?.let { text ->
                        val parsed = AssignmentOcrParser.parse(text, data.courses)
                        if (parsed != null) {
                            found += parsed
                        } else {
                            skipped++
                        }
                    } ?: run { skipped++ }
            }
            val merged = mergeOcrDrafts(found)
            drafts = merged.mapIndexed { index, draft ->
                DraftItem("ocr-$index", draft, true)
            }
            processing = false
            message = when {
                merged.isEmpty() -> "未识别到可用的作业和截止时间。请尝试更清晰的作业详情页截图。"
                else -> "识别到 ${merged.size} 项作业。重复截图已自动合并。"
            }
        }
    }

    val picker = rememberLauncherForActivityResult(
        ActivityResultContracts.GetMultipleContents()
    ) { uris ->
        process(uris)
    }

    FormScaffold(
        title = "截图识别作业",
        subtitle = "本地 OCR · 不上传图片 · 自动合并重复截图",
        onBack = onBack,
        onSave = {
            val selected = drafts.filter { it.selected }.map { it.draft }
            if (selected.isNotEmpty()) onImport(selected)
        },
        saveEnabled = selectedCount > 0 && !processing,
        saveLabel = if (selectedCount > 0) "导入 $selectedCount 项" else "导入"
    ) {
        FormSection(
            title = "识别范围",
            subtitle = "支持作业详情页、倒计时页和已提交页面截图"
        ) {
            Text(
                text = "Lumen 会从截图中提取作业名称、课程、来源平台和 DDL。若截图里只有“剩余 2天 3小时”，会用当前时间反推截止时间；多次截图会按作业名与课程合并。",
                color = FlowInkSecondary,
                fontSize = 11.sp,
                lineHeight = 17.sp
            )
            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                Text(
                    text = if (drafts.isEmpty()) "选择作业截图" else "继续添加截图",
                    color = Color.White,
                    fontSize = 12.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowAccent)
                        .clickable(enabled = !processing) { picker.launch("image/*") }
                        .padding(horizontal = 14.dp, vertical = 9.dp)
                )
                if (drafts.isNotEmpty() && !processing) {
                    Text(
                        text = "清空结果",
                        color = FlowInkSecondary,
                        fontSize = 11.sp,
                        modifier = Modifier
                            .clip(CircleShape)
                            .clickable {
                                drafts = emptyList()
                                message = null
                                skipped = 0
                            }
                            .padding(horizontal = 10.dp, vertical = 9.dp)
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
                    Text(
                        text = "正在本地识别截图…",
                        color = FlowInkSecondary,
                        fontSize = 11.sp
                    )
                }
            }
            message?.let {
                Text(
                    text = it,
                    color = if (drafts.isEmpty()) FlowCoral else FlowMintDeep,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
            if (skipped > 0) {
                Text(
                    text = "有 $skipped 张截图未识别到作业 DDL，可手动新建或换一张更完整的截图。",
                    color = FlowCoralDeep,
                    fontSize = 10.sp,
                    lineHeight = 15.sp
                )
            }
            Text(
                text = "所有 OCR 与解析均在本机完成，不会上传截图。",
                color = FlowInkTertiary,
                fontSize = 9.sp,
                lineHeight = 14.sp
            )
        }

        if (drafts.isNotEmpty()) {
            FormSection(
                title = "待导入作业",
                subtitle = "取消勾选可跳过；已存在的同名作业会在导入时合并"
            ) {
                drafts.forEachIndexed { index, item ->
                    val draft = item.draft
                    val due = draft.dueDate.atTime(
                        draft.dueMinute / 60,
                        draft.dueMinute % 60,
                        draft.dueSecond
                    )
                    val countdown = ScheduleEngine.countdownDisplay(
                        due,
                        now,
                        data.prefs.showSecondsForLongCountdowns,
                        data.prefs.useChineseCountdownUnits
                    )
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .clip(RoundedCornerShape(14.dp))
                            .background(if (item.selected) FlowBackground else FlowDivider.copy(alpha = 0.35f))
                            .padding(horizontal = 8.dp, vertical = 9.dp),
                        verticalAlignment = Alignment.Top
                    ) {
                        Checkbox(
                            checked = item.selected,
                            onCheckedChange = { checked ->
                                drafts = drafts.mapIndexed { i, value ->
                                    if (i == index) value.copy(selected = checked) else value
                                }
                            },
                            colors = CheckboxDefaults.colors(checkedColor = FlowAccent)
                        )
                        Spacer(Modifier.width(4.dp))
                        Column(Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = draft.title,
                                    color = if (item.selected) FlowInk else FlowInkTertiary,
                                    fontSize = 14.sp,
                                    fontWeight = FontWeight.SemiBold,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                    modifier = Modifier.weight(1f, fill = false)
                                )
                                if (draft.sourcePlatform.isNotBlank()) {
                                    Spacer(Modifier.width(5.dp))
                                    Text(
                                        text = draft.sourcePlatform,
                                        color = FlowAccentDeep,
                                        fontSize = 9.sp,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(FlowAccentSoft)
                                            .padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }
                            Spacer(Modifier.height(2.dp))
                            Text(
                                text = buildString {
                                    if (draft.courseName.isNotBlank()) {
                                        append(draft.courseName)
                                        append(" · ")
                                    }
                                    append("截止 ")
                                    append(draft.dueDate.monthValue)
                                    append("/")
                                    append(draft.dueDate.dayOfMonth)
                                    append(" ")
                                    append(ScheduleEngine.timeLabel(draft.dueMinute))
                                },
                                color = FlowInkSecondary,
                                fontSize = 10.sp,
                                lineHeight = 14.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(
                                    text = "剩余 ${countdown.value}",
                                    color = if (item.selected) FlowCoralDeep else FlowInkTertiary,
                                    fontSize = 10.sp,
                                    fontWeight = FontWeight.Medium
                                )
                                if (draft.usedCountdown) {
                                    Spacer(Modifier.width(5.dp))
                                    Text(
                                        text = "倒计时反推",
                                        color = FlowMintDeep,
                                        fontSize = 8.sp,
                                        modifier = Modifier
                                            .clip(CircleShape)
                                            .background(FlowMintSoft)
                                            .padding(horizontal = 5.dp, vertical = 2.dp)
                                    )
                                }
                                Spacer(Modifier.weight(1f))
                                Text(
                                    text = "识别度 ${draft.confidence}%",
                                    color = FlowInkTertiary,
                                    fontSize = 8.sp
                                )
                            }
                        }
                    }
                    if (index != drafts.lastIndex) {
                        Spacer(Modifier.height(7.dp))
                    }
                }
            }
        }
    }
}

private fun mergeOcrDrafts(drafts: List<AssignmentOcrDraft>): List<AssignmentOcrDraft> {
    val result = mutableListOf<AssignmentOcrDraft>()
    drafts.forEach { draft ->
        val key = normalize(draft.title) + "|" + normalize(draft.courseName)
        val existingIndex = result.indexOfFirst {
            normalize(it.title) + "|" + normalize(it.courseName) == key
        }
        if (existingIndex < 0) {
            result += draft
        } else {
            val old = result[existingIndex]
            val chosen = if (old.usedCountdown && !draft.usedCountdown) draft else old
            result[existingIndex] = chosen.copy(
                sourcePlatform = chosen.sourcePlatform.ifBlank { draft.sourcePlatform },
                sourcePackage = chosen.sourcePackage.ifBlank { draft.sourcePackage },
                confidence = maxOf(old.confidence, draft.confidence)
            )
        }
    }
    return result.sortedWith(compareBy({ it.dueDate }, { it.dueMinute }))
}

private fun normalize(value: String): String =
    value.lowercase()
        .replace(Regex("""[\s\p{Punct}，。；：、！？（）【】《》“”‘’]"""), "")
        .trim()
