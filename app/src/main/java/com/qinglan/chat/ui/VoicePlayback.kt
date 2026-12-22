package com.qinglan.chat.ui

import android.media.MediaPlayer
import android.widget.Toast
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Pause
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.runtime.DisposableEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ApiClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File
import kotlin.math.roundToInt

private object VoicePlaybackRegistry {
    var stopCurrent: (() -> Unit)? = null

    fun stop() {
        try {
            stopCurrent?.invoke()
        } catch (_: Exception) {
        }
    }
}

/**
 * 语音播放内容：点击后调用 212 relay 的 get_record 转成 WAV 并缓存到应用私有目录，
 * 使用系统 MediaPlayer 本地播放（QQ 原始语音为 SILK 编码，系统无法直接播放）。
 */
@OptIn(ExperimentalFoundationApi::class)
@Composable
fun VoicePlayContent(
    file: String?,
    url: String?,
    foreground: Color,
    modifier: Modifier = Modifier,
    onLongPress: (() -> Unit)? = null
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var loading by remember(file, url) { mutableStateOf(false) }
    var playing by remember(file, url) { mutableStateOf(false) }
    var durationMs by remember(file, url) { mutableLongStateOf(0L) }
    var player by remember(file, url) { mutableStateOf<MediaPlayer?>(null) }
    var ownsRegistry by remember(file, url) { mutableStateOf(false) }

    DisposableEffect(file, url) {
        onDispose {
            if (ownsRegistry) {
                VoicePlaybackRegistry.stopCurrent = null
                ownsRegistry = false
            }
            try {
                player?.release()
            } catch (_: Exception) {
            }
            player = null
            playing = false
        }
    }

    val toggle: () -> Unit = {
        val current = player
        if (loading) {
            // 正在转码下载，忽略重复点击
        } else if (current != null) {
            if (playing) {
                try {
                    current.pause()
                } catch (_: Exception) {
                }
                playing = false
            } else {
                VoicePlaybackRegistry.stop()
                try {
                    current.start()
                    playing = true
                    ownsRegistry = true
                    VoicePlaybackRegistry.stopCurrent = {
                        if (playing) {
                            try {
                                current.pause()
                            } catch (_: Exception) {
                            }
                            playing = false
                        }
                    }
                } catch (_: Exception) {
                    Toast.makeText(context, "语音播放失败", Toast.LENGTH_SHORT).show()
                }
            }
        } else if (file.isNullOrBlank() && url.isNullOrBlank()) {
            Toast.makeText(context, "语音地址不可用", Toast.LENGTH_SHORT).show()
        } else {
            loading = true
            scope.launch {
                try {
                    val wavFile = withContext(Dispatchers.IO) {
                        val key = Integer.toHexString((file ?: url ?: "").hashCode())
                        val target = File(context.cacheDir, "voice_$key.wav")
                        if (!target.exists() || target.length() <= 0L) {
                            val bytes = ApiClient.recordAudio(file, url)
                            if (bytes == null || bytes.isEmpty()) throw IllegalStateException("转码失败")
                            target.writeBytes(bytes)
                        }
                        target
                    }
                    val mp = MediaPlayer()
                    mp.setDataSource(wavFile.absolutePath)
                    mp.prepare()
                    durationMs = mp.duration.toLong().coerceAtLeast(0L)
                    mp.setOnCompletionListener {
                        playing = false
                        try {
                            it.seekTo(0)
                        } catch (_: Exception) {
                        }
                    }
                    player = mp
                    VoicePlaybackRegistry.stop()
                    mp.start()
                    playing = true
                    ownsRegistry = true
                    VoicePlaybackRegistry.stopCurrent = {
                        if (playing) {
                            try {
                                mp.pause()
                            } catch (_: Exception) {
                            }
                            playing = false
                        }
                    }
                } catch (_: Exception) {
                    Toast.makeText(context, "语音加载失败，请稍后重试", Toast.LENGTH_SHORT).show()
                } finally {
                    loading = false
                }
            }
        }
    }

    val label = when {
        loading -> "加载中…"
        durationMs > 0L -> "${(durationMs / 1000.0).roundToInt().coerceAtLeast(1)}″"
        else -> "语音"
    }

    Row(
        modifier = modifier.combinedClickable(
            onClick = toggle,
            onLongClick = { onLongPress?.invoke() }
        ),
        verticalAlignment = Alignment.CenterVertically
    ) {
        if (loading) {
            CircularProgressIndicator(
                modifier = Modifier.size(18.dp),
                strokeWidth = 2.dp,
                color = foreground
            )
        } else {
            Icon(
                if (playing) Icons.Filled.Pause else Icons.Filled.PlayArrow,
                contentDescription = if (playing) "暂停语音" else "播放语音",
                tint = foreground,
                modifier = Modifier.size(20.dp)
            )
        }
        Spacer(Modifier.width(5.dp))
        Text(text = label, color = foreground, fontSize = 14.sp)
    }
}