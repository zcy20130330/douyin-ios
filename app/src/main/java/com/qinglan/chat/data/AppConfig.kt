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
    fun wsUrl(sinceSeq: Int?): String {
        val base = BASE_URL.replaceFirst("https://", "wss://").replaceFirst("http://", "ws://")
        val suffix = if (sinceSeq != null) "&since_seq=$sinceSeq" else ""
        return base + API_PREFIX + "/ws?key=" + EDGE_KEY + suffix
    }
}