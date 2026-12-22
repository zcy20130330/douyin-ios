package com.qinglan.chat.data

import org.json.JSONArray
import org.json.JSONObject
import java.util.Base64
import java.util.UUID

fun JSONObject.optLongFlex(key: String): Long? {
    if (!has(key) || isNull(key)) return null
    val v = opt(key) ?: return null
    return when (v) {
        is Number -> v.toLong()
        is String -> v.trim().toLongOrNull() ?: v.trim().toDoubleOrNull()?.toLong()
        else -> null
    }
}

fun JSONObject.optIntFlex(key: String): Int? = optLongFlex(key)?.toInt()

fun JSONObject.optBoolFlex(key: String): Boolean? {
    if (!has(key) || isNull(key)) return null
    val v = opt(key) ?: return null
    return when (v) {
        is Boolean -> v
        is Number -> v.toInt() != 0
        is String -> v.equals("true", true) || v == "1"
        else -> null
    }
}

fun JSONObject.optStringOrNull(key: String): String? {
    if (!has(key) || isNull(key)) return null
    val v = opt(key) ?: return null
    if (v == JSONObject.NULL) return null
    return v.toString()
}

fun jsonArrayItems(arr: JSONArray?): List<JSONObject> {
    if (arr == null) return emptyList()
    val out = ArrayList<JSONObject>(arr.length())
    for (i in 0 until arr.length()) {
        arr.optJSONObject(i)?.let { out.add(it) }
    }
    return out
}

data class Me(
    val userId: Long = 0,
    val nickname: String = "",
    val avatar: String? = null,
    val online: Boolean = false,
    val latestSeq: Int = 0
) {
    val displayName: String get() = nickname.ifBlank { if (userId > 0) "QQ $userId" else "我" }
}

data class GroupItem(
    val groupId: Long,
    val groupName: String?,
    val remark: String?,
    val avatar: String?,
    val memberCount: Int?,
    val lastMessageAt: Int?,
    val lastSeq: Int?,
    val lastText: String?,
    val lastSenderName: String?,
    val lastFromSelf: Boolean?
) {
    val displayName: String
        get() = remark?.takeIf { it.isNotBlank() } ?: groupName?.takeIf { it.isNotBlank() } ?: "群 $groupId"
}

data class FriendItem(
    val userId: Long,
    val nickname: String?,
    val remark: String?,
    val avatar: String?,
    val lastMessageAt: Int?,
    val lastSeq: Int?,
    val lastText: String?,
    val lastSenderName: String?,
    val lastFromSelf: Boolean?
) {
    val displayName: String
        get() = remark?.takeIf { it.isNotBlank() } ?: nickname?.takeIf { it.isNotBlank() } ?: "QQ $userId"
}

enum class TargetKind { GROUP, FRIEND }

data class ChatTarget(val kind: TargetKind, val id: Long) {
    fun key(): String = (if (kind == TargetKind.GROUP) "g-" else "f-") + id
}

data class MessageSegment(val type: String, val data: JSONObject) {
    fun str(key: String): String? {
        if (!data.has(key) || data.isNull(key)) return null
        val v = data.opt(key) ?: return null
        return if (v == JSONObject.NULL) null else v.toString()
    }
}

data class MessageSender(
    val userId: Long?,
    val nickname: String?,
    val avatar: String?
)

data class QQCard(
    val app: String,
    val title: String,
    val desc: String,
    val tag: String?,
    val previewUrl: String?,
    val jumpUrl: String?
) {
    val headline: String
        get() = title.ifBlank { desc.ifBlank { "[卡片消息]" } }
}

data class QQContactCard(val type: String, val id: String) {
    val isGroup: Boolean get() = type == "group"
}

data class QQMarkdownButton(val label: String, val data: String?)

data class QQMarkdownCard(
    val content: String,
    val imageUrl: String?,
    val rows: List<List<QQMarkdownButton>>
) {
    val previewText: String
        get() = content.lineSequence().map { it.trim() }.firstOrNull { it.isNotEmpty() }
            ?.take(40) ?: if (rows.isEmpty()) "[Markdown 卡片]" else "[机器人卡片]"
}

