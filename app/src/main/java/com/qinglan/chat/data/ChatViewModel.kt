package com.qinglan.chat.data

import android.app.Application
import android.content.Context
import android.os.Build
import androidx.lifecycle.AndroidViewModel
import androidx.lifecycle.viewModelScope
import com.qinglan.chat.BuildConfig
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.Job
import kotlinx.coroutines.delay
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.flow.update
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
import okhttp3.Request
import okhttp3.Response
import okhttp3.WebSocket
import okhttp3.WebSocketListener
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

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

data class UiState(
    val bootstrapped: Boolean = false,
    val me: Me? = null,
    val groups: List<GroupItem> = emptyList(),
    val friends: List<FriendItem> = emptyList(),
    val conversations: List<ConversationItem> = emptyList(),
    val messages: Map<String, List<ChatMessage>> = emptyMap(),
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

class ChatViewModel(app: Application) : AndroidViewModel(app) {
    private val prefs = app.getSharedPreferences("qinglan_android_cache", Context.MODE_PRIVATE)
    private val clientId: String = prefs.getString("client_id", null)
        ?: UUID.randomUUID().toString().also { prefs.edit().putString("client_id", it).apply() }
    private val deviceName: String = listOf(Build.MANUFACTURER, Build.MODEL)
        .filter { !it.isNullOrBlank() }
        .joinToString(" ")
        .ifBlank { "Android" }
    private val _state = MutableStateFlow(UiState())
    val state: StateFlow<UiState> = _state.asStateFlow()

    private var socket: WebSocket? = null
    private var socketWanted = false
    private var reconnectJob: Job? = null
    private var pingJob: Job? = null
    private var reconnectDelay = 1500L
    private var bootInitiated = false

    init {
        restoreCache()
        viewModelScope.launch {
            refreshAll()
        }
        startSocket()
    }

    // MARK: - 缓存（先显示旧缓存，再静默刷新）

    private fun restoreCache() {
        try {
            val me = prefs.getString("me_json", null)?.let { MessageParser.parseMe(JSONObject(it)) }
            val groupsJson = prefs.getString("groups_json", null)
            val groups = if (groupsJson != null) {
                jsonArrayItems(JSONArray(groupsJson)).map { MessageParser.parseGroup(it) }
            } else emptyList()
            val friendsJson = prefs.getString("friends_json", null)
            val friends = if (friendsJson != null) {
                jsonArrayItems(JSONArray(friendsJson)).map { MessageParser.parseFriend(it) }
            } else emptyList()
            val messages = HashMap<String, List<ChatMessage>>()
            val hasMore = HashMap<String, Boolean>()
            prefs.all.forEach { (k, v) ->
                if (k.startsWith("msgs_") && v is String) {
                    val key = k.removePrefix("msgs_")
                    try {
                        val arr = JSONArray(v)
                        val target = targetFromKey(key)
                        val list = ArrayList<ChatMessage>()
                        for (i in 0 until arr.length()) {
                            arr.optJSONObject(i)?.let { list.add(MessageParser.parseMessage(it, target)) }
                        }
                        if (list.isNotEmpty()) messages[key] = list
                    } catch (_: Exception) {}
                }
                if (k.startsWith("more_") && v is Boolean) {
                    hasMore[k.removePrefix("more_")] = v
                }
            }
            val pinned = prefs.getStringSet("pinned_keys", emptySet())?.toSet() ?: emptySet()
            val muted = prefs.getStringSet("muted_keys", emptySet())?.toSet() ?: emptySet()
            if (me != null || groups.isNotEmpty() || friends.isNotEmpty() || messages.isNotEmpty()) {
                _state.update {
                    it.copy(
                        bootstrapped = true,
                        me = me,
                        groups = groups,
                        friends = friends,
                        messages = messages,
                        hasMore = hasMore,
                        latestSeq = me?.latestSeq ?: 0,
                        pinnedKeys = pinned,
                        mutedKeys = muted,
                        conversations = buildConversations(groups, friends, pinned)
                    )
                }
            }
        } catch (_: Exception) {}
    }

    private fun targetFromKey(key: String): ChatTarget? {
        return when {
            key.startsWith("g-") -> key.removePrefix("g-").toLongOrNull()?.let { ChatTarget(TargetKind.GROUP, it) }
            key.startsWith("f-") -> key.removePrefix("f-").toLongOrNull()?.let { ChatTarget(TargetKind.FRIEND, it) }
            else -> null
        }
    }

    private fun saveBootstrap() {
        val s = _state.value
        prefs.edit().apply {
            s.me?.let { putString("me_json", meToJson(it).toString()) }
            putString("groups_json", JSONArray(s.groups.map { groupToJson(it) }).toString())
            putString("friends_json", JSONArray(s.friends.map { friendToJson(it) }).toString())
        }.apply()
    }

    private fun saveMessages(key: String, list: List<ChatMessage>, hasMore: Boolean) {
        val arr = JSONArray()
        list.takeLast(200).forEach { arr.put(messageToJson(it)) }
        prefs.edit()
            .putString("msgs_$key", arr.toString())
            .putBoolean("more_$key", hasMore)
            .apply()
    }

    private fun meToJson(m: Me) = JSONObject().apply {
        put("user_id", m.userId)
        put("nickname", m.nickname)
        put("avatar", m.avatar ?: JSONObject.NULL)
        put("online", m.online)
        put("latest_seq", m.latestSeq)
    }

    private fun groupToJson(g: GroupItem) = JSONObject().apply {
        put("group_id", g.groupId)
        g.groupName?.let { put("group_name", it) }
        g.remark?.let { put("remark", it) }
        g.avatar?.let { put("avatar", it) }
        g.memberCount?.let { put("member_count", it) }
        g.lastMessageAt?.let { put("last_message_at", it) }
        g.lastSeq?.let { put("last_seq", it) }
        g.lastText?.let { put("last_text", it) }
        g.lastSenderName?.let { put("last_sender_name", it) }
        g.lastFromSelf?.let { put("last_from_self", it) }
    }

    private fun friendToJson(f: FriendItem) = JSONObject().apply {
        put("user_id", f.userId)
        f.nickname?.let { put("nickname", it) }
        f.remark?.let { put("remark", it) }
        f.avatar?.let { put("avatar", it) }
        f.lastMessageAt?.let { put("last_message_at", it) }
        f.lastSeq?.let { put("last_seq", it) }
        f.lastText?.let { put("last_text", it) }
        f.lastSenderName?.let { put("last_sender_name", it) }
        f.lastFromSelf?.let { put("last_from_self", it) }
    }

    private fun messageToJson(m: ChatMessage) = JSONObject().apply {
        m.seq?.let { put("seq", it) }
        m.messageId?.let { put("message_id", it) }
        m.messageType?.let { put("message_type", it) }
        m.groupId?.let { put("group_id", it) }
        m.userId?.let { put("user_id", it) }
        m.selfId?.let { put("self_id", it) }
        m.peerId?.let { put("peer_id", it) }
        m.sender?.let { s ->
            put("sender", JSONObject().apply {
                s.userId?.let { put("user_id", it) }
                s.nickname?.let { put("nickname", it) }
                s.avatar?.let { put("avatar", it) }
            })
        }
        m.isSelfHint?.let { put("is_self", it) }
        put("time", m.time)
        m.rawText?.let { put("text", it) }
        m.rawMessage?.let { put("raw_message", it) }
        put("segments", JSONArray().apply {
            m.segments.forEach { seg ->
                put(JSONObject().apply {
                    put("type", seg.type)
                    put("data", seg.data)
                })
            }
        })
        m.replyTo?.let { put("reply_to", it) }
        m.systemEventIcon?.let { put("system_event_icon", it) }
    }

    // MARK: - 页面数据

    private fun buildConversations(
        groups: List<GroupItem>,
        friends: List<FriendItem>,
        pinned: Set<String> = _state.value.pinnedKeys
    ): List<ConversationItem> {
        val out = ArrayList<ConversationItem>()
        groups.forEach { g ->
            out.add(
                ConversationItem(
                    target = ChatTarget(TargetKind.GROUP, g.groupId),
                    title = g.displayName,
                    avatar = g.avatar,
                    lastText = g.lastText?.takeIf { it.isNotBlank() } ?: "暂无消息",
                    lastAt = g.lastMessageAt ?: 0,
                    lastSenderName = g.lastSenderName,
                    lastFromSelf = g.lastFromSelf == true,
                    memberCount = g.memberCount
                )
            )
        }
        friends.forEach { f ->
            val hasHistory = (f.lastMessageAt ?: 0) > 0 || (f.lastSeq ?: 0) > 0 ||
                _state.value.messages[ChatTarget(TargetKind.FRIEND, f.userId).key()]?.isNotEmpty() == true
            if (!hasHistory) return@forEach
            out.add(
                ConversationItem(
                    target = ChatTarget(TargetKind.FRIEND, f.userId),
                    title = f.displayName,
                    avatar = f.avatar,
                    lastText = f.lastText?.takeIf { it.isNotBlank() } ?: "暂无消息",
                    lastAt = f.lastMessageAt ?: 0,
                    lastSenderName = f.lastSenderName,
                    lastFromSelf = f.lastFromSelf == true
                )
            )
        }
        return out.sortedWith(
            compareByDescending<ConversationItem> { pinned.contains(it.target.key()) }
                .thenByDescending { it.lastAt }
                .thenByDescending { it.lastText.isNotBlank() }
        )
    }

    private fun rebuildConversations() {
        _state.update { s -> s.copy(conversations = buildConversations(s.groups, s.friends)) }
    }

    suspend fun refreshAll() {
        try {
            val result = withContext(Dispatchers.IO) {
                val me = ApiClient.me()
                val groups = ApiClient.groups()
                val friends = ApiClient.friends()
                Triple(me, groups, friends)
            }
            val (me, groupsRes, friendsRes) = result
            _state.update { s ->
                s.copy(
                    bootstrapped = true,
                    me = me,
                    groups = groupsRes.groups,
                    friends = friendsRes.friends,
                    latestSeq = maxOf(s.latestSeq, me.latestSeq, groupsRes.latestSeq ?: 0),
                    offlineError = null,
                    conversations = buildConversations(groupsRes.groups, friendsRes.friends)
                )
            }
            saveBootstrap()
            if (!_state.value.connected) startSocket()
        } catch (e: Exception) {
            val offline = e is ApiException && e.offline
            _state.update { s ->
                val hasAny = s.me != null || s.groups.isNotEmpty() || s.friends.isNotEmpty()
                s.copy(
                    bootstrapped = true,
                    offlineError = if (offline && !hasAny) "网络不可用，请检查网络连接" else s.offlineError
                )
            }
        }
    }

    fun openConversation(target: ChatTarget) {
        _state.update { it.copy(activeTarget = target) }
        viewModelScope.launch { reloadConversation(target) }
    }

    fun closeConversation() {
        _state.update { it.copy(activeTarget = null) }
    }

    suspend fun reloadConversation(target: ChatTarget) {
        val key = target.key()
        val hadCache = _state.value.messages.containsKey(key)
        _state.update { it.copy(loadingConversations = it.loadingConversations + key) }
        try {
            val page = withContext(Dispatchers.IO) { ApiClient.messages(target, limit = 100) }
            if (page.messages.isEmpty() && _state.value.messages[key] == null) {
                // 空会话也记录下来，避免重复请求动画
            }
            val fresh = dedupeSort(page.messages)
            val old = _state.value.messages[key]
            val changed = old == null || old.size != fresh.size ||
                old.map { it.key to it.displayText } != fresh.map { it.key to it.displayText }
            _state.update { s ->
                s.copy(
                    messages = if (changed || !hadCache) s.messages + (key to fresh) else s.messages,
                    hasMore = s.hasMore + (key to page.hasMore),
                    latestSeq = maxOf(s.latestSeq, page.latestSeq ?: 0),
                    offlineError = null
                )
            }
            if (changed || !hadCache) saveMessages(key, fresh, page.hasMore)
        } catch (e: Exception) {
            val offline = e is ApiException && e.offline
            if (offline && !hadCache) {
                _state.update { it.copy(offlineError = "网络不可用，请检查网络连接") }
            }
        } finally {
            _state.update { it.copy(loadingConversations = it.loadingConversations - key) }
        }
    }

    suspend fun loadOlder(target: ChatTarget) {
        val key = target.key()
        val s = _state.value
        if (s.loadingOlder || s.hasMore[key] != true) return
        val firstSeq = s.messages[key]?.firstOrNull()?.seq ?: return
        _state.update { it.copy(loadingOlder = true) }
        try {
            val page = withContext(Dispatchers.IO) { ApiClient.messages(target, limit = 100, beforeSeq = firstSeq) }
            val merged = dedupeSort(page.messages + (_state.value.messages[key] ?: emptyList()))
            _state.update { st ->
                st.copy(
                    messages = st.messages + (key to merged),
                    hasMore = st.hasMore + (key to page.hasMore),
                    loadingOlder = false,
                    latestSeq = maxOf(st.latestSeq, page.latestSeq ?: 0)
                )
            }
            saveMessages(key, merged, page.hasMore)
        } catch (_: Exception) {
            _state.update { it.copy(loadingOlder = false) }
        }
    }

    // MARK: - 发送 / 撤回 / 转发

    fun sendText(target: ChatTarget, text: String, replyToMessageId: Long? = null) {
        val trimmed = text.trim()
        if (trimmed.isEmpty() || _state.value.sending) return
        _state.update { it.copy(sending = true) }
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { ApiClient.sendText(target, trimmed, replyToMessageId) }
                val me = _state.value.me
                val returned = result.message?.takeIf { it.displayText.isNotBlank() || it.segments.isNotEmpty() }
                val msg = returned ?: localMessage(
                    target, text = trimmed, messageId = result.messageId, seq = result.seq,
                    sender = MessageSender(me?.userId, me?.displayName, me?.avatar)
                )
                ingest(msg, replay = false, targetOverride = target)
                _state.update { it.copy(sending = false, offlineError = null) }
            } catch (e: Exception) {
                _state.update {
                    it.copy(
                        sending = false,
                        offlineError = if (e is ApiException && e.offline) "网络不可用，请检查网络连接" else it.offlineError
                    )
                }
            }
        }
    }

    fun sendImage(target: ChatTarget, bytes: ByteArray, filename: String, mime: String) {
        if (_state.value.sending) return
        _state.update { it.copy(sending = true) }
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    val up = ApiClient.uploadMedia(bytes, filename, mime)
                    ApiClient.sendImage(target, up)
                }
                val me = _state.value.me
                val returnedImg = result.message?.takeIf { it.imageUrl != null || it.segments.isNotEmpty() || it.displayText.isNotBlank() }
                val msg = returnedImg ?: localMessage(
                    target, text = "[图片]", messageId = result.messageId, seq = result.seq,
                    sender = MessageSender(me?.userId, me?.displayName, me?.avatar),
                    segments = listOf(MessageSegment("image", JSONObject().put("file", "cpmedia:${UUID.randomUUID()}")))
                )
                ingest(msg, replay = false, targetOverride = target)
                _state.update { it.copy(sending = false, offlineError = null) }
                reloadConversation(target)
            } catch (e: Exception) {
                _state.update {
                    it.copy(
                        sending = false,
                        offlineError = if (e is ApiException && e.offline) "网络不可用，请检查网络连接" else it.offlineError
                    )
                }
            }
        }
    }

    fun sendContactCard(target: ChatTarget, type: String, id: String) {
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) { ApiClient.sendContact(target, type, id) }
                result.message?.let { ingest(it, replay = false, targetOverride = target) }
            } catch (_: Exception) {}
        }
    }

    suspend fun sendFileAwait(target: ChatTarget, bytes: ByteArray, filename: String, mime: String): Boolean {
        return try {
            val result = withContext(Dispatchers.IO) {
                val up = ApiClient.uploadMedia(bytes, filename, mime)
                ApiClient.sendFile(target, up, filename)
            }
            val me = _state.value.me
            val out = result.message ?: localMessage(
                target, text = "[文件] $filename", messageId = result.messageId, seq = result.seq,
                sender = MessageSender(me?.userId, me?.displayName, me?.avatar),
                segments = listOf(MessageSegment("file", JSONObject().apply { put("name", filename); put("file", "cpmedia:local") }))
            )
            ingest(out, replay = false, targetOverride = target)
            reloadConversation(target)
            true
        } catch (_: Exception) { false }
    }

    fun sendFile(target: ChatTarget, bytes: ByteArray, filename: String, mime: String) {
        if (_state.value.sending) return
        _state.update { it.copy(sending = true) }
        viewModelScope.launch {
            try {
                val result = withContext(Dispatchers.IO) {
                    val up = ApiClient.uploadMedia(bytes, filename, mime)
                    ApiClient.sendFile(target, up, filename)
                }
                val me = _state.value.me
                val out = result.message ?: localMessage(
                    target, text = "[文件] $filename", messageId = result.messageId, seq = result.seq,
                    sender = MessageSender(me?.userId, me?.displayName, me?.avatar),
                    segments = listOf(MessageSegment("file", JSONObject().apply { put("name", filename); put("file", "cpmedia:local") }))
                )
                ingest(out, replay = false, targetOverride = target)
                _state.update { it.copy(sending = false, offlineError = null) }
                reloadConversation(target)
            } catch (e: Exception) {
                _state.update {
                    it.copy(
                        sending = false,
                        offlineError = if (e is ApiException && e.offline) "网络不可用，请检查网络连接" else it.offlineError
                    )
                }
            }
        }
    }

    fun sendContactCard(cardType: String, cardId: String, target: ChatTarget) {
        viewModelScope.launch {
            try {
                val sent = withContext(Dispatchers.IO) { ApiClient.sendContact(target, cardType, cardId) }
                val me = _state.value.me
                val out = sent.message ?: localMessage(
                    target, text = if (cardType == "group") "[群名片]" else "[个人名片]",
                    messageId = sent.messageId, seq = sent.seq,
                    sender = MessageSender(me?.userId, me?.displayName, me?.avatar),
                    segments = listOf(
                        MessageSegment("contact", JSONObject().apply { put("type", cardType); put("id", cardId) })
                    )
                )
                ingest(out, replay = false, targetOverride = target)
                reloadConversation(target)
            } catch (_: Exception) {}
        }
    }

    fun forwardMessage(msg: ChatMessage, target: ChatTarget) {
        viewModelScope.launch {
            try {
                val sent = withContext(Dispatchers.IO) {
                    val contact = msg.contactCard
                    if (contact != null) {
                        ApiClient.sendContact(target, contact.type, contact.id)
                    } else {
                        val imgUrl = msg.imageUrl
                        if (imgUrl != null) {
                            val bytes = ApiClient.downloadBytes(imgUrl)
                            if (bytes != null && bytes.isNotEmpty()) {
                                val up = ApiClient.uploadMedia(bytes, "forward-${System.currentTimeMillis()}.png", "image/png")
                                ApiClient.sendImage(target, up)
                            } else {
                                ApiClient.sendText(target, msg.displayText.ifBlank { "[消息]" }, null)
                            }
                        } else {
                            val file = msg.fileSegment
                            if (file != null) {
                                val name = file.str("name") ?: "文件"
                                val url = HttpClient.normalizeUrl(file.str("url") ?: file.str("file"))
                                val bytes = url?.let { ApiClient.downloadBytes(it) }
                                if (bytes != null && bytes.isNotEmpty()) {
                                    val up = ApiClient.uploadMedia(bytes, name, "application/octet-stream")
                                    ApiClient.sendFile(target, up, name)
                                } else {
                                    ApiClient.sendText(target, msg.displayText.ifBlank { "[文件] $name" }, null)
                                }
                            } else {
                                ApiClient.sendText(target, msg.displayText.ifBlank { "[消息]" }, null)
                            }
                        }
                    }
                }
                val me = _state.value.me
                val out = sent.message ?: localMessage(
                    target, text = msg.displayText.ifBlank { "[消息]" },
                    messageId = sent.messageId, seq = sent.seq,
                    sender = MessageSender(me?.userId, me?.displayName, me?.avatar)
                )
                ingest(out, replay = false, targetOverride = target)
                reloadConversation(target)
            } catch (_: Exception) {}
        }
    }

    fun recallMessage(msg: ChatMessage, target: ChatTarget) {
        val mid = msg.messageId ?: return
        viewModelScope.launch {
            try {
                withContext(Dispatchers.IO) { ApiClient.deleteMessage(mid) }
                removeMessage(target.key(), msg)
            } catch (_: Exception) {}
        }
    }

    fun deleteLocalMessage(msg: ChatMessage, target: ChatTarget) {
        removeMessage(target.key(), msg)
    }

    // MARK: - 会话置顶 / 免打扰

    fun togglePin(key: String) {
        val cur = _state.value.pinnedKeys
        val next = if (cur.contains(key)) cur - key else cur + key
        prefs.edit().putStringSet("pinned_keys", next).apply()
        _state.update { s ->
            s.copy(
                pinnedKeys = next,
                conversations = buildConversations(s.groups, s.friends, next)
            )
        }
    }

    fun toggleMute(key: String) {
        val cur = _state.value.mutedKeys
        val next = if (cur.contains(key)) cur - key else cur + key
        prefs.edit().putStringSet("muted_keys", next).apply()
        _state.update { it.copy(mutedKeys = next) }
    }

    // MARK: - 群成员 / 好友资料

    suspend fun loadGroupMembers(groupId: Long, force: Boolean = false) {
        val s = _state.value
        if (s.memberLoading.contains(groupId)) return
        if (!force && !s.groupMembers[groupId].isNullOrEmpty()) return
        _state.update { it.copy(memberLoading = it.memberLoading + groupId) }
        try {
            val list = withContext(Dispatchers.IO) { ApiClient.groupMembers(groupId) }
            _state.update { it.copy(groupMembers = it.groupMembers + (groupId to list)) }
        } catch (_: Exception) {
        } finally {
            _state.update { it.copy(memberLoading = it.memberLoading - groupId) }
        }
    }

    suspend fun refreshFriendProfile(userId: Long): FriendProfile? {
        return try {
            val p = withContext(Dispatchers.IO) { ApiClient.friendProfile(userId) }
            _state.update { it.copy(friendProfiles = it.friendProfiles + (userId to p)) }
            p
        } catch (_: Exception) {
            _state.value.friendProfiles[userId]
        }
    }

    suspend fun setFriendRemark(userId: Long, remark: String): Boolean {
        return try {
            val p = withContext(Dispatchers.IO) { ApiClient.setFriendRemark(userId, remark) }
            _state.update { st ->
                val updatedFriends = st.friends.map {
                    if (it.userId == userId) it.copy(remark = remark.ifBlank { null }) else it
                }
                val old = st.friendProfiles[userId]
                val updatedProfiles = if (old != null) {
                    st.friendProfiles + (userId to old.copy(remark = remark.ifBlank { null }))
                } else if (p != null) {
                    st.friendProfiles + (userId to p)
                } else st.friendProfiles
                st.copy(
                    friends = updatedFriends,
                    friendProfiles = updatedProfiles,
                    conversations = buildConversations(st.groups, updatedFriends, st.pinnedKeys)
                )
            }
            true
        } catch (_: Exception) { false }
    }

    // MARK: - 群管理动作（经 212 relay）

    private suspend fun relayOk(action: String, params: JSONObject): Boolean {
        return try {
            withContext(Dispatchers.IO) { ApiClient.relayAction(action, params) }
            true
        } catch (_: Exception) { false }
    }

    suspend fun renameGroup(groupId: Long, newName: String): Boolean {
        val t = newName.trim()
        if (t.isEmpty()) return false
        val ok = relayOk("set_group_name", JSONObject().put("group_id", groupId).put("group_name", t))
        if (ok) _state.update { s ->
            val gs = s.groups.map { if (it.groupId == groupId) it.copy(groupName = t) else it }
            s.copy(groups = gs, conversations = buildConversations(gs, s.friends, s.pinnedKeys))
        }
        return ok
    }

    suspend fun leaveGroup(groupId: Long): Boolean {
        val ok = relayOk("set_group_leave", JSONObject().put("group_id", groupId))
        if (ok) _state.update { s ->
            val gs = s.groups.filterNot { it.groupId == groupId }
            val key = ChatTarget(TargetKind.GROUP, groupId).key()
            s.copy(
                groups = gs,
                conversations = buildConversations(gs, s.friends, s.pinnedKeys),
                activeTarget = if (s.activeTarget?.key() == key) null else s.activeTarget
            )
        }
        return ok
    }

    suspend fun setGroupCard(groupId: Long, userId: Long, card: String): Boolean {
        val ok = relayOk(
            "set_group_card",
            JSONObject().put("group_id", groupId).put("user_id", userId).put("card", card)
        )
        if (ok) {
            _state.update { s ->
                val list = (s.groupMembers[groupId] ?: emptyList()).map {
                    if (it.userId == userId) it.copy(card = card.ifBlank { null }) else it
                }
                s.copy(groupMembers = s.groupMembers + (groupId to list))
            }
            loadGroupMembers(groupId, force = true)
        }
        return ok
    }

    suspend fun setGroupWholeBan(groupId: Long, enable: Boolean): Boolean =
        relayOk("set_group_whole_ban", JSONObject().put("group_id", groupId).put("enable", enable))

    suspend fun setGroupBan(groupId: Long, userId: Long, duration: Int): Boolean =
        relayOk(
            "set_group_ban",
            JSONObject().put("group_id", groupId).put("user_id", userId).put("duration", duration)
        )

    suspend fun setGroupAdmin(groupId: Long, userId: Long, enable: Boolean): Boolean =
        relayOk(
            "set_group_admin",
            JSONObject().put("group_id", groupId).put("user_id", userId).put("enable", enable)
        )

    suspend fun setGroupSpecialTitle(groupId: Long, userId: Long, title: String): Boolean =
        relayOk(
            "set_group_special_title",
            JSONObject().put("group_id", groupId).put("user_id", userId)
                .put("special_title", title).put("duration", -1)
        )

    suspend fun kickGroupMember(groupId: Long, userId: Long): Boolean =
        relayOk(
            "set_group_kick",
            JSONObject().put("group_id", groupId).put("user_id", userId).put("reject_add_request", false)
        )

    suspend fun publishGroupNotice(groupId: Long, content: String): Boolean {
        val t = content.trim()
        if (t.isEmpty()) return false
        return relayOk("_send_group_notice", JSONObject().put("group_id", groupId).put("content", t))
    }

    suspend fun addEssenceMessage(messageId: Long): Boolean =
        relayOk("set_essence_msg", JSONObject().put("message_id", messageId))

    suspend fun removeEssenceMessage(messageId: Long): Boolean =
        relayOk("delete_essence_msg", JSONObject().put("message_id", messageId))

    // MARK: - 群详情 / 公告 / 文件 / 精华读取

    suspend fun fetchGroupDetail(groupId: Long): GroupExtraInfo? = try {
        val raw = withContext(Dispatchers.IO) {
            ApiClient.relayRequest("get_group_info", JSONObject().put("group_id", groupId))
        }
        raw?.let { ExtraParser.parseGroupExtra(it) }
    } catch (_: Exception) { null }

    suspend fun fetchGroupNotices(groupId: Long): List<GroupNoticeItem> = try {
        val arr = withContext(Dispatchers.IO) {
            ApiClient.relayArray("_get_group_notice", JSONObject().put("group_id", groupId))
        }
        ExtraParser.parseNotices(arr)
    } catch (_: Exception) { emptyList() }

    suspend fun fetchEssenceMessages(groupId: Long): List<EssenceMessageItem> = try {
        val arr = withContext(Dispatchers.IO) {
            ApiClient.relayArray("get_essence_msg_list", JSONObject().put("group_id", groupId))
        }
        ExtraParser.parseEssence(arr)
    } catch (_: Exception) { emptyList() }

    suspend fun fetchGroupFiles(groupId: Long, folderId: String? = null): GroupFilesPage {
        return try {
            val raw = withContext(Dispatchers.IO) {
                if (folderId == null) {
                    ApiClient.relayRequest("get_group_root_files", JSONObject().put("group_id", groupId))
                } else {
                    ApiClient.relayRequest(
                        "get_group_files_by_folder",
                        JSONObject().put("group_id", groupId).put("folder_id", folderId)
                    )
                }
            }
            if (raw != null) ExtraParser.parseGroupFiles(raw) else GroupFilesPage(emptyList(), emptyList())
        } catch (_: Exception) {
            GroupFilesPage(emptyList(), emptyList())
        }
    }

    suspend fun groupFileDownloadUrl(groupId: Long, fileId: String, busid: Int): String? = try {
        val raw = withContext(Dispatchers.IO) {
            ApiClient.relayRequest(
                "get_group_file_url",
                JSONObject().put("group_id", groupId).put("file_id", fileId).put("busid", busid)
            )
        }
        raw?.optStringOrNull("url")
    } catch (_: Exception) { null }

    // MARK: - 好友申请 / 入群申请 / 控制台

    suspend fun loadFriendRequests(): List<FriendRequestItem> = try {
        withContext(Dispatchers.IO) { ApiClient.friendRequests() }
    } catch (_: Exception) { emptyList() }

    suspend fun decideFriendRequest(flag: String, approve: Boolean): Boolean = try {
        withContext(Dispatchers.IO) { ApiClient.decideFriendRequest(flag, approve) }
        true
    } catch (_: Exception) { false }

    suspend fun loadGroupJoinRequests(groupId: Long): List<GroupJoinRequestItem> = try {
        withContext(Dispatchers.IO) { ApiClient.groupJoinRequests(groupId) }
    } catch (_: Exception) { emptyList() }

    suspend fun decideGroupJoinRequest(groupId: Long, flag: String, approve: Boolean): Boolean = try {
        withContext(Dispatchers.IO) { ApiClient.decideGroupJoinRequest(groupId, flag, approve) }
        true
    } catch (_: Exception) { false }

    suspend fun loadConsoleOverview(): ConsoleOverviewLite? = try {
        withContext(Dispatchers.IO) { ApiClient.consoleOverview() }
    } catch (_: Exception) { null }

    suspend fun updateProviderKey(target: String, key: String): ProviderKeyResult? = try {
        withContext(Dispatchers.IO) { ApiClient.setConsoleProviderKey(target, key) }
    } catch (_: Exception) { null }

    private fun removeMessage(key: String, msg: ChatMessage) {
        _state.update { s ->
            val list = (s.messages[key] ?: emptyList()).filterNot {
                it.key == msg.key || (msg.messageId != null && it.messageId == msg.messageId)
            }
            s.copy(messages = s.messages + (key to list))
        }
        saveMessages(key, _state.value.messages[key] ?: emptyList(), _state.value.hasMore[key] == true)
    }

    private fun localMessage(
        target: ChatTarget, text: String, messageId: Long?, seq: Int?,
        sender: MessageSender?, segments: List<MessageSegment>? = null
    ): ChatMessage {
        val segs = segments ?: listOf(MessageSegment("text", JSONObject().put("text", text)))
        return ChatMessage(
            key = "local-${UUID.randomUUID()}",
            seq = seq,
            messageId = messageId,
            messageType = if (target.kind == TargetKind.GROUP) "group" else "private",
            groupId = target.id.takeIf { target.kind == TargetKind.GROUP },
            userId = if (target.kind == TargetKind.FRIEND) target.id else sender?.userId,
            selfId = sender?.userId,
            peerId = target.id.takeIf { target.kind == TargetKind.FRIEND },
            sender = sender,
            isSelfHint = true,
            time = (System.currentTimeMillis() / 1000).toInt(),
            rawText = text,
            displayText = text,
            rawMessage = null,
            segments = segs,
            replyTo = null,
            systemEventIcon = null
        )
    }

    // MARK: - WebSocket

    private fun buildSocketUrl(): String {
        return AppConfig.wsUrl(
            sinceSeq = _state.value.latestSeq.takeIf { it > 0 },
            clientId = clientId,
            platform = "android",
            device = deviceName,
            version = BuildConfig.VERSION_NAME
        )
    }

    private fun startSocket() {
        if (socketWanted) return
        socketWanted = true
        openSocket()
    }

    private fun openSocket() {
        reconnectJob?.cancel()
        pingJob?.cancel()
        socket?.cancel()
        val request = Request.Builder().url(buildSocketUrl()).build()
        socket = HttpClient.client.newWebSocket(request, object : WebSocketListener() {
            override fun onOpen(webSocket: WebSocket, response: Response) {
                pingJob?.cancel()
                pingJob = viewModelScope.launch {
                    while (true) {
                        delay(25_000)
                        try {
                            webSocket.send(JSONObject().put("type", "ping").toString())
                        } catch (_: Exception) {}
                    }
                }
            }

            override fun onMessage(webSocket: WebSocket, text: String) {
                viewModelScope.launch { handleSocketText(text) }
            }

            override fun onClosed(webSocket: WebSocket, code: Int, reason: String) {
                onSocketDropped()
            }

            override fun onFailure(webSocket: WebSocket, t: Throwable, response: Response?) {
                onSocketDropped()
            }
        })
    }

    private fun onSocketDropped() {
        if (!socketWanted) return
        _state.update { it.copy(connected = false, onlineClients = 0, onlineClientList = emptyList()) }
        reconnectJob?.cancel()
        val wait = reconnectDelay
        reconnectDelay = (reconnectDelay * 1.6).toLong().coerceAtMost(10_000L)
        reconnectJob = viewModelScope.launch {
            delay(wait)
            if (socketWanted) openSocket()
        }
    }

    private fun parseOnlineClients(arr: JSONArray?): List<OnlineClient> {
        val out = ArrayList<OnlineClient>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                out.add(
                    OnlineClient(
                        connId = o.optStringOrNull("conn_id").orEmpty(),
                        clientId = o.optStringOrNull("client_id").orEmpty(),
                        platform = o.optStringOrNull("platform").orEmpty(),
                        device = o.optStringOrNull("device").orEmpty(),
                        version = o.optStringOrNull("version").orEmpty(),
                        connectedAt = o.optIntFlex("connected_at") ?: 0
                    )
                )
            }
        }
        return out
    }

    private suspend fun handleSocketText(text: String) {
        val root = try { JSONObject(text) } catch (_: Exception) { return }
        when (root.optStringOrNull("type").orEmpty()) {
            "hello" -> {
                reconnectDelay = 1500L
                val data = root.optJSONObject("data")
                val latest = data?.optIntFlex("latest_seq")
                val clients = parseOnlineClients(data?.optJSONArray("clients"))
                val count = data?.optIntFlex("online_clients") ?: clients.size.coerceAtLeast(1)
                _state.update { s ->
                    s.copy(
                        connected = true,
                        latestSeq = maxOf(s.latestSeq, latest ?: 0),
                        onlineClients = count,
                        onlineClientList = clients
                    )
                }
            }
            "presence" -> {
                val data = root.optJSONObject("data") ?: return
                val clients = parseOnlineClients(data.optJSONArray("clients"))
                val count = data.optIntFlex("online_clients") ?: clients.size.coerceAtLeast(1)
                _state.update { s ->
                    s.copy(connected = true, onlineClients = count, onlineClientList = clients)
                }
            }
            "message" -> {
                val data = root.optJSONObject("data") ?: return
                val msg = MessageParser.parseMessage(data)
                ingest(msg, replay = root.optBoolean("replay", false))
            }
            "sync_required" -> {
                val data = root.optJSONObject("data")
                val from = data?.optIntFlex("from_seq") ?: return
                syncFrom(from)
            }
            "event" -> {
                val data = root.optJSONObject("data") ?: return
                handleEvent(data)
            }
            "pong" -> Unit
        }
    }

    private suspend fun syncFrom(from: Int) {
        var cursor = from
        var guard = 0
        while (guard < 20) {
            guard++
            try {
                val page = withContext(Dispatchers.IO) { ApiClient.syncMessages(cursor, 500) }
                page.messages.forEach { ingest(it, replay = true) }
                if (page.latestSeq != null) _state.update { it.copy(latestSeq = maxOf(it.latestSeq, page.latestSeq)) }
                val next = page.nextSeq
                if (next == null || next <= cursor || page.hasMore != true || page.messages.isEmpty()) break
                cursor = next
            } catch (_: Exception) {
                break
            }
        }
    }

    private fun handleEvent(ev: JSONObject) {
        val noticeType = ev.optStringOrNull("notice_type") ?: ev.optStringOrNull("noticeType") ?: return
        if (noticeType.contains("recall", ignoreCase = true)) {
            val mid = ev.optLongFlex("message_id") ?: return
            _state.update { s ->
                val newMessages = HashMap<String, List<ChatMessage>>()
                var changedKey: String? = null
                s.messages.forEach { (key, list) ->
                    val filtered = list.filterNot { it.messageId == mid }
                    newMessages[key] = filtered
                    if (filtered.size != list.size) changedKey = key
                }
                if (changedKey != null && newMessages[changedKey] != null) {
                    saveMessages(changedKey, newMessages[changedKey]!!, s.hasMore[changedKey] == true)
                }
                s.copy(messages = newMessages)
            }
        }
    }

    // MARK: - 实时消息入列

    private fun conversationKeyFor(msg: ChatMessage, targetOverride: ChatTarget? = null): ChatTarget? {
        if (targetOverride != null) return targetOverride
        val gid = msg.groupId
        if (gid != null && gid > 0) return ChatTarget(TargetKind.GROUP, gid)
        val meId = _state.value.me?.userId ?: 0
        msg.peerId?.let { return ChatTarget(TargetKind.FRIEND, it) }
        val uid = msg.sender?.userId ?: msg.userId
        if (uid != null && uid != meId) return ChatTarget(TargetKind.FRIEND, uid)
        return null
    }

    private fun ingest(msg: ChatMessage, replay: Boolean = false, targetOverride: ChatTarget? = null) {
        val target = conversationKeyFor(msg, targetOverride) ?: return
        val key = target.key()
        val list = _state.value.messages[key] ?: emptyList()
        val merged = dedupeSort(list + msg).let { deduped ->
            // 本地消息被服务器回执替换时保持一份
            deduped
        }
        _state.update { s ->
            val newMessages = s.messages + (key to merged)
            val meId = s.me?.userId ?: 0
            val mine = msg.isSelf(meId)
            val now = msg.time
            val newGroups = if (target.kind == TargetKind.GROUP) {
                s.groups.map { g ->
                    if (g.groupId == target.id && now >= (g.lastMessageAt ?: 0)) {
                        g.copy(
                            lastMessageAt = now, lastSeq = msg.seq ?: g.lastSeq,
                            lastText = msg.displayText.ifBlank { "[消息]" },
                            lastSenderName = msg.senderName,
                            lastFromSelf = mine
                        )
                    } else g
                }
            } else s.groups
            val newFriends = if (target.kind == TargetKind.FRIEND) {
                s.friends.map { f ->
                    if (f.userId == target.id && now >= (f.lastMessageAt ?: 0)) {
                        f.copy(
                            lastMessageAt = now, lastSeq = msg.seq ?: f.lastSeq,
                            lastText = msg.displayText.ifBlank { "[消息]" },
                            lastSenderName = msg.senderName,
                            lastFromSelf = mine
                        )
                    } else f
                }
            } else s.friends
            s.copy(
                messages = newMessages,
                groups = newGroups,
                friends = newFriends,
                conversations = buildConversations(newGroups, newFriends),
                latestSeq = maxOf(s.latestSeq, msg.seq ?: 0)
            )
        }
        saveMessages(key, merged, _state.value.hasMore[key] == true)
        if (target.kind == TargetKind.GROUP || target.kind == TargetKind.FRIEND) saveBootstrap()
    }

    private fun dedupeSort(list: List<ChatMessage>): List<ChatMessage> {
        val map = LinkedHashMap<String, ChatMessage>()
        for (m in list) {
            val dedupeKey = when {
                m.messageId != null -> "id:${m.messageId}"
                m.seq != null -> "seq:${m.seq}-${m.isSelfHint ?: false}"
                else -> m.key
            }
            map[dedupeKey] = m
        }
        return map.values.sortedWith(compareBy<ChatMessage> { it.time }.thenBy { it.seq ?: Int.MAX_VALUE }.thenBy { it.key })
    }

    override fun onCleared() {
        socketWanted = false
        reconnectJob?.cancel()
        pingJob?.cancel()
        socket?.close(1000, null)
        super.onCleared()
    }
}