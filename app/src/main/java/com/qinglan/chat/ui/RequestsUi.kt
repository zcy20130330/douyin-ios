package com.qinglan.chat.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.FriendRequestItem
import com.qinglan.chat.data.GroupJoinRequestItem
import kotlinx.coroutines.launch
import java.text.SimpleDateFormat
import java.util.Date
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FriendRequestsSheet(vm: ChatViewModel, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<FriendRequestItem>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<FriendRequestItem?>(null) }
    var busy by remember { mutableStateOf<Set<String>>(emptySet()) }

    LaunchedEffect(Unit) {
        items = vm.loadFriendRequests()
        loaded = true
    }

    fun decide(item: FriendRequestItem, approve: Boolean) {
        if (busy.contains(item.flag)) return
        busy = busy + item.flag
        scope.launch {
            val ok = vm.decideFriendRequest(item.flag, approve)
            if (ok) items = items.filterNot { it.flag == item.flag }
            busy = busy - item.flag
            if (detail?.flag == item.flag) detail = null
            vm.refreshAll()
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.statusBarsPadding(),
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        dragHandle = null
    ) {
        Column(
            Modifier.fillMaxWidth().fillMaxHeight().padding(bottom = 18.dp)
        ) {
            val d = detail
            if (d == null) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("好友申请", fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                    Spacer(Modifier.weight(1f))
                    if (items.isNotEmpty()) Text("${items.size} 条", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Filled.Close, contentDescription = "关闭")
                    }
                }
                if (loaded && items.isEmpty()) {
                    Box(Modifier.fillMaxWidth().height(280.dp), contentAlignment = Alignment.Center) {
                        Text("暂无好友申请", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                } else {
                    LazyColumn(Modifier.fillMaxWidth()) {
                        items(items, key = { it.flag }) { item ->
                            Row(
                                modifier = Modifier.fillMaxWidth().clickable { detail = item }
                                    .padding(start = 16.dp, end = 8.dp, top = 10.dp, bottom = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Avatar(item.avatar, item.displayName, 44.dp)
                                Spacer(Modifier.width(12.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(item.displayName, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("QQ ${item.userId}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                if (busy.contains(item.flag)) {
                                    Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) { LoadingCenter() }
                                } else {
                                    RequestActionButtons(
                                        onApprove = { decide(item, true) },
                                        onReject = { decide(item, false) }
                                    )
                                }
                            }
                            ChatRowDivider(startPadding = 72.dp)
                        }
                    }
                }
            } else {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = { detail = null }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                    Text("好友申请", fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                }
                Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Avatar(d.avatar, d.displayName, 56.dp)
                        Spacer(Modifier.width(14.dp))
                        Column {
                            Text(d.displayName, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                            Spacer(Modifier.height(2.dp))
                            Text("QQ ${d.userId}", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    Spacer(Modifier.height(18.dp))
                    Text("验证消息", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(6.dp))
                    Text(d.applicationText, fontSize = 15.sp)
                    if (!d.source.isNullOrBlank()) {
                        Spacer(Modifier.height(14.dp))
                        Text("来源", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.height(4.dp))
                        Text(sourceLabel(d.source), fontSize = 14.sp)
                    }
                    if (d.time != null && d.time > 0) {
                        Spacer(Modifier.height(14.dp))
                        Text("时间", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.height(4.dp))
                        Text(formatFullTime(d.time.toLong()), fontSize = 14.sp)
                    }
                    Spacer(Modifier.height(22.dp))
                    if (busy.contains(d.flag)) {
                        Box(Modifier.fillMaxWidth().height(52.dp), contentAlignment = Alignment.Center) { LoadingCenter() }
                    } else {
                        Row(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            androidx.compose.material3.OutlinedButton(
                                onClick = { decide(d, false) },
                                modifier = Modifier.weight(1f).height(48.dp)
                            ) { Text("拒绝") }
                            androidx.compose.material3.Button(
                                onClick = { decide(d, true) },
                                modifier = Modifier.weight(1f).height(48.dp)
                            ) { Text("同意") }
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun RequestActionButtons(onApprove: () -> Unit, onReject: () -> Unit) {
    Row(verticalAlignment = Alignment.CenterVertically) {
        IconButton(onClick = onReject, modifier = Modifier.padding(start = 6.dp, end = 6.dp)) {
            Icon(Icons.Filled.Close, contentDescription = "拒绝", tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(21.dp))
        }
        IconButton(onClick = onApprove, modifier = Modifier.padding(start = 6.dp, end = 10.dp)) {
            Icon(Icons.Filled.Check, contentDescription = "同意", tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(23.dp))
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun GroupJoinRequestsSheet(groupId: Long, groupName: String, vm: ChatViewModel, onDismiss: () -> Unit) {
    val scope = rememberCoroutineScope()
    var items by remember { mutableStateOf<List<GroupJoinRequestItem>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var detail by remember { mutableStateOf<GroupJoinRequestItem?>(null) }
    var busy by remember { mutableStateOf<Set<String>>(emptySet()) }

    LaunchedEffect(groupId) {
        items = vm.loadGroupJoinRequests(groupId)
        loaded = true
    }

    fun decide(item: GroupJoinRequestItem, approve: Boolean) {
        if (busy.contains(item.flag)) return
        busy = busy + item.flag
        scope.launch {
            val ok = vm.decideGroupJoinRequest(groupId, item.flag, approve)
            if (ok) items = items.filterNot { it.flag == item.flag }
            busy = busy - item.flag
            if (detail?.flag == item.flag) detail = null
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.statusBarsPadding(),
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        dragHandle = null
    ) {
        Column(Modifier.fillMaxWidth().fillMaxHeight().padding(bottom = 18.dp)) {
            val d = detail
            if (d == null) {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("入群申请", fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                    Spacer(Modifier.width(8.dp))
                    Text(groupName, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f))
                    if (items.isNotEmpty()) Text("${items.size} 条", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    IconButton(onClick = onDismiss) {
                        Icon(Icons.Filled.Close, contentDescription = "关闭")
                    }
                }
                if (loaded && items.isEmpty()) {
                    Box(Modifier.fillMaxWidth().height(280.dp), contentAlignment = Alignment.Center) {
                        Text("暂无入群申请", fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                } else {
                    LazyColumn(Modifier.fillMaxWidth()) {
                        items(items, key = { it.flag }) { item ->
                            Row(
                                modifier = Modifier.fillMaxWidth().clickable { detail = item }
                                    .padding(start = 16.dp, end = 8.dp, top = 10.dp, bottom = 10.dp),
                                verticalAlignment = Alignment.CenterVertically
                            ) {
                                Avatar(item.avatar, item.displayName, 44.dp)
                                Spacer(Modifier.width(12.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(item.displayName, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Text("QQ ${item.userId}", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                if (busy.contains(item.flag)) {
                                    Box(Modifier.size(44.dp), contentAlignment = Alignment.Center) { LoadingCenter() }
                                } else {
                                    RequestActionButtons(
                                        onApprove = { decide(item, true) },
                                        onReject = { decide(item, false) }
                                    )
                                }
                            }
                            ChatRowDivider(startPadding = 72.dp)
                        }
                    }
                }
            } else {
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 2.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    IconButton(onClick = { detail = null }) {
                        Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
                    }
                    Text("入群申请", fontWeight = FontWeight.SemiBold, fontSize = 17.sp)
                }
                Column(Modifier.fillMaxWidth().padding(horizontal = 20.dp, vertical = 8.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Avatar(d.avatar, d.displayName, 56.dp)
                        Spacer(Modifier.width(14.dp))
                        Column {
                            Text(d.displayName, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                            Spacer(Modifier.height(2.dp))
                            Text("QQ ${d.userId}", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    }
                    Spacer(Modifier.height(18.dp))
                    Text("申请信息", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(6.dp))
                    Text(d.applicationText, fontSize = 15.sp)
                    if (d.time != null && d.time > 0) {
                        Spacer(Modifier.height(14.dp))
                        Text("时间", fontSize = 12.5.sp, fontWeight = FontWeight.SemiBold, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.height(4.dp))
                        Text(formatFullTime(d.time.toLong()), fontSize = 14.sp)
                    }
                    Spacer(Modifier.height(22.dp))
                    if (busy.contains(d.flag)) {
                        Box(Modifier.fillMaxWidth().height(52.dp), contentAlignment = Alignment.Center) { LoadingCenter() }
                    } else {
                        Row(
                            Modifier.fillMaxWidth(),
                            horizontalArrangement = Arrangement.spacedBy(12.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            androidx.compose.material3.OutlinedButton(
                                onClick = { decide(d, false) },
                                modifier = Modifier.weight(1f).height(48.dp)
                            ) { Text("拒绝") }
                            androidx.compose.material3.Button(
                                onClick = { decide(d, true) },
                                modifier = Modifier.weight(1f).height(48.dp)
                            ) { Text("同意") }
                        }
                    }
                }
            }
        }
    }
}

private fun sourceLabel(raw: String?): String = when (raw?.lowercase()) {
    "doubt" -> "通过搜索 / 群聊添加"
    "event" -> "通过群聊添加"
    null, "" -> "未知来源"
    else -> raw
}

fun formatFullTime(ts: Long): String {
    return try {
        SimpleDateFormat("yyyy-MM-dd HH:mm:ss", Locale.CHINA).format(Date(ts * 1000L))
    } catch (_: Exception) { "—" }
}