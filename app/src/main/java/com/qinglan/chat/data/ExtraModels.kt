package com.qinglan.chat.data

import org.json.JSONArray
import org.json.JSONObject

data class MemberItem(
    val userId: Long,
    val nickname: String?,
    val card: String?,
    val avatar: String?,
    val role: String?,
    val title: String?,
    val shutUpTimestamp: Long?
) {
    val displayName: String
        get() = card?.takeIf { it.isNotBlank() } ?: nickname?.takeIf { it.isNotBlank() } ?: "QQ $userId"
    val roleBadge: String?
        get() = when (role) {
            "owner" -> "群主"
            "admin" -> "管理员"
            else -> null
        }
    val isBanned: Boolean get() = (shutUpTimestamp ?: 0) > System.currentTimeMillis() / 1000
}

data class FriendProfile(
    val userId: Long,
    val nickname: String?,
    val remark: String?,
    val sex: String?,
    val age: Int?,
    val birthdayYear: Int?,
    val birthdayMonth: Int?,
    val birthdayDay: Int?,
    val avatar: String?
) {
    val sexText: String?
        get() = when (sex?.lowercase()) {
            "male" -> "男"
            "female" -> "女"
            else -> null
        }
    val validAge: Int? get() = age?.takeIf { it > 0 && it < 150 }
    val birthdayText: String?
        get() {
            val m = birthdayMonth ?: return null
            val d = birthdayDay ?: return null
            return if (m in 1..12 && d in 1..31) "${m}月${d}日" else null
        }
    val constellation: String?
        get() {
            val m = birthdayMonth ?: return null
            val d = birthdayDay ?: return null
            if (m !in 1..12 || d !in 1..31) return null
            val edges = listOf(
                1 to (20 to "水瓶座"), 2 to (19 to "双鱼座"), 3 to (21 to "白羊座"),
                4 to (20 to "金牛座"), 5 to (21 to "双子座"), 6 to (22 to "巨蟹座"),
                7 to (23 to "狮子座"), 8 to (23 to "处女座"), 9 to (23 to "天秤座"),
                10 to (24 to "天蝎座"), 11 to (23 to "射手座"), 12 to (22 to "摩羯座")
            )
            val idx = edges.indexOfFirst { it.first == m }
            if (idx < 0) return null
            val (day, name) = edges[idx].second
            return if (d >= day) name else if (idx == 0) "摩羯座" else edges[idx - 1].second.second
        }
}

data class FriendRequestItem(
    val flag: String,
    val userId: Long,
    val nickname: String?,
    val avatar: String?,
    val message: String?,
    val time: Int?,
    val source: String?
) {
    val displayName: String get() = nickname?.takeIf { it.isNotBlank() } ?: "QQ $userId"
    val applicationText: String get() = message?.takeIf { it.isNotBlank() } ?: "请求添加你为好友"
}

data class GroupJoinRequestItem(
    val flag: String,
    val userId: Long,
    val nickname: String?,
    val avatar: String?,
    val message: String?,
    val time: Int?,
    val requestId: String?
) {
    val displayName: String get() = nickname?.takeIf { it.isNotBlank() } ?: "QQ $userId"
    val applicationText: String get() = message?.takeIf { it.isNotBlank() } ?: "未填写申请信息"
}

data class GroupNoticeItem(
    val id: String,
    val senderId: Long?,
    val publishTime: Int,
    val text: String,
    val imageUrls: List<String>
)

data class GroupFileItem(
    val id: String,
    val fileId: String,
    val busid: Int,
    val name: String,
    val size: Long,
    val uploadTime: Int,
    val uploaderName: String
)

data class GroupFolderItem(
    val id: String,
    val folderId: String,
    val name: String,
    val totalFileCount: Int,
    val createTime: Int,
    val creatorName: String
)

data class GroupFilesPage(
    val files: List<GroupFileItem>,
    val folders: List<GroupFolderItem>
)

data class EssenceMessageItem(
    val id: Long,
    val senderId: Long?,
    val senderNick: String,
    val time: Int,
    val text: String,
    val imageUrl: String?
)

data class GroupExtraInfo(
    val groupName: String?,
    val groupRemark: String?,
    val memberCount: Int,
    val maxMemberCount: Int,
    val description: String?,
    val allShut: Boolean
)

