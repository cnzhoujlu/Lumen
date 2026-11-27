package com.example.lumen.ui.mistakes

import androidx.compose.foundation.Image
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
import androidx.compose.ui.graphics.asImageBitmap
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.data.model.LumenData
import com.example.lumen.data.model.Mistake
import com.example.lumen.domain.MistakeParser
import com.example.lumen.mistakes.MistakeImageProcessor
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

@Composable
fun MistakeBookScreen(
    data: LumenData,
    onBack: () -> Unit,
    onAdd: () -> Unit,
    onOpen: (Mistake) -> Unit,
    onPaper: () -> Unit
) {
    val mistakes = data.mistakes.sortedByDescending { it.createdAt }
    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = "错题本",
            subtitle = "${mistakes.size} 道错题 · 快速自测与组卷",
            onBack = onBack,
            trailing = {
                Row(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                    Text(
                        text = "组卷 PDF",
                        color = FlowAccentDeep,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.Medium,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(FlowAccentSoft)
                            .clickable(onClick = onPaper)
                            .padding(horizontal = 9.dp, vertical = 7.dp)
                    )
                    Text(
                        text = "新建",
                        color = Color.White,
                        fontSize = 10.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(FlowAccent)
                            .clickable(onClick = onAdd)
                            .padding(horizontal = 9.dp, vertical = 7.dp)
                    )
                }
            }
        )
        LazyColumn(
            modifier = Modifier
                .fillMaxSize()
                .navigationBarsPadding(),
            contentPadding = PaddingValues(start = 16.dp, end = 16.dp, top = 8.dp, bottom = 28.dp),
            verticalArrangement = Arrangement.spacedBy(10.dp)
        ) {
            if (mistakes.isEmpty()) {
                item {
                    SectionCard {
                        Column(
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(horizontal = 20.dp, vertical = 38.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            Icon(
                                painter = painterResource(R.drawable.ic_mistake),
                                contentDescription = null,
                                tint = FlowCoralDeep,
                                modifier = Modifier.size(42.dp)
                            )
                            Spacer(Modifier.height(12.dp))
                            Text(
                                text = "还没有错题",
                                color = FlowInk,
                                fontSize = 17.sp,
                                fontWeight = FontWeight.Bold
                            )
                            Spacer(Modifier.height(4.dp))
                            Text(
                                text = "上传题目截图，Lumen 会本地 OCR、增强裁切，并生成可自测的错题卡片。",
                                color = FlowInkSecondary,
                                fontSize = 11.sp,
                                lineHeight = 16.sp
                            )
                        }
                    }
                }
            } else {
                items(mistakes, key = { it.id }) { mistake ->
                    MistakeCard(mistake = mistake, onClick = { onOpen(mistake) })
                }
            }
        }
    }
}

@Composable
private fun MistakeCard(mistake: Mistake, onClick: () -> Unit) {
    SectionCard {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .clickable(onClick = onClick)
                .padding(15.dp)
        ) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = MistakeParser.typeLabel(mistake.questionType),
                    color = FlowCoralDeep,
                    fontSize = 9.sp,
                    fontWeight = FontWeight.SemiBold,
                    modifier = Modifier
                        .clip(CircleShape)
                        .background(FlowCoralSoft)
                        .padding(horizontal = 7.dp, vertical = 3.dp)
                )
                if (mistake.courseName.isNotBlank()) {
                    Spacer(Modifier.width(6.dp))
                    Text(mistake.courseName, color = FlowInkSecondary, fontSize = 9.sp)
                }
                Spacer(Modifier.weight(1f))
                if (mistake.reviewCount > 0) {
                    Text(
                        text = "自测 ${mistake.correctCount}/${mistake.reviewCount}",
                        color = FlowInkTertiary,
                        fontSize = 9.sp
                    )
                }
            }
            Spacer(Modifier.height(7.dp))
            Text(
                text = mistake.stem.ifBlank { "（仅图片错题）" },
                color = FlowInk,
                fontSize = 14.sp,
                lineHeight = 20.sp,
                fontWeight = FontWeight.Medium,
                maxLines = 3,
                overflow = TextOverflow.Ellipsis
            )
            if (mistake.imagePaths.isNotEmpty()) {
                Spacer(Modifier.height(6.dp))
                Text(
                    text = "含 ${mistake.imagePaths.size} 张题图",
                    color = FlowInkTertiary,
                    fontSize = 9.sp
                )
            }
            if (mistake.answer.isNotBlank()) {
                Spacer(Modifier.height(4.dp))
                Text(
                    text = "答案：${mistake.answer}",
                    color = FlowMintDeep,
                    fontSize = 10.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }
        }
    }
}