data class QQForwardNode(
    val senderName: String,
    val senderAvatar: String?,
    val time: Int,
    val text: String,
    val imageUrl: String? = null,
    val recordFile: String? = null,
    val recordUrl: String? = null
)

data class ChatMessage(
    val key: String,
    val seq: Int?,
    val messageId: Long?,
    val messageType: String?,
    val groupId: Long?,
    val userId: Long?,
    val selfId: Long?,
    val peerId: Long?,
    val sender: MessageSender?,
    val isSelfHint: Boolean?,
    val time: Int,
    val rawText: String?,
    val displayText: String,
    val rawMessage: String?,
    val segments: List<MessageSegment>,
    val replyTo: Long?,
    val systemEventIcon: String?,
    val pending: Boolean = false
) {
    val senderName: String
        get() = sender?.nickname?.takeIf { it.isNotBlank() } ?: if (isSelfHint == true) "我" else (userId?.let { "QQ $it" } ?: "对方")
    val senderAvatar: String? get() = sender?.avatar

    /**
     * 是否属于当前登录账号。
     * 注意不能只信 is_self：AI / 其他客户端用同一个 QQ 号通过 OneBot 自动发出消息时，
     * 网关可能把 is_self 标成 false，但 sender.user_id（或 self_id）仍是当前账号，必须按自己消息展示。
     */
    fun isSelf(meId: Long): Boolean {
        val senderId = sender?.userId ?: userId
        return isSelfHint == true ||
            (meId > 0 && senderId == meId) ||
            (selfId != null && selfId > 0 && senderId == selfId)
    }

    val faceSegment: MessageSegment? get() = segments.firstOrNull { it.type == "face" }
    val imageSegment: MessageSegment? get() = segments.firstOrNull { it.type == "image" }
    val videoSegment: MessageSegment? get() = segments.firstOrNull { it.type == "video" }
    val fileSegment: MessageSegment? get() = segments.firstOrNull { it.type == "file" }
    val contactSegment: MessageSegment? get() = segments.firstOrNull { it.type == "contact" }
    val jsonSegment: MessageSegment? get() = segments.firstOrNull { it.type == "json" }
    val markdownSegment: MessageSegment? get() = segments.firstOrNull { it.type == "markdown" }
    val replySegment: MessageSegment? get() = segments.firstOrNull { it.type == "reply" }
    val recordSegment: MessageSegment? get() = segments.firstOrNull { it.type == "record" }
    val forwardSegment: MessageSegment? get() = segments.firstOrNull { it.type == "forward" }
    val replyMessageId: Long? get() = replyTo ?: replySegment?.str("id")?.toLongOrNull()
    val recordUrl: String?
        get() {
            val seg = recordSegment ?: return null
            return HttpClient.normalizeUrl(seg.str("url"))
                ?: HttpClient.normalizeUrl(seg.str("file"))
                ?: seg.str("url")?.takeIf { it.startsWith("http") }
        }
    val forwardId: String? get() = forwardSegment?.str("id")?.takeIf { it.isNotBlank() }

    val singleFaceName: String?
        get() {
            val t = displayText.trim()
            if (t.length < 3 || !t.startsWith("[") || !t.endsWith("]")) return null
            val inner = t.substring(1, t.length - 1)
            if (inner.contains("[") || inner.contains("]")) return null
            return if (QQFaceCatalog.faceByName(inner) != null) inner else null
        }

    val isStickerImage: Boolean
        get() {
            val seg = imageSegment ?: return false
            val sub = seg.str("sub_type") ?: seg.str("subtype")
            if (sub == "1" || sub == "7") return true
            val summary = seg.str("summary").orEmpty()
            if (summary.contains("表情") || summary.contains("贴图")) return true
            return seg.str("emoji_id") != null || seg.str("emoji_package_id") != null
        }

    val imageUrl: String?
        get() {
            val seg = imageSegment ?: return null
            return HttpClient.normalizeUrl(seg.str("url"))
                ?: HttpClient.normalizeUrl(seg.str("file"))
                ?: seg.str("url")?.takeIf { it.startsWith("http") }
        }

    val videoUrl: String?
        get() {
            val seg = videoSegment ?: return null
            return HttpClient.normalizeUrl(seg.str("url")) ?: HttpClient.normalizeUrl(seg.str("file"))
        }

    val card: QQCard? get() = MessageParser.parseCard(jsonSegment)
    val contactCard: QQContactCard? get() {
        val seg = contactSegment ?: return null
        val id = seg.str("id") ?: seg.str("qq") ?: return null
        return QQContactCard(seg.str("type") ?: "qq", id)
    }
    val markdownCard: QQMarkdownCard? get() = MessageParser.parseMarkdown(markdownSegment)
}

