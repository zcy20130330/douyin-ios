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

private val Purple = Color(0xFF6D4AFF)
private val PurpleDark = Color(0xFFC9BCFF)

private val LightColors = lightColorScheme(
    primary = Purple,
    onPrimary = Color.White,
    primaryContainer = Color(0xFFE8E0FF),
    onPrimaryContainer = Color(0xFF21005D),
    secondary = Color(0xFF625B71),
    secondaryContainer = Color(0xFFEAE0FF),
    background = Color(0xFFF6F5FA),
    surface = Color.White,
    surfaceVariant = Color(0xFFF2F1F7),
    onSurfaceVariant = Color(0xFF5D5A66),
    outline = Color(0xFFD5D3DD)
)

/**
 * 深色方案：使用 Material 3 深色色调阶梯（surfaceContainerLowest → Highest），
 * 压低纯黑与高饱和紫色，提升卡片、弹层、输入框与消息气泡的层次和文字对比度。
 */
private val DarkColors = darkColorScheme(
    primary = PurpleDark,
    onPrimary = Color(0xFF2B1A63),
    primaryContainer = Color(0xFF433187),
    onPrimaryContainer = Color(0xFFE9DFFF),
    secondary = Color(0xFFCBC2DB),
    onSecondary = Color(0xFF332D41),
    secondaryContainer = Color(0xFF4A4359),
    onSecondaryContainer = Color(0xFFE8DFF5),
    tertiary = Color(0xFFE5B9D5),
    onTertiary = Color(0xFF44263B),
    tertiaryContainer = Color(0xFF5C3C52),
    onTertiaryContainer = Color(0xFFFFD8EC),
    error = Color(0xFFFFB4AB),
    onError = Color(0xFF690005),
    errorContainer = Color(0xFF93000A),
    onErrorContainer = Color(0xFFFFDAD6),
    background = Color(0xFF101014),
    onBackground = Color(0xFFE7E1EC),
    surface = Color(0xFF17161D),
    onSurface = Color(0xFFE7E1EC),
    surfaceVariant = Color(0xFF35323E),
    onSurfaceVariant = Color(0xFFCAC4D4),
    outline = Color(0xFF938F9E),
    outlineVariant = Color(0xFF45424E),
    inverseSurface = Color(0xFFE7E1EC),
    inverseOnSurface = Color(0xFF312F36),
    inversePrimary = Purple,
    surfaceDim = Color(0xFF101014),
    surfaceBright = Color(0xFF36343F),
    surfaceContainerLowest = Color(0xFF0B0A0F),
    surfaceContainerLow = Color(0xFF1B1A21),
    surfaceContainer = Color(0xFF201F27),
    surfaceContainerHigh = Color(0xFF292832),
    surfaceContainerHighest = Color(0xFF34323D),
    scrim = Color(0xFF000000)
)

/**
 * Material 3 主题：默认使用青岚品牌配色（浅色/深色两套），
 * 需要跟随系统壁纸动态取色时可显式传入 dynamicColor = true（Android 12+）。
 */
@Composable
fun QinglanTheme(
    dynamicColor: Boolean = false,
    content: @Composable () -> Unit
) {
    val dark = isSystemInDarkTheme()
    val context = LocalContext.current
    val colorScheme = when {
        dynamicColor && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S ->
            if (dark) dynamicDarkColorScheme(context) else dynamicLightColorScheme(context)
        dark -> DarkColors
        else -> LightColors
    }
    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}