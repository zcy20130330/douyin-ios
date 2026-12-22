package com.qinglan.chat.data

import android.util.Base64
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.HttpUrl.Companion.toHttpUrlOrNull
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.MultipartBody
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException

class ApiException(
    message: String,
    cause: Throwable? = null,
    val offline: Boolean = false
) : Exception(message, cause)

data class GroupsResult(val groups: List<GroupItem>, val latestSeq: Int?)
data class FriendsResult(val friends: List<FriendItem>)
data class MessagesPage(
    val messages: List<ChatMessage>,
    val hasMore: Boolean,
    val latestSeq: Int?,
    val nextSeq: Int? = null
)
data class SendResult(val messageId: Long?, val seq: Int?, val message: ChatMessage?)
data class UploadResult(val id: String, val segmentType: String?)

object ApiClient {
    private suspend fun <T> withRetry(attempts: Int = 3, block: suspend () -> T): T {
        var last: Exception? = null
        for (i in 0 until attempts) {
            try {
                return block()
            } catch (e: ApiException) {
                last = e
                if (!e.offline && e.message?.contains("网络错误") != true) break
            } catch (e: Exception) {
                last = e
                break
            }
            if (i < attempts - 1) {
                Thread.sleep(350L * (i + 1))
            }
        }
        throw last ?: ApiException("请求失败")
    }

    private fun encodePath(path: String): String {
        // 路径本身只包含 ID 与固定英文段，无需转义
        return path
    }

    private fun executeJson(
        method: String,
        path: String,
        query: List<Pair<String, String>> = emptyList(),
        body: String? = null,
        contentType: String? = "application/json",
        timeoutSeconds: Int? = null
    ): JSONObject {
        val base = AppConfig.apiUrl(encodePath(path)).toHttpUrlOrNull()
            ?: throw ApiException("服务器地址格式不正确")
        val urlBuilder = base.newBuilder()
        query.forEach { (k, v) -> urlBuilder.addQueryParameter(k, v) }
        val url = urlBuilder.build()
        val builder = Request.Builder().url(url)
        if (method == "GET") {
            builder.get()
        } else {
            val bytes = body?.toByteArray(Charsets.UTF_8) ?: ByteArray(0)
            builder.method(method, bytes.toRequestBody(contentType?.toMediaType()))
        }
        val client = if (timeoutSeconds != null && timeoutSeconds > 60) {
            HttpClient.client.newBuilder().readTimeout(timeoutSeconds.toLong(), java.util.concurrent.TimeUnit.SECONDS).build()
        } else HttpClient.client
        val response = try {
            client.newCall(builder.build()).execute()
        } catch (e: IOException) {
            throw ApiException("网络错误：${e.message ?: "连接失败"}", e, offline = true)
        }
        response.use { resp ->
            val text = resp.body?.string().orEmpty()
            val json = try {
                JSONObject(text)
            } catch (_: Exception) {
                if (resp.code == 404) throw ApiException("接口不可用或鉴权失败", offline = false)
                if (resp.code == 401) throw ApiException("鉴权失败，请检查 Access Key", offline = false)
                throw ApiException("服务器返回非 JSON 响应（HTTP ${resp.code}）", offline = resp.code >= 500)
            }
            val ok = json.optBoolean("ok", false)
            val data = json.optJSONObject("data")
            if (ok && data != null) return data
            if (ok && data == null) return JSONObject()
            val err = json.optJSONObject("error")?.optStringOrNull("message")
            if (!err.isNullOrBlank()) throw ApiException(err, offline = false)
            if (resp.code == 404) throw ApiException("接口不可用或鉴权失败", offline = false)
            if (resp.code == 401) throw ApiException("鉴权失败，请检查 Access Key", offline = false)
            throw ApiException("请求失败（HTTP ${resp.code}）", offline = resp.code >= 500)
        }
    }

    suspend fun me(): Me = withRetry {
        MessageParser.parseMe(executeJson("GET", "/me"))
    }

    suspend fun groups(): GroupsResult = withRetry {
        val data = executeJson("GET", "/groups")
        val list = jsonArrayItems(data.optJSONArray("groups")).map { MessageParser.parseGroup(it) }
        GroupsResult(list, data.optIntFlex("latest_seq"))
    }

    suspend fun friends(): FriendsResult = withRetry {
        val data = executeJson("GET", "/friends")
        val list = jsonArrayItems(data.optJSONArray("friends")).map { MessageParser.parseFriend(it) }
        FriendsResult(list)
    }

