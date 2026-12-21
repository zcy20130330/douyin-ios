package com.qinglan.chat.data

import android.content.Context
import okhttp3.MediaType.Companion.toMediaType
import okhttp3.OkHttpClient
import okhttp3.Request
import okhttp3.RequestBody.Companion.toRequestBody
import org.json.JSONArray
import org.json.JSONObject
import java.io.IOException
import java.util.concurrent.TimeUnit

data class AstrabotPlugin(
    val id: String,
    val name: String,
    val version: String,
    val author: String,
    val desc: String,
    val enabled: Boolean,
    val failed: Boolean,
    val error: String?
)

data class AstrabotOption(val id: String, val name: String, val detail: String)

class AstrabotException(message: String, val offline: Boolean = false) : Exception(message)

object AstrabotSettings {
    private const val PREFS = "qinglan_astrabot"
    private const val K_BASE = "base_url"
    private const val K_KEY = "api_key"
    private const val K_USER = "username"
    private const val K_CONFIG = "config_id"
    private const val K_PERSONA = "persona_id"
    private const val K_PLUGINS_CACHE = "plugins_cache"
    private const val K_PROFILES_CACHE = "profiles_cache"
    private const val K_PERSONAS_CACHE = "personas_cache"

    private fun sp(c: Context) = c.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun baseUrl(c: Context): String = sp(c).getString(K_BASE, "").orEmpty()
    fun setBaseUrl(c: Context, v: String) { sp(c).edit().putString(K_BASE, v.trim()).apply() }
    fun apiKey(c: Context): String = sp(c).getString(K_KEY, "").orEmpty()
    fun setApiKey(c: Context, v: String) { sp(c).edit().putString(K_KEY, v.trim()).apply() }
    fun username(c: Context): String = sp(c).getString(K_USER, "qinglan").orEmpty().ifBlank { "qinglan" }
    fun setUsername(c: Context, v: String) { sp(c).edit().putString(K_USER, v.trim()).apply() }
    fun configId(c: Context): String = sp(c).getString(K_CONFIG, "").orEmpty()
    fun setConfigId(c: Context, v: String) { sp(c).edit().putString(K_CONFIG, v).apply() }
    fun personaId(c: Context): String = sp(c).getString(K_PERSONA, "").orEmpty()
    fun setPersonaId(c: Context, v: String) { sp(c).edit().putString(K_PERSONA, v).apply() }

    fun normalizedBase(c: Context): String = baseUrl(c).trim().trimEnd('/')
    fun isConfigured(c: Context): Boolean = normalizedBase(c).isNotEmpty() && apiKey(c).trim().isNotEmpty()

    fun cachedPlugins(c: Context): List<AstrabotPlugin> {
        val raw = sp(c).getString(K_PLUGINS_CACHE, null) ?: return emptyList()
        return try { AstrabotClient.parsePlugins(JSONArray(raw)) } catch (_: Exception) { emptyList() }
    }
    fun savePlugins(c: Context, list: List<AstrabotPlugin>) {
        val arr = JSONArray()
        list.forEach { p ->
            arr.put(JSONObject().apply {
                put("id", p.id); put("name", p.name); put("version", p.version)
                put("author", p.author); put("desc", p.desc); put("enabled", p.enabled)
                put("failed", p.failed); put("error", p.error ?: JSONObject.NULL)
            })
        }
        sp(c).edit().putString(K_PLUGINS_CACHE, arr.toString()).apply()
    }
    fun cachedOptions(c: Context, kind: String): List<AstrabotOption> {
        val key = if (kind == "profiles") K_PROFILES_CACHE else K_PERSONAS_CACHE
        val raw = sp(c).getString(key, null) ?: return emptyList()
        return try { AstrabotClient.parseOptions(JSONArray(raw), emptyList()) } catch (_: Exception) { emptyList() }
    }
    fun saveOptions(c: Context, kind: String, list: List<AstrabotOption>) {
        val key = if (kind == "profiles") K_PROFILES_CACHE else K_PERSONAS_CACHE
        val arr = JSONArray()
        list.forEach { o -> arr.put(JSONObject().apply { put("id", o.id); put("name", o.name); put("detail", o.detail) }) }
        sp(c).edit().putString(key, arr.toString()).apply()
    }
}