object MessageParser {
    fun parseMe(obj: JSONObject): Me = Me(
        userId = obj.optLongFlex("user_id") ?: obj.optLongFlex("userId") ?: 0,
        nickname = obj.optStringOrNull("nickname").orEmpty(),
        avatar = obj.optStringOrNull("avatar"),
        online = obj.optBoolFlex("online") ?: false,
        latestSeq = obj.optIntFlex("latest_seq") ?: obj.optIntFlex("latestSeq") ?: 0
    )

    fun parseGroup(obj: JSONObject): GroupItem = GroupItem(
        groupId = obj.optLongFlex("group_id") ?: obj.optLongFlex("groupId") ?: 0,
        groupName = obj.optStringOrNull("group_name") ?: obj.optStringOrNull("groupName"),
        remark = obj.optStringOrNull("remark"),
        avatar = obj.optStringOrNull("avatar"),
        memberCount = obj.optIntFlex("member_count"),
        lastMessageAt = obj.optIntFlex("last_message_at"),
        lastSeq = obj.optIntFlex("last_seq"),
        lastText = obj.optStringOrNull("last_text"),
        lastSenderName = obj.optStringOrNull("last_sender_name"),
        lastFromSelf = obj.optBoolFlex("last_from_self")
    )

    fun parseFriend(obj: JSONObject): FriendItem = FriendItem(
        userId = obj.optLongFlex("user_id") ?: obj.optLongFlex("uin") ?: obj.optLongFlex("qq") ?: 0,
        nickname = obj.optStringOrNull("nickname"),
        remark = obj.optStringOrNull("remark"),
        avatar = obj.optStringOrNull("avatar"),
        lastMessageAt = obj.optIntFlex("last_message_at"),
        lastSeq = obj.optIntFlex("last_seq"),
        lastText = obj.optStringOrNull("last_text"),
        lastSenderName = obj.optStringOrNull("last_sender_name"),
        lastFromSelf = obj.optBoolFlex("last_from_self")
    )