    suspend fun messages(
        target: ChatTarget,
        limit: Int = 100,
        sinceSeq: Int? = null,
        beforeSeq: Int? = null
    ): MessagesPage = withRetry {
        val query = ArrayList<Pair<String, String>>()
        query.add("limit" to limit.coerceIn(1, 500).toString())
        when (target.kind) {
            TargetKind.GROUP -> query.add("group_id" to target.id.toString())
            TargetKind.FRIEND -> query.add("user_id" to target.id.toString())
        }
        if (sinceSeq != null) query.add("since_seq" to sinceSeq.toString())
        if (beforeSeq != null) query.add("before_seq" to beforeSeq.toString())
        val data = executeJson("GET", "/messages", query)
        val msgs = jsonArrayItems(data.optJSONArray("messages"))
            .map { MessageParser.parseMessage(it, target) }
        MessagesPage(
            messages = msgs,
            hasMore = data.optBoolFlex("has_more") ?: false,
            latestSeq = data.optIntFlex("latest_seq"),
            nextSeq = data.optIntFlex("next_seq")
        )
    }

    suspend fun syncMessages(sinceSeq: Int, limit: Int = 500): MessagesPage = withRetry {
        val query = listOf("limit" to limit.coerceIn(1, 500).toString(), "since_seq" to sinceSeq.toString())
        val data = executeJson("GET", "/messages", query)
        val msgs = jsonArrayItems(data.optJSONArray("messages")).map { MessageParser.parseMessage(it) }
        MessagesPage(
            messages = msgs,
            hasMore = data.optBoolFlex("has_more") ?: false,
            latestSeq = data.optIntFlex("latest_seq"),
            nextSeq = data.optIntFlex("next_seq")
        )
    }

    suspend fun forwardMessages(id: String): List<QQForwardNode> = withRetry {
        val data = relayOnce("get_forward_msg", JSONObject().put("id", id)) as? JSONObject
            ?: throw ApiException("转发消息加载失败")
        MessageParser.parseForwardNodes(data)
    }

    suspend fun recordAudio(file: String?, url: String?): ByteArray? = withRetry {
        val source = file?.takeIf { it.isNotBlank() } ?: url?.takeIf { it.isNotBlank() }
            ?: throw ApiException("语音地址为空")
        val params = JSONObject().apply {
            put("file", source)
            put("out_format", "wav")
        }
        val data = relayOnce("get_record", params) as? JSONObject
        val b64 = data?.optStringOrNull("base64")
        if (!b64.isNullOrBlank()) {
            Base64.decode(b64, Base64.DEFAULT)
        } else {
            val fallback = data?.optStringOrNull("url") ?: data?.optStringOrNull("file")
            fallback?.let { downloadBytes(it) }
        }
    }

    suspend fun sendText(target: ChatTarget, text: String, replyToMessageId: Long? = null): SendResult {
        val segments = ArrayList<JSONObject>()
        if (replyToMessageId != null) {
            segments.add(JSONObject().apply {
                put("type", "reply")
                put("data", JSONObject().put("id", replyToMessageId.toString()))
            })
        }
        segments.add(JSONObject().apply {
            put("type", "text")
            put("data", JSONObject().put("text", text))
        })
        return sendSegments(target, segments)
    }

    suspend fun sendImage(target: ChatTarget, uploaded: UploadResult): SendResult {
        val segType = uploaded.segmentType?.takeIf { it.isNotBlank() } ?: "image"
        val seg = JSONObject().apply {
            put("type", segType)
            put("data", JSONObject().put("file", "cpmedia:${uploaded.id}"))
        }
        return sendSegments(target, listOf(seg))
    }

    suspend fun sendFile(target: ChatTarget, uploaded: UploadResult, filename: String): SendResult {
        val seg = JSONObject().apply {
            put("type", "file")
            put("data", JSONObject().apply {
                put("file", "cpmedia:${uploaded.id}")
                put("name", filename)
            })
        }
        return sendSegments(target, listOf(seg))
    }

    suspend fun sendContact(target: ChatTarget, type: String, id: String): SendResult {
        val seg = JSONObject().apply {
            put("type", "contact")
            put("data", JSONObject().apply {
                put("type", type)
                put("id", id)
            })
        }
        return sendSegments(target, listOf(seg))
    }

