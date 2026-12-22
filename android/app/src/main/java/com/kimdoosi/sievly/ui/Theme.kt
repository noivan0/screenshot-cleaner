package com.kimdoosi.sievly.ui

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Shapes
import androidx.compose.material3.Typography
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp

/**
 * Sievly 디자인 시스템 (DESIGN_SYSTEM.md) — iOS와 동일 색·타이포·간격.
 * 액센트 1개 예산(면적 10% 상한), 카드 radius 16, 썸네일 14, 버튼 높이 50.
 */
object SievlyColors {
    val accentLight = Color(0xFFC2410C)
    val accentDark = Color(0xFFF08A4B)
    val accentFill = Color(0xFFC2410C)
    val accentTintLight = Color(0xFFFFF3E8)
    val accentTintDark = Color(0x38C2410C)
    val inkLight = Color(0xFF1C1C1E)
    val secondaryLight = Color(0xFF636366)
    val secondaryDark = Color(0xFFAEAEB2)
    val backgroundLight = Color(0xFFF2F2F7)
    val cardLight = Color(0xFFFFFFFF)
    val cardDark = Color(0xFF1C1C1E)
    val destructiveLight = Color(0xFFD70015)
    val destructiveDark = Color(0xFFFF453A)
    val successLight = Color(0xFF248A3D)
    val successDark = Color(0xFF30D158)
    val separatorLight = Color(0x1F3C3C43)
    val separatorDark = Color(0x99545458)
}

private val LightScheme = lightColorScheme(
    primary = SievlyColors.accentLight,
    onPrimary = Color.White,
    primaryContainer = SievlyColors.accentTintLight,
    onPrimaryContainer = SievlyColors.accentLight,
    background = SievlyColors.backgroundLight,
    onBackground = SievlyColors.inkLight,
    surface = SievlyColors.cardLight,
    onSurface = SievlyColors.inkLight,
    surfaceVariant = SievlyColors.backgroundLight,
    onSurfaceVariant = SievlyColors.secondaryLight,
    outline = SievlyColors.separatorLight,
    outlineVariant = SievlyColors.separatorLight,
    error = SievlyColors.destructiveLight,
    onError = Color.White,
)

private val DarkScheme = darkColorScheme(
    primary = SievlyColors.accentDark,
    onPrimary = Color(0xFF1C1C1E),
    primaryContainer = SievlyColors.accentTintDark,
    onPrimaryContainer = SievlyColors.accentDark,
    background = Color.Black,
    onBackground = Color.White,
    surface = SievlyColors.cardDark,
    onSurface = Color.White,
    surfaceVariant = Color(0xFF2C2C2E),
    onSurfaceVariant = SievlyColors.secondaryDark,
    outline = SievlyColors.separatorDark,
    outlineVariant = SievlyColors.separatorDark,
    error = SievlyColors.destructiveDark,
    onError = Color.White,
)

/** HIG 텍스트 스타일 대응: largeTitle 34 / title 28 / title3 20 / headline 17 / body 17 / subheadline 15 / footnote 13 */
private val SievlyTypography = Typography(
    displaySmall = TextStyle(fontSize = 34.sp, fontWeight = FontWeight.Bold, lineHeight = 41.sp),
    headlineMedium = TextStyle(fontSize = 28.sp, fontWeight = FontWeight.Bold, lineHeight = 34.sp),
    titleLarge = TextStyle(fontSize = 20.sp, fontWeight = FontWeight.SemiBold, lineHeight = 25.sp),
    titleMedium = TextStyle(fontSize = 17.sp, fontWeight = FontWeight.SemiBold, lineHeight = 22.sp),
    bodyLarge = TextStyle(fontSize = 17.sp, lineHeight = 22.sp),
    bodyMedium = TextStyle(fontSize = 15.sp, lineHeight = 20.sp),
    bodySmall = TextStyle(fontSize = 13.sp, lineHeight = 18.sp),
    labelMedium = TextStyle(fontSize = 12.sp, fontWeight = FontWeight.SemiBold, lineHeight = 16.sp),
)

private val SievlyShapes = Shapes(
    small = RoundedCornerShape(8.dp),
    medium = RoundedCornerShape(14.dp),
    large = RoundedCornerShape(16.dp),
)

@Composable
fun SievlyTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (isSystemInDarkTheme()) DarkScheme else LightScheme,
        typography = SievlyTypography,
        shapes = SievlyShapes,
        content = content,
    )
}
