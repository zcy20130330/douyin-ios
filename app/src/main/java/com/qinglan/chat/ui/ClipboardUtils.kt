package com.qinglan.chat.ui

import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context

/** 复制纯文本；Android 13+ 系统会自行展示复制成功提示。 */
fun copyPlainText(context: Context, text: String, label: String = "文本") {
    val manager = context.getSystemService(ClipboardManager::class.java) ?: return
    manager.setPrimaryClip(ClipData.newPlainText(label, text))
}