    suspend fun sendSegments(target: ChatTarget, segments: List<JSONObject>): SendResult = withRetry {
        val payload = JSONObject().apply {
            when (target.kind) {
                TargetKind.GROUP -> put("group_id", target.id)
                TargetKind.FRIEND -> put("user_id", target.id)
            }
            put("message", JSONArray(segments))
        }
        val data = executeJson("POST", "/messages/send", body = payload.toString(), timeoutSeconds = 45)
        val msgObj = data.optJSONObject("message")
        SendResult(
            messageId = data.optLongFlex("message_id") ?: msgObj?.optLongFlex("message_id"),
            seq = data.optIntFlex("seq") ?: msgObj?.optIntFlex("seq"),
            message = msgObj?.let { MessageParser.parseMessage(it, target) }
        )
    }

    suspend fun deleteMessage(messageId: Long): Long? = withRetry {
        val body = JSONObject().put("message_id", messageId).toString()
        val data = executeJson("POST", "/messages/delete", body = body)
        data.optLongFlex("message_id") ?: messageId
    }

    suspend fun uploadMedia(bytes: ByteArray, filename: String, mime: String): UploadResult = withRetry {
        val body = MultipartBody.Builder()
            .setType(MultipartBody.FORM)
            .addFormDataPart("file", filename, bytes.toRequestBody(mime.toMediaType()))
            .build()
        val request = Request.Builder().url(AppConfig.apiUrl("/media")).post(body).build()
        val response = try {
            HttpClient.client.newCall(request).execute()
        } catch (e: IOException) {
            throw ApiException("网络错误：${e.message ?: "上传失败"}", e, offline = true)
        }
        response.use { resp ->
            val text = resp.body?.string().orEmpty()
            val json = try { JSONObject(text) } catch (_: Exception) {
                throw ApiException("上传响应解析失败（HTTP ${resp.code}）", offline = resp.code >= 500)
            }
            val data = json.optJSONObject("data")
            if (json.optBoolean("ok", false) && data != null) {
                val id = data.optStringOrNull("id") ?: data.optStringOrNull("file_id") ?: throw ApiException("上传结果缺少 id")
                val segType = data.optJSONObject("segment")?.optStringOrNull("type")
                    ?: data.optStringOrNull("kind")?.takeIf { it == "image" || it == "video" }
                return@withRetry UploadResult(id, segType)
            }
            val msg = json.optJSONObject("error")?.optStringOrNull("message")
            throw ApiException(msg ?: "上传失败（HTTP ${resp.code}）", offline = resp.code >= 500)
        }
    }

    /**
     * 通过 212 relay 刷新 QQ 文件下载地址（rkey 会过期，且直接下发的 http 地址在部分网络会被重置）。
     * 群文件走 get_group_file_url，私聊文件走 get_private_file_url。
     */
    suspend fun fileDownloadUrl(target: ChatTarget, fileId: String): String? = withRetry {
        val params = JSONObject().apply {
            when (target.kind) {
                TargetKind.GROUP -> {
                    put("group_id", target.id)
                    put("file_id", fileId)
                }
                TargetKind.FRIEND -> {
                    put("user_id", target.id)
                    put("file_id", fileId)
                }
            }
        }
        val action = if (target.kind == TargetKind.GROUP) "get_group_file_url" else "get_private_file_url"
        val data = relayOnce(action, params) as? JSONObject
        data?.optStringOrNull("url")?.takeIf { it.isNotBlank() }
    }

    fun downloadBytes(url: String): ByteArray? {
        val first = downloadOnce(url)
        if (first != null && first.isNotEmpty()) return first
        // QQ 文件直链常见为 http://ip:80/asn.com/...，部分网络对 80 端口连接重置，换同一地址的 HTTPS(443) 再试
        val parsed = url.toHttpUrlOrNull()
        if (parsed != null && parsed.scheme == "http" && parsed.port == 80) {
            val https = parsed.newBuilder().scheme("https").port(443).build().toString()
            val retry = downloadOnce(https)
            if (retry != null && retry.isNotEmpty()) return retry
        }
        return null
    }

