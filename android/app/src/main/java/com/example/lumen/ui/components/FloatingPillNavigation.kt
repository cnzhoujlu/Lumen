package com.example.lumen.ui.components

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.offset
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.BottomSheetDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.draw.shadow
import androidx.compose.ui.graphics.Brush
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.semantics.contentDescription
import androidx.compose.ui.semantics.semantics
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.example.lumen.R
import com.example.lumen.ui.theme.FlowAccent
import com.example.lumen.ui.theme.FlowAccentDeep
import com.example.lumen.ui.theme.FlowAccentSoft
import com.example.lumen.ui.theme.FlowDivider
import com.example.lumen.ui.theme.FlowHairline
import com.example.lumen.ui.theme.FlowInk
import com.example.lumen.ui.theme.FlowInkSecondary
import com.example.lumen.ui.theme.FlowInkTertiary
import com.example.lumen.ui.theme.FlowMintDeep
import com.example.lumen.ui.theme.FlowMintSoft
import com.example.lumen.ui.theme.FlowShadowAmbient
import com.example.lumen.ui.theme.FlowShadowSpot
import com.example.lumen.ui.theme.FlowSheetOption
import com.example.lumen.ui.theme.FlowSurface

enum class AddTarget(val title: String, val subtitle: String, val iconRes: Int) {
    ASSIGNMENT("新建作业", "添加任务、课程与截止时间", R.drawable.ic_assignment),
    OCR_ASSIGNMENT("截图识别作业", "从作业截图提取课程、DDL 与来源平台", R.drawable.ic_scan),
    EXAM("新建考试", "记录考试时间、考场与课程", R.drawable.ic_exam),
    SCHEDULE("新建日程", "安排一次性的学习或生活事项", R.drawable.ic_event)
}

