package com.qinglan.chat.ui

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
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
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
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
    vm: com.qinglan.chat.data.ChatViewModel,
    onOpen: (ChatTarget) -> Unit,
    onRefresh: suspend () -> Unit
) {
    val scope = rememberCoroutineScope()
    var refreshing by remember { mutableStateOf(false) }
    var showPlusMenu by remember { mutableStateOf(false) }
    var showProfile by remember { mutableStateOf(false) }
    var showFileTransfer by remember { mutableStateOf(false) }
    var showScanner by remember { mutableStateOf(false) }

    // 预取最近群成员，保证会话列表里的 @QQ号 能直接解析成群昵称
    LaunchedEffect(state.bootstrapped, state.conversations.map { it.target.id }) {
        if (state.bootstrapped) {
            state.conversations.take(10).forEach { item ->
                if (item.target.kind == com.qinglan.chat.data.TargetKind.GROUP &&
                    state.groupMembers[item.target.id].isNullOrEmpty()
                ) {
                    vm.loadGroupMembers(item.target.id)
                }
            }
        }
    }

    if (showScanner) {
        QRScannerScreen(onClose = { showScanner = false })
        return
    }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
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
                        Column(verticalArrangement = Arrangement.Center) {
                            Text(
                                text = me?.displayName ?: "QQ",
                                fontWeight = FontWeight.SemiBold,
                                fontSize = 17.sp,
                                lineHeight = 19.sp,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis
                            )
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                OnlineDot(online = state.connected, modifier = Modifier.height(8.dp).width(8.dp))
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
                                    lineHeight = 12.sp,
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
                        DropdownMenuItem(text = { Text("传文件") }, onClick = {
                            showPlusMenu = false
                            showFileTransfer = true
                        })
                        DropdownMenuItem(text = { Text("扫一扫") }, onClick = {
                            showPlusMenu = false
                            showScanner = true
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
                                val cleanedLastText = com.qinglan.chat.data.AstrbotMessageParser.displayText(item.lastText)
                                    ?.takeIf { it.isNotBlank() } ?: item.lastText
                                ConversationRow(
                                    item = item,
                                    previewText = if (item.target.kind == com.qinglan.chat.data.TargetKind.GROUP) {
                                        com.qinglan.chat.data.QQTextResolver.resolveGroupText(cleanedLastText, item.target.id, state)
                                    } else cleanedLastText,
                                    onClick = { onOpen(item.target) }
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (showProfile) {
        ProfileSheet(state = state, vm = vm, onDismiss = { showProfile = false })
    }
    if (showFileTransfer) {
        FileTransferSheet(state = state, vm = vm, onDismiss = { showFileTransfer = false })
    }
}

@Composable
private fun ConversationRow(item: ConversationItem, previewText: String, onClick: () -> Unit) {
    Row(
        modifier = Modifier.fillMaxWidth().clickable(onClick = onClick)
            .padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Avatar(item.avatar, item.title, 50.dp)
        Spacer(Modifier.width(13.dp))
        Column(modifier = Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(
                    text = item.title,
                    fontWeight = FontWeight.Medium,
                    fontSize = 17.sp,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    modifier = Modifier.weight(1f)
                )
                if (item.lastAt > 0) {
                    Spacer(Modifier.width(8.dp))
                    Text(
                        text = formatChatTime(item.lastAt),
                        fontSize = 12.5.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        softWrap = false,
                        textAlign = androidx.compose.ui.text.style.TextAlign.End
                    )
                }
            }
            Spacer(Modifier.height(3.dp))
            val preview = buildString {
                if (item.lastFromSelf && item.lastText != "暂无消息") append("我：")
                else if (item.target.kind == com.qinglan.chat.data.TargetKind.GROUP && !item.lastSenderName.isNullOrBlank() && item.lastText != "暂无消息") {
                    append(item.lastSenderName).append("：")
                }
                append(previewText)
            }
            Text(
                text = preview,
                fontSize = 14.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        }
    }
}