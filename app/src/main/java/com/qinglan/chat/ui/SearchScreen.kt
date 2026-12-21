package com.qinglan.chat.ui

import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.Search
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Scaffold
import androidx.compose.material3.Text
import androidx.compose.material3.TopAppBar
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.ChatMessage
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.ConversationItem
import com.qinglan.chat.data.TargetKind
import com.qinglan.chat.data.UiState

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun SearchScreen(
    state: UiState,
    onOpen: (ChatTarget) -> Unit
) {
    var query by remember { mutableStateOf("") }
    val q = query.trim()

    val conversations = state.conversations
    val matchedConversations = remember(q, conversations) {
        if (q.isBlank()) emptyList()
        else conversations.filter { it.title.contains(q, true) || it.lastText.contains(q, true) }
    }
    val matchedMessages = remember(q, state.messages, conversations) {
        if (q.isBlank()) emptyList()
        else {
            val lookup = conversations.associateBy { it.target.key() }
            val out = ArrayList<Pair<ConversationItem, ChatMessage>>()
            for ((key, list) in state.messages) {
                val conv = lookup[key] ?: continue
                for (m in list.asReversed()) {
                    if (m.displayText.contains(q, true) || m.senderName.contains(q, true)) {
                        out.add(conv to m)
                        if (out.size >= 60) break
                    }
                }
                if (out.size >= 60) break
            }
            out
        }
    }

    Scaffold(
        topBar = {
            TopAppBar(title = { Text("搜索", fontWeight = FontWeight.SemiBold) })
        }
    ) { padding ->
        Column(modifier = Modifier.fillMaxSize().padding(padding)) {
            OutlinedTextField(
                value = query,
                onValueChange = { query = it },
                placeholder = { Text("搜索联系人、群聊或消息") },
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
            LazyColumn(modifier = Modifier.fillMaxSize()) {
                if (matchedConversations.isNotEmpty()) {
                    item { SectionTitle("联系人与群聊") }
                    items(matchedConversations, key = { "c-${it.target.key()}" }) { conv ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable { onOpen(conv.target) }
                                .padding(horizontal = 14.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(conv.avatar, conv.title, 44.dp)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Text(conv.title, fontWeight = FontWeight.Medium, fontSize = 15.5.sp, maxLines = 1, overflow = TextOverflow.Ellipsis)
                                Text(
                                    if (conv.target.kind == TargetKind.GROUP) "群聊" else "好友 · QQ ${conv.target.id}",
                                    fontSize = 12.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                        ChatRowDivider(startPadding = 70.dp)
                    }
                }
                if (matchedMessages.isNotEmpty()) {
                    item { SectionTitle("聊天记录") }
                    items(matchedMessages, key = { "m-${it.first.target.key()}-${it.second.key}" }) { (conv, msg) ->
                        Row(
                            modifier = Modifier.fillMaxWidth().clickable { onOpen(conv.target) }
                                .padding(horizontal = 14.dp, vertical = 9.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Avatar(conv.avatar, conv.title, 44.dp)
                            Spacer(Modifier.width(12.dp))
                            Column(Modifier.weight(1f)) {
                                Row(verticalAlignment = Alignment.CenterVertically) {
                                    Text(
                                        conv.title,
                                        fontWeight = FontWeight.Medium,
                                        fontSize = 15.sp,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        modifier = Modifier.weight(1f, fill = false)
                                    )
                                    Spacer(Modifier.width(6.dp))
                                    Text(msg.senderName, fontSize = 12.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                    Spacer(Modifier.weight(1f))
                                    Text(formatChatTime(msg.time), fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                                }
                                Text(
                                    msg.displayText.ifBlank { "[消息]" },
                                    fontSize = 13.5.sp,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                        }
                        ChatRowDivider(startPadding = 70.dp)
                    }
                }
            }
        }
    }
}