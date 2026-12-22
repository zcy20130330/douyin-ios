package com.qinglan.chat.data

/**
 * 把群聊文本里的 @QQ号 解析成群昵称/群名片；
 * 把系统事件里的 “QQ 123456” 占位符解析成对应昵称。
 * 规则与 iOS 的 QQTextResolver 保持一致。
 */
object QQTextResolver {
    private val atRegex = Regex("(?<![A-Za-z0-9_.])@([0-9]{5,12})(?![0-9])")
    private val qqRegex = Regex("(?<![A-Za-z0-9])QQ[ \\t]*([0-9]{5,12})(?![0-9])", RegexOption.IGNORE_CASE)

    fun resolveMentions(text: String, nameFor: (Long) -> String?): String {
        if (!text.contains("@")) return text
        return atRegex.replace(text) { m ->
            val uid = m.groupValues.getOrNull(1)?.toLongOrNull() ?: return@replace m.value
            val name = nameFor(uid)?.trim()
            if (!name.isNullOrEmpty()) "@$name" else "@$uid"
        }
    }

    fun resolveQQPlaceholders(text: String, nameFor: (Long) -> String?): String {
        if (!text.contains("QQ", ignoreCase = true)) return text
        return qqRegex.replace(text) { m ->
            val uid = m.groupValues.getOrNull(1)?.toLongOrNull() ?: return@replace m.value
            val name = nameFor(uid)?.trim()
            if (!name.isNullOrEmpty()) name else "QQ $uid"
        }
    }

    fun qqIDs(text: String): List<Long> {
        if (!text.contains("@") && !text.contains("QQ", ignoreCase = true)) return emptyList()
        val out = ArrayList<Long>()
        atRegex.findAll(text).forEach { m ->
            m.groupValues.getOrNull(1)?.toLongOrNull()?.let { out.add(it) }
        }
        qqRegex.findAll(text).forEach { m ->
            m.groupValues.getOrNull(1)?.toLongOrNull()?.let { out.add(it) }
        }
        return out
    }

    fun groupDisplayName(uid: Long, groupId: Long?, state: UiState): String? {
        if (groupId != null) {
            val member = state.groupMembers[groupId]?.firstOrNull { it.userId == uid }
            if (member != null) {
                member.card?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
                member.nickname?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
            }
        }
        val friend = state.friends.firstOrNull { it.userId == uid }
        if (friend != null) {
            friend.nickname?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
            friend.remark?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        }
        if (state.me?.userId == uid) {
            state.me?.nickname?.trim()?.takeIf { it.isNotEmpty() }?.let { return it }
        }
        return null
    }

    /** 仅解析 @QQ号（用于会话预览、搜索等非完整消息场景）。 */
    fun resolveGroupText(text: String, groupId: Long?, state: UiState): String {
        if (text.isEmpty()) return text
        return resolveMentions(text) { uid -> groupDisplayName(uid, groupId, state) }
    }

    /** 完整消息展示文本：解析 AstrBot 结构化输出，群聊解析 @，系统事件额外解析 “QQ 号码” 占位符。 */
    fun resolveDisplayText(message: ChatMessage, state: UiState): String {
        val base = AstrbotMessageParser.displayText(message.displayText) ?: message.displayText
        val gid = message.groupId ?: return base
        var out = resolveGroupText(base, gid, state)
        if (message.systemEventIcon != null && out.contains("QQ", ignoreCase = true)) {
            out = resolveQQPlaceholders(out) { uid -> groupDisplayName(uid, gid, state) }
        }
        return out
    }
}