data class ConsoleProviderLite(
    val target: String,
    val providerId: String?,
    val kind: String?,
    val label: String?,
    val type: String?,
    val apiBase: String?,
    val model: String?,
    val field: String?,
    val keyMasked: String?,
    val keySet: Boolean?,
    val enable: Boolean?
) {
    val displayLabel: String = label?.trim()?.takeIf { it.isNotEmpty() } ?: providerId ?: target
    val fieldLabel: String = when (field) {
        "api_key" -> "API Key"
        "embedding_api_key" -> "Embedding Key"
        "rerank_api_key" -> "Rerank Key"
        "key" -> "Key"
        else -> field ?: "Key"
    }
    val meta: String = listOfNotNull(
        type?.takeIf { it.isNotBlank() },
        model?.takeIf { it.isNotBlank() },
        apiBase?.takeIf { it.isNotBlank() },
        kind?.takeIf { it.isNotBlank() && it != "provider_inline" && it != "provider_source" }
    ).joinToString(" · ")
}

data class ProviderKeyResult(
    val target: String?,
    val description: String?,
    val keyMasked: String?,
    val restarted: Boolean?,
    val restartMessage: String?
)

data class ConsoleOverviewLite(
    val botOnline: Boolean,
    val botUserId: Long,
    val botNickname: String,
    val onebotOk: Boolean,
    val astrbotState: String,
    val astrbotUptime: Long,
    val astrbotMemoryMb: Double?,
    val gatewayUptime: Long,
    val gatewayWsClients: Int,
    val gatewayLatestSeq: Int,
    val gatewayUpstream: Boolean,
    val gatewayGroups: Int,
    val gatewayTotal: Long,
    val gatewayToday: Long,
    val gatewayApiSent: Long,
    val repliesBotToday: Long,
    val repliesBotTotal: Long,
    val llmCompletedToday: Long,
    val llmCompletedTotal: Long,
    val llmErrorTotal: Long,
    val incomingPlatformToday: Long,
    val incomingPlatformTotal: Long,
    val tokenTodayTotal: Long?,
    val tokenTodayCalls: Long?,
    val tokenTotalTotal: Long?,
    val tokenTotalCalls: Long?,
    val providers: List<ConsoleProviderLite> = emptyList()
)

object ExtraParser {
    private fun objStr(o: JSONObject?, key: String): String? = o?.optStringOrNull(key)

    fun parseMember(o: JSONObject): MemberItem = MemberItem(
        userId = o.optLongFlex("user_id") ?: o.optLongFlex("userId") ?: 0,
        nickname = objStr(o, "nickname"),
        card = objStr(o, "card"),
        avatar = objStr(o, "avatar"),
        role = objStr(o, "role"),
        title = objStr(o, "title"),
        shutUpTimestamp = o.optLongFlex("shut_up_timestamp") ?: o.optLongFlex("shutUpTimestamp")
    )

    fun parseFriendProfile(o: JSONObject, fallbackUid: Long): FriendProfile = FriendProfile(
        userId = o.optLongFlex("user_id") ?: o.optLongFlex("userId") ?: fallbackUid,
        nickname = objStr(o, "nickname"),
        remark = objStr(o, "remark"),
        sex = objStr(o, "sex"),
        age = o.optIntFlex("age"),
        birthdayYear = o.optIntFlex("birthday_year") ?: o.optIntFlex("birthdayYear"),
        birthdayMonth = o.optIntFlex("birthday_month") ?: o.optIntFlex("birthdayMonth"),
        birthdayDay = o.optIntFlex("birthday_day") ?: o.optIntFlex("birthdayDay"),
        avatar = objStr(o, "avatar")
    )

    fun parseFriendRequest(o: JSONObject): FriendRequestItem = FriendRequestItem(
        flag = objStr(o, "flag").orEmpty(),
        userId = o.optLongFlex("user_id") ?: o.optLongFlex("userId") ?: 0,
        nickname = objStr(o, "nickname"),
        avatar = objStr(o, "avatar"),
        message = objStr(o, "message"),
        time = o.optIntFlex("time"),
        source = objStr(o, "source")
    )

    fun parseGroupJoinRequest(o: JSONObject): GroupJoinRequestItem = GroupJoinRequestItem(
        flag = objStr(o, "flag").orEmpty(),
        userId = o.optLongFlex("user_id") ?: o.optLongFlex("userId") ?: 0,
        nickname = objStr(o, "nickname"),
        avatar = objStr(o, "avatar"),
        message = objStr(o, "message"),
        time = o.optIntFlex("time"),
        requestId = objStr(o, "request_id") ?: objStr(o, "requestId")
    )

    private fun decodeHtml(s: String): String {
        var out = s
            .replace("&#10;", "\n").replace("&#13;", "")
            .replace("&lt;", "<").replace("&gt;", ">")
            .replace("&quot;", "\"").replace("&apos;", "'")
            .replace("&nbsp;", " ")
            .replace('\u00A0', ' ')
        out = Regex("&#(\\d+);").replace(out) { m ->
            m.groupValues[1].toIntOrNull()?.let { String(Character.toChars(it)) } ?: m.value
        }
        out = Regex("&#[xX]([0-9a-fA-F]+);").replace(out) { m ->
            m.groupValues[1].toIntOrNull(16)?.let { String(Character.toChars(it)) } ?: m.value
        }
        return out.replace("&amp;", "&")
    }