@Composable
fun MistakeDetailScreen(
    data: LumenData,
    mistakeId: String,
    onBack: () -> Unit,
    onSaveAnswer: (String, String) -> Unit,
    onReview: (Boolean) -> Unit,
    onDelete: () -> Unit
) {
    val mistake = data.mistakes.firstOrNull { it.id == mistakeId }
    if (mistake == null) {
        Column(Modifier.fillMaxSize().background(FlowBackground)) {
            DetailTopBar(title = "错题详情", onBack = onBack)
            Text("错题不存在", color = FlowInk, modifier = Modifier.padding(20.dp))
        }
        return
    }
    var answerDraft by remember(mistake.answer) { mutableStateOf(mistake.answer) }
    var given by remember(mistake.id) { mutableStateOf("") }
    var result by remember(mistake.id) { mutableStateOf<Boolean?>(null) }
    var explanation by remember(mistake.explanation) { mutableStateOf(mistake.explanation) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .background(FlowBackground)
    ) {
        DetailTopBar(
            title = MistakeParser.typeLabel(mistake.questionType),
            subtitle = mistake.courseName.ifBlank { "未绑定课程" },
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
            if (mistake.imagePaths.isNotEmpty()) {
                item {
                    SectionCard {
                        Column(Modifier.padding(12.dp)) {
                            LazyRow(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                items(mistake.imagePaths) { path ->
                                    val bitmap = remember(path) {
                                        MistakeImageProcessor.loadThumbnail(path, 900)
                                    }
                                    if (bitmap != null) {
                                        Image(
                                            bitmap = bitmap.asImageBitmap(),
                                            contentDescription = null,
                                            contentScale = ContentScale.Fit,
                                            modifier = Modifier
                                                .height(190.dp)
                                                .clip(RoundedCornerShape(10.dp))
                                                .background(FlowBackground)
                                        )
                                    }
                                }
                            }
                        }
                    }
                }
            }

            item {
                FormSection(title = "题目") {
                    Text(
                        text = mistake.stem.ifBlank { "（仅图片错题）" },
                        color = FlowInk,
                        fontSize = 14.sp,
                        lineHeight = 21.sp
                    )
                    if (mistake.options.isNotEmpty()) {
                        Spacer(Modifier.height(6.dp))
                        mistake.options.forEach { option ->
                            Text(
                                text = option,
                                color = FlowInkSecondary,
                                fontSize = 12.sp,
                                lineHeight = 19.sp
                            )
                        }
                    }
                }
            }

            item {
                FormSection(title = "快速自测", subtitle = "答完立即查看对错，并记录复习次数") {
                    when (mistake.questionType) {
                        "CHOICE" -> {
                            if (mistake.options.isEmpty()) {
                                FormTextField(
                                    label = "你的答案",
                                    value = given,
                                    onValueChange = { given = it },
                                    placeholder = "例如：A"
                                )
                            } else {
                                LazyRow(horizontalArrangement = Arrangement.spacedBy(6.dp)) {
                                    items(mistake.options) { option ->
                                        val letter = option.take(1).uppercase()
                                        ChoicePill(
                                            text = option,
                                            selected = given.uppercase().startsWith(letter),
                                            onClick = { given = letter }
                                        )
                                    }
                                }
                            }
                        }
                        "JUDGE" -> Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                            ChoicePill(
                                text = "正确",
                                selected = given == "正确",
                                onClick = { given = "正确" }
                            )
                            ChoicePill(
                                text = "错误",
                                selected = given == "错误",
                                onClick = { given = "错误" }
                            )
                        }
                        "FILL" -> FormTextField(
                            label = "你的答案",
                            value = given,
                            onValueChange = { given = it },
                            placeholder = "填写后提交"
                        )
                        else -> Text(
                            text = "这道题暂不支持自动自测，可先查看答案复习。",
                            color = FlowInkSecondary,
                            fontSize = 11.sp
                        )
                    }
                    Spacer(Modifier.height(6.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        if (mistake.questionType != "OTHER") {
                            Text(
                                text = "提交自测",
                                color = Color.White,
                                fontSize = 11.sp,
                                fontWeight = FontWeight.SemiBold,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(FlowAccent)
                                    .clickable {
                                        val correct = MistakeParser.isCorrect(
                                            mistake.questionType,
                                            mistake.answer,
                                            given
                                        )
                                        result = correct
                                        onReview(correct)
                                    }
                                    .padding(horizontal = 13.dp, vertical = 8.dp)
                            )
                        }
                        if (mistake.answer.isNotBlank()) {
                            Text(
                                text = "查看答案",
                                color = FlowAccentDeep,
                                fontSize = 10.sp,
                                modifier = Modifier
                                    .clip(CircleShape)
                                    .background(FlowAccentSoft)
                                    .clickable { result = null; given = mistake.answer }
                                    .padding(horizontal = 11.dp, vertical = 8.dp)
                            )
                        }
                    }
                    result?.let { correct ->
                        Text(
                            text = if (correct) "回答正确" else "还差一点，正确答案：${mistake.answer}",
                            color = if (correct) FlowMintDeep else FlowCoralDeep,
                            fontSize = 11.sp,
                            fontWeight = FontWeight.Medium
                        )
                    }
                    Text(
                        text = "自测记录：${mistake.reviewCount} 次，答对 ${mistake.correctCount} 次",
                        color = FlowInkTertiary,
                        fontSize = 9.sp
                    )
                }
            }

            item {
                FormSection(title = "答案与解析") {
                    FormTextField(
                        label = "正确答案",
                        value = answerDraft,
                        onValueChange = { answerDraft = it },
                        placeholder = "选择题填 A；判断题填 对/错；填空题填答案"
                    )
                    FormTextField(
                        label = "解析 / 易错点",
                        value = explanation,
                        onValueChange = { explanation = it },
                        placeholder = "复习时回看",
                        singleLine = false,
                        minLines = 2
                    )
                    Text(
                        text = "保存答案",
                        color = FlowAccentDeep,
                        fontSize = 11.sp,
                        fontWeight = FontWeight.SemiBold,
                        modifier = Modifier
                            .clip(CircleShape)
                            .background(FlowAccentSoft)
                            .clickable {
                                onSaveAnswer(answerDraft.trim(), explanation.trim())
                            }
                            .padding(horizontal = 13.dp, vertical = 8.dp)
                    )
                }
            }
        }
    }
}
