package com.qinglan.chat.ui

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.horizontalScroll
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.BoxWithConstraints
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.ExperimentalLayoutApi
import androidx.compose.foundation.layout.FlowRow
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Add
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Folder
import androidx.compose.material.icons.filled.PhotoLibrary
import androidx.compose.material.icons.filled.Remove
import androidx.compose.material.icons.filled.Search
import androidx.compose.material.icons.filled.Share
import androidx.compose.material.icons.filled.Star
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.FriendProfile
import com.qinglan.chat.data.GroupItem
import com.qinglan.chat.data.GroupNoticeItem
import com.qinglan.chat.data.MemberItem
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.launch

enum class InfoPage {
    MAIN, MEMBERS, NOTICES, FILES, ALBUM, ESSENCE, SEARCH, JOIN_REQUESTS, GROUP_ADMIN
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ConversationInfoSheet(
    target: ChatTarget,
    state: UiState,
    vm: ChatViewModel,
    onDismiss: () -> Unit,
    onOpenTarget: (ChatTarget) -> Unit,
    onPreviewImage: (String) -> Unit
) {
    var page by remember(target) { mutableStateOf(InfoPage.MAIN) }
    var manageMember by remember { mutableStateOf<MemberItem?>(null) }
    var cardPicker by remember { mutableStateOf<Pair<String, String>?>(null) }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.statusBarsPadding(),
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        dragHandle = null
    ) {
        Column(
            Modifier.fillMaxWidth().fillMaxHeight().padding(bottom = 14.dp)
        ) {
            val picker = cardPicker
            val managing = manageMember
            if (picker != null) {
                SendCardPage(
                    cardType = picker.first,
                    cardId = picker.second,
                    state = state,
                    vm = vm,
                    onBack = { cardPicker = null },
                    onSent = { onCloseOrDismiss(onDismiss) }
                )
            } else if (managing != null && target.kind == TargetKind.GROUP) {
                MemberManagePage(
                    groupId = target.id,
                    member = managing,
                    state = state,
                    vm = vm,
                    onBack = { manageMember = null }
                )
            } else if (page == InfoPage.MAIN) {
                if (target.kind == TargetKind.GROUP) {
                    GroupInfoMain(
                        groupId = target.id,
                        state = state,
                        vm = vm,
                        onClose = onDismiss,
                        onOpenTarget = onOpenTarget,
                        onSendCard = { cardPicker = "group" to target.id.toString() },
                        onPage = { page = it },
                        onMemberManage = { manageMember = it }
                    )
                } else {
                    FriendInfoMain(
                        userId = target.id,
                        state = state,
                        vm = vm,
                        onClose = onDismiss,
                        onOpenTarget = onOpenTarget,
                        onSendCard = { cardPicker = "person" to target.id.toString() }
                    )
                }
            } else {
                val title = when (page) {
                    InfoPage.MEMBERS -> "群成员"
                    InfoPage.NOTICES -> "群公告"
                    InfoPage.FILES -> "群文件"
                    InfoPage.ALBUM -> "相册"
                    InfoPage.ESSENCE -> "精华消息"
                    InfoPage.SEARCH -> "查找聊天记录"
                    InfoPage.JOIN_REQUESTS -> "入群申请"
                    InfoPage.GROUP_ADMIN -> "群管理"
                    else -> ""
                }
                SubPageHeader(title) { page = InfoPage.MAIN }
                when (page) {
                    InfoPage.MEMBERS -> GroupMembersPage(
                        groupId = target.id, state = state, vm = vm,
                        onMemberClick = { manageMember = it },
                        onManageGroup = { page = InfoPage.GROUP_ADMIN }
                    )
                    InfoPage.NOTICES -> GroupNoticesPage(groupId = target.id, state = state, vm = vm)
                    InfoPage.FILES -> GroupFilesContent(groupId = target.id, vm = vm)
                    InfoPage.ALBUM -> GroupAlbumPage(target = target, state = state, onPreviewImage = onPreviewImage)
                    InfoPage.ESSENCE -> GroupEssencePage(groupId = target.id, state = state, vm = vm, onPreviewImage = onPreviewImage)
                    InfoPage.SEARCH -> ChatHistorySearchPage(target = target, state = state, onOpenTarget = onOpenTarget)
                    InfoPage.JOIN_REQUESTS -> GroupJoinRequestsPage(groupId = target.id, state = state, vm = vm)
                    InfoPage.GROUP_ADMIN -> GroupAdminPage(
                        groupId = target.id, state = state, vm = vm,
                        onMembers = { page = InfoPage.MEMBERS }
                    )
                    else -> Unit
                }
            }
        }
    }
}

