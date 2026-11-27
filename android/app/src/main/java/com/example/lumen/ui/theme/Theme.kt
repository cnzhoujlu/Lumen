package com.example.lumen.ui.theme

import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

private val FlowLightColorScheme = lightColorScheme(
    primary = FlowAccent,
    onPrimary = Color.White,
    primaryContainer = FlowAccentSoft,
    onPrimaryContainer = FlowAccentDeep,
    secondary = FlowMint,
    onSecondary = Color.White,
    secondaryContainer = FlowMintSoft,
    onSecondaryContainer = FlowMintDeep,
    tertiary = FlowAccentDeep,
    onTertiary = Color.White,
    background = FlowBackground,
    onBackground = FlowInk,
    surface = FlowSurface,
    onSurface = FlowInk,
    surfaceVariant = FlowSheetOption,
    onSurfaceVariant = FlowInkSecondary,
    outline = FlowHairline,
    outlineVariant = FlowDivider,
    error = Color(0xFFBA1A1A),
    onError = Color.White
)

private val FlowShapes = Shapes(
    extraSmall = RoundedCornerShape(8.dp),
    small = RoundedCornerShape(12.dp),
    medium = RoundedCornerShape(20.dp),
    large = RoundedCornerShape(28.dp),
    extraLarge = RoundedCornerShape(32.dp)
)

@Composable
fun LumenTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = FlowLightColorScheme,
        typography = Typography,
        shapes = FlowShapes,
        content = content
    )
}
