package com.example.lumen.ui.theme

import androidx.compose.ui.graphics.Color

// Core neutral palette
val FlowBackground = Color(0xFFF8F9FA)
val FlowSurface = Color(0xFFFFFFFF)
val FlowInk = Color(0xFF1A1A1A)
val FlowInkSecondary = Color(0xFF757575)
val FlowInkTertiary = Color(0xFF9AA0AA)
val FlowDivider = Color(0xFFF0F2F6)
val FlowHairline = Color(0xFFE8EBF0)
val FlowSheetOption = Color(0xFFF7F9FC)

// Accent palette
val FlowAccent = Color(0xFF2F6BFF)
val FlowAccentDeep = Color(0xFF1D4ED8)
val FlowAccentSoft = Color(0xFFEDF3FF)

// Secondary accent for exams and calm states
val FlowMint = Color(0xFF16B89A)
val FlowMintDeep = Color(0xFF0B8F7A)
val FlowMintSoft = Color(0xFFE8F8F4)

// Timeline / urgency accents
val FlowCoral = Color(0xFFF05A5A)
val FlowCoralDeep = Color(0xFFC93737)
val FlowCoralSoft = Color(0xFFFFEEEE)
val FlowAmber = Color(0xFFE99A23)
val FlowAmberDeep = Color(0xFFA96500)
val FlowAmberSoft = Color(0xFFFFF5E4)
val FlowViolet = Color(0xFF7C6BF2)
val FlowVioletDeep = Color(0xFF5747C9)
val FlowVioletSoft = Color(0xFFF0EEFF)

fun courseAccent(key: String): CourseAccent = when (key) {
    "mint" -> CourseAccent(FlowMint, FlowMintDeep, FlowMintSoft)
    "amber" -> CourseAccent(FlowAmber, FlowAmberDeep, FlowAmberSoft)
    "violet" -> CourseAccent(FlowViolet, FlowVioletDeep, FlowVioletSoft)
    else -> CourseAccent(FlowAccent, FlowAccentDeep, FlowAccentSoft)
}

data class CourseAccent(
    val main: Color,
    val deep: Color,
    val soft: Color
)


// Intentional, low-alpha shadows instead of harsh black elevation
val FlowShadowAmbient = Color(0x121A2233)
val FlowShadowSpot = Color(0x0D1A2233)
