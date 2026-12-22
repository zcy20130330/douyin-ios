package com.qinglan.chat.ui

import androidx.activity.compose.BackHandler
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.WindowInsets
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TextField
import androidx.compose.material3.TextFieldDefaults
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.withStyle
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ChatMessage
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.FriendItem
import com.qinglan.chat.data.GroupItem
import com.qinglan.chat.data.QQTextResolver
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState

private sealed class SearchPage {
    data object Home : SearchPage()
    data object MoreContacts : SearchPage()
    data object MoreGroups : SearchPage()
    data object MoreThreads : SearchPage()
    data class ThreadDetail(val target: ChatTarget, val title: String) : SearchPage()
}

private data class ThreadHit(
    val target: ChatTarget,
    val title: String,
    val avatar: String?,
    val isGroup: Boolean,
    val messages: List<ChatMessage>
)

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SearchScreen(
    state: UiState,
    onOpen: (ChatTarget) -> Unit
) {
    var query by rememberSaveable { mutableStateOf("") }
    var page by remember { mutableStateOf<SearchPage>(SearchPage.Home) }
    val q = query.trim()

    val contactHits = remember(q, state.friends) {
        if (q.isEmpty()) emptyList() else state.friends.filter { f ->
            f.displayName.contains(q, ignoreCase = true) ||
                f.nickname.orEmpty().contains(q, ignoreCase = true) ||
                f.remark.orEmpty().contains(q, ignoreCase = true) ||
                f.userId.toString().contains(q)
        }
    }
    val groupHits = remember(q, state.groups) {
        if (q.isEmpty()) emptyList() else state.groups.filter { g ->
            g.displayName.contains(q, ignoreCase = true) ||
                g.groupName.orEmpty().contains(q, ignoreCase = true) ||
                g.groupId.toString().contains(q)
        }
    }
    val threadHits = remember(q, state.messages, state.groups, state.friends, state.groupMembers) {
        if (q.isEmpty()) emptyList()
        else state.messages.mapNotNull { (key, list) ->
            val matched = list.filter { m ->
                val shown = com.qinglan.chat.data.QQTextResolver.resolveDisplayText(m, state)
                shown.contains(q, ignoreCase = true) ||
                    m.displayText.contains(q, ignoreCase = true) ||
                    m.senderName.contains(q, ignoreCase = true)
            }.reversed()
            if (matched.isEmpty()) null else {
                val parts = key.split(":")
                val kind = if (parts.firstOrNull() == "group") TargetKind.GROUP else TargetKind.FRIEND
                val id = parts.getOrNull(1)?.toLongOrNull() ?: return@mapNotNull null
                val target = ChatTarget(kind, id)
                val title = if (kind == TargetKind.GROUP) {
                    state.groups.firstOrNull { it.groupId == id }?.displayName ?: "群 $id"
                } else {
                    state.friends.firstOrNull { it.userId == id }?.displayName ?: "QQ $id"
                }
                val avatar = if (kind == TargetKind.GROUP) {
                    state.groups.firstOrNull { it.groupId == id }?.avatar
                } else state.friends.firstOrNull { it.userId == id }?.avatar
                ThreadHit(target, title, avatar, kind == TargetKind.GROUP, matched)
            }
        }.sortedByDescending { it.messages.firstOrNull()?.time ?: 0 }
    }

    val currentPage = page
    BackHandler(enabled = currentPage != SearchPage.Home) { page = SearchPage.Home }
    if (currentPage != SearchPage.Home) {
        when (currentPage) {
            is SearchPage.ThreadDetail -> {
                SearchSubHeader("与「${currentPage.title}」的聊天记录") { page = SearchPage.Home }
                val hit = threadHits.firstOrNull { it.target == currentPage.target }
                LazyColumn(Modifier.fillMaxSize()) {
                    val list = hit?.messages ?: emptyList()
                    items(list, key = { it.key }) { m ->
                        Row(
                            Modifier.fillMaxWidth().clickable { onOpen(currentPage.target) }
                                .padding(horizontal = 16.dp, vertical = 10.dp)
                        ) {
                            Column(Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(m.senderName, fontSize = 13.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                    Spacer(Modifier.width(8.dp))
                                    Text(formatChatTime(m.time), fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                Spacer(Modifier.height(2.dp))
                                val resolvedDisplay = QQTextResolver.resolveDisplayText(message = m, state = state)
                HighlightedText(resolvedDisplay.ifBlank { "[消息]" }, q, fontSize = 14.5f)
                            }
                        }
                        ChatRowDivider(startPadding = 16.dp)
                    }
                }
            }
            SearchPage.MoreContacts -> {
                SearchSubHeader("联系人 · 共 ${contactHits.size} 个") { page = SearchPage.Home }
                LazyColumn(Modifier.fillMaxSize()) {
                    items(contactHits, key = { it.userId }) { f ->
                        ContactRow(f) { onOpen(ChatTarget(TargetKind.FRIEND, f.userId)) }
                        ChatRowDivider()
                    }
                }
            }
            SearchPage.MoreGroups -> {
                SearchSubHeader("群聊 · 共 ${groupHits.size} 个") { page = SearchPage.Home }
                LazyColumn(Modifier.fillMaxSize()) {
                    items(groupHits, key = { it.groupId }) { g ->
                        GroupRow(g) { onOpen(ChatTarget(TargetKind.GROUP, g.groupId)) }
                        ChatRowDivider()
                    }
                }
            }
            SearchPage.MoreThreads -> {
                SearchSubHeader("聊天记录 · 共 ${threadHits.size} 个会话") { page = SearchPage.Home }
                LazyColumn(Modifier.fillMaxSize()) {
                    items(threadHits, key = { it.target.key() }) { hit ->
                        ThreadRow(hit = hit, query = q, state = state) { page = SearchPage.ThreadDetail(hit.target, hit.title) }
                    }
                }
            }
            SearchPage.Home -> Unit
        }
        return
    }

    Scaffold(
        contentWindowInsets = WindowInsets(0, 0, 0, 0),
        topBar = {
            Column(Modifier.fillMaxWidth().statusBarsPadding()) {
            TextField(
                value = query,
                onValueChange = { query = it },
                singleLine = true,
                leadingIcon = {
                    Icon(
                        Icons.Filled.Search,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                },
                trailingIcon = {
                    if (query.isNotEmpty()) {
                        IconButton(onClick = { query = "" }) {
                            Icon(Icons.Filled.Close, contentDescription = "清空")
                        }
                    }
                },
                placeholder = {
                    Text(
                        "搜索联系人、群聊、聊天记录",
                        fontSize = 15.sp,
                        color = MaterialTheme.colorScheme.onSurfaceVariant
                    )
                },
                shape = RoundedCornerShape(28.dp),
                colors = TextFieldDefaults.colors(
                    focusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    unfocusedContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    disabledContainerColor = MaterialTheme.colorScheme.surfaceContainerHigh,
                    focusedIndicatorColor = Color.Transparent,
                    unfocusedIndicatorColor = Color.Transparent,
                    disabledIndicatorColor = Color.Transparent
                ),
                modifier = Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)
            )
            }
        }
    ) { padding ->
        Box(Modifier.fillMaxSize().padding(padding)) {
            if (q.isEmpty()) return@Box
            LazyColumn(Modifier.fillMaxSize()) {
                if (contactHits.isNotEmpty()) {
                    item { SearchSectionHeader("联系人", contactHits.size) { page = SearchPage.MoreContacts } }
                    items(contactHits.take(3), key = { "c-${it.userId}" }) { f ->
                        ContactRow(f, query = q) { onOpen(ChatTarget(TargetKind.FRIEND, f.userId)) }
                        ChatRowDivider()
                    }
                }
                if (groupHits.isNotEmpty()) {
                    item { SearchSectionHeader("群聊", groupHits.size) { page = SearchPage.MoreGroups } }
                    items(groupHits.take(3), key = { "g-${it.groupId}" }) { g ->
                        GroupRow(g, query = q) { onOpen(ChatTarget(TargetKind.GROUP, g.groupId)) }
                        ChatRowDivider()
                    }
                }
                if (threadHits.isNotEmpty()) {
                    item { SearchSectionHeader("聊天记录", threadHits.size) { page = SearchPage.MoreThreads } }
                    items(threadHits.take(3), key = { "t-${it.target.key()}" }) { hit ->
                        ThreadRow(hit = hit, query = q, state = state) { page = SearchPage.ThreadDetail(hit.target, hit.title) }
                    }
                }
            }
        }
    }
}

@Composable
private fun SearchSubHeader(title: String, onBack: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(horizontal = 6.dp, vertical = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onBack) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
        }
        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 17.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
    }
}