@Composable
fun FloatingPillNavigation(
    modifier: Modifier = Modifier,
    selectedIndex: Int,
    onTabSelected: (Int) -> Unit,
    onAddClick: () -> Unit
) {
    Box(
        modifier = modifier
            .fillMaxWidth()
            .navigationBarsPadding()
            .padding(start = 20.dp, top = 0.dp, end = 20.dp, bottom = 16.dp)
            .height(84.dp)
    ) {
        Box(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(68.dp)
                .shadow(
                    elevation = 18.dp,
                    shape = CircleShape,
                    clip = false,
                    ambientColor = FlowShadowAmbient,
                    spotColor = FlowShadowSpot
                )
                .clip(CircleShape)
                .background(FlowSurface)
                .border(1.dp, Color(0xFFF1F3F7), CircleShape)
        )

        Row(
            modifier = Modifier
                .align(Alignment.BottomCenter)
                .fillMaxWidth()
                .height(68.dp)
                .padding(horizontal = 6.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            NavigationTab(
                modifier = Modifier.weight(1f),
                iconRes = R.drawable.ic_home,
                label = "概览",
                selected = selectedIndex == 0,
                onClick = { onTabSelected(0) }
            )
            NavigationTab(
                modifier = Modifier.weight(1f),
                iconRes = R.drawable.ic_timeline,
                label = "时间线",
                selected = selectedIndex == 1,
                onClick = { onTabSelected(1) }
            )
            Box(
                modifier = Modifier
                    .weight(1f)
                    .fillMaxHeight(),
                contentAlignment = Alignment.TopCenter
            ) {
                AddButton(
                    modifier = Modifier.offset(y = (-8).dp),
                    onClick = onAddClick
                )
            }
            NavigationTab(
                modifier = Modifier.weight(1f),
                iconRes = R.drawable.ic_category,
                label = "工具",
                selected = selectedIndex == 2,
                onClick = { onTabSelected(2) }
            )
            NavigationTab(
                modifier = Modifier.weight(1f),
                iconRes = R.drawable.ic_settings,
                label = "设置",
                selected = selectedIndex == 3,
                onClick = { onTabSelected(3) }
            )
        }
    }
}

@Composable
private fun NavigationTab(
    modifier: Modifier,
    iconRes: Int,
    label: String,
    selected: Boolean,
    onClick: () -> Unit
) {
    val contentColor = if (selected) FlowAccentDeep else FlowInkTertiary
    Column(
        modifier = modifier
            .height(56.dp)
            .clip(RoundedCornerShape(16.dp))
            .clickable(role = Role.Tab, onClick = onClick)
            .padding(vertical = 4.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Box(
            modifier = Modifier
                .size(28.dp)
                .background(
                    color = if (selected) FlowAccentSoft else Color.Transparent,
                    shape = RoundedCornerShape(9.dp)
                ),
            contentAlignment = Alignment.Center
        ) {
            Icon(
                painter = painterResource(iconRes),
                contentDescription = label,
                tint = contentColor,
                modifier = Modifier.size(19.dp)
            )
        }
        Spacer(Modifier.height(2.dp))
        Text(
            text = label,
            color = contentColor,
            fontSize = 9.5.sp,
            lineHeight = 13.sp,
            fontWeight = if (selected) FontWeight.SemiBold else FontWeight.Medium,
            maxLines = 1
        )
    }
}

@Composable
private fun AddButton(modifier: Modifier = Modifier, onClick: () -> Unit) {
    Box(
        modifier = modifier
            .size(54.dp)
            .shadow(
                elevation = 12.dp,
                shape = CircleShape,
                clip = false,
                ambientColor = FlowAccent.copy(alpha = 0.28f),
                spotColor = FlowAccent.copy(alpha = 0.22f)
            )
            .clip(CircleShape)
            .background(
                Brush.linearGradient(
                    listOf(Color(0xFF5A8BFF), FlowAccent)
                )
            )
            .border(1.dp, Color.White.copy(alpha = 0.32f), CircleShape)
            .clickable(role = Role.Button, onClick = onClick)
            .semantics { contentDescription = "新建" },
        contentAlignment = Alignment.Center
    ) {
        Icon(
            painter = painterResource(R.drawable.ic_add),
            contentDescription = null,
            tint = Color.White,
            modifier = Modifier.size(25.dp)
        )
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AddItemSheet(
    onDismiss: () -> Unit,
    onSelect: (AddTarget) -> Unit
) {
    val sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = sheetState,
        containerColor = FlowSurface,
        shape = RoundedCornerShape(topStart = 28.dp, topEnd = 28.dp),
        dragHandle = { BottomSheetDefaults.DragHandle(color = FlowHairline) },
        scrimColor = Color(0x66101722)
    ) {
        Column(
            modifier = Modifier
                .fillMaxWidth()
                .navigationBarsPadding()
                .padding(start = 20.dp, end = 20.dp, bottom = 16.dp)
        ) {
            Row(
                modifier = Modifier.fillMaxWidth(),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Column(Modifier.weight(1f)) {
                    Text(
                        text = "快速添加",
                        color = FlowInk,
                        fontSize = 20.sp,
                        lineHeight = 26.sp,
                        fontWeight = FontWeight.Bold
                    )
                    Spacer(Modifier.height(4.dp))
                    Text(
                        text = "把下一件重要的事放进你的时间流",
                        color = FlowInkSecondary,
                        fontSize = 12.sp,
                        lineHeight = 17.sp
                    )
                }
                Text(
                    text = "取消",
                    color = FlowAccentDeep,
                    fontSize = 12.sp,
                    lineHeight = 16.sp,
                    fontWeight = FontWeight.Medium,
                    modifier = Modifier
                        .clip(RoundedCornerShape(8.dp))
                        .clickable(role = Role.Button, onClick = onDismiss)
                        .padding(horizontal = 8.dp, vertical = 8.dp)
                )
            }

            Spacer(Modifier.height(18.dp))
            AddTarget.entries.forEachIndexed { index, target ->
                val accent = if (target == AddTarget.EXAM) FlowMintDeep else FlowAccentDeep
                val soft = if (target == AddTarget.EXAM) FlowMintSoft else FlowAccentSoft
                Surface(
                    onClick = { onSelect(target) },
                    modifier = Modifier.fillMaxWidth(),
                    shape = RoundedCornerShape(16.dp),
                    color = FlowSheetOption,
                    border = BorderStroke(1.dp, FlowDivider)
                ) {
                    Row(
                        modifier = Modifier.padding(horizontal = 14.dp, vertical = 13.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Box(
                            modifier = Modifier
                                .size(42.dp)
                                .background(soft, RoundedCornerShape(13.dp)),
                            contentAlignment = Alignment.Center
                        ) {
                            Icon(
                                painter = painterResource(target.iconRes),
                                contentDescription = null,
                                tint = accent,
                                modifier = Modifier.size(21.dp)
                            )
                        }
                        Spacer(Modifier.width(12.dp))
                        Column(Modifier.weight(1f)) {
                            Text(
                                text = target.title,
                                color = FlowInk,
                                fontSize = 15.sp,
                                lineHeight = 20.sp,
                                fontWeight = FontWeight.SemiBold
                            )
                            Spacer(Modifier.height(3.dp))
                            Text(
                                text = target.subtitle,
                                color = FlowInkSecondary,
                                fontSize = 11.5.sp,
                                lineHeight = 16.sp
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
                if (index != AddTarget.entries.lastIndex) {
                    Spacer(Modifier.height(10.dp))
                }
            }
        }
    }
}
