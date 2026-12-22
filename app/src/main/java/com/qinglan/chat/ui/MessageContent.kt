package com.qinglan.chat.ui

import android.content.ActivityNotFoundException
import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.core.content.FileProvider
import androidx.compose.foundation.BorderStroke
import androidx.compose.foundation.ExperimentalFoundationApi
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.combinedClickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.layout.widthIn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.InlineTextContent
import androidx.compose.foundation.text.appendInlineContent
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.BrokenImage
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.PlayArrow
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.VerticalAlignTop
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.LinkAnnotation
import androidx.compose.ui.text.Placeholder
import androidx.compose.ui.text.PlaceholderVerticalAlign
import androidx.compose.ui.text.SpanStyle
import androidx.compose.ui.text.TextLinkStyles
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.buildAnnotatedString
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.withLink
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.TextUnit
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import coil.compose.SubcomposeAsyncImage
import com.qinglan.chat.data.ApiClient
import com.qinglan.chat.data.ChatMessage
import com.qinglan.chat.data.HttpClient
import com.qinglan.chat.data.MessageSegment
import com.qinglan.chat.data.QQCard
import com.qinglan.chat.data.QQContactCard
import com.qinglan.chat.data.QQFace
import com.qinglan.chat.data.QQFaceCatalog
import com.qinglan.chat.data.QQMarkdownCard
import com.qinglan.chat.data.QQTextResolver
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import java.io.File

enum class MessageRunPosition { SINGLE, FIRST, MIDDLE, LAST }

// MARK: - QQ 小黄脸

internal val MessageBubbleShape = RoundedCornerShape(18.dp)

@Composable
fun QQFaceImage(name: String, size: Dp, modifier: Modifier = Modifier) {
    val face = QQFaceCatalog.faceByName(name) ?: return
    AsyncImage(
        model = QQFaceCatalog.imageUrl(face.em),
        contentDescription = "[$name]",
        contentScale = ContentScale.Fit,
        modifier = modifier.size(size)
    )
}

private data class FaceToken(val start: Int, val end: Int, val face: QQFace)

private fun findFaceTokens(text: String): List<FaceToken> {
    val out = ArrayList<FaceToken>()
    val regex = Regex("\\[([^\\[\\]]{1,12})]")
    regex.findAll(text).forEach { m ->
        val face = QQFaceCatalog.faceByName(m.groupValues[1])
        if (face != null) out.add(FaceToken(m.range.first, m.range.last, face))
    }
    return out
}

private val URL_REGEX = Regex("https?://[^\\s\\u4e00-\\u9fff<>\"']+")
private const val URL_TRAILING = ".,!?)];:'\"，。！？）】；：、"

/** 把纯文本里的 http(s) 链接做成 Material 3 可点击链接（点击由系统浏览器打开）。 */
private fun AnnotatedString.Builder.appendTextWithLinks(text: String, linkColor: Color) {
    if (text.isEmpty()) return
    var cursor = 0
    URL_REGEX.findAll(text).forEach { m ->
        if (m.range.first > cursor) append(text.substring(cursor, m.range.first))
        val raw = m.value
        val trimmed = raw.trimEnd(*URL_TRAILING.toCharArray())
        if (trimmed.isNotEmpty()) {
            withLink(
                LinkAnnotation.Url(
                    url = trimmed,
                    styles = TextLinkStyles(
                        style = SpanStyle(color = linkColor, textDecoration = TextDecoration.Underline)
                    )
                )
            ) { append(trimmed) }
            val trailing = raw.substring(trimmed.length)
            if (trailing.isNotEmpty()) append(trailing)
        } else {
            append(raw)
        }
        cursor = m.range.last + 1
    }
    if (cursor < text.length) append(text.substring(cursor))
}