@Composable
private fun SearchSectionHeader(title: String, count: Int, onMore: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().padding(start = 16.dp, end = 12.dp, top = 12.dp, bottom = 6.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, fontWeight = FontWeight.SemiBold, fontSize = 14.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.width(5.dp))
        Text("· $count", fontSize = 13.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Spacer(Modifier.weight(1f))
        if (count > 3) {
            Text("更多 ›", fontSize = 13.sp, color = MaterialTheme.colorScheme.primary, modifier = Modifier.clickable(onClick = onMore))
        }
    }
}

@Composable
private fun HighlightedText(text: String, query: String, fontSize: Float = 13f) {
    val idx = if (query.isEmpty()) -1 else text.indexOf(query, ignoreCase = true)
    if (idx < 0) {
        Text(text, fontSize = fontSize.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
        return
    }
    val annotated = androidx.compose.ui.text.buildAnnotatedString {
        append(text.substring(0, idx))
        withStyle(androidx.compose.ui.text.SpanStyle(color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.SemiBold)) {
            append(text.substring(idx, idx + query.length))
        }
        append(text.substring(idx + query.length))
    }
    Text(annotated, fontSize = fontSize.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
}

@Composable
private fun ContactRow(f: FriendItem, query: String = "", onClick: () -> Unit) {
    val displayName = f.displayName.takeIf {
        it.replace("\u200B", "").replace("\uFEFF", "").isNotBlank()
    } ?: f.nickname?.takeIf {
        it.replace("\u200B", "").replace("\uFEFF", "").isNotBlank()
    } ?: "QQ ${f.userId}"
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Avatar(f.avatar, displayName, 44.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(displayName, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(2.dp))
            HighlightedText("QQ ${f.userId}" + (if (!f.nickname.isNullOrBlank() && f.nickname != displayName) " · ${f.nickname}" else ""), query, 12.5f)
        }
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(20.dp)
        )
    }
}

