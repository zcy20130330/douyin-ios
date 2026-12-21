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
private val PurpleDark = Color(0xFFB9A8FF)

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

private val DarkColors = darkColorScheme(
    primary = PurpleDark,
    onPrimary = Color(0xFF2A1A66),
    primaryContainer = Color(0xFF49358C),
    onPrimaryContainer = Color(0xFFE8E0FF),
    background = Color(0xFF121116),
    surface = Color(0xFF1B1A21),
    surfaceVariant = Color(0xFF26242E),
    onSurfaceVariant = Color(0xFFC8C4D0),
    outline = Color(0xFF46434F)
)

/**
 * Material 3 主题：Android 12+ 默认跟随系统动态取色（Material You），
 * 低版本或关闭动态取色时回退到青岚紫色品牌色。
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
        dark -> DarkColors
        else -> LightColors
    }
    MaterialTheme(
        colorScheme = colorScheme,
        content = content
    )
}