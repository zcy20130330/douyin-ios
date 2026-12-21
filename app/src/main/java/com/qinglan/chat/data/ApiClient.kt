package com.qinglan.chat.data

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
}