@Composable
fun QQFaceText(
    text: String,
    modifier: Modifier = Modifier,
    fontSize: TextUnit = 16.sp,
    color: Color = Color.Unspecified,
    maxLines: Int = Int.MAX_VALUE
) {
    val tokens = remember(text) { findFaceTokens(text) }
    val linkColor = MaterialTheme.colorScheme.primary
    val inline = HashMap<String, InlineTextContent>()
    val annotated = buildAnnotatedString {
        var cursor = 0
        tokens.forEachIndexed { idx, token ->
            if (token.start > cursor) appendTextWithLinks(text.substring(cursor, token.start), linkColor)
            val id = "qqface_${idx}_${token.face.id}"
            inline[id] = InlineTextContent(
                Placeholder(
                    width = 19.sp,
                    height = 19.sp,
                    placeholderVerticalAlign = PlaceholderVerticalAlign.Center
                )
            ) {
                AsyncImage(
                    model = QQFaceCatalog.imageUrl(token.face.em),
                    contentDescription = "[${token.face.name}]",
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize()
                )
            }
            appendInlineContent(id, "[${token.face.name}]")
            cursor = token.end + 1
        }
        if (cursor < text.length) appendTextWithLinks(text.substring(cursor), linkColor)
    }
    Text(
        text = annotated,
        inlineContent = inline,
        modifier = modifier,
        fontSize = fontSize,
        color = color,
        lineHeight = fontSize * 1.38f,
        maxLines = maxLines,
        overflow = TextOverflow.Ellipsis
    )
}

// MARK: - 消息气泡

