package com.qinglan.chat.ui

import android.content.Context
import android.net.Uri
import android.provider.OpenableColumns
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ChevronRight
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

private data class TransferTarget(
    val target: ChatTarget,
    val title: String,
    val avatar: String?,
    val isGroup: Boolean
)

private fun queryDisplayName(context: Context, uri: Uri, fallback: String): String {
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

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun FileTransferSheet(state: UiState, vm: ChatViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var pickedTarget by remember { mutableStateOf<TransferTarget?>(null) }
    var sending by remember { mutableStateOf(false) }
    var sentFileName by remember { mutableStateOf<String?>(null) }
    var sentToTitle by remember { mutableStateOf<String?>(null) }

    val targets = remember(state.groups, state.friends) {
        val out = ArrayList<TransferTarget>()
        state.groups.forEach {
            out.add(
                TransferTarget(
                    ChatTarget(TargetKind.GROUP, it.groupId),
                    it.displayName, it.avatar, true
                )
            )
        }
        state.friends.forEach {
            out.add(
                TransferTarget(
                    ChatTarget(TargetKind.FRIEND, it.userId),
                    it.displayName, it.avatar, false
                )
            )
        }
        out
    }

    val picker = rememberLauncherForActivityResult(ActivityResultContracts.OpenDocument()) { uri ->
        val target = pickedTarget
        if (uri == null || target == null || sending) return@rememberLauncherForActivityResult
        sending = true
        scope.launch {
            try {
                val (name, mime, bytes) = withContext(Dispatchers.IO) {
                    val n = queryDisplayName(context, uri, "文件")
                    val m = context.contentResolver.getType(uri) ?: "application/octet-stream"
                    val b = context.contentResolver.openInputStream(uri)?.use { it.readBytes() }
                    Triple(n, m, b)
                }
                if (bytes != null && bytes.isNotEmpty()) {
                    val ok = withContext(Dispatchers.Main) {
                        vm.sendFileAwait(target.target, bytes, name, mime)
                    }
                    if (ok) {
                        sentFileName = name
                        sentToTitle = target.title
                    }
                }
            } catch (_: Exception) {
            } finally {
                sending = false
            }
        }
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.statusBarsPadding(),
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        dragHandle = null
    ) {
        Column(
            Modifier.fillMaxWidth().fillMaxHeight().padding(bottom = 20.dp)
        ) {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 4.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Text("传文件", fontWeight = FontWeight.SemiBold, fontSize = 19.sp, modifier = Modifier.weight(1f))
                IconButton(onClick = onDismiss) {
                    Icon(Icons.Filled.Close, contentDescription = "关闭")
                }
            }
            val sent = sentFileName
            val target = pickedTarget
            if (sending) {
                Column(
                    Modifier.fillMaxWidth().weight(1f),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    LoadingCenter("正在上传并发送…")
                    if (target != null) {
                        Spacer(Modifier.height(10.dp))
                        Text("发送给 ${target.title}", fontSize = 14.sp, fontWeight = FontWeight.Medium)
                    }
                }
            } else if (sent != null) {
                Column(
                    Modifier.fillMaxWidth().weight(1f).padding(horizontal = 24.dp),
                    verticalArrangement = Arrangement.Center,
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        Icons.Filled.CheckCircle, contentDescription = null,
                        tint = MaterialTheme.colorScheme.primary,
                        modifier = Modifier.width(56.dp).height(56.dp)
                    )
                    Spacer(Modifier.height(12.dp))
                    Text("文件已发送", fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                    Spacer(Modifier.height(6.dp))
                    Text(sent, fontSize = 14.sp, fontWeight = FontWeight.Medium, textAlign = TextAlign.Center, maxLines = 2, overflow = TextOverflow.Ellipsis)
                    if (!sentToTitle.isNullOrBlank()) {
                        Spacer(Modifier.height(3.dp))
                        Text("发送给 $sentToTitle", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Spacer(Modifier.height(18.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                        OutlinedButton(onClick = {
                            sentFileName = null
                            sentToTitle = null
                            pickedTarget = null
                        }) { Text("再传一个") }
                        Button(onClick = onDismiss) { Text("完成") }
                    }
                }
            } else {
                Text(
                    "选择要发送到的会话",
                    fontSize = 12.5.sp,
                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                    modifier = Modifier.padding(horizontal = 18.dp, vertical = 6.dp)
                )
                LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
                    items(targets, key = { it.target.key() }) { item ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable {
                                pickedTarget = item
                                picker.launch(arrayOf("*/*"))
                            }.padding(horizontal = 16.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(item.avatar, item.title, 44.dp)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(item.title, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(if (item.isGroup) "群聊" else "好友", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Icon(Icons.Filled.ChevronRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        ChatRowDivider(startPadding = 72.dp)
                    }
                }
            }
        }
    }
}