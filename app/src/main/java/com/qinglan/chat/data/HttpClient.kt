package com.qinglan.chat.data

import android.net.Uri
import okhttp3.OkHttpClient
import java.net.URI
import java.security.SecureRandom
import java.security.cert.X509Certificate
import java.util.concurrent.TimeUnit
import javax.net.ssl.SSLContext
import javax.net.ssl.X509TrustManager

object HttpClient {
    private val trustManager = object : X509TrustManager {
        override fun checkClientTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
        override fun checkServerTrusted(chain: Array<out X509Certificate>?, authType: String?) {}
        override fun getAcceptedIssuers(): Array<X509Certificate> = emptyArray()
    }

    val client: OkHttpClient by lazy {
        val sslContext = SSLContext.getInstance("TLS").apply {
            init(null, arrayOf(trustManager), SecureRandom())
        }
        OkHttpClient.Builder()
            .sslSocketFactory(sslContext.socketFactory, trustManager)
            .hostnameVerifier { _, _ -> true }
            .connectTimeout(20, TimeUnit.SECONDS)
            .readTimeout(60, TimeUnit.SECONDS)
            .writeTimeout(120, TimeUnit.SECONDS)
            .pingInterval(25, TimeUnit.SECONDS)
            .addInterceptor { chain ->
                val request = chain.request()
                val host = request.url.host
                val builder = request.newBuilder()
                if (host == AppConfig.API_HOST) {
                    builder.header("X-Access-Key", AppConfig.EDGE_KEY)
                }
                builder.header("User-Agent", "QinglanChat-Android/1.0")
                chain.proceed(builder.build())
            }
            .build()
    }

    /// 把消息段里的 url / file 统一解析为可加载的完整地址
    fun normalizeUrl(raw: String?): String? {
        val value = raw?.trim().orEmpty()
        if (value.isEmpty()) return null
        if (value.startsWith("http://", ignoreCase = true) || value.startsWith("https://", ignoreCase = true)) {
            return value
        }
        if (value.startsWith("cpmedia:")) {
            return AppConfig.mediaUrl(value.removePrefix("cpmedia:"))
        }
        if (value.startsWith("/edge/v1/client/media/")) {
            return AppConfig.BASE_URL + value + (if (value.contains("?")) "&" else "?") + "key=" + AppConfig.EDGE_KEY
        }
        if (value.startsWith("/")) {
            return AppConfig.BASE_URL + value
        }
        return null
    }

    fun avatarUrl(raw: String?): String? {
        val value = raw?.trim().orEmpty()
        if (value.isEmpty()) return null
        if (value.startsWith("http")) return value
        if (value.startsWith("/")) return AppConfig.BASE_URL + value
        return null
    }
}