package com.qinglan.chat.ui

import android.content.Intent
import android.net.Uri
import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.aspectRatio
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Check
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Description
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.EssenceMessageItem
import com.qinglan.chat.data.GroupFileItem
import com.qinglan.chat.data.GroupFilesPage
import com.qinglan.chat.data.GroupJoinRequestItem
import com.qinglan.chat.data.GroupNoticeItem
import com.qinglan.chat.data.MemberItem
import com.qinglan.chat.data.QQTextResolver
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.launch
import java.util.Locale

// MARK: - 群成员

@Composable
fun ColumnScope.GroupMembersPage(
    groupId: Long,
    state: UiState,
    vm: ChatViewModel,
    onMemberClick: (MemberItem) -> Unit,
    onManageGroup: () -> Unit
) {
    val members = state.groupMembers[groupId].orEmpty()
    val meId = state.me?.userId ?: 0
    val myRole = members.firstOrNull { it.userId == meId }?.role ?: "member"
    val canManage = myRole == "owner" || myRole == "admin"
    var showInvite by remember { mutableStateOf(false) }
    var showRemove by remember { mutableStateOf(false) }
    LaunchedEffect(groupId) { vm.loadGroupMembers(groupId, force = true) }
    if (showInvite) {
        GroupInviteSheet(
            groupId = groupId,
            groupName = state.groups.firstOrNull { it.groupId == groupId }?.displayName ?: "群聊",
            avatar = state.groups.firstOrNull { it.groupId == groupId }?.avatar,
            onDismiss = { showInvite = false }
        )
    }
    if (showRemove) {
        GroupMemberRemoveSheet(
            groupId = groupId,
            state = state,
            vm = vm,
            onDismiss = { showRemove = false }
        )
    }
    if (state.memberLoading.contains(groupId) && members.isEmpty()) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) { LoadingCenter() }
        return
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        item {
            Row(
                Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp),
                horizontalArrangement = Arrangement.spacedBy(10.dp)
            ) {
                FilledTonalButton(onClick = { showInvite = true }, modifier = Modifier.weight(1f)) {
                    Icon(Icons.Filled.Add, contentDescription = null, modifier = Modifier.size(18.dp))
                    Spacer(Modifier.width(6.dp))
                    Text("邀请好友")
                }
                if (canManage) {
                    OutlinedButton(onClick = { showRemove = true }, modifier = Modifier.weight(1f)) {
                        Icon(Icons.Filled.Remove, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.width(6.dp))
                        Text("移除成员")
                    }
                }
            }
        }
        if (canManage) {
            item {
                Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 2.dp)) {
                    OutlinedButton(onClick = onManageGroup, modifier = Modifier.fillMaxWidth()) {
                        Text("进入群管理")
                    }
                }
            }
        }
        items(members, key = { it.userId }) { m ->
            Row(
                Modifier.fillMaxWidth().clickable { onMemberClick(m) }
                    .padding(horizontal = 16.dp, vertical = 8.dp),
                verticalAlignment = Alignment.CenterVertically
            ) {
                Avatar(m.avatar, m.displayName, 42.dp)
                Spacer(Modifier.width(12.dp))
                Column(Modifier.weight(1f)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(m.displayName, fontWeight = FontWeight.Medium, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        m.roleBadge?.let { badge ->
                            Spacer(Modifier.width(6.dp))
                            Surface(
                                color = if (m.role == "owner") Color(0xFFF5A623) else MaterialTheme.colorScheme.primary,
                                shape = RoundedCornerShape(4.dp)
                            ) {
                                Text(badge, color = if (m.role == "owner") Color(0xFF3B2600) else MaterialTheme.colorScheme.onPrimary, fontSize = 9.5.sp, modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp))
                            }
                        }
                        if (!m.title.isNullOrBlank()) {
                            Spacer(Modifier.width(6.dp))
                            Surface(color = MaterialTheme.colorScheme.secondaryContainer, shape = RoundedCornerShape(4.dp)) {
                                Text(m.title, fontSize = 9.5.sp, color = MaterialTheme.colorScheme.onSecondaryContainer, modifier = Modifier.padding(horizontal = 4.dp, vertical = 1.dp))
                            }
                        }
                    }
                    Text(
                        "QQ ${m.userId}" + if (m.isBanned) " · 已禁言" else "",
                        fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
            }
            ChatRowDivider(startPadding = 70.dp)
        }
    }
}

