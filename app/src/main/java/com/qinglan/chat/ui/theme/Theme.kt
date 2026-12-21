package com.qinglan.chat.ui.theme

import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.darkColorScheme
import androidx.compose.material3.lightColorScheme
import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color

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

@Composable
fun QinglanTheme(content: @Composable () -> Unit) {
    MaterialTheme(
        colorScheme = if (isSystemInDarkTheme()) DarkColors else LightColors,
        content = content
    )
}