@OptIn(ExperimentalFoundationApi::class)
@Composable
fun MessageRow(
    msg: ChatMessage,
    meId: Long,
    isGroup: Boolean,
    state: UiState,
    onLongPress: () -> Unit,
    onImageClick: (String) -> Unit,
    onOpenTarget: (com.qinglan.chat.data.ChatTarget) -> Unit,
    onTapQuote: (ChatMessage) -> Unit = {},
    onOpenForward: (String) -> Unit = {},
    runPosition: MessageRunPosition = MessageRunPosition.SINGLE,
    compactTop: Boolean = false
) {
    val mine = msg.isSelf(meId)
    val isIncomingGroup = isGroup && !mine
    val isRunStart = runPosition == MessageRunPosition.SINGLE || runPosition == MessageRunPosition.FIRST
    val resolvedDisplay = remember(msg.displayText, state.groupMembers, state.friends, state.me) {
        QQTextResolver.resolveDisplayText(msg, state)
    }
    val context = LocalContext.current
    val avatarSize = 36.dp
    Row(
        modifier = Modifier.fillMaxWidth().padding(
            start = 10.dp,
            end = 10.dp,
            top = if (compactTop) 1.dp else 5.dp,
            bottom = 2.dp
        ),
        horizontalArrangement = if (mine) Arrangement.End else Arrangement.Start,
        verticalAlignment = Alignment.Top
    ) {
        if (isIncomingGroup) {
            if (isRunStart) {
                Avatar(msg.senderAvatar, msg.senderName, avatarSize)
            } else {
                Spacer(Modifier.width(avatarSize))
            }
            Spacer(Modifier.width(8.dp))
        }
        Column(
            horizontalAlignment = if (mine) Alignment.End else Alignment.Start,
            modifier = Modifier.widthIn(max = 300.dp)
        ) {
            if (isIncomingGroup && isRunStart) {
                Text(
                    text = msg.senderName,
                    fontSize = 11.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(start = 4.dp, bottom = 2.dp),
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis
                )
            }

            val sticker = msg.isStickerImage
            val imageUrl = msg.imageUrl
            val contact = msg.contactCard
            val card = msg.card
            val md = msg.markdownCard
            val videoUrl = msg.videoUrl
            val fileSeg = msg.fileSegment
            val recordSeg = msg.recordSegment
            val forwardId = msg.forwardId

            when {
                sticker && imageUrl != null -> {
                    SubcomposeAsyncImage(
                        model = imageUrl,
                        contentDescription = "表情",
                        contentScale = ContentScale.Fit,
                        loading = {
                            Box(Modifier.size(90.dp), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator(Modifier.size(22.dp), strokeWidth = 2.dp)
                            }
                        },
                        error = {
                            Box(
                                Modifier.size(64.dp).clip(MessageBubbleShape)
                                    .background(MaterialTheme.colorScheme.surfaceContainerHigh),
                                contentAlignment = Alignment.Center
                            ) {
                                Icon(
                                    Icons.Filled.BrokenImage,
                                    contentDescription = "表情加载失败",
                                    tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                    modifier = Modifier.size(24.dp)
                                )
                            }
                        },
                        modifier = Modifier
                            .widthIn(max = 150.dp)
                            .heightIn(max = 150.dp)
                            .clip(MessageBubbleShape)
                            .combinedClickable(onClick = { onImageClick(imageUrl) }, onLongClick = onLongPress)
                    )
                }
                contact != null -> {
                    ContactCardBubble(
                        contact = contact,
                        state = state,
                        onLongPress = onLongPress,
                        onOpen = {
                            val target = if (contact.isGroup) {
                                contact.id.toLongOrNull()?.let {
                                    com.qinglan.chat.data.ChatTarget(com.qinglan.chat.data.TargetKind.GROUP, it)
                                }
                            } else {
                                contact.id.toLongOrNull()?.let {
                                    com.qinglan.chat.data.ChatTarget(com.qinglan.chat.data.TargetKind.FRIEND, it)
                                }
                            }
                            if (target != null) {
                                onOpenTarget(target)
                            } else {
                                Toast.makeText(context, "名片：${contact.id}", Toast.LENGTH_SHORT).show()
                            }
                        }
                    )
                }
                card != null -> {
                    CardBubble(card = card, mine = mine, onLongPress = onLongPress)
                }
                md != null -> {
                    MarkdownBubble(md = md, onLongPress = onLongPress)
                }
                forwardId != null -> {
                    ForwardBubble(
                        mine = mine,
                        onLongPress = onLongPress,
                        onClick = { onOpenForward(forwardId) }
                    )
                }
                recordSeg != null -> {
                    val shape = MessageBubbleShape
                    val bg = if (mine) MaterialTheme.colorScheme.primary
                        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
                        else MaterialTheme.colorScheme.surface
                    val fg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
                    Surface(
                        shape = shape,
                        color = bg,
                        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
                        shadowElevation = if (mine) 0.dp else 0.5.dp
                    ) {
                        VoicePlayContent(
                            file = recordSeg.str("file"),
                            url = msg.recordUrl,
                            foreground = fg,
                            onLongPress = onLongPress,
                            modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp)
                        )
                    }
                }
                imageUrl != null -> {
                    ImageBubble(url = imageUrl, onClick = { onImageClick(imageUrl) }, onLongPress = onLongPress)
                }
                videoUrl != null -> {
                    val videoBg = if (mine) MaterialTheme.colorScheme.primary
                        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
                        else MaterialTheme.colorScheme.surface
                    val videoFg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
                    Surface(
                        shape = MessageBubbleShape,
                        color = videoBg,
                        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
                        shadowElevation = if (mine) 0.dp else 0.5.dp,
                        modifier = Modifier.combinedClickable(
                            onClick = {
                                try {
                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(videoUrl)))
                                } catch (_: Exception) {}
                            },
                            onLongClick = onLongPress
                        )
                    ) {
                        Row(
                            modifier = Modifier.padding(horizontal = 16.dp, vertical = 12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            androidx.compose.material3.Icon(
                                Icons.Filled.PlayArrow,
                                contentDescription = null,
                                tint = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.primary
                            )
                            Spacer(Modifier.width(6.dp))
                            Text("视频", fontSize = 15.sp, color = videoFg)
                        }
                    }
                }
                fileSeg != null -> {
                    FileBubble(fileSeg = fileSeg, mine = mine, onLongPress = onLongPress)
                }
                else -> {
                    val singleFace = msg.singleFaceName
                    val shape = MessageBubbleShape
                    val bg = if (mine) MaterialTheme.colorScheme.primary
                        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
                        else MaterialTheme.colorScheme.surface
                    val fg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
                    val replyMsg = msg.replyMessageId?.let { rid ->
                        state.messages.values.flatten().firstOrNull { it.messageId == rid }
                    }
                    Surface(
                        shape = shape,
                        color = bg,
                        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
                        shadowElevation = if (mine) 0.dp else 0.5.dp
                    ) {
                        Column(
                            modifier = Modifier
                                .combinedClickable(onClick = {}, onLongClick = onLongPress)
                                .padding(
                                    horizontal = if (singleFace != null) 10.dp else if (replyMsg != null) 9.dp else 11.dp,
                                    vertical = if (singleFace != null) 10.dp else if (replyMsg != null) 9.dp else 7.dp
                                )
                        ) {
                            if (replyMsg != null && singleFace == null) {
                                ReplyQuote(
                                    reply = replyMsg,
                                    quoteText = QQTextResolver.resolveDisplayText(replyMsg, state),
                                    mine = mine,
                                    meId = meId,
                                    onClick = { onTapQuote(replyMsg) }
                                )
                                Spacer(Modifier.height(5.dp))
                            }
                            if (singleFace != null) {
                                val faceDp = with(LocalDensity.current) { 30.sp.toDp() }
                                QQFaceImage(name = singleFace, size = faceDp)
                            } else if (msg.systemEventIcon != null) {
                                Text(
                                    text = resolvedDisplay.ifEmpty { "[系统消息]" },
                                    fontSize = 13.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            } else if (resolvedDisplay.isNotEmpty()) {
                                QQFaceText(
                                    text = resolvedDisplay,
                                    fontSize = 16.sp,
                                    color = fg,
                                    modifier = Modifier.widthIn(max = 270.dp)
                                )
                            } else {
                                Text("[暂不支持的消息]", fontSize = 14.sp, color = fg)
                            }
                        }
                    }
                }
            }
        }
        }
}

