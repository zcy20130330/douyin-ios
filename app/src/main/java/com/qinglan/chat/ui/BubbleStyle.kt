package com.qinglan.chat.ui

import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.isSystemInDarkTheme
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Surface
import androidx.compose.runtime.Composable
import androidx.compose.runtime.Immutable
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.unit.dp

/** 所有消息气泡统一使用 18dp 四边圆角。 */
internal val MessageBubbleShape = RoundedCornerShape(18.dp)

@Immutable
internal data class MessageBubbleColors(
    val background: Color,
    val foreground: Color,
    val secondary: Color
)

/** 普通 / 文件 / 语音 / 转发 / 卡片 / 视频气泡共用的配色规则。 */
@Composable
internal fun messageBubbleColors(mine: Boolean): MessageBubbleColors {
    val scheme = MaterialTheme.colorScheme
    val background = when {
        mine -> scheme.primary
        isSystemInDarkTheme() -> scheme.surfaceContainerHigh
        else -> scheme.surface
    }
    val foreground = if (mine) scheme.onPrimary else scheme.onSurface
    val secondary = if (mine) scheme.onPrimary.copy(alpha = 0.76f) else scheme.onSurfaceVariant
    return MessageBubbleColors(background, foreground, secondary)
}

/** 消息气泡统一外壳：圆角、底色、描边、阴影都在这里，避免每个气泡各自复制一份。 */
@Composable
internal fun MessageBubbleSurface(
    mine: Boolean,
    modifier: Modifier = Modifier,
    content: @Composable () -> Unit
) {
    Surface(
        shape = MessageBubbleShape,
        color = messageBubbleColors(mine).background,
        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
        shadowElevation = if (mine) 0.dp else 0.5.dp,
        modifier = modifier,
        content = content
    )
}