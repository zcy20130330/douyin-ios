package com.qinglan.chat.data

object AppConfig {
    const val BASE_URL = "https://36.213.18.212:38443"
    const val EDGE_KEY = "3902c8f91c6e2233ffb11ee30d6b6d729a606f18"
    const val API_PREFIX = "/edge/v1/client"
    const val API_HOST = "36.213.18.212"
    const val DISPLAY_NAME = "QQ"
    const val APP_LABEL = "青岚聊天"

    fun apiUrl(path: String): String = BASE_URL + API_PREFIX + path
    fun mediaUrl(id: String): String = BASE_URL + API_PREFIX + "/media/" + id + "?key=" + EDGE_KEY
    fun wsUrl(
        sinceSeq: Int?,
        clientId: String? = null,
        platform: String? = null,
        device: String? = null,
        version: String? = null
    ): String {
        val base = BASE_URL.replaceFirst("https://", "wss://").replaceFirst("http://", "ws://")
        val sb = StringBuilder(base + API_PREFIX + "/ws?key=" + EDGE_KEY)
        if (sinceSeq != null) sb.append("&since_seq=").append(sinceSeq)
        fun appendEncoded(name: String, value: String?) {
            val v = value?.trim().orEmpty()
            if (v.isNotEmpty()) {
                sb.append("&").append(name).append("=")
                    .append(java.net.URLEncoder.encode(v, "UTF-8"))
            }
        }
        appendEncoded("client_id", clientId)
        appendEncoded("platform", platform)
        appendEncoded("device", device)
        appendEncoded("version", version)
        return sb.toString()
    }
}