package com.qinglan.chat.ui.theme

import android.os.Build
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.dynamicDarkColorScheme
import androidx.compose.material3.dynamicLightColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext

private val Blue = Color(0xFF1565C0)
private val BlueDark = Color(0xFFA6C8FF)

/** 回退浅色方案：系统不支持动态取色时使用的蓝色主题。 */
private val LightFallbackColors = lightColorScheme(
    primary = Blue,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFD6E3FF),
    onPrimaryContainer = Color(0xFF001B3D),
    secondary = Color(0xFF565E71),
    onSecondary = Color.White,
    secondaryContainer = Color(0xFFDAE2F9),
    onSecondaryContainer = Color(0xFF131C2B),
    tertiary = Color(0xFF00639B),
    onTertiary = Color.White,
    tertiaryContainer = Color(0xFFCDE5FF),
    onTertiaryContainer = Color(0xFF001D33),
    background = Color(0xFFF7F9FF),
    onBackground = Color(0xFF181C20),
    surface = Color.White,
    onSurface = Color(0xFF181C20),
    surfaceVariant = Color(0xFFE0E2EC),
    onSurfaceVariant = Color(0xFF44474E),
    outline = Color(0xFF74777F),
    outlineVariant = Color(0xFFC4C6D0),
    inverseSurface = Color(0xFF2D3136),
    inverseOnSurface = Color(0xFFEFF1F7),
    inversePrimary = BlueDark,
    surfaceDim = Color(0xFFD8DAE0),
    surfaceBright = Color(0xFFF7F9FF),
    surfaceContainerLowest = Color.White,
    surfaceContainerLow = Color(0xFFF1F4FA),
    surfaceContainer = Color(0xFFEBEEF4),
    surfaceContainerHigh = Color(0xFFE5E8EE),
    surfaceContainerHighest = Color(0xFFDFE3E9),
    scrim = Color(0xFF000000)
)

/** 回退深色方案：系统不支持动态取色时使用的蓝色深色主题。 */
private val DarkFallbackColors = darkColorScheme(
    primary = BlueDark,
    onPrimary = Color(0xFF00315F),
    primaryContainer = Color(0xFF004781),
    onPrimaryContainer = Color(0xFFD4E3FF),
    secondary = Color(0xFFBFC6DC),
    onSecondary = Color(0xFF293041),
    secondaryContainer = Color(0xFF3F4759),
    onSecondaryContainer = Color(0xFFDBE2F9),
    tertiary = Color(0xFF8FCDFF),
    onTertiary = Color(0xFF003353),
    tertiaryContainer = Color(0xFF004B75),
    onTertiaryContainer = Color(0xFFCDE5FF),
    error = Color(0xFFFFB4AB),
    onError = Color(0xFF690005),
    errorContainer = Color(0xFF93000A),
    onErrorContainer = Color(0xFFFFDAD6),
    background = Color(0xFF0F141A),
    onBackground = Color(0xFFDFE3EA),
    surface = Color(0xFF141A21),
    onSurface = Color(0xFFDFE3EA),
    surfaceVariant = Color(0xFF42474F),
    onSurfaceVariant = Color(0xFFC2C7D0),
    outline = Color(0xFF8C919A),
    outlineVariant = Color(0xFF42474F),
    inverseSurface = Color(0xFFDFE3EA),
    inverseOnSurface = Color(0xFF2D3136),
    inversePrimary = Blue,
    surfaceDim = Color(0xFF0F141A),
    surfaceBright = Color(0xFF363B42),
    surfaceContainerLowest = Color(0xFF0A0E13),
    surfaceContainerLow = Color(0xFF181D23),
    surfaceContainer = Color(0xFF1C2127),
    surfaceContainerHigh = Color(0xFF262B32),
    surfaceContainerHighest = Color(0xFF31363D),
    scrim = Color(0xFF000000)
)

/**
 * Material 3 主题：Android 12+ 优先使用系统动态取色（Material You），
 * 系统不支持时回退到蓝色主题；需要固定蓝色时可显式传入 dynamicColor = false。
 */
@Composable
fun QinglanTheme(
    dynamicColor: Boolean = true,
    content: @Composable () -> Unit
) {
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val colorScheme = when {
        dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
            if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> DarkFallbackColors
        else -> LightFallbackColors
    }
    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}