// MARK: - 成员管理

@Composable
fun ColumnScope.MemberManagePage(
    groupId: Long,
    member: MemberItem,
    state: UiState,
    vm: ChatViewModel,
    onBack: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val meId = state.me?.userId ?: 0
    val members = state.groupMembers[groupId].orEmpty()
    val myRole = members.firstOrNull { it.userId == meId }?.role ?: "member"
    val current = members.firstOrNull { it.userId == member.userId } ?: member
    val isSelf = current.userId == meId
    val canManage = myRole == "owner" || myRole == "admin"
    val canActOnTarget = canManage && !isSelf && current.role != "owner" && !(myRole == "admin" && current.role == "admin")

    var editDialog by remember { mutableStateOf<String?>(null) }
    var confirmKick by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }

    Column(Modifier.fillMaxWidth().weight(1f)) {
        SubPageHeader("成员管理", onBack)
        LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
            item {
                Column(
                    Modifier.fillMaxWidth().padding(vertical = 10.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Avatar(current.avatar, current.displayName, 64.dp)
                    Spacer(Modifier.height(6.dp))
                    Text(current.displayName, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
                    Spacer(Modifier.height(3.dp))
                    Text(
                        "QQ ${current.userId}" + (current.roleBadge?.let { " · $it" } ?: "") + (current.title?.takeIf { it.isNotBlank() }?.let { " · $it" } ?: ""),
                        fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                }
            }
            item {
                if (busy) {
                    Box(Modifier.fillMaxWidth().height(56.dp), contentAlignment = Alignment.Center) { LoadingCenter() }
                }
            }
            if (isSelf || canManage) {
                item {
                    SectionTitle("群名片")
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp).clickable { editDialog = "card" }
                    ) {
                        Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
                            Text("修改群名片", fontSize = 15.sp, modifier = Modifier.weight(1f))
                            Text(current.card?.ifBlank { "未设置" } ?: "未设置", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                            Spacer(Modifier.width(4.dp))
                            Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
                        }
                    }
                }
            }
            if (canActOnTarget) {
                item {
                    SectionTitle("禁言")
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp)
                    ) {
                        Column(Modifier.padding(12.dp)) {
                            Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                                OutlinedButton(
                                    onClick = {
                                        busy = true
                                        scope.launch {
                                            val ok = vm.setGroupBan(groupId, current.userId, 600)
                                            busy = false
                                            Toast.makeText(context, if (ok) "已禁言 10 分钟" else "操作失败", Toast.LENGTH_SHORT).show()
                                            if (ok) vm.loadGroupMembers(groupId, force = true)
                                        }
                                    },
                                    modifier = Modifier.weight(1f)
                                ) { Text("10分钟", fontSize = 13.sp) }
                                OutlinedButton(
                                    onClick = {
                                        busy = true
                                        scope.launch {
                                            val ok = vm.setGroupBan(groupId, current.userId, 3600)
                                            busy = false
                                            Toast.makeText(context, if (ok) "已禁言 1 小时" else "操作失败", Toast.LENGTH_SHORT).show()
                                            if (ok) vm.loadGroupMembers(groupId, force = true)
                                        }
                                    },
                                    modifier = Modifier.weight(1f)
                                ) { Text("1小时", fontSize = 13.sp) }
                                OutlinedButton(
                                    onClick = {
                                        busy = true
                                        scope.launch {
                                            val ok = vm.setGroupBan(groupId, current.userId, 86400)
                                            busy = false
                                            Toast.makeText(context, if (ok) "已禁言 1 天" else "操作失败", Toast.LENGTH_SHORT).show()
                                            if (ok) vm.loadGroupMembers(groupId, force = true)
                                        }
                                    },
                                    modifier = Modifier.weight(1f)
                                ) { Text("1天", fontSize = 13.sp) }
                            }
                            Spacer(Modifier.height(8.dp))
                            OutlinedButton(
                                onClick = {
                                    busy = true
                                    scope.launch {
                                        val ok = vm.setGroupBan(groupId, current.userId, 0)
                                        busy = false
                                        Toast.makeText(context, if (ok) "已解除禁言" else "操作失败", Toast.LENGTH_SHORT).show()
                                        if (ok) vm.loadGroupMembers(groupId, force = true)
                                    }
                                },
                                modifier = Modifier.fillMaxWidth()
                            ) { Text("解除禁言") }
                        }
                    }
                }
                if (myRole == "owner") {
                    item {
                        SectionTitle("管理员")
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp)
                        ) {
                            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 9.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text("设为管理员", fontSize = 15.sp, modifier = Modifier.weight(1f))
                                Switch(
                                    checked = current.role == "admin",
                                    onCheckedChange = { enable ->
                                        busy = true
                                        scope.launch {
                                            val ok = vm.setGroupAdmin(groupId, current.userId, enable)
                                            busy = false
                                            Toast.makeText(context, if (ok) (if (enable) "已设为管理员" else "已取消管理员") else "操作失败", Toast.LENGTH_SHORT).show()
                                            if (ok) vm.loadGroupMembers(groupId, force = true)
                                        }
                                    }
                                )
                            }
                        }
                    }
                    item {
                        SectionTitle("群头衔")
                        Surface(
                            shape = RoundedCornerShape(14.dp),
                            color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp).clickable { editDialog = "title" }
                        ) {
                            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 13.dp), verticalAlignment = Alignment.CenterVertically) {
                                Text("设置专属头衔", fontSize = 15.sp, modifier = Modifier.weight(1f))
                                Text(current.title?.ifBlank { "未设置" } ?: "未设置", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Spacer(Modifier.width(4.dp))
                                Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
                            }
                        }
                    }
                }
                item {
                    TextButton(
                        onClick = { confirmKick = true },
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp)
                    ) { Text("移出本群", color = MaterialTheme.colorScheme.error) }
                }
            }
            item { Spacer(Modifier.height(12.dp)) }
        }
    }

    val dialog = editDialog
    if (dialog != null) {
        val (title, initial, hint) = when (dialog) {
            "title" -> Triple("设置专属头衔", current.title.orEmpty(), "留空则清除头衔")
            else -> Triple("修改群名片", current.card.orEmpty(), "留空则使用 QQ 昵称")
        }
        TextEditDialog(
            title = title,
            initial = initial,
            hint = hint,
            onDismiss = { editDialog = null },
            onConfirm = { value ->
                editDialog = null
                busy = true
                scope.launch {
                    val ok = if (dialog == "title") {
                        vm.setGroupSpecialTitle(groupId, current.userId, value)
                    } else {
                        vm.setGroupCard(groupId, current.userId, value)
                    }
                    busy = false
                    Toast.makeText(context, if (ok) "已保存" else "操作失败", Toast.LENGTH_SHORT).show()
                    if (ok) vm.loadGroupMembers(groupId, force = true)
                }
            }
        )
    }

    if (confirmKick) {
        AlertDialog(
            onDismissRequest = { confirmKick = false },
            title = { Text("移出 ${current.displayName}") },
            text = { Text("该成员将不再位于本群中。") },
            confirmButton = {
                TextButton(onClick = {
                    confirmKick = false
                    busy = true
                    scope.launch {
                        val ok = vm.kickGroupMember(groupId, current.userId)
                        busy = false
                        if (ok) {
                            Toast.makeText(context, "已移出本群", Toast.LENGTH_SHORT).show()
                            vm.loadGroupMembers(groupId, force = true)
                            onBack()
                        } else {
                            Toast.makeText(context, "操作失败", Toast.LENGTH_SHORT).show()
                        }
                    }
                }) { Text("移出", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = { TextButton(onClick = { confirmKick = false }) { Text("取消") } }
        )
    }
}

// MARK: - 群管理

@Composable
fun ColumnScope.GroupAdminPage(
    groupId: Long,
    state: UiState,
    vm: ChatViewModel,
    onMembers: () -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val members = state.groupMembers[groupId].orEmpty()
    var allShut by remember { mutableStateOf(false) }
    var loaded by remember { mutableStateOf(false) }
    LaunchedEffect(groupId) {
        vm.loadGroupMembers(groupId)
        val detail = vm.fetchGroupDetail(groupId)
        allShut = detail?.allShut ?: false
        loaded = true
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        item {
            SectionTitle("群设置")
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp)
            ) {
                Column(Modifier.padding(horizontal = 14.dp, vertical = 6.dp)) {
                    Row(Modifier.fillMaxWidth().padding(vertical = 8.dp), verticalAlignment = Alignment.CenterVertically) {
                        Column(Modifier.weight(1f)) {
                            Text("全员禁言", fontSize = 15.sp)
                            Text("开启后仅管理员可发言", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        Switch(
                            checked = allShut,
                            enabled = loaded,
                            onCheckedChange = { enable ->
                                allShut = enable
                                scope.launch {
                                    val ok = vm.setGroupWholeBan(groupId, enable)
                                    if (!ok) {
                                        allShut = !enable
                                        Toast.makeText(context, "操作失败", Toast.LENGTH_SHORT).show()
                                    } else {
                                        Toast.makeText(context, if (enable) "已开启全员禁言" else "已关闭全员禁言", Toast.LENGTH_SHORT).show()
                                    }
                                }
                            }
                        )
                    }
                    ChatRowDivider(startPadding = 0.dp)
                    Row(
                        Modifier.fillMaxWidth().clickable(onClick = onMembers).padding(vertical = 13.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("成员管理", fontSize = 15.sp, modifier = Modifier.weight(1f))
                        Text("禁言、管理员、头衔、移出", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        Spacer(Modifier.width(4.dp))
                        Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
                    }
                }
            }
        }
        item {
            SectionTitle("管理员列表")
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp)
            ) {
                Column(Modifier.padding(vertical = 6.dp)) {
                    val list = members.filter { it.role == "owner" || it.role == "admin" }
                    if (list.isEmpty()) {
                        Text("暂无管理员信息", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(14.dp))
                    } else {
                        list.forEach { m ->
                            Row(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                                Avatar(m.avatar, m.displayName, 32.dp)
                                Spacer(Modifier.width(10.dp))
                                Text(m.displayName, fontSize = 14.5.sp, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(m.roleBadge ?: "", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 群公告

@Composable
fun ColumnScope.GroupNoticesPage(
    groupId: Long,
    state: UiState,
    vm: ChatViewModel,
    onChanged: () -> Unit = {}
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val members = state.groupMembers[groupId].orEmpty()
    val meId = state.me?.userId ?: 0
    val myRole = members.firstOrNull { it.userId == meId }?.role ?: "member"
    val canManage = myRole == "owner" || myRole == "admin"
    var notices by remember { mutableStateOf<List<GroupNoticeItem>>(emptyList()) }
    var loaded by remember { mutableStateOf(false) }
    var publish by remember { mutableStateOf(false) }
    var busy by remember { mutableStateOf(false) }

    suspend fun reload() {
        notices = vm.fetchGroupNotices(groupId)
        loaded = true
    }
    LaunchedEffect(groupId) {
        vm.loadGroupMembers(groupId)
        reload()
    }

    Column(Modifier.fillMaxWidth().weight(1f)) {
        if (canManage) {
            Row(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 8.dp)) {
                Button(onClick = { publish = true }, modifier = Modifier.fillMaxWidth()) { Text("发布群公告") }
            }
        }
        if (loaded && notices.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text("暂无群公告", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
                items(notices, key = { it.id }) { n ->
                    Surface(
                        shape = RoundedCornerShape(14.dp),
                        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
                    ) {
                        Column(Modifier.padding(14.dp)) {
                            if (n.publishTime > 0) {
                                Text(formatFullTime(n.publishTime.toLong()), fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                Spacer(Modifier.height(6.dp))
                            }
                            Text(n.text.ifBlank { "（无文字内容）" }, fontSize = 15.sp, lineHeight = 22.sp)
                            n.imageUrls.forEach { u ->
                                Spacer(Modifier.height(8.dp))
                                AsyncImage(
                                    model = u, contentDescription = null,
                                    contentScale = ContentScale.FillWidth,
                                    modifier = Modifier.fillMaxWidth().clip(RoundedCornerShape(10.dp))
                                )
                            }
                        }
                    }
                }
            }
        }
    }

    if (publish) {
        var text by remember { mutableStateOf("") }
        AlertDialog(
            onDismissRequest = { if (!busy) publish = false },
            title = { Text("发布群公告") },
            text = {
                OutlinedTextField(
                    value = text,
                    onValueChange = { text = it },
                    placeholder = { Text("公告内容", fontSize = 13.sp) },
                    minLines = 4,
                    maxLines = 8,
                    modifier = Modifier.fillMaxWidth()
                )
            },
            confirmButton = {
                TextButton(
                    enabled = !busy && text.isNotBlank(),
                    onClick = {
                        busy = true
                        scope.launch {
                            val ok = vm.publishGroupNotice(groupId, text)
                            busy = false
                            publish = false
                            Toast.makeText(context, if (ok) "公告已发布" else "发布失败", Toast.LENGTH_SHORT).show()
                            if (ok) reload()
                        }
                    }
                ) { Text(if (busy) "正在发布…" else "发布") }
            },
            dismissButton = { TextButton(enabled = !busy, onClick = { publish = false }) { Text("取消") } }
        )
    }
}

// MARK: - 群文件

@Composable
fun ColumnScope.GroupFilesContent(groupId: Long, vm: ChatViewModel) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    var stack by remember { mutableStateOf<List<Pair<String, String>>>(emptyList()) }
    var page by remember { mutableStateOf(GroupFilesPage(emptyList(), emptyList())) }
    var loading by remember { mutableStateOf(true) }
    var busyFile by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(groupId, stack) {
        loading = true
        page = vm.fetchGroupFiles(groupId, stack.lastOrNull()?.first)
        loading = false
    }

    if (loading) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) { LoadingCenter() }
        return
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        if (stack.isNotEmpty()) {
            item {
                Row(
                    Modifier.fillMaxWidth().clickable { stack = stack.dropLast(1) }
                        .padding(horizontal = 16.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Text("‹ 返回上一级", fontSize = 14.5.sp, color = MaterialTheme.colorScheme.primary)
                    Spacer(Modifier.weight(1f))
                    Text(stack.joinToString(" / ") { it.second }, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
                }
                ChatRowDivider(startPadding = 16.dp)
            }
        }
        if (page.folders.isNotEmpty()) {
            item { SectionTitle("文件夹") }
            items(page.folders, key = { it.id }) { f ->
                Row(
                    Modifier.fillMaxWidth().clickable { stack = stack + (f.folderId to f.name) }
                        .padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Filled.Folder, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(f.name, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text("${f.totalFileCount} 个文件" + (if (f.creatorName.isNotBlank()) " · ${f.creatorName}" else ""), fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(20.dp))
                }
                ChatRowDivider(startPadding = 48.dp)
            }
        }
        if (page.files.isNotEmpty()) {
            item { SectionTitle("文件") }
            items(page.files, key = { it.id }) { f ->
                Row(
                    Modifier.fillMaxWidth().clickable {
                        if (busyFile == null) {
                            busyFile = f.id
                            scope.launch {
                                val url = vm.groupFileDownloadUrl(groupId, f.fileId, f.busid)
                                busyFile = null
                                if (url.isNullOrBlank()) {
                                    Toast.makeText(context, "获取下载链接失败", Toast.LENGTH_SHORT).show()
                                } else {
                                    try {
                                        context.startActivity(Intent(Intent.ACTION_VIEW, Uri.parse(url)))
                                    } catch (_: Exception) {
                                        Toast.makeText(context, "无法打开下载链接", Toast.LENGTH_SHORT).show()
                                    }
                                }
                            }
                        }
                    }.padding(horizontal = 16.dp, vertical = 10.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Icon(Icons.Filled.Description, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(22.dp))
                    Spacer(Modifier.width(10.dp))
                    Column(Modifier.weight(1f)) {
                        Text(f.name, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                        Text(
                            "${formatFileSize(f.size)} · ${f.uploaderName.ifBlank { "未知" }}" + (if (f.uploadTime > 0) " · ${formatShortDate(f.uploadTime.toLong())}" else ""),
                            fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    if (busyFile == f.id) LoadingCenter() else Text("下载", fontSize = 13.sp, color = MaterialTheme.colorScheme.primary)
                }
                ChatRowDivider(startPadding = 48.dp)
            }
        }
        if (page.folders.isEmpty() && page.files.isEmpty()) {
            item {
                Box(Modifier.fillMaxWidth().height(200.dp), contentAlignment = Alignment.Center) {
                    Text("文件夹为空", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
        }
    }
}

private fun formatFileSize(size: Long): String {
    if (size < 1024) return "$size B"
    val kb = size / 1024.0
    if (kb < 1024) return String.format(Locale.US, "%.1f KB", kb)
    val mb = kb / 1024.0
    if (mb < 1024) return String.format(Locale.US, "%.1f MB", mb)
    return String.format(Locale.US, "%.2f GB", mb / 1024.0)
}

private fun formatShortDate(ts: Long): String {
    return try {
        java.text.SimpleDateFormat("MM-dd HH:mm", Locale.CHINA).format(java.util.Date(ts * 1000L))
    } catch (_: Exception) { "" }
}

// MARK: - 群相册

@Composable
fun ColumnScope.GroupAlbumPage(target: ChatTarget, state: UiState, onPreviewImage: (String) -> Unit) {
    val list = state.messages[target.key()].orEmpty()
    val photos = remember(list) { list.mapNotNull { it.imageUrl }.reversed() }
    if (photos.isEmpty()) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
            Text("相册里还没有图片", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        items(photos.chunked(3)) { row ->
            Row(Modifier.fillMaxWidth().padding(horizontal = 4.dp), horizontalArrangement = Arrangement.spacedBy(3.dp)) {
                row.forEach { u ->
                    AsyncImage(
                        model = u,
                        contentDescription = "图片",
                        contentScale = ContentScale.Crop,
                        modifier = Modifier.weight(1f).aspectRatio(1f).clip(RoundedCornerShape(4.dp)).clickable { onPreviewImage(u) }
                    )
                }
                repeat(3 - row.size) { Spacer(Modifier.weight(1f).aspectRatio(1f)) }
            }
            Spacer(Modifier.height(3.dp))
        }
    }
}

// MARK: - 精华消息

@Composable
fun ColumnScope.GroupEssencePage(
    groupId: Long,
    state: UiState,
    vm: ChatViewModel,
    onPreviewImage: (String) -> Unit
) {
    val context = LocalContext.current
    val scope = rememberCoroutineScope()
    val members = state.groupMembers[groupId].orEmpty()
    val meId = state.me?.userId ?: 0
    val myRole = members.firstOrNull { it.userId == meId }?.role ?: "member"
    val canManage = myRole == "owner" || myRole == "admin"
    var items by remember { mutableStateOf<List<EssenceMessageItem>>(emptyList()) }
    var loading by remember { mutableStateOf(true) }

    suspend fun reload() {
        items = vm.fetchEssenceMessages(groupId)
        loading = false
    }
    LaunchedEffect(groupId) {
        vm.loadGroupMembers(groupId)
        reload()
    }

    if (loading) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) { LoadingCenter() }
        return
    }
    if (items.isEmpty()) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
            Text("暂无精华消息", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        items(items, key = { it.id }) { e ->
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
            ) {
                Column(Modifier.padding(14.dp)) {
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        Text(e.senderNick, fontWeight = FontWeight.Medium, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.primary, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                        if (e.time > 0) Text(formatShortDate(e.time.toLong()), fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                    Spacer(Modifier.height(5.dp))
                    Text(e.text, fontSize = 14.5.sp, lineHeight = 21.sp)
                    if (!e.imageUrl.isNullOrBlank()) {
                        Spacer(Modifier.height(8.dp))
                        AsyncImage(
                            model = e.imageUrl, contentDescription = null,
                            contentScale = ContentScale.Crop,
                            modifier = Modifier.fillMaxWidth().height(150.dp).clip(RoundedCornerShape(10.dp)).clickable { onPreviewImage(e.imageUrl) }
                        )
                    }
                    if (canManage) {
                        Spacer(Modifier.height(8.dp))
                        TextButton(
                            onClick = {
                                scope.launch {
                                    val ok = vm.removeEssenceMessage(e.id)
                                    Toast.makeText(context, if (ok) "已移出精华" else "操作失败", Toast.LENGTH_SHORT).show()
                                    if (ok) reload()
                                }
                            },
                            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 0.dp)
                        ) { Text("移出精华", color = MaterialTheme.colorScheme.error, fontSize = 13.sp) }
                    }
                }
            }
        }
    }
}

// MARK: - 查找聊天记录

@Composable
fun ColumnScope.ChatHistorySearchPage(
    target: ChatTarget,
    state: UiState,
    onOpenTarget: (ChatTarget) -> Unit
) {
    var query by remember { mutableStateOf("") }
    val all = state.messages[target.key()].orEmpty()
    val results = if (query.isBlank()) all else all.filter { m ->
        QQTextResolver.resolveDisplayText(m, state).contains(query, ignoreCase = true) || m.senderName.contains(query, ignoreCase = true)
    }
    Column(Modifier.fillMaxWidth().weight(1f)) {
        OutlinedTextField(
            value = query,
            onValueChange = { query = it },
            singleLine = true,
            leadingIcon = { Icon(Icons.Filled.Search, contentDescription = null) },
            placeholder = { Text("搜索聊天记录", fontSize = 14.sp) },
            modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
        )
        if (results.isEmpty()) {
            Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
                Text("没有找到相关记录", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
        } else {
            LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
                items(results.reversed(), key = { it.key }) { m ->
                    Row(
                        Modifier.fillMaxWidth().clickable { onOpenTarget(target) }
                            .padding(horizontal = 16.dp, vertical = 9.dp)
                    ) {
                        Column(Modifier.weight(1f)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                Text(m.senderName, fontSize = 13.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Spacer(Modifier.width(8.dp))
                                Text(formatChatTime(m.time), fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                            }
                            Spacer(Modifier.height(2.dp))
                            Text(QQTextResolver.resolveDisplayText(m, state).ifBlank { "[消息]" }, fontSize = 14.sp, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                    }
                    ChatRowDivider(startPadding = 16.dp)
                }
            }
        }
    }
}

// MARK: - 入群申请（内嵌页）

@Composable
fun ColumnScope.GroupJoinRequestsPage(groupId: Long, state: UiState, vm: ChatViewModel) {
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
    val d = detail
    if (d != null) {
        Column(Modifier.fillMaxWidth().weight(1f).padding(horizontal = 20.dp, vertical = 8.dp)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                TextButton(onClick = { detail = null }, contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 0.dp)) { Text("‹ 返回") }
            }
            Spacer(Modifier.height(6.dp))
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
            Row(Modifier.fillMaxWidth(), horizontalArrangement = Arrangement.spacedBy(12.dp)) {
                OutlinedButton(onClick = { decide(d, false) }, modifier = Modifier.weight(1f).height(48.dp)) { Text("拒绝") }
                Button(onClick = { decide(d, true) }, modifier = Modifier.weight(1f).height(48.dp)) { Text("同意") }
            }
        }
        return
    }
    if (loaded && items.isEmpty()) {
        Box(Modifier.fillMaxWidth().weight(1f), contentAlignment = Alignment.Center) {
            Text("暂无入群申请", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        return
    }
    LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
        items(items, key = { it.flag }) { item ->
            Row(
                Modifier.fillMaxWidth().clickable { detail = item }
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
                    LoadingCenter()
                } else {
                    IconButton(onClick = { decide(item, false) }) {
                        Icon(Icons.Filled.Close, contentDescription = "拒绝", tint = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.size(21.dp))
                    }
                    IconButton(onClick = { decide(item, true) }) {
                        Icon(Icons.Filled.Check, contentDescription = "同意", tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(23.dp))
                    }
                }
            }
            ChatRowDivider(startPadding = 72.dp)
        }
    }
}