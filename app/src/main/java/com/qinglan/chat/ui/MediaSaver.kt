package com.qinglan.chat.ui

import android.content.ContentValues
import android.content.Context
import android.os.Build
import android.os.Environment
import android.provider.MediaStore
import com.qinglan.chat.data.ApiClient
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.withContext

object MediaSaver {
    suspend fun saveToGallery(context: Context, url: String, isVideo: Boolean): Boolean = withContext(Dispatchers.IO) {
        try {
            val bytes = ApiClient.downloadBytes(url) ?: return@withContext false
            if (bytes.isEmpty()) return@withContext false
            val resolver = context.contentResolver
            val ext = when {
                url.contains(".png", true) -> "png"
                url.contains(".gif", true) -> "gif"
                url.contains(".webp", true) -> "webp"
                url.contains(".mp4", true) -> "mp4"
                url.contains(".mov", true) -> "mov"
                isVideo -> "mp4"
                else -> "jpg"
            }
            val name = "qinglan_${System.currentTimeMillis()}.$ext"
            val mime = when (ext) {
                "png" -> "image/png"
                "gif" -> "image/gif"
                "webp" -> "image/webp"
                "mp4" -> "video/mp4"
                "mov" -> "video/quicktime"
                else -> "image/jpeg"
            }
            val values = ContentValues().apply {
                put(MediaStore.MediaColumns.DISPLAY_NAME, name)
                put(MediaStore.MediaColumns.MIME_TYPE, mime)
                put(MediaStore.MediaColumns.DATE_ADDED, System.currentTimeMillis() / 1000)
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                    put(
                        MediaStore.MediaColumns.RELATIVE_PATH,
                        (if (isVideo) Environment.DIRECTORY_MOVIES else Environment.DIRECTORY_PICTURES) + "/QinglanChat"
                    )
                    put(MediaStore.MediaColumns.IS_PENDING, 1)
                }
            }
            val collection = if (isVideo) {
                MediaStore.Video.Media.EXTERNAL_CONTENT_URI
            } else {
                MediaStore.Images.Media.EXTERNAL_CONTENT_URI
            }
            val item = resolver.insert(collection, values) ?: return@withContext false
            resolver.openOutputStream(item)?.use { out -> out.write(bytes) }
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.Q) {
                values.clear()
                values.put(MediaStore.MediaColumns.IS_PENDING, 0)
                resolver.update(item, values, null, null)
            }
            true
        } catch (_: Exception) {
            false
        }
    }
}