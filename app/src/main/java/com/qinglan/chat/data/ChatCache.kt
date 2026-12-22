package com.qinglan.chat.data

import android.content.Context
import org.json.JSONArray
import org.json.JSONObject
import java.util.UUID

/** 从 SharedPreferences 恢复出的本地缓存快照。 */
internal data class CachedSnapshot(
    val me: Me?,
    val groups: List<GroupItem>,
    val friends: List<FriendItem>,
    val messages: Map<String, List<ChatMessage>>,
    val hasMore: Map<String, Boolean>,
    val pinnedKeys: Set<String>,
    val mutedKeys: Set<String>
)

/**
 * 本地缓存读写集中在这里：
 * - 客户端 ID
 * - 登录用户 / 群 / 好友 / 会话消息
 * - 置顶、免打扰标记
 * JSON 结构的持久化不污染 ChatViewModel 的业务状态逻辑。
 */
internal class ChatCache(context: Context) {
    private val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)

    val clientId: String = prefs.getString(KEY_CLIENT_ID, null)
        ?: UUID.randomUUID().toString().also { prefs.edit().putString(KEY_CLIENT_ID, it).apply() }

    fun restore(): CachedSnapshot? {
        return try {
            val me = prefs.getString(KEY_ME, null)?.let { MessageParser.parseMe(JSONObject(it)) }
            val groups = prefs.getString(KEY_GROUPS, null)?.let { raw ->
                jsonArrayItems(JSONArray(raw)).map { MessageParser.parseGroup(it) }
            } ?: emptyList()
            val friends = prefs.getString(KEY_FRIENDS, null)?.let { raw ->
                jsonArrayItems(JSONArray(raw)).map { MessageParser.parseFriend(it) }
            } ?: emptyList()
            val messages = HashMap<String, List<ChatMessage>>()
            val hasMore = HashMap<String, Boolean>()
            prefs.all.forEach { (key, value) ->
                if (key.startsWith(PREFIX_MSGS) && value is String) {
                    val conversationKey = key.removePrefix(PREFIX_MSGS)
                    try {
                        val array = JSONArray(value)
                        val target = targetFromKey(conversationKey) ?: return@forEach
                        val list = ArrayList<ChatMessage>()
                        for (i in 0 until array.length()) {
                            array.optJSONObject(i)?.let { list.add(MessageParser.parseMessage(it, target)) }
                        }
                        if (list.isNotEmpty()) messages[conversationKey] = list
                    } catch (_: Exception) {
                    }
                }
                if (key.startsWith(PREFIX_MORE) && value is Boolean) {
                    hasMore[key.removePrefix(PREFIX_MORE)] = value
                }
            }
            val pinned = prefs.getStringSet(KEY_PINNED, emptySet())?.toSet() ?: emptySet()
            val muted = prefs.getStringSet(KEY_MUTED, emptySet())?.toSet() ?: emptySet()
            if (me == null && groups.isEmpty() && friends.isEmpty() && messages.isEmpty()) {
                null
            } else {
                CachedSnapshot(me, groups, friends, messages, hasMore, pinned, muted)
            }
        } catch (_: Exception) {
            null
        }
    }

    fun saveBootstrap(me: Me?, groups: List<GroupItem>, friends: List<FriendItem>) {
        prefs.edit().apply {
            me?.let { putString(KEY_ME, meToJson(it).toString()) }
            putString(KEY_GROUPS, JSONArray(groups.map { groupToJson(it) }).toString())
            putString(KEY_FRIENDS, JSONArray(friends.map { friendToJson(it) }).toString())
        }.apply()
    }

    fun saveMessages(key: String, list: List<ChatMessage>, hasMore: Boolean) {
        val array = JSONArray()
        list.takeLast(MAX_CACHED_MESSAGES).forEach { array.put(messageToJson(it)) }
        prefs.edit()
            .putString("$PREFIX_MSGS$key", array.toString())
            .putBoolean("$PREFIX_MORE$key", hasMore)
            .apply()
    }

    fun savePinned(keys: Set<String>) {
        prefs.edit().putStringSet(KEY_PINNED, keys).apply()
    }

    fun saveMuted(keys: Set<String>) {
        prefs.edit().putStringSet(KEY_MUTED, keys).apply()
    }

    private fun targetFromKey(key: String): ChatTarget? = when {
        key.startsWith("g-") -> key.removePrefix("g-").toLongOrNull()?.let { ChatTarget(TargetKind.GROUP, it) }
        key.startsWith("f-") -> key.removePrefix("f-").toLongOrNull()?.let { ChatTarget(TargetKind.FRIEND, it) }
        else -> null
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
        m.sender?.let { sender ->
            put("sender", JSONObject().apply {
                sender.userId?.let { put("user_id", it) }
                sender.nickname?.let { put("nickname", it) }
                sender.avatar?.let { put("avatar", it) }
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

    private companion object {
        const val PREFS_NAME = "qinglan_android_cache"
        const val KEY_CLIENT_ID = "client_id"
        const val KEY_ME = "me_json"
        const val KEY_GROUPS = "groups_json"
        const val KEY_FRIENDS = "friends_json"
        const val KEY_PINNED = "pinned_keys"
        const val KEY_MUTED = "muted_keys"
        const val PREFIX_MSGS = "msgs_"
        const val PREFIX_MORE = "more_"
        const val MAX_CACHED_MESSAGES = 200
    }
}