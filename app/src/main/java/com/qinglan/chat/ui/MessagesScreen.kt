package com.qinglan.chat.ui

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.outlined.Info
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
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
import androidx.compose.material3.pulltorefresh.PullToRefreshBox
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import androidx.compose.ui.window.Dialog
import androidx.compose.ui.window.DialogProperties
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ConversationItem
import com.qinglan.chat.data.Me
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.launch

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun MessagesScreen(
    state: UiState,
    onOpen: (ChatTarget) -> Unit,
    onRefresh: suspend () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    var showPlusMenu by remember { mutableStateOf(false) }
    var dialog by remember { mutableStateOf<String?>(null) }
    var friendQq by remember { mutableStateOf("") }
    var showProfile by remember { mutableStateOf(false) }
    val clipboard = LocalClipboardManager.current

    Scaffold(
        topBar = {
            TopAppBar(
                title = {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        modifier = Modifier.clickable { showProfile = true }
                    ) {
                        val me = state.me
                        Avatar(me?.avatar, me?.displayName ?: "QQ", 34.dp)
                        Spacer(Modifier.width(10.dp))
                        Column {
                            Text(
                                text = me?.displayName ?: "QQ",
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 17.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                OnlineDot(online = state.connected)
                                Spacer(Modifier.width(4.dp))
                                Text(
                                    text = when {
                                        state.offlineError != null -> "网络不可用"
                                        state.connected -> when {
                                            state.onlineClients > 1 -> "在线 · ${state.onlineClients} 台设备"
                                            me?.online == true -> "在线"
                                            else -> "已连接"
                                        }
                                        else -> "正在连接…"
                                    },
                                    fontSize = 11.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    }
                },
                actions = {
                    IconButton(onClick = { showPlusMenu = true }) {
                        Icon(Icons.Filled.Add, contentDescription = "更多")
                    }
                    DropdownMenu(expanded = showPlusMenu, onDismissRequest = { showPlusMenu = false }) {
                        DropdownMenuItem(text = { Text("发起群聊") }, onClick = {
                            showPlusMenu = false
                            dialog = "群聊功能请在已加入的群里发起，新群请联系管理员创建。"
                        })
                        DropdownMenuItem(text = { Text("加好友") }, onClick = {
                            showPlusMenu = false
                            dialog = "add_friend"
                        })
                        DropdownMenuItem(text = { Text("刷新数据") }, onClick = {
                            showPlusMenu = false
                            scope.launch {
                                refreshing = true
                                onRefresh()
                                refreshing = false
                            }
                        })
                    }
                }
            )
        }
    ) { padding ->
        Box(modifier = Modifier.fillMaxSize().padding(padding)) {
            if (!state.bootstrapped) {
                LoadingCenter()
            } else {
                Column(Modifier.fillMaxSize()) {
                    state.offlineError?.let { err ->
                        Surface(color = MaterialTheme.colorScheme.errorContainer) {
                            Text(
                                err,
                                color = MaterialTheme.colorScheme.onErrorContainer,
                                fontSize = 13.sp,
                                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)
                            )
                        }
                    }
                    PullToRefreshBox(
                        isRefreshing = refreshing,
                        onRefresh = {
                            refreshing = true
                            scope.launch {
                                onRefresh()
                                refreshing = false
                            }
                        },
                        modifier = Modifier.fillMaxSize()
                    ) {
                        LazyColumn(modifier = Modifier.fillMaxSize()) {
                            items(state.conversations, key = { it.target.key() }) { item ->
                                ConversationRow(item = item, onClick = { onOpen(item.target) })
                                ChatRowDivider()
                            }
                        }
                    }
                }
            }
        }
    }

    if (showProfile) {
        val me = state.me
        ModalBottomSheet(
            onDismissRequest = { showProfile = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp).padding(bottom = 30.dp),
                horizontalAlignment = Alignment.CenterHorizontally
            ) {
                Avatar(me?.avatar, me?.displayName ?: "QQ", 68.dp)
                Spacer(Modifier.height(10.dp))
                Text(me?.displayName ?: "QQ", fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                Spacer(Modifier.height(4.dp))
                Text(
                    if ((me?.userId ?: 0) > 0) "QQ ${me?.userId}" else "未获取到账号",
                    fontSize = 13.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant
                )
                if (state.connected) {
                    Spacer(Modifier.height(6.dp))
                    Text(
                        "同时在线 ${state.onlineClients.coerceAtLeast(1)} 台设备",
                        fontSize = 12.5.sp,
                        color = MaterialTheme.colorScheme.primary
                    )
                    if (state.onlineClientList.isNotEmpty()) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            state.onlineClientList.joinToString("  ·  ") { onlineClientLabel(it) },
                            fontSize = 11.5.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
                            maxLines = 3,
                            overflow = TextOverflow.Ellipsis,
                            modifier = Modifier.padding(horizontal = 8.dp)
                        )
                    }
                }
                Spacer(Modifier.height(18.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                    OutlinedButton(onClick = {
                        me?.let {
                            if (it.userId > 0) {
                                clipboard.setText(androidx.compose.ui.text.AnnotatedString(it.userId.toString()))
                                Toast.makeText(context, "已复制 QQ 号", Toast.LENGTH_SHORT).show()
                            }
                        }
                    }) { Text("复制 QQ 号") }
                    Button(onClick = {
                        showProfile = false
                        scope.launch {
                            refreshing = true
                            onRefresh()
                            refreshing = false
                        }
                    }) { Text("刷新数据") }
                }
            }
        }
    }

    when (dialog) {
        "add_friend" -> AlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text("加好友") },
            text = {
                Column {
                    Text("输入对方的 QQ 号，复制验证消息后发送给对方。", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(10.dp))
                    OutlinedTextField(
                        value = friendQq,
                        onValueChange = { friendQq = it.filter { c -> c.isDigit() }.take(14) },
                        label = { Text("对方 QQ 号") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                }
            },
            confirmButton = {
                TextButton(onClick = {
                    val qq = friendQq.trim()
                    if (qq.isNotEmpty()) {
                        clipboard.setText(androidx.compose.ui.text.AnnotatedString("你好，我想加你为 QQ 好友，我的 QQ 是 ${state.me?.userId ?: ""}"))
                        Toast.makeText(context, "已复制验证消息", Toast.LENGTH_SHORT).show()
                    }
                    dialog = null
                }) { Text("复制验证消息") }
            },
            dismissButton = { TextButton(onClick = { dialog = null }) { Text("关闭") } }
        )
        null -> Unit
        else -> AlertDialog(
            onDismissRequest = { dialog = null },
            title = { Text("提示") },
            text = { Text(dialog ?: "") },
            confirmButton = { TextButton(onClick = { dialog = null }) { Text("知道了") } }
        )
    }
}

@Composable
private fun ConversationRow(item: ConversationItem, onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)
            .padding(horizontal = 14.dp, vertical = 11.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Avatar(item.avatar, item.title, 48.dp)
        Spacer(Modifier.width(12.dp))
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = item.title,
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 16.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f, fill = false)
                )
                item.memberCount?.let { count ->
                    Spacer(Modifier.width(6.dp))
                    Text("($count)", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                Spacer(Modifier.weight(1f))
                if (item.lastAt > 0) {
                    Text(
                        text = formatChatTime(item.lastAt),
                        fontSize = 11.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
            Spacer(Modifier.height(4.dp))
            val preview = buildString {
                if (item.lastFromSelf && item.lastText != "暂无消息") append("我：")
                else if (item.target.kind == com.qinglan.chat.data.TargetKind.GROUP && !item.lastSenderName.isNullOrBlank() && item.lastText != "暂无消息") {
                    append(item.lastSenderName).append("：")
                }
                append(item.lastText)
            }
            Text(
                text = preview,
                fontSize = 13.5.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}