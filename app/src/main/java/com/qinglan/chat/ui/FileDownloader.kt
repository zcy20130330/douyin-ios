package com.qinglan.chat.ui

import android.content.Context
import com.qinglan.chat.data.ApiClient
import com.qinglan.chat.data.ChatTarget
import com.qinglan.chat.data.HttpClient
import com.qinglan.chat.data.MessageSegment
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext
import java.io.File

/** 文件消息通用的文件名、MIME 与下载缓存逻辑（点击打开和长按另存为共用）。 */
object FileDownloader {
    fun fileName(fileSeg: MessageSegment): String =
        fileSeg.str("name") ?: fileSeg.str("file")?.substringAfterLast('/') ?: "文件"

    fun resolveMime(provided: String?, fileName: String): String {
        val explicit = provided?.trim()?.takeIf { it.contains('/') }
        if (explicit != null) return explicit
        return when (fileName.substringAfterLast('.', "").lowercase()) {
            "mp4" -> "video/mp4"
            "mkv" -> "video/x-matroska"
            "webm" -> "video/webm"
            "mov" -> "video/quicktime"
            "3gp" -> "video/3gpp"
            "mp3" -> "audio/mpeg"
            "m4a" -> "audio/mp4"
            "wav" -> "audio/wav"
            "ogg" -> "audio/ogg"
            "flac" -> "audio/flac"
            "jpg", "jpeg" -> "image/jpeg"
            "png" -> "image/png"
            "gif" -> "image/gif"
            "webp" -> "image/webp"
            "pdf" -> "application/pdf"
            "zip" -> "application/zip"
            "rar" -> "application/vnd.rar"
            "7z" -> "application/x-7z-compressed"
            "txt", "log", "md" -> "text/plain"
            "json" -> "application/json"
            "html", "htm" -> "text/html"
            "apk" -> "application/vnd.android.package-archive"
            "doc" -> "application/msword"
            "docx" -> "application/vnd.openxmlformats-officedocument.wordprocessingml.document"
            "xls" -> "application/vnd.ms-excel"
            "xlsx" -> "application/vnd.openxmlformats-officedocument.spreadsheetml.sheet"
            "ppt" -> "application/vnd.ms-powerpoint"
            "pptx" -> "application/vnd.openxmlformats-officedocument.presentationml.presentation"
            else -> "*/*"
        }
    }

    fun sanitizeFileName(raw: String): String {
        val cleaned = raw.substringAfterLast('/').substringAfterLast('\\')
            .replace(Regex("[\\\\/:*?\"<>|\\p{Cntrl}]"), "_")
            .trim()
            .trim('.')
        return cleaned.takeLast(120).ifBlank { "download_${System.currentTimeMillis()}" }
    }

    /**
     * 下载并缓存文件消息到 cacheDir/downloads。
     * 直链失败时会尝试 HTTPS，仍失败则向 212 relay 申请刷新后的下载地址。
     */
    suspend fun downloadCached(context: Context, fileSeg: MessageSegment, target: ChatTarget?): File =
        withContext(Dispatchers.IO) {
            val fileName = fileName(fileSeg)
            val fileUrl = HttpClient.normalizeUrl(fileSeg.str("url") ?: fileSeg.str("file"))
            val fileId = fileSeg.str("file_id") ?: fileSeg.str("id")
            if (fileUrl.isNullOrBlank() && (fileId.isNullOrBlank() || target == null)) {
                throw IllegalStateException("文件地址不可用")
            }
            val dir = File(context.cacheDir, "downloads").apply { mkdirs() }
            val out = File(dir, sanitizeFileName(fileName))
            if (!out.exists() || out.length() <= 0L) {
                var bytes = fileUrl?.let { ApiClient.downloadBytes(it) }
                if ((bytes == null || bytes.isEmpty()) && !fileId.isNullOrBlank() && target != null) {
                    val fresh = try { ApiClient.fileDownloadUrl(target, fileId) } catch (_: Exception) { null }
                    if (!fresh.isNullOrBlank()) bytes = ApiClient.downloadBytes(fresh)
                }
                if (bytes == null || bytes.isEmpty()) throw IllegalStateException("下载失败")
                out.writeBytes(bytes)
            }
            out
        }
}