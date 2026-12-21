package com.qinglan.chat.ui

import android.widget.Toast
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
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardActions
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.ContentCopy
import androidx.compose.material.icons.filled.Delete
import androidx.compose.material.icons.filled.EmojiEmotions
import androidx.compose.material.icons.filled.Image
import androidx.compose.material.icons.filled.MoreVert
import androidx.compose.material.icons.filled.Reply
import androidx.compose.material.icons.filled.Send
import androidx.compose.material.icons.filled.Share
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.derivedStateOf
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.TextRange
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.TextFieldValue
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
    val clipboard = LocalClipboardManager.current
    val key = target.key()
    val messages = state.messages[key] ?: emptyList()
    val meId = state.me?.userId ?: 0

    val group = if (target.kind == TargetKind.GROUP) state.groups.firstOrNull { it.groupId == target.id } else null
    val friend = if (target.kind == TargetKind.FRIEND) state.friends.firstOrNull { it.userId == target.id } else null
    val title = group?.displayName ?: friend?.displayName ?: if (target.kind == TargetKind.GROUP) "群 ${target.id}" else "QQ ${target.id}"
    val avatar = group?.avatar ?: friend?.avatar
    val subtitle = if (target.kind == TargetKind.GROUP) {
        group?.memberCount?.let { "$it 人" } ?: "群聊"
    } else "QQ ${target.id}"

    var input by remember(key) { mutableStateOf(TextFieldValue("")) }
    var replyTarget by remember(key) { mutableStateOf<ChatMessage?>(null) }
    var menuMsg by remember { mutableStateOf<ChatMessage?>(null) }
    var forwardMsg by remember { mutableStateOf<ChatMessage?>(null) }
    var previewUrl by remember { mutableStateOf<String?>(null) }
    var showFacePanel by remember { mutableStateOf(false) }
    var showChatInfo by remember { mutableStateOf(false) }
    var mentionDismissedFor by remember { mutableStateOf<String?>(null) }
    val listState = rememberLazyListState()

    BackHandler { vm.closeConversation() }

    // 新消息仅在原本靠近底部时才自动贴底（reverseLayout 下 index 0 即最底部）
    val nearBottom by remember { derivedStateOf { listState.firstVisibleItemIndex <= 2 } }
    var prevCount by remember(key) { mutableIntStateOf(messages.size) }
    LaunchedEffect(messages.size) {
        if (messages.size > prevCount && (prevCount == 0 || nearBottom)) {
            listState.scrollToItem(0)
        }
        prevCount = messages.size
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

    val mentionTargets = remember(messages, meId) {
        messages.filter { !it.isSelf(meId) }
            .map { Triple(it.sender?.userId, it.senderName, it.senderAvatar) }
            .distinctBy { it.second }
            .take(30)
    }
    val showMentionSheet = target.kind == TargetKind.GROUP &&
        input.text.endsWith("@") && mentionTargets.isNotEmpty() && mentionDismissedFor != input.text

    Scaffold(
        topBar = {
            TopAppBar(
                navigationIcon = {
                    IconButton(onClick = { vm.closeConversation() }) {
                        Icon(Icons.Filled.ArrowBack, contentDescription = "返回")
                    }
                },
                title = {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Avatar(avatar, title, 32.dp)
                        Spacer(Modifier.width(9.dp))
                        Column {
                            Text(
                                title,
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 16.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Text(subtitle, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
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
                            items(messages.asReversed(), key = { it.key }) { msg ->
                                MessageRow(
                                    msg = msg,
                                    meId = meId,
                                    isGroup = target.kind == TargetKind.GROUP,
                                    state = state,
                                    onLongPress = { menuMsg = msg },
                                    onImageClick = { url -> previewUrl = url },
                                    onOpenTarget = { t -> vm.openConversation(t) }
                                )
                            }
                            if (state.hasMore[key] == true) {
                                item(key = "load-older") {
                                    Box(
                                        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
                                        contentAlignment = Alignment.Center
                                    ) {
                                        if (state.loadingOlder) {
                                            CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                                        } else {
                                            TextButton(onClick = { scope.launch { vm.loadOlder(target) } }) {
                                                Text("查看更早的消息", fontSize = 13.sp)
                                            }
                                        }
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
                                        reply.displayText.ifBlank { "[消息]" },
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                                IconButton(onClick = { replyTarget = null }, modifier = Modifier.size(32.dp)) {
                                    Icon(Icons.Filled.Delete, contentDescription = "取消回复", modifier = Modifier.size(18.dp))
                                }
                            }
                        }
                    }
                    Row(
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 6.dp),
                        verticalAlignment = Alignment.Bottom
                    ) {
                        IconButton(onClick = {
                            imagePicker.launch(PickVisualMediaRequest(ActivityResultContracts.PickVisualMedia.ImageOnly))
                        }) {
                            Icon(Icons.Filled.Image, contentDescription = "发送图片")
                        }
                        OutlinedTextField(
                            value = input,
                            onValueChange = {
                                input = it
                                mentionDismissedFor = null
                            },
                            placeholder = { Text("发消息…") },
                            singleLine = false,
                            maxLines = 4,
                            shape = RoundedCornerShape(22.dp),
                            keyboardOptions = KeyboardOptions(imeAction = ImeAction.Send),
                            keyboardActions = KeyboardActions(onSend = { doSend() }),
                            modifier = Modifier.weight(1f).heightIn(max = 120.dp)
                        )
                        IconButton(onClick = { showFacePanel = true }) {
                            Icon(Icons.Filled.EmojiEmotions, contentDescription = "表情")
                        }
                        if (state.sending) {
                            Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) {
                                CircularProgressIndicator(Modifier.size(20.dp), strokeWidth = 2.dp)
                            }
                        } else if (input.text.isNotBlank()) {
                            IconButton(onClick = doSend) {
                                Icon(Icons.Filled.Send, contentDescription = "发送", tint = MaterialTheme.colorScheme.primary)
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
                    msg.displayText.ifBlank { "[消息]" },
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 8.dp)
                )
                Surface(color = MaterialTheme.colorScheme.outline.copy(alpha = 0.3f), modifier = Modifier.fillMaxWidth().height(0.5.dp)) {}
                ActionRow(Icons.Filled.ContentCopy, "复制") {
                    clipboard.setText(AnnotatedString(msg.displayText.ifBlank { "[消息]" }))
                    Toast.makeText(context, "已复制", Toast.LENGTH_SHORT).show()
                    menuMsg = null
                }
                ActionRow(Icons.Filled.Reply, "回复") {
                    replyTarget = msg
                    menuMsg = null
                }
                ActionRow(Icons.Filled.Share, "转发") {
                    forwardMsg = msg
                    menuMsg = null
                }
                if (mine && msg.messageId != null) {
                    ActionRow(Icons.Filled.Delete, "撤回") {
                        vm.recallMessage(msg, target)
                        menuMsg = null
                    }
                }
                ActionRow(Icons.Filled.Delete, "删除", tint = MaterialTheme.colorScheme.error) {
                    vm.deleteLocalMessage(msg, target)
                    menuMsg = null
                }
            }
        }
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
                    items(mentionTargets, key = { it.second }) { (_, name, avatar) ->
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
                Row(
                    modifier = Modifier.fillMaxWidth().padding(start = 20.dp, end = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("QQ 表情", fontWeight = FontWeight.SemiBold, fontSize = 17.sp, modifier = Modifier.weight(1f))
                    TextButton(onClick = { showFacePanel = false }) { Text("完成") }
                }
                LazyVerticalGrid(
                    columns = GridCells.Fixed(6),
                    modifier = Modifier.fillMaxWidth().height(340.dp),
                    contentPadding = PaddingValues(horizontal = 10.dp, vertical = 6.dp)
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

    // 聊天信息
    if (showChatInfo) {
        ModalBottomSheet(
            onDismissRequest = { showChatInfo = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 22.dp).padding(bottom = 30.dp)) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(avatar, title, 54.dp)
                    Spacer(Modifier.width(12.dp))
                    Column(Modifier.weight(1f)) {
                        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                        Spacer(Modifier.height(2.dp))
                        Text(
                            if (target.kind == TargetKind.GROUP) "群号 ${target.id}" else "QQ ${target.id}",
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                        if (target.kind == TargetKind.GROUP) {
                            Text(
                                group?.memberCount?.let { "成员 $it 人" } ?: "群聊",
                                fontSize = 12.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    }
                    OutlinedButton(onClick = {
                        clipboard.setText(AnnotatedString(target.id.toString()))
                        Toast.makeText(context, "已复制号码", Toast.LENGTH_SHORT).show()
                    }) { Text("复制") }
                }
                Spacer(Modifier.height(18.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    Button(
                        onClick = {
                            showChatInfo = false
                            scope.launch { vm.reloadConversation(target) }
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("刷新消息") }
                    OutlinedButton(
                        onClick = {
                            showChatInfo = false
                            scope.launch { listState.scrollToItem(0) }
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("回到底部") }
                }
            }
        }
    }

    // 全屏图片预览
    previewUrl?.let { url ->
        Dialog(
            onDismissRequest = { previewUrl = null },
            properties = DialogProperties(usePlatformDefaultWidth = false, decorFitsSystemWindows = false)
        ) {
            Box(
                modifier = Modifier.fillMaxSize().background(Color.Black)
                    .clickable { previewUrl = null },
                contentAlignment = Alignment.Center
            ) {
                AsyncImage(
                    model = url,
                    contentDescription = "图片预览",
                    contentScale = ContentScale.Fit,
                    modifier = Modifier.fillMaxSize()
                )
            }
        }
    }
}

@Composable
private fun ActionRow(icon: ImageVector, label: String, tint: Color = MaterialTheme.colorScheme.onSurface, onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)
            .padding(horizontal = 22.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Icon(icon, contentDescription = null, tint = tint, modifier = Modifier.size(21.dp))
        Spacer(Modifier.width(14.dp))
        Text(label, fontSize = 15.5.sp, color = tint)
    }
}