    fun parseNotices(arr: JSONArray?): List<GroupNoticeItem> {
        val out = ArrayList<GroupNoticeItem>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val d = arr.optJSONObject(i) ?: continue
                val msg = d.optJSONObject("message") ?: JSONObject()
                val text = decodeHtml(objStr(msg, "text").orEmpty())
                val urls = ArrayList<String>()
                val imgs = msg.optJSONArray("image")
                if (imgs != null) {
                    for (j in 0 until imgs.length()) {
                        val u = objStr(imgs.optJSONObject(j), "url")
                        if (!u.isNullOrBlank()) urls.add(HttpClient.normalizeUrl(u) ?: u)
                    }
                }
                out.add(
                    GroupNoticeItem(
                        id = objStr(d, "notice_id") ?: "n-$i-${System.currentTimeMillis()}",
                        senderId = d.optLongFlex("sender_id"),
                        publishTime = d.optIntFlex("publish_time") ?: 0,
                        text = text,
                        imageUrls = urls
                    )
                )
            }
        }
        return out.sortedByDescending { it.publishTime }
    }

    fun parseGroupFiles(d: JSONObject): GroupFilesPage {
        val files = ArrayList<GroupFileItem>()
        val folders = ArrayList<GroupFolderItem>()
        val filesArr = d.optJSONArray("files")
        if (filesArr != null) {
            for (i in 0 until filesArr.length()) {
                val f = filesArr.optJSONObject(i) ?: continue
                val fid = objStr(f, "file_id") ?: ""
                val name = objStr(f, "file_name") ?: "未命名文件"
                val ut = f.optIntFlex("upload_time") ?: 0
                files.add(
                    GroupFileItem(
                        id = fid.ifEmpty { "$name-$ut" },
                        fileId = fid,
                        busid = f.optIntFlex("busid") ?: 0,
                        name = name,
                        size = f.optLongFlex("file_size") ?: 0,
                        uploadTime = ut,
                        uploaderName = objStr(f, "uploader_name").orEmpty()
                    )
                )
            }
        }
        val foldersArr = d.optJSONArray("folders")
        if (foldersArr != null) {
            for (i in 0 until foldersArr.length()) {
                val f = foldersArr.optJSONObject(i) ?: continue
                val fid = objStr(f, "folder_id") ?: ""
                val name = objStr(f, "folder_name") ?: "未命名文件夹"
                folders.add(
                    GroupFolderItem(
                        id = fid.ifEmpty { name },
                        folderId = fid,
                        name = name,
                        totalFileCount = f.optIntFlex("total_file_count") ?: 0,
                        createTime = f.optIntFlex("create_time") ?: 0,
                        creatorName = objStr(f, "create_name").orEmpty()
                    )
                )
            }
        }
        return GroupFilesPage(files, folders)
    }

    fun parseEssence(arr: JSONArray?): List<EssenceMessageItem> {
        val out = ArrayList<EssenceMessageItem>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val d = arr.optJSONObject(i) ?: continue
                val mid = d.optLongFlex("message_id") ?: continue
                val parts = ArrayList<String>()
                var imageUrl: String? = null
                val content = d.optJSONArray("content")
                if (content != null) {
                    for (j in 0 until content.length()) {
                        val seg = content.optJSONObject(j) ?: continue
                        val sd = seg.optJSONObject("data") ?: JSONObject()
                        when (objStr(seg, "type").orEmpty()) {
                            "text" -> objStr(sd, "text")?.let { parts.add(it) }
                            "image" -> {
                                if (imageUrl == null) imageUrl = HttpClient.normalizeUrl(objStr(sd, "url"))
                                parts.add("[图片]")
                            }
                            "file" -> parts.add("[文件] " + (objStr(sd, "name") ?: "文件"))
                            "face" -> parts.add("[表情]")
                        }
                    }
                }
                val text = parts.joinToString(" ").trim().ifEmpty { "[消息]" }
                out.add(
                    EssenceMessageItem(
                        id = mid,
                        senderId = d.optLongFlex("sender_id"),
                        senderNick = objStr(d, "sender_nick") ?: "成员",
                        time = d.optIntFlex("sender_time") ?: 0,
                        text = text,
                        imageUrl = imageUrl
                    )
                )
            }
        }
        return out
    }

    fun parseGroupExtra(d: JSONObject): GroupExtraInfo = GroupExtraInfo(
        groupName = objStr(d, "group_name"),
        groupRemark = objStr(d, "group_remark"),
        memberCount = d.optIntFlex("member_count") ?: 0,
        maxMemberCount = d.optIntFlex("max_member_count") ?: 0,
        description = objStr(d, "group_description"),
        allShut = d.optBoolFlex("group_all_shut") ?: false
    )

    fun parseConsole(o: JSONObject): ConsoleOverviewLite {
        val bot = o.optJSONObject("bot") ?: JSONObject()
        val astr = bot.optJSONObject("astrbot") ?: JSONObject()
        val gw = bot.optJSONObject("gateway") ?: JSONObject()
        val msgs = o.optJSONObject("messages") ?: JSONObject()
        val tokens = o.optJSONObject("tokens") ?: JSONObject()
        val today = tokens.optJSONObject("today")
        val total = tokens.optJSONObject("total")
        return ConsoleOverviewLite(
            botOnline = bot.optBoolFlex("online") ?: false,
            botUserId = bot.optLongFlex("user_id") ?: 0,
            botNickname = objStr(bot, "nickname").orEmpty(),
            onebotOk = bot.optBoolFlex("onebot_ok") ?: false,
            astrbotState = objStr(astr, "state") ?: "unknown",
            astrbotUptime = astr.optLongFlex("uptime_s") ?: 0,
            astrbotMemoryMb = astr.optDoubleFlex("memory_mb"),
            gatewayUptime = gw.optLongFlex("uptime_s") ?: 0,
            gatewayWsClients = gw.optIntFlex("ws_clients") ?: 0,
            gatewayLatestSeq = gw.optIntFlex("latest_seq") ?: 0,
            gatewayUpstream = gw.optBoolFlex("upstream_connected") ?: false,
            gatewayGroups = msgs.optIntFlex("gateway_groups") ?: 0,
            gatewayTotal = msgs.optLongFlex("gateway_total") ?: 0,
            gatewayToday = msgs.optLongFlex("gateway_today") ?: 0,
            gatewayApiSent = msgs.optLongFlex("gateway_api_sent") ?: 0,
            repliesBotToday = msgs.optLongFlex("replies_bot_today") ?: 0,
            repliesBotTotal = msgs.optLongFlex("replies_bot_total") ?: 0,
            llmCompletedToday = msgs.optLongFlex("llm_completed_today") ?: 0,
            llmCompletedTotal = msgs.optLongFlex("llm_completed_total") ?: 0,
            llmErrorTotal = msgs.optLongFlex("llm_error_total") ?: 0,
            incomingPlatformToday = msgs.optLongFlex("incoming_platform_today") ?: 0,
            incomingPlatformTotal = msgs.optLongFlex("incoming_platform_total") ?: 0,
            tokenTodayTotal = today?.optLongFlex("total"),
            tokenTodayCalls = today?.optLongFlex("calls"),
            tokenTotalTotal = total?.optLongFlex("total"),
            tokenTotalCalls = total?.optLongFlex("calls"),
            providers = parseProviders(o.optJSONArray("providers"))
        )
    }

    fun parseProviders(arr: JSONArray?): List<ConsoleProviderLite> {
        val out = ArrayList<ConsoleProviderLite>()
        if (arr != null) {
            for (i in 0 until arr.length()) {
                val p = arr.optJSONObject(i) ?: continue
                val target = objStr(p, "target") ?: continue
                out.add(
                    ConsoleProviderLite(
                        target = target,
                        providerId = objStr(p, "id") ?: objStr(p, "provider_id"),
                        kind = objStr(p, "kind"),
                        label = objStr(p, "label"),
                        type = objStr(p, "type"),
                        apiBase = objStr(p, "apiBase") ?: objStr(p, "api_base"),
                        model = objStr(p, "model"),
                        field = objStr(p, "field"),
                        keyMasked = objStr(p, "keyMasked") ?: objStr(p, "key_masked"),
                        keySet = p.optBoolFlex("keySet") ?: p.optBoolFlex("key_set"),
                        enable = p.optBoolFlex("enable") ?: p.optBoolFlex("enabled")
                    )
                )
            }
        }
        return out
    }

    fun parseProviderKeyResult(o: JSONObject): ProviderKeyResult = ProviderKeyResult(
        target = objStr(o, "target"),
        description = objStr(o, "description"),
        keyMasked = objStr(o, "keyMasked") ?: objStr(o, "key_masked"),
        restarted = o.optBoolFlex("restarted"),
        restartMessage = objStr(o, "restartMessage") ?: objStr(o, "restart_message")
    )
}

private fun JSONObject.optDoubleFlex(key: String): Double? {
    if (!has(key) || isNull(key)) return null
    val v = opt(key) ?: return null
    return when (v) {
        is Number -> v.toDouble()
        is String -> v.trim().toDoubleOrNull()
        else -> null
    }
}