object AstrabotClient {
    private val client: OkHttpClient by lazy {
        HttpClient.client.newBuilder()
            .connectTimeout(20, TimeUnit.SECONDS)
            .readTimeout(45, TimeUnit.SECONDS)
            .writeTimeout(45, TimeUnit.SECONDS)
            .build()
    }

    private fun rawRequest(
        context: Context,
        path: String,
        method: String = "GET",
        query: Map<String, String> = emptyMap(),
        body: JSONObject? = null
    ): Any? {
        val base = AstrabotSettings.normalizedBase(context)
        val key = AstrabotSettings.apiKey(context).trim()
        if (base.isEmpty() || key.isEmpty()) throw AstrabotException("请先填写 Astrabot 服务地址和 API Key")
        val sb = StringBuilder(base).append("/api/v1").append(path)
        if (query.isNotEmpty()) {
            sb.append("?")
            sb.append(query.entries.joinToString("&") { (k, v) ->
                java.net.URLEncoder.encode(k, "UTF-8") + "=" + java.net.URLEncoder.encode(v, "UTF-8")
            })
        }
        val builder = Request.Builder().url(sb.toString())
            .header("Authorization", "Bearer $key")
            .header("X-API-Key", key)
            .header("Accept", "application/json")
        when (method.uppercase()) {
            "POST" -> builder.post((body?.toString() ?: "{}").toRequestBody("application/json".toMediaType()))
            "PATCH" -> builder.patch((body?.toString() ?: "{}").toRequestBody("application/json".toMediaType()))
            "PUT" -> builder.put((body?.toString() ?: "{}").toRequestBody("application/json".toMediaType()))
            else -> builder.get()
        }
        val resp = try {
            client.newCall(builder.build()).execute()
        } catch (e: IOException) {
            throw AstrabotException("网络错误：${e.message ?: "连接失败"}", offline = true)
        } catch (e: Exception) {
            throw AstrabotException("连接失败：${e.message}")
        }
        resp.use { r ->
            val text = r.body?.string().orEmpty()
            val obj = try { JSONObject(text) } catch (_: Exception) { null }
            val message = obj?.optStringOrNull("message") ?: obj?.optStringOrNull("error")
                ?: obj?.optStringOrNull("detail") ?: ""
            if (r.code == 401) throw AstrabotException("API Key 无效或未通过认证")
            if (r.code == 403) throw AstrabotException(message.ifEmpty { "API Key 权限不足" })
            if (r.code !in 200..299) {
                throw AstrabotException(if (message.isEmpty()) "请求失败（HTTP ${r.code}）" else "$message（HTTP ${r.code}）")
            }
            if (obj == null) throw AstrabotException("数据解析失败：服务器返回了非 JSON 响应")
            val status = obj.optStringOrNull("status")
            if (status != null && !status.equals("ok", ignoreCase = true)) {
                throw AstrabotException(obj.optStringOrNull("message") ?: obj.optStringOrNull("error") ?: "操作失败")
            }
            return if (obj.has("data") && !obj.isNull("data")) obj.opt("data") else obj
        }
    }

    fun fetchPlugins(context: Context): List<AstrabotPlugin> {
        val data = rawRequest(context, "/plugins", query = mapOf("include_reserved" to "false"))
        val arr = when (data) {
            is JSONArray -> data
            is JSONObject -> data.optJSONArray("plugins") ?: JSONArray()
            else -> JSONArray()
        }
        return parsePlugins(arr)
    }

