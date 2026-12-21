package com.qinglan.chat.ui

import android.widget.Toast
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.outlined.Settings
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.material3.TopAppBar
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.ImeAction
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.AppConfig
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.FriendItem
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ContactsScreen(
    state: UiState,
    onOpen: (ChatTarget) -> Unit,
    onSendContactCard: (String, String, ChatTarget) -> Unit,
    onRefresh: suspend () -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    var query by remember { mutableStateOf("") }
    var showSettings by remember { mutableStateOf(false) }
    var friendInfo by remember { mutableStateOf<FriendItem?>(null) }
    var cardPickerFor by remember { mutableStateOf<FriendItem?>(null) }

    val filtered = state.friends.filter { f ->
        query.isBlank() || f.displayName.contains(query, true) ||
            f.userId.toString().contains(query.trim()) ||
            (f.nickname?.contains(query, true) == true)
    }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("联系人", fontWeight = FontWeight.SemiBold) },
                actions = {
                    IconButton(onClick = { showSettings = true }) {
                        Icon(Icons.Outlined.Settings, contentDescription = "设置")
                    }
                }
            )
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("搜索好友昵称或 QQ 号") },
                leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
                trailingIcon = {
                    if (query.isNotEmpty()) {
                        IconButton(onClick = { query = "" }) {
                            Icon(Icons.Filled.Close, contentDescription = "清空")
                        }
                    }
                },
                singleLine = true,
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)
            )
            if (!state.bootstrapped) {
                LoadingCenter()
            } else {
                LazyColumn(modifier = Modifier.fillMaxSize()) {
                    items(filtered, key = { it.userId }) { friend ->
                        Row(
                            modifier = Modifier.fillMaxWidth()
                                .clickable { onOpen(ChatTarget(TargetKind.FRIEND, friend.userId)) }
                                .padding(horizontal = 14.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(friend.avatar, friend.displayName, 46.dp)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(
                                    friend.displayName,
                                    fontWeight = FontWeight.Medium,
                                    fontSize = 16.sp,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis
                                )
                                Spacer(Modifier.height(2.dp))
                                Text(
                                    "QQ ${friend.userId}",
                                    fontSize = 12.5.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                            TextButton(onClick = { friendInfo = friend }) { Text("好友信息") }
                        }
                        ChatRowDivider()
                    }
                }
            }
        }
    }

    friendInfo?.let { friend ->
        ModalBottomSheet(
            onDismissRequest = { friendInfo = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 22.dp).padding(bottom = 30.dp)
            ) {
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(friend.avatar, friend.displayName, 58.dp)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(friend.displayName, fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                        Spacer(Modifier.height(3.dp))
                        Text("QQ ${friend.userId}", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        if (!friend.remark.isNullOrBlank() && !friend.nickname.isNullOrBlank()) {
                            Spacer(Modifier.height(2.dp))
                            Text("昵称：${friend.nickname}", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                }
                Spacer(Modifier.height(18.dp))
                Row(horizontalArrangement = Arrangement.spacedBy(10.dp), modifier = Modifier.fillMaxWidth()) {
                    Button(
                        onClick = {
                            friendInfo = null
                            onOpen(ChatTarget(TargetKind.FRIEND, friend.userId))
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("发消息") }
                    OutlinedButton(
                        onClick = {
                            friendInfo = null
                            cardPickerFor = friend
                        },
                        modifier = Modifier.weight(1f)
                    ) { Text("发送名片") }
                    OutlinedButton(
                        onClick = {
                            clipboard.setText(AnnotatedString(friend.userId.toString()))
                            Toast.makeText(context, "已复制 QQ 号", Toast.LENGTH_SHORT).show()
                        }
                    ) { Text("复制") }
                }
            }
        }
    }

    cardPickerFor?.let { friend ->
        val targets = remember(state.groups, state.friends) {
            state.groups.map { Triple(ChatTarget(TargetKind.GROUP, it.groupId), it.displayName, it.avatar) } +
                state.friends.map { Triple(ChatTarget(TargetKind.FRIEND, it.userId), it.displayName, it.avatar) }
        }
        ModalBottomSheet(
            onDismissRequest = { cardPickerFor = null },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(bottom = 24.dp)) {
                Text(
                    "把 ${friend.displayName} 的名片发送到",
                    fontWeight = FontWeight.SemiBold,
                    fontSize = 17.sp,
                    modifier = Modifier.padding(horizontal = 22.dp, vertical = 12.dp)
                )
                LazyColumn(modifier = Modifier.fillMaxWidth().height(420.dp)) {
                    items(targets, key = { it.first.key() }) { (target, title, avatar) ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                onSendContactCard("qq", friend.userId.toString(), target)
                                Toast.makeText(context, "已发送名片", Toast.LENGTH_SHORT).show()
                                cardPickerFor = null
                            }.padding(horizontal = 20.dp, vertical = 10.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(avatar, title, 42.dp)
                            Spacer(Modifier.width(12.dp))
                            Text(title, fontSize = 15.5.sp, fontWeight = FontWeight.Medium)
                        }
                    }
                }
            }
        }
    }

    if (showSettings) {
        ModalBottomSheet(
            onDismissRequest = { showSettings = false },
            sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
        ) {
            Column(Modifier.fillMaxWidth().padding(horizontal = 22.dp).padding(bottom = 30.dp)) {
                Text("设置", fontWeight = FontWeight.SemiBold, fontSize = 20.sp)
                Spacer(Modifier.height(16.dp))
                val me = state.me
                Row(verticalAlignment = Alignment.CenterVertically) {
                    Avatar(me?.avatar, me?.displayName ?: "QQ", 52.dp)
                    Spacer(Modifier.width(12.dp))
                    Column {
                        Text(me?.displayName ?: "未登录", fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                        Text(
                            if ((me?.userId ?: 0) > 0) "QQ ${me?.userId}" else "账号信息尚未加载",
                            fontSize = 12.5.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                }
                Spacer(Modifier.height(18.dp))
                SettingsLine("服务器", AppConfig.API_HOST + ":38443")
                SettingsLine("连接状态", if (state.connected) "WebSocket 已连接" else "正在连接 / 重连中")
                SettingsLine("同时在线", if (state.connected) "${state.onlineClients.coerceAtLeast(1)} 台设备" else "—")
                if (state.connected && state.onlineClientList.isNotEmpty()) {
                    SettingsLine(
                        "在线设备",
                        state.onlineClientList.joinToString("、") { onlineClientLabel(it) }
                    )
                }
                SettingsLine("实时序列", state.latestSeq.toString())
                SettingsLine("版本", "青岚 QQ Android 1.0（原生 Compose）")
                Spacer(Modifier.height(18.dp))
                Button(
                    onClick = {
                        showSettings = false
                        Toast.makeText(context, "正在刷新数据", Toast.LENGTH_SHORT).show()
                    },
                    modifier = Modifier.fillMaxWidth()
                ) { Text("刷新数据") }
            }
        }
    }
}

@Composable
private fun SettingsLine(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 8.dp),
        horizontalArrangement = Arrangement.SpaceBetween,
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.width(16.dp))
        Text(value, fontSize = 14.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}