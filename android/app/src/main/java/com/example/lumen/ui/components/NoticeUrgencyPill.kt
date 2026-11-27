package com.example.lumen.ui.components

import androidx.compose.runtime.Composable
import androidx.compose.ui.Modifier
import com.example.lumen.domain.ScheduleEngine
import com.example.lumen.ui.theme.FlowAmberDeep
import com.example.lumen.ui.theme.FlowAmberSoft
import com.example.lumen.ui.theme.FlowCoralDeep
import com.example.lumen.ui.theme.FlowCoralSoft
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowBackground

@Composable
fun NoticeUrgencyPill(
    level: Int,
    modifier: Modifier = Modifier,
    showOrdinary: Boolean = false
) {
    val safeLevel = level.coerceIn(1, 3)
    if (safeLevel == 1 && !showOrdinary) return
    val label = ScheduleEngine.noticeUrgencyLabel(safeLevel)
    when (safeLevel) {
        1 -> AccentPill(
            text = label,
            modifier = modifier,
            contentColor = FlowInkSecondary,
            background = FlowBackground
        )
        2 -> AccentPill(
            text = label,
            modifier = modifier,
            contentColor = FlowAmberDeep,
            background = FlowAmberSoft
        )
        else -> AccentPill(
            text = label,
            modifier = modifier,
            contentColor = FlowCoralDeep,
            background = FlowCoralSoft
        )
    }
}
