package com.qinglan.chat.ui

import android.app.Activity
import android.content.Intent
import android.net.Uri
import android.provider.OpenableColumns
import android.widget.Toast
import androidx.core.content.FileProvider
import java.io.File
import androidx.activity.compose.BackHandler
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.PickVisualMediaRequest
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.navigationBarsPadding
import androidx.compose.foundation.layout.imePadding
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.grid.GridCells
import androidx.compose.foundation.lazy.grid.LazyVerticalGrid
import androidx.compose.foundation.lazy.grid.items
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.lazy.rememberLazyListState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.BasicTextField
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CameraAlt
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.Download
import androidx.compose.material.icons.filled.EmojiEmotions
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.automirrored.filled.Reply
import androidx.compose.material.icons.automirrored.filled.Send
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.CenterAlignedTopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.runtime.snapshotFlow
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.SolidColor
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.TextStyle
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import coil.compose.AsyncImage
import com.qinglan.chat.data.ChatMessage
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.QQFaceCatalog
import com.qinglan.chat.data.QQTextResolver
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ChatScreen(
    state: UiState,
    target: ChatTarget,
    vm: ChatViewModel
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val key = target.key()
    val messages = state.messages[key] ?: emptyList()
    val meId = state.me?.userId ?: 0
    fun sameSender(a: ChatMessage, b: ChatMessage): Boolean {
        val aMine = a.isSelf(meId)
        val bMine = b.isSelf(meId)
        if (aMine != bMine) return false
        if (aMine) return true
        if (target.kind == TargetKind.FRIEND) return true
        val ua = a.sender?.userId ?: a.userId
        val ub = b.sender?.userId ?: b.userId
        return ua != null && ua == ub
    }
    val eventMessages = state.eventMessages[key].orEmpty()
    val allMessages = remember(messages, eventMessages) {
        if (eventMessages.isEmpty()) messages
        else (messages + eventMessages).sortedWith(
            compareBy<ChatMessage> { it.time }.thenBy { it.seq ?: Int.MAX_VALUE }
        )
    }
    val displayMessages = remember(allMessages, target.kind, target.id, meId) {
        com.qinglan.chat.data.AstrbotMessageParser.mergeMessages(allMessages) { a, b -> sameSender(a, b) }
    }
    val groupRunInfo: Map<String, Pair<MessageRunPosition, Boolean>> = remember(displayMessages, target.kind, target.id, meId) {
        val out = HashMap<String, Pair<MessageRunPosition, Boolean>>()
        displayMessages.forEachIndexed { idx, cur ->
            val isEvent = cur.systemEventIcon != null
            val pos = if (isEvent) {
                MessageRunPosition.SINGLE
            } else {
                val prevSame = idx > 0 && displayMessages[idx - 1].systemEventIcon == null && sameSender(displayMessages[idx - 1], cur)
                val nextSame = idx + 1 < displayMessages.size && displayMessages[idx + 1].systemEventIcon == null && sameSender(cur, displayMessages[idx + 1])
                when {
                    !prevSame && !nextSame -> MessageRunPosition.SINGLE
                    !prevSame -> MessageRunPosition.FIRST
                    nextSame -> MessageRunPosition.MIDDLE
                    else -> MessageRunPosition.LAST
                }
            }
            val compactTop = idx > 0 && (
                pos == MessageRunPosition.MIDDLE || pos == MessageRunPosition.LAST
                )
            out[cur.key] = pos to compactTop
        }
        out
    }

    val group = if (target.kind == TargetKind.GROUP) state.groups.firstOrNull { it.groupId == target.id } else null
    val friend = if (target.kind == TargetKind.FRIEND) state.friends.firstOrNull { it.userId == target.id } else null
    val selfMember = if (target.kind == TargetKind.GROUP) {
        state.groupMembers[target.id]?.firstOrNull { it.userId == meId }
    } else null
    val title = if (target.kind == TargetKind.GROUP) {
        group?.remark?.takeIf { it.isNotBlank() }
            ?: group?.groupName?.takeIf { it.isNotBlank() }
            ?: selfMember?.card?.takeIf { it.isNotBlank() }
            ?: selfMember?.nickname?.takeIf { it.isNotBlank() }
            ?: "群聊"
    } else {
        friend?.remark?.takeIf { it.isNotBlank() }
            ?: friend?.nickname?.takeIf { it.isNotBlank() }
            ?: "好友"
    }

    var input by remember(key) { mutableStateOf(TextFieldValue("")) }
    var replyTarget by remember(key) { mutableStateOf<ChatMessage?>(null) }
    var menuMsg by remember { mutableStateOf<ChatMessage?>(null) }
    var forwardMsg by remember { mutableStateOf<ChatMessage?>(null) }
    var forwardViewId by remember { mutableStateOf<String?>(null) }
    var previewUrl by remember { mutableStateOf<String?>(null) }
    var showFacePanel by remember { mutableStateOf(false) }
    var showChatInfo by remember { mutableStateOf(false) }
    var showAttachMenu by remember { mutableStateOf(false) }
    var cameraUri by remember { mutableStateOf<Uri?>(null) }
    var savingMedia by remember { mutableStateOf(false) }
    var savingFile by remember { mutableStateOf(false) }
    var pendingSaveFile by remember { mutableStateOf<Pair<File, String>?>(null) }
    val saveFileLauncher = rememberLauncherForActivityResult(ActivityResultContracts.StartActivityForResult()) { result ->
        val pending = pendingSaveFile
        pendingSaveFile = null
        if (result.resultCode == Activity.RESULT_OK && pending != null) {
            val uri = result.data?.data
            if (uri != null) {
                scope.launch {
                    val ok = withContext(Dispatchers.IO) {
                        try {
                            context.contentResolver.openOutputStream(uri)?.use { out ->
                                pending.first.inputStream().use { it.copyTo(out) }
                            }
                            true
                        } catch (_: Exception) {
                            false
                        }
                    }
                    Toast.makeText(context, if (ok) "已保存" else "保存失败", Toast.LENGTH_SHORT).show()
                }
            }
        }
    }
    val launchSaveFilePicker: (File, String, String) -> Unit = { file, name, mime ->
        pendingSaveFile = file to name
        try {
            saveFileLauncher.launch(Intent(Intent.ACTION_CREATE_DOCUMENT).apply {
                addCategory(Intent.CATEGORY_OPENABLE)
                type = mime
                putExtra(Intent.EXTRA_TITLE, FileDownloader.sanitizeFileName(name))
            })
        } catch (_: Exception) {
            pendingSaveFile = null
            Toast.makeText(context, "无法选择保存位置", Toast.LENGTH_SHORT).show()
        }
    }
    var mentionDismissedFor by remember { mutableStateOf<String?>(null) }
    val listState = rememberLazyListState()

    val myRole = if (target.kind == TargetKind.GROUP) {
        state.groupMembers[target.id]?.firstOrNull { it.userId == meId }?.role ?: "member"
    } else "member"
    val canManageGroup = target.kind == TargetKind.GROUP && (myRole == "owner" || myRole == "admin")

    LaunchedEffect(key) {
        if (target.kind == TargetKind.GROUP) vm.loadGroupMembers(target.id)
    }

    BackHandler { vm.closeConversation() }

    // 新消息仅在原本靠近底部时才自动贴底（reverseLayout 下 index 0 即最底部）
    val nearBottom by remember { derivedStateOf { listState.firstVisibleItemIndex <= 2 } }
    // 滑到顶部时自动加载更早的消息（reverseLayout 下最后一项即最旧消息）
    LaunchedEffect(key, state.hasMore[key]) {
        snapshotFlow {
            val info = listState.layoutInfo
            val total = info.totalItemsCount
            total > 0 && (info.visibleItemsInfo.lastOrNull()?.index ?: -1) >= total - 3
        }.collect { nearTop ->
            if (nearTop && state.hasMore[key] == true && !state.loadingOlder) {
                vm.loadOlder(target)
            }
        }
    }
    var lastNewestKey by remember(key) { mutableStateOf(messages.lastOrNull()?.key) }
    var newAnchorKey by remember(key) { mutableStateOf<String?>(null) }
    LaunchedEffect(messages) {
        val currentNewest = messages.lastOrNull()?.key
        if (currentNewest != null && currentNewest != lastNewestKey) {
            if (lastNewestKey == null || nearBottom) {
                listState.scrollToItem(0)
                newAnchorKey = null
            } else if (newAnchorKey == null) {
                // 原本停在上面看旧消息时来了新消息：记录第一条新消息，在它上方显示「以下为新消息」分隔。
                // 只比较最新消息 key，向上加载更早消息不会改变最新消息，因此不会误显示该分隔。
                val oldIdx = lastNewestKey?.let { key0 -> messages.indexOfFirst { it.key == key0 } } ?: -1
                newAnchorKey = messages.getOrNull(oldIdx + 1)?.key
            }
            lastNewestKey = currentNewest
        }
    }
    LaunchedEffect(nearBottom) {
        if (nearBottom) newAnchorKey = null
    }

    val imagePicker = rememberLauncherForActivityResult(ActivityResultContracts.PickVisualMedia()) { uri ->
        if (uri != null) {
            val mime = context.contentResolver.getType(uri) ?: "image/jpeg"
            val ext = when {
                mime.contains("png") -> "png"
                mime.contains("gif") -> "gif"
                mime.contains("webp") -> "webp"
                else -> "jpg"
            }
            val filename = "upload-${System.currentTimeMillis()}.$ext"
            scope.launch {
                val bytes = withContext(Dispatchers.IO) {
                    try {
                        context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    } catch (_: Exception) { null }
                }
                if (bytes != null && bytes.isNotEmpty()) {
                    vm.sendImage(target, bytes, filename, mime)
                }
            }
        }
    }

    val cameraLauncher = rememberLauncherForActivityResult(ActivityResultContracts.TakePicture()) { ok ->
        val uri = cameraUri
        if (ok && uri != null) {
            scope.launch {
                val bytes = withContext(Dispatchers.IO) {
                    try { context.contentResolver.openInputStream(uri)?.use { it.readBytes() } } catch (_: Exception) { null }
                }
                if (bytes != null && bytes.isNotEmpty()) {
                    vm.sendImage(target, bytes, "camera-${System.currentTimeMillis()}.jpg", "image/jpeg")
                }
            }
        }
    }
    val launchCamera: () -> Unit = {
        try {
            val file = File(context.cacheDir, "camera_${System.currentTimeMillis()}.jpg")
            val uri = FileProvider.getUriForFile(context, "${context.packageName}.fileprovider", file)
            cameraUri = uri
            cameraLauncher.launch(uri)
        } catch (_: Exception) {
            Toast.makeText(context, "无法打开相机", Toast.LENGTH_SHORT).show()
        }
    }
    val cameraPermissionLauncher = rememberLauncherForActivityResult(ActivityResultContracts.RequestPermission()) { granted ->
        if (granted) launchCamera()
        else Toast.makeText(context, "需要相机权限才能拍照", Toast.LENGTH_SHORT).show()
    }
    val filePicker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        if (uri != null) {
            scope.launch {
                val data = withContext(Dispatchers.IO) {
                    try {
                        val name = queryPickedName(context, uri, "文件")
                        val mime = context.contentResolver.getType(uri) ?: "application/octet-stream"
                        val bytes = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                        Triple(name, mime, bytes)
                    } catch (_: Exception) { null }
                }
                if (data != null && data.third != null && data.third!!.isNotEmpty()) {
                    vm.sendFile(target, data.third!!, data.first, data.second)
                }
            }
        }
    }

    val appendText: (String) -> Unit = { token ->
        val next = input.text + token
        input = TextFieldValue(next, TextRange(next.length))
        mentionDismissedFor = null
    }

    val doSend: () -> Unit = {
        val text = input.text.trim()
        if (text.isNotEmpty() && !state.sending) {
            val replyId = replyTarget?.let { it.messageId ?: it.replyMessageId }
            vm.sendText(target, text, replyId)
            input = TextFieldValue("")
            replyTarget = null
        }
    }

    val mentionTargets = remember(messages, meId, state.groupMembers[target.id]) {
        val fromMembers = state.groupMembers[target.id].orEmpty()
            .filter { it.userId != meId }
            .map { Triple(it.userId, it.displayName, it.avatar) }
        if (fromMembers.isNotEmpty()) fromMembers
        else messages.filter { !it.isSelf(meId) }
            .map { Triple(it.sender?.userId, it.senderName, it.senderAvatar) }
            .distinctBy { it.second }
    }.take(40)
    val showMentionSheet = target.kind == TargetKind.GROUP &&
        input.text.endsWith("@") && mentionTargets.isNotEmpty() && mentionDismissedFor != input.text

    Scaffold(
        contentWindowInsets = androidx.compose.foundation.layout.WindowInsets(0, 0, 0, 0),
        topBar = {
            CenterAlignedTopAppBar(
                navigationIcon = {
                    IconButton(onClick = { vm.closeConversation() }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                title = {
                    Text(
                        text = title,
                        fontWeight = FontWeight.SemiBold,
                        fontSize = 17.sp,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center
                    )
                },
                actions = {
                    IconButton(onClick = { showChatInfo = true }) {
                        Icon(Icons.Filled.MoreVert, contentDescription = "聊天信息")
                    }
                }
            )
        }
    ) { padding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(padding)
                .navigationBarsPadding()
                .imePadding()
        ) {
            state.offlineError?.let { err ->
                Surface(color = MaterialTheme.colorScheme.errorContainer) {
                    Text(
                        err,
                        color = MaterialTheme.colorScheme.onErrorContainer,
                        fontSize = 13.sp,
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp)
                    )
                }
            }
            if (state.bootstrapped && !state.connected && state.offlineError == null) {
                Surface(color = MaterialTheme.colorScheme.tertiaryContainer) {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        CircularProgressIndicator(
                            modifier = Modifier.size(13.dp),
                            strokeWidth = 1.6.dp,
                            color = MaterialTheme.colorScheme.onTertiaryContainer
                        )
                        Spacer(Modifier.width(8.dp))
                        Text("正在重新连接…", color = MaterialTheme.colorScheme.onTertiaryContainer, fontSize = 12.5.sp)
                    }
                }
            }

            Box(modifier = Modifier.weight(1f).fillMaxWidth()) {
                when {
                    messages.isEmpty() && (state.loadingConversations.contains(key) || !state.bootstrapped) -> {
                        LoadingCenter()
                    }
                    messages.isEmpty() -> {
                        // 空会话不显示额外提示，保持空白聊天背景
                    }
                    else -> {
                        LazyColumn(
                            state = listState,
                            reverseLayout = true,
                            modifier = Modifier.fillMaxSize(),
                            contentPadding = PaddingValues(vertical = 6.dp)
                        ) {
                            items(displayMessages.asReversed(), key = { it.key }) { msg ->
                                Column {
                                    if (msg.key == newAnchorKey) {
                                        Text(
                                            "以下为新消息",
                                            modifier = Modifier.fillMaxWidth().padding(vertical = 5.dp),
                                            textAlign = TextAlign.Center,
                                            fontSize = 12.sp,
                                            fontWeight = FontWeight.SemiBold,
                                            color = MaterialTheme.colorScheme.primary
                                        )
                                    }
                                    MessageRow(
                                        msg = msg,
                                        meId = meId,
                                        isGroup = target.kind == TargetKind.GROUP,
                                        state = state,
                                        onLongPress = { menuMsg = msg },
                                        onImageClick = { url -> previewUrl = url },
                                        onOpenTarget = { t -> vm.openConversation(t) },
                                        onOpenForward = { id -> forwardViewId = id },
                                        onTapQuote = { quoted ->
                                            val idx = displayMessages.asReversed().indexOfFirst { it.key == quoted.key }
                                            if (idx >= 0) scope.launch { listState.animateScrollToItem(idx) }
                                        },
                                        runPosition = groupRunInfo[msg.key]?.first ?: MessageRunPosition.SINGLE,
                                        compactTop = groupRunInfo[msg.key]?.second == true
                                    )
                                }
                            }
                            if (state.loadingOlder) {
                                item(key = "load-older-progress") {
                                    Box(
                                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                                    }
                                }
                            }
                        }
                    }
                }
            }

            Surface(color = MaterialTheme.colorScheme.surface, shadowElevation = 10.dp) {
                Column(modifier = Modifier.fillMaxWidth()) {
                    replyTarget?.let { reply ->
                        Surface(color = MaterialTheme.colorScheme.surfaceVariant) {
                            Row(
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 6.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Box(
                                    Modifier.width(3.dp).height(30.dp)
                                        .background(MaterialTheme.colorScheme.primary, RoundedCornerShape(2.dp))
                                )
                                Spacer(Modifier.width(8.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(
                                        "回复 ${reply.senderName}",
                                        fontSize = 12.sp,
                                        fontWeight = FontWeight.Medium,
                                        color = MaterialTheme.colorScheme.primary,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                    Text(
                                        QQTextResolver.resolveDisplayText(reply, state).ifEmpty { "[消息]" },
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                IconButton(onClick = { replyTarget = null }, modifier = Modifier.size(32.dp)) {
                                    Icon(Icons.Filled.Close, contentDescription = "取消回复", modifier = Modifier.size(18.dp))
                                }
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.Bottom
                    ) {
                        Surface(
                            shape = RoundedCornerShape(26.dp),
                            color = MaterialTheme.colorScheme.surfaceContainerHigh,
                            modifier = Modifier.weight(1f)
                        ) {
                            Row(
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 4.dp),
                                verticalAlignment = Alignment.Bottom
                            ) {
                                IconButton(onClick = { showAttachMenu = true }) {
                                    Icon(
                                        Icons.Filled.Add,
                                        contentDescription = "更多",
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                                BasicTextField(
                                    value = input,
                                    onValueChange = {
                                        input = it
                                        mentionDismissedFor = null
                                    },
                                    singleLine = false,
                                    maxLines = 4,
                                    textStyle = TextStyle(
                                        color = MaterialTheme.colorScheme.onSurface,
                                        fontSize = 16.sp,
                                        lineHeight = 22.sp
                                    ),
                                    cursorBrush = SolidColor(MaterialTheme.colorScheme.primary),
                                    keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                                    keyboardActions = KeyboardActions(onSend = { doSend() }),
                                    modifier = Modifier.weight(1f).padding(vertical = 13.dp),
                                    decorationBox = { inner ->
                                        Box(contentAlignment = Alignment.CenterStart) {
                                            if (input.text.isEmpty()) {
                                                Text(
                                                    "发消息…",
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    fontSize = 16.sp
                                                )
                                            }
                                            inner()
                                        }
                                    }
                                )
                                IconButton(onClick = { showFacePanel = true }) {
                                    Icon(
                                        Icons.Filled.EmojiEmotions,
                                        contentDescription = "表情",
                                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                                    )
                                }
                            }
                        }
                        Spacer(Modifier.width(8.dp))
                        val canSend = input.text.isNotBlank() && !state.sending
                        Surface(
                            onClick = { if (canSend) doSend() },
                            enabled = canSend,
                            shape = CircleShape,
                            color = if (canSend) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.surfaceContainerHigh,
                            contentColor = if (canSend) MaterialTheme.colorScheme.onPrimary else MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.size(48.dp)
                        ) {
                            if (state.sending) {
                                Box(contentAlignment = Alignment.Center) {
                                    CircularProgressIndicator(
                                        modifier = Modifier.size(20.dp),
                                        strokeWidth = 2.dp,
                                        color = MaterialTheme.colorScheme.primary
                                    )
                                }
                            } else {
                                Box(
                                    modifier = Modifier.fillMaxSize(),
                                    contentAlignment = Alignment.Center
                                ) {
                                    Icon(
                                        Icons.AutoMirrored.Filled.Send,
                                        contentDescription = "发送",
                                        modifier = Modifier.size(22.dp)
                                    )
                                }
                            }
                        }
                    }
                }
            }
        }
    }

    // 长按消息菜单
    menuMsg?.let { msg ->
        val mine = msg.isSelf(meId)
        ModalBottomSheet(
            onDismissRequest = { menuMsg = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 22.dp)) {
                Text(
                    QQTextResolver.resolveDisplayText(msg, state).ifEmpty { "[消息]" },
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 8.dp)
                )
                Surface(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.3f), modifier = Modifier.fillMaxWidth().height(0.5.dp)) {}
                ActionRow(Icons.AutoMirrored.Filled.Reply, "回复") {
                    replyTarget = msg
                    menuMsg = null
                }
                ActionRow(Icons.Filled.Share, "转发") {
                    forwardMsg = msg
                    menuMsg = null
                }
                ActionRow(Icons.Filled.ContentCopy, "复制") {
                    copyPlainText(context, QQTextResolver.resolveDisplayText(msg, state).ifEmpty { "[消息]" }, "消息")
                    if (android.os.Build.VERSION.SDK_INT < android.os.Build.VERSION_CODES.TIRAMISU) {
                        Toast.makeText(context, "已复制", Toast.LENGTH_SHORT).show()
                    }
                    menuMsg = null
                }
                val saveUrl = msg.videoUrl ?: msg.imageUrl
                if (!saveUrl.isNullOrBlank() && !savingMedia) {
                    ActionRow(Icons.Filled.Download, "保存") {
                        menuMsg = null
                        savingMedia = true
                        scope.launch {
                            val ok = MediaSaver.saveToGallery(context, saveUrl, msg.videoUrl != null)
                            savingMedia = false
                            Toast.makeText(context, if (ok) "已保存" else "保存失败", Toast.LENGTH_SHORT).show()
                        }
                    }
                }
                val fileSeg = msg.fileSegment
                if (fileSeg != null && !savingFile) {
                    ActionRow(Icons.Filled.Download, "保存") {
                        menuMsg = null
                        savingFile = true
                        scope.launch {
                            val file = try { FileDownloader.downloadCached(context, fileSeg, target) } catch (_: Exception) { null }
                            savingFile = false
                            if (file != null) {
                                val name = FileDownloader.fileName(fileSeg)
                                val mime = FileDownloader.resolveMime(fileSeg.str("mime") ?: fileSeg.str("mime_type"), name)
                                launchSaveFilePicker(file, name, mime)
                            } else {
                                Toast.makeText(context, "保存失败", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }
                }
                if ((mine || canManageGroup) && msg.messageId != null) {
                    ActionRow(Icons.Filled.Delete, "撤回") {
                        vm.recallMessage(msg, target)
                        menuMsg = null
                    }
                }
                if (canManageGroup && msg.messageId != null) {
                    ActionRow(Icons.Filled.Star, "设为精华") {
                        val mid = msg.messageId ?: return@ActionRow
                        menuMsg = null
                        scope.launch {
                            val ok = vm.addEssenceMessage(mid)
                            Toast.makeText(context, if (ok) "已设为精华消息" else "设置失败", Toast.LENGTH_SHORT).show()
                        }
                    }
                }
                ActionRow(Icons.Filled.Delete, "删除", tint = MaterialTheme.colorScheme.error) {
                    vm.deleteLocalMessage(msg, target)
                    menuMsg = null
                }
            }
        }
    }

    // 输入框 + 号附件菜单（相册 / 拍照 / 文件）
    if (showAttachMenu) {
        ModalBottomSheet(
            onDismissRequest = { showAttachMenu = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 26.dp)) {
                Text(
                    "发送",
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 16.sp,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 10.dp)
                )
                ActionRow(Icons.Filled.Image, "相册") {
                    showAttachMenu = false
                    imagePicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                }
                ActionRow(Icons.Filled.CameraAlt, "拍照") {
                    showAttachMenu = false
                    val granted = androidx.core.content.ContextCompat.checkSelfPermission(
                        context, android.Manifest.permission.CAMERA
                    ) == android.content.pm.PackageManager.PERMISSION_GRANTED
                    if (granted) launchCamera() else cameraPermissionLauncher.launch(android.Manifest.permission.CAMERA)
                }
                ActionRow(Icons.Filled.Folder, "文件") {
                    showAttachMenu = false
                    filePicker.launch(arrayOf("*/*"))
                }
            }
        }
    }

    // 合并转发 / 聊天记录详情
    forwardViewId?.let { id ->
        ForwardMessagesSheet(
            forwardId = id,
            onDismiss = { forwardViewId = null }
        )
    }

    // 转发会话选择
    forwardMsg?.let { msg ->
        val targets = state.conversations.filter { it.target != target }
        ModalBottomSheet(
            onDismissRequest = { forwardMsg = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
                Text(
                    "转发到会话",
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 17.sp,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 12.dp)
                )
                LazyColumn(modifier = Modifier.fillMaxWidth().heightIn(max = 430.dp)) {
                    items(targets, key = { it.target.key() }) { conv ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                vm.forwardMessage(msg, conv.target)
                                Toast.makeText(context, "已转发给 ${conv.title}", Toast.LENGTH_SHORT).show()
                                forwardMsg = null
                            }.padding(horizontal = 20.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(conv.avatar, conv.title, 42.dp)
                            Spacer(Modifier.width(12.dp))
                            Text(conv.title, fontSize = 15.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        }
                    }
                }
            }
        }
    }

    // 群聊 @ 成员候选
    if (showMentionSheet) {
        ModalBottomSheet(
            onDismissRequest = { mentionDismissedFor = input.text },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 22.dp)) {
                Text(
                    "选择要 @ 的成员",
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 16.sp,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 10.dp)
                )
                LazyColumn(modifier = Modifier.fillMaxWidth().heightIn(max = 380.dp)) {
                    items(mentionTargets, key = { it.first?.toString() ?: it.second }) { (_, name, avatar) ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                val base = input.text.dropLast(1)
                                val next = "$base@$name "
                                input = TextFieldValue(next, TextRange(next.length))
                            }.padding(horizontal = 20.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(avatar, name, 38.dp)
                            Spacer(Modifier.width(10.dp))
                            Text(name, fontSize = 15.sp)
                        }
                    }
                }
            }
        }
    }

    // QQ 表情面板
    if (showFacePanel) {
        ModalBottomSheet(
            onDismissRequest = { showFacePanel = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
                LazyVerticalGrid(
                    columns = GridCells.Fixed(6),
                    modifier = Modifier.fillMaxWidth().height(340.dp),
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 10.dp)
                ) {
                    items(QQFaceCatalog.quickFaces, key = { it }) { name ->
                        Column(
                            modifier = Modifier.clickable { appendText("[$name]") }.padding(vertical = 9.dp),
                            horizontalAlignment = Alignment.CenterHorizontally
                        ) {
                            QQFaceImage(name, 36.dp)
                            Spacer(Modifier.height(4.dp))
                            Text(
                                name,
                                fontSize = 10.5.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                        }
                    }
                }
            }
        }
    }

    // 聊天信息（对齐 iOS：群聊信息 / 个人资料）
    if (showChatInfo) {
        ConversationInfoSheet(
            target = target,
            state = state,
            vm = vm,
            onDismiss = { showChatInfo = false },
            onOpenTarget = { t ->
                showChatInfo = false
                if (t != target) {
                    vm.closeConversation()
                    vm.openConversation(t)
                }
            },
            onPreviewImage = { url ->
                showChatInfo = false
                previewUrl = url
            }
        )
    }

    // 全屏图片预览
    previewUrl?.let { url ->
        Dialog(
            onDismissRequest = { previewUrl = null },
            properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
        ) {
            Box(
                modifier = Modifier.fillMaxSize().background(Color.Black),
                contentAlignment = Alignment.Center
            ) {
                AsyncImage(
                    model = url,
                    contentDescription = "图片预览",
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize().clickable { previewUrl = null }
                )
                Row(
                    modifier = Modifier.align(Alignment.TopEnd)
                        .padding(top = 34.dp, end = 14.dp),
                    horizontalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Surface(color = Color.Black.copy(alpha = 0.5f), shape = RoundedCornerShape(50)) {
                        IconButton(onClick = {
                            if (!savingMedia) {
                                savingMedia = true
                                scope.launch {
                                    val ok = MediaSaver.saveToGallery(context, url, false)
                                    savingMedia = false
                                    Toast.makeText(context, if (ok) "已保存" else "保存失败", Toast.LENGTH_SHORT).show()
                                }
                            }
                        }) {
                            Icon(Icons.Filled.Download, contentDescription = "保存", tint = Color.White)
                        }
                    }
                    Surface(color = Color.Black.copy(alpha = 0.5f), shape = RoundedCornerShape(50)) {
                        IconButton(onClick = { previewUrl = null }) {
                            Icon(Icons.Filled.Close, contentDescription = "关闭", tint = Color.White)
                        }
                    }
                }
            }
        }
    }
}

private fun queryPickedName(context: android.content.Context, uri: Uri, fallback: String): String {
    try {
        context.contentResolver.query(uri, arrayOf(OpenableColumns.DISPLAY_NAME), null, null, null)?.use { c ->
            if (c.moveToFirst()) {
                val name = c.getString(0)
                if (!name.isNullOrBlank()) return name
            }
        }
    } catch (_: Exception) {}
    return fallback
}

@Composable
private fun ActionRow(icon: ImageVector, label: String, tint: Color = MaterialTheme.colorScheme.onSurface, onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().heightIn(min = 48.dp).clickable(onClick = onClick)
            .padding(horizontal = 22.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(21.dp))
        Spacer(Modifier.width(14.dp))
        Text(label, fontSize = 15.5.sp, color = tint)
    }
}