private fun onCloseOrDismiss(onDismiss: () -> Unit) = onDismiss()

@Composable
fun SubPageHeader(title: String, onBack: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onBack) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
        }
        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 18.sp)
    }
}

@Composable
private fun PageTitle(
    title: String,
    onClose: () -> Unit,
    actions: (@Composable () -> Unit)? = null
) {
    Row(
        Modifier.fillMaxWidth().padding(start = 18.dp, end = 6.dp, top = 2.dp, bottom = 2.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 20.sp, modifier = Modifier.weight(1f))
        if (actions != null) actions()
        IconButton(onClick = onClose) {
            Icon(Icons.Filled.Close, contentDescription = "关闭")
        }
    }
}

@Composable
private fun ActionRow(
    title: String,
    subtitle: String? = null,
    value: String? = null,
    titleColor: Color = MaterialTheme.colorScheme.onSurface,
    trailing: (@Composable () -> Unit)? = null,
    showDivider: Boolean = true,
    onClick: (() -> Unit)? = null
) {
    Row(
        modifier = Modifier.fillMaxWidth()
            .then(if (onClick != null) Modifier.clickable(onClick = onClick) else Modifier)
            .padding(horizontal = 18.dp, vertical = 13.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Column(Modifier.weight(1f)) {
            Text(title, fontSize = 16.sp, color = titleColor, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!subtitle.isNullOrBlank()) {
                Text(subtitle, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
        if (!value.isNullOrBlank()) {
            Spacer(Modifier.width(12.dp))
            Text(
                value,
                fontSize = 15.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                textAlign = androidx.compose.ui.text.style.TextAlign.End,
                modifier = Modifier.weight(1f, fill = false)
            )
        }
        if (trailing != null) {
            Spacer(Modifier.width(10.dp))
            trailing()
        } else if (onClick != null) {
            Spacer(Modifier.width(4.dp))
            Icon(
                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                contentDescription = null,
                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.size(20.dp)
            )
        }
    }
    if (showDivider) ChatRowDivider(startPadding = 18.dp)
}

@Composable
private fun CardBox(content: @Composable () -> Unit) {
    Surface(
        shape = RoundedCornerShape(16.dp),
        color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
    ) {
        Column(Modifier.fillMaxWidth()) { content() }
    }
}

@OptIn(ExperimentalLayoutApi::class)
@Composable
private fun ColumnScope.GroupInfoMain(
    groupId: Long,
    state: UiState,
    vm: ChatViewModel,
    onClose: () -> Unit,
    onOpenTarget: (ChatTarget) -> Unit,
    onSendCard: () -> Unit,
    onPage: (InfoPage) -> Unit,
    onMemberManage: (MemberItem) -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    val group = state.groups.firstOrNull { it.groupId == groupId }
    val meId = state.me?.userId ?: 0
    val members = state.groupMembers[groupId].orEmpty()
    val meMember = members.firstOrNull { it.userId == meId }
    val myRole = meMember?.role ?: "member"
    val canManage = myRole == "owner" || myRole == "admin"
    val actionTileCount = if (canManage) 2 else 1
    val prefs = remember { context.getSharedPreferences("qinglan_android_cache", android.content.Context.MODE_PRIVATE) }
    var remark by remember(groupId) { mutableStateOf(prefs.getString("group_remark_$groupId", "") ?: "") }
    var notices by remember(groupId) { mutableStateOf<List<GroupNoticeItem>>(emptyList()) }
    var editKind by remember { mutableStateOf<String?>(null) }
    var confirmLeave by remember { mutableStateOf(false) }
    var showInvite by remember { mutableStateOf(false) }
    var showRemove by remember { mutableStateOf(false) }

    LaunchedEffect(groupId) {
        vm.loadGroupMembers(groupId)
        notices = vm.fetchGroupNotices(groupId)
    }

    Column(Modifier.fillMaxWidth().weight(1f)) {
        PageTitle("聊天信息", onClose, actions = {
            IconButton(onClick = onSendCard) {
                Icon(Icons.Filled.Share, contentDescription = "发送群名片")
            }
        })
        LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
            item {
                // 群头部（左对齐：64dp 头像 + 群名 + 群号）
                Row(
                    Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 12.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Avatar(group?.avatar, group?.displayName ?: "群", 64.dp)
                    Spacer(Modifier.width(14.dp))
                    Column(Modifier.weight(1f)) {
                        Text(
                            group?.displayName ?: "群聊",
                            fontWeight = FontWeight.SemiBold,
                            fontSize = 22.sp,
                            maxLines = 1,
                            overflow = TextOverflow.Ellipsis,
                            modifier = if (canManage) Modifier.clickable { editKind = "name" } else Modifier
                        )
                        Spacer(Modifier.height(5.dp))
                        Text(
                            "群号 $groupId",
                            fontSize = 14.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.clickable {
                                clipboard.setText(AnnotatedString(groupId.toString()))
                                Toast.makeText(context, "已复制群号", Toast.LENGTH_SHORT).show()
                            }
                        )
                    }
                }
            }
            // 群成员预览：与 iOS 一样包在一个圆角分组卡片里，列数根据屏幕宽度自适应
            item {
                Surface(
                    shape = RoundedCornerShape(16.dp),
                    color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 6.dp)
                ) {
                    Column(Modifier.fillMaxWidth()) {
                        Row(
                            Modifier.fillMaxWidth().clickable { onPage(InfoPage.MEMBERS) }
                                .padding(horizontal = 16.dp, vertical = 14.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("群成员", fontSize = 17.sp, fontWeight = FontWeight.Medium, color = MaterialTheme.colorScheme.onSurface)
                            Spacer(Modifier.weight(1f))
                            Text(
                                "${members.size.takeIf { it > 0 } ?: group?.memberCount ?: 0}人",
                                fontSize = 16.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                            Spacer(Modifier.width(4.dp))
                            Icon(
                                Icons.AutoMirrored.Filled.KeyboardArrowRight,
                                contentDescription = "查看全部群成员",
                                tint = MaterialTheme.colorScheme.onSurfaceVariant,
                                modifier = Modifier.size(20.dp)
                            )
                        }
                        ChatRowDivider(startPadding = 16.dp)
                        if (state.memberLoading.contains(groupId) && members.isEmpty()) {
                            Row(Modifier.fillMaxWidth().padding(20.dp), horizontalArrangement = Arrangement.Center) {
                                CircularProgressIndicator(Modifier.size(24.dp), strokeWidth = 2.5.dp)
                            }
                        } else {
                            BoxWithConstraints(Modifier.fillMaxWidth()) {
                                val columns = (((maxWidth - 24.dp + 6.dp) / 62.dp).toInt()).coerceIn(3, 8)
                                val visibleMembers = remember(members, actionTileCount, columns) {
                                    if (members.isEmpty()) emptyList()
                                    else {
                                        val total = members.size + actionTileCount
                                        if (total <= columns) members
                                        else {
                                            val targetSlots = minOf((total / columns) * columns, columns * 3)
                                            val memberSlots = maxOf(0, targetSlots - actionTileCount)
                                            members.take(memberSlots)
                                        }
                                    }
                                }
                                FlowRow(
                                    modifier = Modifier.fillMaxWidth().padding(horizontal = 12.dp, vertical = 12.dp),
                                    maxItemsInEachRow = columns,
                                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                                    verticalArrangement = Arrangement.spacedBy(10.dp)
                                ) {
                                    visibleMembers.forEach { m ->
                                        Column(
                                            Modifier.weight(1f).clickable {
                                                if (m.userId == meId) {
                                                    editKind = "card"
                                                } else if (canManage) {
                                                    onMemberManage(m)
                                                } else {
                                                    Toast.makeText(context, "${m.displayName}（QQ ${m.userId}）", Toast.LENGTH_SHORT).show()
                                                }
                                            },
                                            horizontalAlignment = Alignment.CenterHorizontally
                                        ) {
                                            Box {
                                                Avatar(m.avatar, m.displayName, 48.dp)
                                                if (m.role == "owner" || m.role == "admin") {
                                                    Surface(
                                                        color = if (m.role == "owner") Color(0xFFF5A623) else MaterialTheme.colorScheme.primary,
                                                        shape = RoundedCornerShape(3.dp),
                                                        modifier = Modifier.align(Alignment.BottomCenter)
                                                    ) {
                                                        Text(
                                                            if (m.role == "owner") "群主" else "管理",
                                                            fontSize = 8.5.sp,
                                                            lineHeight = 10.sp,
                                                            color = if (m.role == "owner") Color(0xFF3B2600) else MaterialTheme.colorScheme.onPrimary,
                                                            maxLines = 1,
                                                            softWrap = false,
                                                            modifier = Modifier.padding(horizontal = 3.dp, vertical = 0.dp)
                                                        )
                                                    }
                                                }
                                            }
                                            Spacer(Modifier.height(5.dp))
                                            Text(m.displayName, fontSize = 12.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                        }
                                    }
                                    MemberActionTile(label = "邀请", icon = Icons.Filled.Add, modifier = Modifier.weight(1f)) { showInvite = true }
                                    if (canManage) {
                                        MemberActionTile(label = "移除", icon = Icons.Filled.Remove, modifier = Modifier.weight(1f)) { showRemove = true }
                                    }
                                }
                            }
                        }
                    }
                }
            }
            // 群资料（位置紧跟群成员预览）
            item {
                CardBox {
                    ActionRow(
                        "群名称", value = group?.groupName ?: "—",
                        onClick = if (canManage) ({ editKind = "name" }) else null
                    )
                    ActionRow("群备注", value = remark.ifBlank { "未设置" }, onClick = { editKind = "remark" })
                    ActionRow(
                        "群公告",
                        value = notices.firstOrNull()?.text?.lineSequence()?.firstOrNull()?.takeIf { it.isNotBlank() } ?: "暂无公告",
                        showDivider = canManage,
                        onClick = { onPage(InfoPage.NOTICES) }
                    )
                    if (canManage) {
                        ActionRow("群管理", value = "全员禁言、成员管理", onClick = { onPage(InfoPage.GROUP_ADMIN) })
                        ActionRow("进群申请", value = "审核新成员申请", showDivider = false, onClick = { onPage(InfoPage.JOIN_REQUESTS) })
                    }
                }
            }
            item { SectionTitle("群应用") }
            item {
                CardBox {
                    Row(
                        Modifier.fillMaxWidth().padding(horizontal = 8.dp, vertical = 6.dp),
                        horizontalArrangement = Arrangement.spacedBy(4.dp)
                    ) {
                        GroupAppTile("文件", Icons.Filled.Folder, Modifier.weight(1f)) { onPage(InfoPage.FILES) }
                        GroupAppTile("相册", Icons.Filled.PhotoLibrary, Modifier.weight(1f)) { onPage(InfoPage.ALBUM) }
                        GroupAppTile("精华消息", Icons.Filled.Star, Modifier.weight(1f)) { onPage(InfoPage.ESSENCE) }
                    }
                }
            }
            item {
                CardBox {
                    ActionRow(
                        "查找聊天记录", "图片、视频、文件等",
                        showDivider = false,
                        trailing = { Icon(Icons.Filled.Search, contentDescription = null, tint = MaterialTheme.colorScheme.onSurfaceVariant) },
                        onClick = { onPage(InfoPage.SEARCH) }
                    )
                }
            }
            item {
                CardBox {
                    ActionRow("设为置顶", trailing = {
                        Switch(
                            checked = state.pinnedKeys.contains("group:$groupId"),
                            onCheckedChange = { vm.togglePin("group:$groupId") }
                        )
                    })
                    ActionRow("消息免打扰", showDivider = false, trailing = {
                        Switch(
                            checked = state.mutedKeys.contains("group:$groupId"),
                            onCheckedChange = { vm.toggleMute("group:$groupId") }
                        )
                    })
                }
            }
            item {
                CardBox {
                    ActionRow(
                        "我在本群的昵称",
                        value = meMember?.card?.ifBlank { meMember.nickname }.orEmpty().ifBlank { state.me?.displayName ?: "未设置" },
                        showDivider = false,
                        onClick = { editKind = "card" }
                    )
                }
            }
            if (myRole != "owner") {
                item {
                    TextButton(
                        onClick = { confirmLeave = true },
                        modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)
                    ) {
                        Text("退出群聊", color = MaterialTheme.colorScheme.error)
                    }
                }
            }
        }
    }

    val ek = editKind
    if (ek != null) {
        val title = when (ek) { "name" -> "修改群名称"; "remark" -> "设置群备注"; else -> "修改我在本群的昵称" }
        val initial = when (ek) {
            "name" -> group?.groupName.orEmpty()
            "remark" -> remark
            else -> meMember?.card.orEmpty()
        }
        TextEditDialog(
            title = title,
            initial = initial,
            hint = "",
            onDismiss = { editKind = null },
            onConfirm = { value ->
                editKind = null
                scope.launch {
                    when (ek) {
                        "name" -> {
                            if (value.isNotBlank()) {
                                val ok = vm.renameGroup(groupId, value)
                                Toast.makeText(context, if (ok) "群名称已修改" else "修改失败", Toast.LENGTH_SHORT).show()
                            }
                        }
                        "remark" -> {
                            remark = value
                            prefs.edit().putString("group_remark_$groupId", value).apply()
                        }
                        "card" -> {
                            val ok = vm.setGroupCard(groupId, meId, value)
                            Toast.makeText(context, if (ok) "群昵称已修改" else "修改失败", Toast.LENGTH_SHORT).show()
                        }
                    }
                }
            }
        )
    }

    if (confirmLeave) {
        AlertDialog(
            onDismissRequest = { confirmLeave = false },
            title = { Text("退出群聊") },
            text = { Text("退出后将不再接收该群消息，可在 QQ 中重新加入。") },
            confirmButton = {
                TextButton(onClick = {
                    confirmLeave = false
                    scope.launch {
                        val ok = vm.leaveGroup(groupId)
                        if (ok) {
                            Toast.makeText(context, "已退出群聊", Toast.LENGTH_SHORT).show()
                            onClose()
                        } else {
                            Toast.makeText(context, "退出失败", Toast.LENGTH_SHORT).show()
                        }
                    }
                }) { Text("退出群聊", color = MaterialTheme.colorScheme.error) }
            },
            dismissButton = { TextButton(onClick = { confirmLeave = false }) { Text("取消") } }
        )
    }

    if (showInvite) {
        GroupInviteSheet(
            groupId = groupId,
            groupName = group?.displayName ?: "群聊",
            avatar = group?.avatar,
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
}

@Composable
private fun MemberActionTile(label: String, icon: ImageVector, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(
        modifier = modifier.clickable(onClick = onClick),
        verticalArrangement = Arrangement.Top,
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Box(
            Modifier.size(48.dp).clip(CircleShape).background(MaterialTheme.colorScheme.surfaceVariant),
            contentAlignment = Alignment.Center
        ) {
            Icon(icon, contentDescription = label, tint = MaterialTheme.colorScheme.onSurfaceVariant)
        }
        Spacer(Modifier.height(5.dp))
        Text(
            label,
            fontSize = 12.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            softWrap = false,
            textAlign = androidx.compose.ui.text.style.TextAlign.Center,
            modifier = Modifier.fillMaxWidth()
        )
    }
}

@Composable
private fun GroupAppTile(label: String, icon: ImageVector, modifier: Modifier = Modifier, onClick: () -> Unit) {
    Column(
        modifier = modifier.clip(RoundedCornerShape(12.dp)).clickable(onClick = onClick).padding(vertical = 12.dp),
        horizontalAlignment = Alignment.CenterHorizontally
    ) {
        Icon(icon, contentDescription = null, tint = MaterialTheme.colorScheme.primary, modifier = Modifier.size(26.dp))
        Spacer(Modifier.height(5.dp))
        Text(label, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurface)
    }
}

@Composable
private fun ColumnScope.FriendInfoMain(
    userId: Long,
    state: UiState,
    vm: ChatViewModel,
    onClose: () -> Unit,
    onOpenTarget: (ChatTarget) -> Unit,
    onSendCard: () -> Unit
) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    val friend = state.friends.firstOrNull { it.userId == userId }
    val profile = state.friendProfiles[userId]
    var editRemark by remember { mutableStateOf(false) }

    LaunchedEffect(userId) {
        vm.refreshFriendProfile(userId)
    }

    Column(Modifier.fillMaxWidth().weight(1f)) {
        PageTitle("个人资料", onClose)
        LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
            item {
                Column(
                    Modifier.fillMaxWidth().padding(horizontal = 18.dp, vertical = 6.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Avatar(profile?.avatar ?: friend?.avatar, friend?.displayName ?: "QQ $userId", 72.dp)
                    Spacer(Modifier.height(8.dp))
                    Text(friend?.displayName ?: "QQ $userId", fontWeight = FontWeight.SemiBold, fontSize = 19.sp)
                    Spacer(Modifier.height(4.dp))
                    Text("QQ $userId", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
            }
            item { SectionTitle("资料") }
            item {
                CardBox {
                    ActionRow("昵称", profile?.nickname ?: friend?.displayName ?: "—")
                    ActionRow("备注", profile?.remark ?: friend?.remark ?: "未设置", onClick = { editRemark = true })
                    ActionRow("QQ 号", userId.toString(), onClick = {
                        clipboard.setText(AnnotatedString(userId.toString()))
                        Toast.makeText(context, "已复制 QQ 号", Toast.LENGTH_SHORT).show()
                    })
                    profile?.sexText?.let { ActionRow("性别", it) }
                    profile?.validAge?.let { ActionRow("年龄", "$it 岁") }
                    profile?.birthdayText?.let { ActionRow("生日", it) }
                    profile?.constellation?.let { ActionRow("星座", it) }
                }
            }
            item { SectionTitle("操作") }
            item {
                CardBox {
                    ActionRow("发消息", "打开与 ${friend?.displayName ?: "好友"} 的会话", onClick = {
                        onClose()
                        onOpenTarget(ChatTarget(TargetKind.FRIEND, userId))
                    })
                    ActionRow("发送个人名片", "把该好友推荐给其他会话", onClick = onSendCard)
                }
            }
        }
    }

    if (editRemark) {
        TextEditDialog(
            title = "修改备注",
            initial = profile?.remark ?: friend?.remark.orEmpty(),
            hint = "留空则清除备注",
            onDismiss = { editRemark = false },
            onConfirm = { value ->
                editRemark = false
                scope.launch {
                    val ok = vm.setFriendRemark(userId, value)
                    Toast.makeText(context, if (ok) "备注已更新" else "修改失败", Toast.LENGTH_SHORT).show()
                }
            }
        )
    }
}

@Composable
private fun ColumnScope.SendCardPage(
    cardType: String,
    cardId: String,
    state: UiState,
    vm: ChatViewModel,
    onBack: () -> Unit,
    onSent: () -> Unit
) {
    Column(Modifier.fillMaxWidth().weight(1f)) {
        SubPageHeader(if (cardType == "group") "发送群名片" else "发送个人名片", onBack)
        Text(
            "选择要发送到的会话",
            fontSize = 12.5.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.padding(horizontal = 18.dp, vertical = 6.dp)
        )
        LazyColumn(Modifier.fillMaxWidth().weight(1f)) {
            item { SectionTitle("群聊") }
            items(state.groups.size) { idx ->
                val g = state.groups[idx]
                Row(
                    Modifier.fillMaxWidth().clickable {
                        vm.sendContactCard(cardType, cardId, ChatTarget(TargetKind.GROUP, g.groupId))
                        onSent()
                    }.padding(horizontal = 16.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Avatar(g.avatar, g.displayName, 42.dp)
                    Spacer(Modifier.width(12.dp))
                    Text(g.displayName, fontSize = 15.5.sp, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("群聊", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                ChatRowDivider(startPadding = 70.dp)
            }
            item { SectionTitle("好友") }
            items(state.friends.size) { idx ->
                val f = state.friends[idx]
                Row(
                    Modifier.fillMaxWidth().clickable {
                        vm.sendContactCard(cardType, cardId, ChatTarget(TargetKind.FRIEND, f.userId))
                        onSent()
                    }.padding(horizontal = 16.dp, vertical = 9.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Avatar(f.avatar, f.displayName, 42.dp)
                    Spacer(Modifier.width(12.dp))
                    Text(f.displayName, fontSize = 15.5.sp, modifier = Modifier.weight(1f), maxLines = 1, overflow = TextOverflow.Ellipsis)
                    Text("好友", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                }
                ChatRowDivider(startPadding = 70.dp)
            }
        }
    }
}

@Composable
fun TextEditDialog(
    title: String,
    initial: String,
    hint: String,
    onDismiss: () -> Unit,
    onConfirm: (String) -> Unit,
    numeric: Boolean = false
) {
    var text by remember { mutableStateOf(initial) }
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(title) },
        text = {
            OutlinedTextField(
                value = text,
                onValueChange = { text = it },
                singleLine = true,
                placeholder = if (hint.isNotBlank()) ({ Text(hint, fontSize = 13.sp) }) else null,
                modifier = Modifier.fillMaxWidth()
            )
        },
        confirmButton = { TextButton(onClick = { onConfirm(text) }) { Text("保存") } },
        dismissButton = { TextButton(onClick = onDismiss) { Text("取消") } }
    )
}