@Composable
private fun GroupRow(g: GroupItem, query: String = "", onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Avatar(g.avatar, g.displayName, 44.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Text(g.displayName, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
            Spacer(Modifier.height(2.dp))
            HighlightedText("群聊 · ${g.memberCount} 人 · 群号 ${g.groupId}", query, 12.5f)
        }
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(20.dp)
        )
    }
}

@Composable
private fun ThreadRow(hit: ThreadHit, query: String, state: UiState, onClick: () -> Unit) {
    Row(
        Modifier.fillMaxWidth().clickable(onClick = onClick).padding(horizontal = 16.dp, vertical = 10.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Avatar(hit.avatar, hit.title, 44.dp)
        Spacer(Modifier.width(12.dp))
        Column(Modifier.weight(1f)) {
            Row(verticalAlignment = Alignment.CenterVertically) {
                Text(hit.title, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                Spacer(Modifier.width(6.dp))
                Text("(${hit.messages.size} 条)", fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                Spacer(Modifier.weight(1f))
                Text(if (hit.isGroup) "群聊" else "好友", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
            }
            Spacer(Modifier.height(3.dp))
            val first = hit.messages.first()
            val firstText = com.qinglan.chat.data.QQTextResolver.resolveDisplayText(first, state)
            Text(
                buildAnnotatedStringWithHighlight("${first.senderName}：$firstText", query),
                fontSize = 13.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis
            )
        }
        Spacer(Modifier.width(6.dp))
        Icon(
            Icons.AutoMirrored.Filled.KeyboardArrowRight,
            contentDescription = null,
            tint = MaterialTheme.colorScheme.onSurfaceVariant,
            modifier = Modifier.size(20.dp)
        )
    }
    ChatRowDivider(startPadding = 72.dp)
}

@Composable
private fun buildAnnotatedStringWithHighlight(text: String, query: String): androidx.compose.ui.text.AnnotatedString {
    return if (query.isEmpty()) {
        androidx.compose.ui.text.AnnotatedString(text)
    } else {
        val idx = text.indexOf(query, ignoreCase = true)
        if (idx < 0) androidx.compose.ui.text.AnnotatedString(text)
        else androidx.compose.ui.text.buildAnnotatedString {
            append(text.substring(0, idx))
            withStyle(androidx.compose.ui.text.SpanStyle(color = MaterialTheme.colorScheme.primary, fontWeight = FontWeight.SemiBold)) {
                append(text.substring(idx, idx + query.length))
            }
            append(text.substring(idx + query.length))
        }
    }
}