@Composable
private fun ReplyQuote(reply: ChatMessage, quoteText: String, mine: Boolean, meId: Long, onClick: () -> Unit) {
    val cardFill = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.14f) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.06f)
    val nameColor = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.95f) else MaterialTheme.colorScheme.onSurface
    val metaColor = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.68f) else MaterialTheme.colorScheme.onSurfaceVariant
    val bodyColor = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.92f) else MaterialTheme.colorScheme.onSurface.copy(alpha = 0.88f)
    val sender = reply.senderName.ifBlank { if (reply.isSelf(meId)) "我" else "对方" }
    val timeText = formatChatTime(reply.time)
    val quoteTextResolved = quoteText.ifEmpty { "[消息]" }
    // 对齐 iOS：圆角引用卡片（无左侧竖条），姓名 + 时间 + 跳转图标，正文最多 2 行并支持 QQ 表情
    Surface(
        color = cardFill,
        shape = RoundedCornerShape(9.dp),
        modifier = Modifier.widthIn(max = 270.dp).clickable(onClick = onClick)
    ) {
        Column(
            Modifier.padding(horizontal = 10.dp, vertical = 8.dp),
            verticalArrangement = Arrangement.spacedBy(4.dp)
        ) {
            Row(Modifier.fillMaxWidth(), verticalAlignment = Alignment.CenterVertically) {
                Row(Modifier.weight(1f), verticalAlignment = Alignment.CenterVertically) {
                    Text(
                        sender,
                        fontSize = 13.sp,
                        fontWeight = FontWeight.Medium,
                        color = nameColor,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        modifier = Modifier.weight(1f, fill = false)
                    )
                    if (timeText.isNotBlank()) {
                        Spacer(Modifier.width(4.dp))
                        Text(timeText, fontSize = 12.5.sp, color = metaColor, maxLines = 1, softWrap = false)
                    }
                }
            }
            QQFaceText(
                text = quoteTextResolved,
                fontSize = 14.5.sp,
                color = bodyColor,
                maxLines = 2,
                modifier = Modifier.fillMaxWidth()
            )
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun FileBubble(fileSeg: MessageSegment, mine: Boolean, onLongPress: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val fileName = fileSeg.str("name") ?: fileSeg.str("file")?.substringAfterLast('/') ?: "文件"
    val fileUrl = HttpClient.normalizeUrl(fileSeg.str("url") ?: fileSeg.str("file"))
    val fileSize = fileSeg.str("size")?.toLongOrNull()
    var downloading by remember(fileUrl, fileName) { mutableStateOf(false) }
    val fileBg = if (mine) MaterialTheme.colorScheme.primary
        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
        else MaterialTheme.colorScheme.surface
    val fileFg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
    val fileSub = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.76f) else MaterialTheme.colorScheme.onSurfaceVariant

    val openLocalFile: () -> Unit = {
        if (!downloading) {
            if (fileUrl.isNullOrBlank()) {
                Toast.makeText(context, "文件地址不可用", Toast.LENGTH_SHORT).show()
            } else {
                downloading = true
                scope.launch {
                    try {
                        val file = withContext(Dispatchers.IO) {
                            val safeName = sanitizeFileName(fileName)
                            val dir = File(context.cacheDir, "downloads").apply { mkdirs() }
                            val out = File(dir, safeName)
                            if (!out.exists() || out.length() <= 0L) {
                                val bytes = ApiClient.downloadBytes(fileUrl)
                                if (bytes == null || bytes.isEmpty()) throw IllegalStateException("下载失败")
                                out.writeBytes(bytes)
                            }
                            out
                        }
                        val mime = resolveFileMime(fileSeg.str("mime") ?: fileSeg.str("mime_type"), fileName)
                        val uri = FileProvider.getUriForFile(
                            context,
                            "${context.packageName}.fileprovider",
                            file
                        )
                        val intent = Intent(Intent.ACTION_VIEW).apply {
                            setDataAndType(uri, mime)
                            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION or Intent.FLAG_ACTIVITY_NEW_TASK)
                        }
                        try {
                            // 有默认软件时系统直接打开默认软件；多个候选且未设默认时系统会自动弹出选择器
                            context.startActivity(intent)
                        } catch (_: ActivityNotFoundException) {
                            Toast.makeText(context, "没有可用于打开该文件的应用", Toast.LENGTH_SHORT).show()
                        }
                    } catch (_: Exception) {
                        Toast.makeText(context, "文件下载失败", Toast.LENGTH_SHORT).show()
                    } finally {
                        downloading = false
                    }
                }
            }
        }
    }

    Surface(
        shape = MessageBubbleShape,
        color = fileBg,
        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
        shadowElevation = if (mine) 0.dp else 0.5.dp,
        modifier = Modifier.widthIn(max = 240.dp).combinedClickable(
            onClick = openLocalFile,
            onLongClick = onLongPress
        )
    ) {
        Row(
            Modifier.padding(horizontal = 12.dp, vertical = 11.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            if (downloading) {
                CircularProgressIndicator(
                    modifier = Modifier.size(22.dp),
                    strokeWidth = 2.dp,
                    color = fileSub
                )
            } else {
                Icon(Icons.Filled.Description, contentDescription = null, tint = fileSub, modifier = Modifier.size(24.dp))
            }
            Spacer(Modifier.width(10.dp))
            Column(Modifier.weight(1f)) {
                Text(fileName, fontWeight = FontWeight.Medium, fontSize = 14.5.sp, color = fileFg, maxLines = 2, overflow = TextOverflow.Ellipsis)
                Spacer(Modifier.height(2.dp))
                Text(
                    buildString {
                        if (downloading) {
                            append("下载中…")
                        } else {
                            append("文件")
                            if (fileSize != null && fileSize > 0) {
                                val kb = fileSize / 1024.0
                                append(" · ")
                                append(
                                    when {
                                        kb < 1024 -> "%.1f KB".format(kb)
                                        kb < 1024 * 1024 -> "%.1f MB".format(kb / 1024.0)
                                        else -> "%.2f GB".format(kb / 1024.0 / 1024.0)
                                    }
                                )
                            }
                        }
                    },
                    fontSize = 11.5.sp,
                    color = fileSub
                )
            }
        }
    }
}

private fun sanitizeFileName(raw: String): String {
    val cleaned = raw.substringAfterLast('/').substringAfterLast('\\')
        .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
        .trim()
        .trim('.')
    return cleaned.takeLast(120).ifBlank { "download_${System.currentTimeMillis()}" }
}

private fun resolveFileMime(provided: String?, fileName: String): String {
    val explicit = provided?.trim()?.takeIf { it.contains('/') }
    if (explicit != null) return explicit
    return when (fileName.substringAfterLast('.', "").lowercase()) {
        "mp4" -> "video/mp4"
        "mkv" -> "video/x-matroska"
        "webm" -> "video/webm"
        "mov" -> "video/quicktime"
        "3gp" -> "video/3gpp"
        "mp3" -> "audio/mpeg"
        "m4a" -> "audio/mp4"
        "wav" -> "audio/wav"
        "ogg" -> "audio/ogg"
        "flac" -> "audio/flac"
        "jpg", "jpeg" -> "image/jpeg"
        "png" -> "image/png"
        "gif" -> "image/gif"
        "webp" -> "image/webp"
        "pdf" -> "application/pdf"
        "zip" -> "application/zip"
        "rar" -> "application/vnd.rar"
        "7z" -> "application/x-7z-compressed"
        "txt", "log", "md" -> "text/plain"
        "json" -> "application/json"
        "html", "htm" -> "text/html"
        "apk" -> "application/vnd.android.package-archive"
        "doc" -> "application/msword"
        "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
        "xls" -> "application/vnd.ms-excel"
        "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
        "ppt" -> "application/vnd.ms-powerpoint"
        "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
        else -> "*/*"
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ImageBubble(url: String, onClick: () -> Unit, onLongPress: () -> Unit) {
    val shape = MessageBubbleShape
    Box(
        modifier = Modifier
            .widthIn(max = 235.dp)
            .heightIn(min = 70.dp, max = 300.dp)
            .clip(shape)
            .background(MaterialTheme.colorScheme.surfaceVariant)
            .combinedClickable(onClick = onClick, onLongClick = onLongPress)
    ) {
        SubcomposeAsyncImage(
            model = url,
            contentDescription = "图片",
            contentScale = ContentScale.Fit,
            loading = {
                Box(Modifier.size(170.dp, 120.dp), contentAlignment = Alignment.Center) {
                    CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.dp)
                }
            },
            error = {
                Box(Modifier.size(170.dp, 100.dp), contentAlignment = Alignment.Center) {
                    androidx.compose.material3.Icon(
                        Icons.Filled.BrokenImage,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            },
            modifier = Modifier.widthIn(max = 235.dp).heightIn(max = 300.dp)
        )
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ForwardBubble(mine: Boolean, onLongPress: () -> Unit, onClick: () -> Unit) {
    val shape = MessageBubbleShape
    val bg = if (mine) MaterialTheme.colorScheme.primary
        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
        else MaterialTheme.colorScheme.surface
    val fg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
    Surface(
        shape = shape,
        color = bg,
        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
        shadowElevation = if (mine) 0.dp else 0.5.dp,
        modifier = Modifier.combinedClickable(onClick = onClick, onLongClick = onLongPress)
    ) {
        Row(
            modifier = Modifier.padding(horizontal = 12.dp, vertical = 9.dp),
            verticalAlignment = Alignment.CenterVertically
        ) {
            Icon(
                Icons.Filled.Share,
                contentDescription = null,
                tint = fg,
                modifier = Modifier.size(18.dp)
            )
            Spacer(Modifier.width(7.dp))
            Text("聊天记录", fontSize = 15.sp, fontWeight = FontWeight.Medium, color = fg)
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun CardBubble(card: QQCard, mine: Boolean, onLongPress: () -> Unit) {
    val context = LocalContext.current
    val shape = MessageBubbleShape
    val bg = if (mine) MaterialTheme.colorScheme.primary
        else if (androidx.compose.foundation.isSystemInDarkTheme()) MaterialTheme.colorScheme.surfaceContainerHigh
        else MaterialTheme.colorScheme.surface
    val fg = if (mine) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurface
    val sub = if (mine) MaterialTheme.colorScheme.onPrimary.copy(alpha = 0.76f) else MaterialTheme.colorScheme.onSurfaceVariant
    Surface(
        shape = shape,
        color = bg,
        border = if (mine) null else BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.28f)),
        shadowElevation = if (mine) 0.dp else 0.5.dp,
        modifier = Modifier.width(250.dp).combinedClickable(
            onClick = {
                val jump = card.jumpUrl
                if (!jump.isNullOrBlank()) {
                    try {
                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(jump)))
                    } catch (_: Exception) {}
                }
            },
            onLongClick = onLongPress
        )
    ) {
        Column {
            val preview = card.previewUrl
            if (!preview.isNullOrBlank()) {
                AsyncImage(
                    model = preview,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxWidth().height(128.dp)
                )
            }
            Column(Modifier.padding(horizontal = 12.dp, vertical = 10.dp)) {
                Text(
                    card.headline,
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 15.sp,
                    color = fg,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis
                )
                if (card.desc.isNotBlank() && card.desc != card.headline) {
                    Spacer(Modifier.height(4.dp))
                    Text(
                        card.desc,
                        fontSize = 12.5.sp,
                        color = sub,
                        maxLines = 3,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun ContactCardBubble(contact: QQContactCard, state: UiState, onLongPress: () -> Unit, onOpen: () -> Unit) {
    val name: String
    val avatar: String?
    val subtitle: String
    if (contact.isGroup) {
        val g = state.groups.firstOrNull { it.groupId.toString() == contact.id }
        name = g?.displayName ?: "群 $contact.id"
        avatar = g?.avatar
        subtitle = "群名片 · ${contact.id}"
    } else {
        val f = state.friends.firstOrNull { it.userId.toString() == contact.id }
        name = f?.displayName ?: "QQ $contact.id"
        avatar = f?.avatar
        subtitle = "个人名片 · ${contact.id}"
    }
    Surface(
        shape = MessageBubbleShape,
        color = MaterialTheme.colorScheme.surface,
        border = BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.35f)),
        modifier = Modifier.width(242.dp).combinedClickable(onClick = onOpen, onLongClick = onLongPress)
    ) {
        Column(Modifier.padding(12.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Avatar(avatar, name, 44.dp)
                Spacer(Modifier.width(10.dp))
                Column(Modifier.weight(1f)) {
                    Text(name, fontWeight = FontWeight.SemiBold, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Spacer(Modifier.height(2.dp))
                    Text(subtitle, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
            }
        }
    }
}

@OptIn(ExperimentalFoundationApi::class)
@Composable
private fun MarkdownBubble(md: QQMarkdownCard, onLongPress: () -> Unit) {
    val context = LocalContext.current
    var expanded by remember(md) { mutableStateOf(false) }
    val longContent = md.content.length > 80 || md.content.count { it == '\n' } >= 4
    Surface(
        shape = MessageBubbleShape,
        color = MaterialTheme.colorScheme.surface,
        border = BorderStroke(0.5.dp, MaterialTheme.colorScheme.outline.copy(alpha = 0.35f)),
        modifier = Modifier.width(260.dp).combinedClickable(onClick = {}, onLongClick = onLongPress)
    ) {
        Column(Modifier.padding(12.dp)) {
            if (md.content.isNotBlank()) {
                QQFaceText(
                    text = md.content,
                    fontSize = 14.5.sp,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = if (expanded || !longContent) Int.MAX_VALUE else 6
                )
                if (longContent) {
                    TextButton(
                        onClick = { expanded = !expanded },
                        modifier = Modifier.padding(top = 2.dp)
                    ) {
                        Text(if (expanded) "收起" else "展开全部", fontSize = 13.sp)
                    }
                }
            }
            val img = md.imageUrl
            if (!img.isNullOrBlank()) {
                Spacer(Modifier.height(8.dp))
                AsyncImage(
                    model = img,
                    contentDescription = null,
                    contentScale = ContentScale.Crop,
                    modifier = Modifier.fillMaxWidth().heightIn(max = 220.dp).clip(RoundedCornerShape(10.dp))
                )
            }
            if (md.rows.isNotEmpty()) {
                Spacer(Modifier.height(8.dp))
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    md.rows.forEach { row ->
                        Row(
                            modifier = Modifier.horizontalScroll(rememberScrollState()),
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            row.forEach { btn ->
                                OutlinedButton(
                                    onClick = {
                                        val data = btn.data
                                        if (!data.isNullOrBlank()) {
                                            val isLink = data.startsWith("http://", true) || data.startsWith("https://", true) || data.contains("://")
                                            if (isLink) {
                                                try {
                                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(data)))
                                                } catch (_: Exception) {
                                                    Toast.makeText(context, "无法打开链接", Toast.LENGTH_SHORT).show()
                                                }
                                            } else if (data.length <= 64 && (data.startsWith("mqq", true) || data.startsWith("qq", true))) {
                                                try {
                                                    context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(data)))
                                                } catch (_: Exception) {
                                                    Toast.makeText(context, btn.label, Toast.LENGTH_SHORT).show()
                                                }
                                            } else {
                                                val cm = context.getSystemService(android.content.Context.CLIPBOARD_SERVICE) as android.content.ClipboardManager
                                                cm.setPrimaryClip(android.content.ClipData.newPlainText("卡片按钮", data))
                                                Toast.makeText(context, "已复制：${btn.label}", Toast.LENGTH_SHORT).show()
                                            }
                                        } else {
                                            Toast.makeText(context, btn.label, Toast.LENGTH_SHORT).show()
                                        }
                                    },
                                    contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 10.dp, vertical = 4.dp)
                                ) { Text(btn.label, fontSize = 12.5.sp, maxLines = 1) }
                            }
                        }
                    }
                }
            }
        }
    }
}