    private fun downloadOnce(url: String): ByteArray? {
        return try {
            val req = Request.Builder().url(url).get().build()
            HttpClient.client.newCall(req).execute().use { resp ->
                if (!resp.isSuccessful) {
                    android.util.Log.w("QinglanFile", "download HTTP ${resp.code} host=${resp.request.url.host}")
                    null
                } else resp.body?.bytes()
            }
        } catch (e: Exception) {
            android.util.Log.w("QinglanFile", "download failed: ${e.javaClass.simpleName} host=${url.substringAfter("://").substringBefore('/')}")
            null
        }
    }

    // MARK: - 212 Relay（群管理 / 群详情 / 公告 / 文件 / 精华）

    private fun relayOnce(action: String, params: JSONObject): Any? {
        val request = Request.Builder()
            .url(AppConfig.apiUrl("/relay/$action"))
            .post(params.toString().toRequestBody("application/json".toMediaType()))
            .build()
        val response = try {
            HttpClient.client.newCall(request).execute()
        } catch (e: IOException) {
            throw ApiException("网络错误：${e.message ?: "连接失败"}", e, offline = true)
        }
        response.use { resp ->
            val text = resp.body?.string().orEmpty()
            val obj = try { JSONObject(text) } catch (_: Exception) {
                throw ApiException("服务器返回非 JSON 响应（HTTP ${resp.code}）", offline = resp.code >= 500)
            }
            val status = obj.optStringOrNull("status")
            val retcode = obj.optIntFlex("retcode") ?: -1
            if (status == "ok" && retcode == 0) return obj.opt("data")
            val msg = obj.optStringOrNull("wording") ?: obj.optStringOrNull("message")
                ?: obj.optStringOrNull("error") ?: "操作失败"
            throw ApiException(msg, offline = false)
        }
    }

    suspend fun relayRequest(action: String, params: JSONObject = JSONObject()): JSONObject? = withRetry {
        val raw = relayOnce(action, params)
        raw as? JSONObject
    }

    suspend fun relayArray(action: String, params: JSONObject = JSONObject()): JSONArray? = withRetry {
        val raw = relayOnce(action, params)
        raw as? JSONArray
    }

    suspend fun relayAction(action: String, params: JSONObject = JSONObject()) {
        withRetry { relayOnce(action, params); true }
    }

    suspend fun groupMembers(groupId: Long): List<MemberItem> = withRetry {
        val data = executeJson("GET", "/groups/$groupId/members", timeoutSeconds = 40)
        jsonArrayItems(data.optJSONArray("members")).map { ExtraParser.parseMember(it) }
    }

    suspend fun friendProfile(userId: Long): FriendProfile = withRetry {
        val data = executeJson("GET", "/friends/$userId/profile", timeoutSeconds = 40)
        ExtraParser.parseFriendProfile(data, userId)
    }

    suspend fun setFriendRemark(userId: Long, remark: String): FriendProfile? = withRetry {
        val body = JSONObject().put("remark", remark).toString()
        val data = executeJson("POST", "/friends/$userId/remark", body = body, timeoutSeconds = 40)
        ExtraParser.parseFriendProfile(data, userId)
    }

    suspend fun friendRequests(): List<FriendRequestItem> = withRetry {
        val data = executeJson("GET", "/friend-requests", timeoutSeconds = 40)
        jsonArrayItems(data.optJSONArray("requests")).map { ExtraParser.parseFriendRequest(it) }
    }

    suspend fun decideFriendRequest(flag: String, approve: Boolean) {
        val body = JSONObject().put("flag", flag).put("approve", approve).toString()
        executeJson("POST", "/friend-requests/decision", body = body, timeoutSeconds = 40)
    }

    suspend fun groupJoinRequests(groupId: Long): List<GroupJoinRequestItem> = withRetry {
        val data = executeJson("GET", "/groups/$groupId/join-requests", timeoutSeconds = 40)
        jsonArrayItems(data.optJSONArray("requests")).map { ExtraParser.parseGroupJoinRequest(it) }
    }

    suspend fun decideGroupJoinRequest(groupId: Long, flag: String, approve: Boolean) {
        val body = JSONObject().put("flag", flag).put("approve", approve).toString()
        executeJson("POST", "/groups/$groupId/join-requests/decision", body = body, timeoutSeconds = 40)
    }

    suspend fun consoleOverview(): ConsoleOverviewLite = withRetry {
        val data = executeJson("GET", "/console/overview", timeoutSeconds = 40)
        ExtraParser.parseConsole(data)
    }

    suspend fun setConsoleProviderKey(target: String, key: String): ProviderKeyResult = withRetry {
        val body = JSONObject().put("target", target).put("key", key).toString()
        val data = executeJson("POST", "/console/provider_key", body = body, timeoutSeconds = 110)
        ExtraParser.parseProviderKeyResult(data)
    }
}