    fun setPluginEnabled(context: Context, pluginId: String, enabled: Boolean) {
        rawRequest(
            context, "/plugins/enabled", method = "PATCH",
            body = JSONObject().put("plugin_id", pluginId).put("enabled", enabled)
        )
    }

    fun reloadPlugin(context: Context, pluginId: String) {
        rawRequest(context, "/plugins/reload", method = "POST", body = JSONObject().put("plugin_id", pluginId))
    }

    fun fetchConfigProfiles(context: Context): List<AstrabotOption> {
        val data = rawRequest(context, "/config-profiles")
        return parseOptions(data, listOf("profiles", "configs", "items"))
    }

    fun fetchPersonas(context: Context): List<AstrabotOption> {
        val data = rawRequest(context, "/personas")
        return parseOptions(data, listOf("personas", "items"))
    }

    fun testConnection(context: Context): String {
        return try {
            val profiles = fetchConfigProfiles(context)
            "连接成功 · 读取到 ${profiles.size} 个配置文件"
        } catch (e: AstrabotException) {
            if (e.message?.contains("403") == true || e.message?.contains("权限") == true) {
                val plugins = fetchPlugins(context)
                "连接成功 · 读取到 ${plugins.size} 个插件"
            } else throw e
        }
    }

    fun parsePlugins(arr: JSONArray): List<AstrabotPlugin> {
        val out = ArrayList<AstrabotPlugin>()
        for (i in 0 until arr.length()) {
            val d = arr.optJSONObject(i) ?: continue
            val id = str(d, "root_dir_name", "plugin_id", "id", "name")
            if (id.isEmpty()) continue
            val name = str(d, "display_name", "name", "plugin_name", "root_dir_name").ifEmpty { id }
            val enabled = d.optBoolFlex("activated") ?: d.optBoolFlex("enabled") ?: d.optBoolFlex("active") ?: false
            val failed = d.optBoolFlex("failed") ?: false
            val err = str(d, "error").takeIf { it.isNotEmpty() }
            out.add(
                AstrabotPlugin(
                    id = id, name = name, version = str(d, "version", "ver"),
                    author = str(d, "author", "author_name"),
                    desc = str(d, "desc", "description", "short_desc", "summary"),
                    enabled = enabled, failed = failed, error = err
                )
            )
        }
        return out
    }

    fun parseOptions(data: Any?, preferredKeys: List<String>): List<AstrabotOption> {
        val rows = ArrayList<JSONObject>()
        when (data) {
            is JSONArray -> for (i in 0 until data.length()) data.optJSONObject(i)?.let { rows.add(it) }
            is JSONObject -> {
                var found: JSONArray? = null
                for (key in preferredKeys) {
                    val a = data.optJSONArray(key)
                    if (a != null) { found = a; break }
                }
                if (found != null) {
                    for (i in 0 until found.length()) found.optJSONObject(i)?.let { rows.add(it) }
                } else {
                    val it = data.keys()
                    while (it.hasNext()) {
                        val k = it.next()
                        val v = data.optJSONObject(k) ?: continue
                        if (!v.has("id") && !v.has("config_id") && !v.has("persona_id")) v.put("id", k)
                        rows.add(v)
                    }
                }
            }
        }
        val seen = HashSet<String>()
        val out = ArrayList<AstrabotOption>()
        rows.forEach { row ->
            val id = str(row, "id", "config_id", "profile_id", "persona_id", "name", "config_name")
            if (id.isEmpty() || !seen.add(id)) return@forEach
            val name = str(row, "name", "config_name", "display_name", "persona", "title", "id").ifEmpty { id }
            val detail = str(row, "description", "desc", "detail", "model", "provider", "provider_id")
            out.add(AstrabotOption(id, name, detail))
        }
        return out
    }

    private fun str(o: JSONObject, vararg keys: String): String {
        for (k in keys) {
            val v = o.opt(k) ?: continue
            if (v is String && v.isNotEmpty()) return v
            if (v is Number) return v.toString()
        }
        return ""
    }
}