    fun parseSegments(arr: JSONArray?): List<MessageSegment> {
        val out = ArrayList<MessageSegment>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val o = arr.optJSONObject(i) ?: continue
                val type = o.optStringOrNull("type").orEmpty()
                val data = o.optJSONObject("data") ?: JSONObject()
                out.add(MessageSegment(type, data))
            }
        }
        return out
    }

    fun parseMessage(obj: JSONObject, targetHint: ChatTarget? = null): ChatMessage {
        // 网关正常消息用 segments；OneBot 原始 message_sent 事件用 message 数组，两种都兼容
        val segments = parseSegments(obj.optJSONArray("segments") ?: obj.optJSONArray("message"))
        val senderObj = obj.optJSONObject("sender")
        val sender = if (senderObj != null) {
            MessageSender(
                userId = senderObj.optLongFlex("user_id") ?: senderObj.optLongFlex("userId"),
                nickname = senderObj.optStringOrNull("nickname") ?: senderObj.optStringOrNull("card"),
                avatar = senderObj.optStringOrNull("avatar")
            )
        } else null
        val faceIds = segments.filter { it.type == "face" }.mapNotNull { it.str("id") }
        val segmentText = segments.filter { it.type == "text" }
            .mapNotNull { it.str("text") }
            .joinToString("")
        val rawText = obj.optStringOrNull("text")
            ?: segmentText.ifBlank { obj.optStringOrNull("raw_message") }
        val normalizedText = QQFaceCatalog.normalizeFaceTokens(rawText.orEmpty(), faceIds)
        val groupId = obj.optLongFlex("group_id") ?: obj.optLongFlex("groupId")
            ?: targetHint?.id?.takeIf { targetHint.kind == TargetKind.GROUP }
        val userId = obj.optLongFlex("user_id") ?: obj.optLongFlex("userId")
            ?: targetHint?.id?.takeIf { targetHint.kind == TargetKind.FRIEND }
        val messageId = obj.optLongFlex("message_id")
        val seq = obj.optIntFlex("seq") ?: obj.optIntFlex("message_seq")
        val isSelfHint = obj.optBoolFlex("is_self")
        val key = when {
            messageId != null -> "m$messageId"
            seq != null -> "s${groupId ?: 0}-${userId ?: 0}-$seq-${isSelfHint ?: false}"
            else -> "l${UUID.randomUUID()}"
        }
        val time = obj.optIntFlex("time") ?: (System.currentTimeMillis() / 1000).toInt()
        val reply = segments.firstOrNull { it.type == "reply" }
        val card = parseCard(segments.firstOrNull { it.type == "json" })
        val contact = segments.firstOrNull { it.type == "contact" }
        val md = parseMarkdown(segments.firstOrNull { it.type == "markdown" })
        val image = segments.firstOrNull { it.type == "image" }
        val file = segments.firstOrNull { it.type == "file" }
        val video = segments.firstOrNull { it.type == "video" }
        val face = segments.firstOrNull { it.type == "face" }
        val record = segments.firstOrNull { it.type == "record" }
        val forward = segments.firstOrNull { it.type == "forward" }
        val display = when {
            normalizedText.isNotEmpty() -> normalizedText
            card != null -> card.headline
            contact != null -> "[个人名片]"
            md != null -> md.previewText
            forward != null -> "[合并转发]"
            record != null -> "[语音]"
            image != null -> {
                val summary = image.str("summary")
                if (summary?.contains("表情") == true) "[动画表情]" else "[图片]"
            }
            video != null -> "[视频]"
            file != null -> "[文件] " + (file.str("name") ?: file.str("file") ?: "")
            face != null -> {
                val id = face.str("id")
                val name = id?.let { QQFaceCatalog.faceById(it)?.name } ?: face.str("text")?.removeSurrounding("[", "]") ?: "表情"
                "[$name]"
            }
            else -> ""
        }
        return ChatMessage(
            key = key,
            seq = seq,
            messageId = messageId,
            messageType = obj.optStringOrNull("message_type"),
            groupId = groupId,
            userId = userId,
            selfId = obj.optLongFlex("self_id"),
            peerId = obj.optLongFlex("peer_id") ?: obj.optLongFlex("peerId") ?: obj.optLongFlex("target_id"),
            sender = sender,
            isSelfHint = isSelfHint,
            time = time,
            rawText = rawText,
            displayText = display,
            rawMessage = obj.optStringOrNull("raw_message"),
            segments = segments,
            replyTo = obj.optLongFlex("reply_to") ?: reply?.str("id")?.toLongOrNull(),
            systemEventIcon = obj.optStringOrNull("system_event_icon")
        )
    }

    fun parseCard(seg: MessageSegment?): QQCard? {
        if (seg == null) return null
        val raw = seg.str("data") ?: return null
        val root = try { JSONObject(raw) } catch (_: Exception) { return null }
        val app = root.optStringOrNull("app").orEmpty()
        val prompt = root.optStringOrNull("prompt").orEmpty()
        val meta = root.optJSONObject("meta")
        var title = ""
        var desc = ""
        var preview: String? = null
        var jump: String? = null
        var tag: String? = null

        fun pick(o: JSONObject, vararg keys: String): String? {
            for (k in keys) {
                val s = o.optStringOrNull(k)?.trim()
                if (!s.isNullOrEmpty() && s != "0") return s
            }
            return null
        }

        if (meta != null) {
            val it = meta.keys()
            while (it.hasNext()) {
                val value = meta.optJSONObject(it.next()) ?: continue
                title = title.ifEmpty { decodeMaybe(value.optStringOrNull("title")) ?: "" }
                desc = desc.ifEmpty {
                    decodeMaybe(value.optStringOrNull("desc"))
                        ?: decodeMaybe(value.optStringOrNull("text"))
                        ?: decodeMaybe(value.optStringOrNull("summary"))
                        ?: ""
                }
                preview = preview ?: pick(value, "preview", "cover", "icon", "image", "pic", "picUrl")
                jump = jump ?: pick(value, "jumpUrl", "jump_url", "qqdocurl", "url")
                tag = tag ?: pick(value, "tag", "tagName", "source", "appName", "title")
            }
        }
        val cleanDesc = desc.replace(Regex("\\s+"), " ").trim()
        val cleanTitle = title.replace(Regex("\\s+"), " ").trim()
        val finalTitle = cleanTitle.ifEmpty { prompt.ifEmpty { cleanDesc }.take(32) }
        val finalDesc = if (cleanTitle.isNotEmpty()) cleanDesc else ""
        val finalTag = tag?.takeIf { it != cleanTitle } ?: when {
            app.startsWith("com.tencent.") && app.contains("news") -> "QQ 看点"
            app.contains("feed") -> "群相册"
            app.contains("mannounce") -> "群公告"
            else -> "卡片"
        }
        return QQCard(
            app = app,
            title = finalTitle,
            desc = finalDesc,
            tag = finalTag,
            previewUrl = HttpClient.normalizeUrl(preview),
            jumpUrl = jump
        )
    }

    fun parseMarkdown(seg: MessageSegment?): QQMarkdownCard? {
        if (seg == null) return null
        var raw = seg.str("content").orEmpty()
        if (raw.isBlank()) return null
        raw = raw.replace(Regex("^\\[\\]\\([^)]*\\)\\s*", RegexOption.MULTILINE), "")
        var imageUrl: String? = null
        val imgMatches = Regex("!\\[([^\\]]*)\\]\\(([^)]+)\\)").findAll(raw).toList()
        for (m in imgMatches) {
            if (imageUrl == null) imageUrl = HttpClient.normalizeUrl(m.groupValues[2].trim())
        }
        raw = raw.replace(Regex("!\\[([^\\]]*)\\]\\(([^)]+)\\)"), "")
        var guard = 0
        while (guard < 200) {
            guard++
            val m = Regex("\\[([^\\]]+)\\]\\([^)]+\\)").find(raw) ?: break
            raw = raw.replaceRange(m.range, m.groupValues[1])
        }
        raw = raw.replace("### ", "").replace("## ", "").replace("**", "").replace("__", "")
            .replace("&amp;", "&").replace("&lt;", "<").replace("&gt;", ">")
        val lines = raw.lines().map { it.trimEnd() }.dropWhile { it.isBlank() }
            .dropLastWhile { it.isBlank() }
        val content = lines.joinToString("\n").trim()
        if (content.isEmpty() && imageUrl == null) return null
        val rows = ArrayList<List<QQMarkdownButton>>()
        val kb = seg.data.optJSONObject("rows")
        if (kb != null) {
            rows.add(emptyList())
        } else {
            val rowsRaw = seg.str("rows")
            if (!rowsRaw.isNullOrBlank()) {
                try {
                    val arr = JSONArray(rowsRaw)
                    for (i in 0 until arr.length()) {
                        val row = arr.optJSONObject(i) ?: continue
                        val btns = row.optJSONArray("buttons") ?: continue
                        val list = ArrayList<QQMarkdownButton>()
                        for (j in 0 until btns.length()) {
                            val b = btns.optJSONObject(j) ?: continue
                            list.add(QQMarkdownButton(b.optStringOrNull("label") ?: "", b.optStringOrNull("data")))
                        }
                        if (list.isNotEmpty()) rows.add(list)
                    }
                } catch (_: Exception) {}
            }
        }
        return QQMarkdownCard(content, imageUrl, rows)
    }

    fun parseForwardNodes(data: JSONObject): List<QQForwardNode> {
        val arr = data.optJSONArray("messages") ?: data.optJSONArray("message") ?: return emptyList()
        val out = ArrayList<QQForwardNode>()
        for (i in 0 until arr.length()) {
            val obj = arr.optJSONObject(i) ?: continue
            val sender = obj.optJSONObject("sender")
            val senderName = sender?.optStringOrNull("card")?.takeIf { it.isNotBlank() }
                ?: sender?.optStringOrNull("nickname")?.takeIf { it.isNotBlank() }
                ?: sender?.optStringOrNull("user_id")?.let { "QQ $it" }
                ?: "成员"
            val avatar = HttpClient.normalizeUrl(sender?.optStringOrNull("avatar"))
            val time = obj.optIntFlex("time") ?: 0
            val sb = StringBuilder()
            var imageUrl: String? = null
            var recordFile: String? = null
            var recordUrl: String? = null
            fun append(s: String) {
                if (s.isNotEmpty()) sb.append(s)
            }
            val segArr = obj.optJSONArray("message")
            if (segArr != null) {
                for (j in 0 until segArr.length()) {
                    val seg = segArr.optJSONObject(j) ?: continue
                    val type = seg.optStringOrNull("type").orEmpty()
                    val d = seg.optJSONObject("data") ?: JSONObject()
                    when (type) {
                        "text" -> append(d.optStringOrNull("text").orEmpty())
                        "face" -> {
                            val id = d.optStringOrNull("id")
                            val name = id?.let { QQFaceCatalog.faceById(it)?.name }
                                ?: d.optStringOrNull("text")?.removeSurrounding("[", "]")
                                ?: "表情"
                            append("[$name]")
                        }
                        "image" -> {
                            if (imageUrl == null) {
                                imageUrl = HttpClient.normalizeUrl(d.optStringOrNull("url"))
                                    ?: HttpClient.normalizeUrl(d.optStringOrNull("file"))
                            }
                            append("[图片]")
                        }
                        "record" -> {
                            if (recordFile == null) recordFile = d.optStringOrNull("file")
                            if (recordUrl == null) {
                                recordUrl = HttpClient.normalizeUrl(d.optStringOrNull("url"))
                                    ?: HttpClient.normalizeUrl(d.optStringOrNull("file"))
                            }
                            append("[语音]")
                        }
                        "video" -> append("[视频]")
                        "file" -> {
                            val name = d.optStringOrNull("name")
                                ?: d.optStringOrNull("file")?.substringAfterLast('/')
                                ?: ""
                            append(if (name.isBlank()) "[文件]" else "[文件] $name")
                        }
                        "json", "markdown" -> append("[卡片消息]")
                        "xml" -> {
                            val raw = d.optStringOrNull("data").orEmpty()
                            val brief = Regex("brief=\"([^\"]+)\"").find(raw)?.groupValues?.getOrNull(1)
                            append(brief?.takeIf { it.isNotBlank() } ?: "[聊天记录]")
                        }
                        "forward" -> append("[聊天记录]")
                        else -> {}
                    }
                }
            } else {
                val raw = obj.optStringOrNull("raw_message") ?: obj.optStringOrNull("content") ?: ""
                if (raw.isNotBlank()) append(raw.replace(Regex("\\[CQ:[^\\]]*\\]"), "[消息]"))
            }
            out.add(
                QQForwardNode(
                    senderName = senderName,
                    senderAvatar = avatar,
                    time = time,
                    text = sb.toString().trim().ifEmpty { "[消息]" },
                    imageUrl = imageUrl,
                    recordFile = recordFile,
                    recordUrl = recordUrl
                )
            )
        }
        return out
    }

    private fun decodeMaybe(s: String?): String? {
        val value = s?.trim().orEmpty()
        if (value.isEmpty()) return null
        // 群公告等卡片的 title/text 是 base64，解码后才是可读中文
        if (value.length >= 8 && value.matches(Regex("^[A-Za-z0-9+/=]+$"))) {
            try {
                val bytes = Base64.getDecoder().decode(value)
                val decoded = String(bytes, Charsets.UTF_8)
                if (decoded.all { it.code >= 0x20 || it == '\n' || it == '\r' || it == '\t' }) return decoded
            } catch (_: Exception) {}
        }
        return value
    }
}