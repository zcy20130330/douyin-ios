package com.qinglan.chat.data

/** 单条会话预览项，对应消息列表里的一行。 */
data class ConversationItem(
    val target: ChatTarget,
    val title: String,
    val avatar: String?,
    val lastText: String,
    val lastAt: Int,
    val lastSenderName: String?,
    val lastFromSelf: Boolean,
    val memberCount: Int? = null
)

data class OnlineClient(
    val connId: String,
    val clientId: String,
    val platform: String,
    val device: String,
    val version: String,
    val connectedAt: Int
)

/** 整个客户端共享的单一 UI 状态。 */
data class UiState(
    val bootstrapped: Boolean = false,
    val me: Me? = null,
    val groups: List<GroupItem> = emptyList(),
    val friends: List<FriendItem> = emptyList(),
    val conversations: List<ConversationItem> = emptyList(),
    val messages: Map<String, List<ChatMessage>> = emptyMap(),
    val eventMessages: Map<String, List<ChatMessage>> = emptyMap(),
    val hasMore: Map<String, Boolean> = emptyMap(),
    val latestSeq: Int = 0,
    val connected: Boolean = false,
    val onlineClients: Int = 0,
    val onlineClientList: List<OnlineClient> = emptyList(),
    val groupMembers: Map<Long, List<MemberItem>> = emptyMap(),
    val memberLoading: Set<Long> = emptySet(),
    val friendProfiles: Map<Long, FriendProfile> = emptyMap(),
    val pinnedKeys: Set<String> = emptySet(),
    val mutedKeys: Set<String> = emptySet(),
    val offlineError: String? = null,
    val loadingOlder: Boolean = false,
    val sending: Boolean = false,
    val activeTarget: ChatTarget? = null,
    val loadingConversations: Set<String> = emptySet()
)