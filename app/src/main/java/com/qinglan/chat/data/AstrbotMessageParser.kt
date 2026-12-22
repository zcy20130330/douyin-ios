package com.qinglan.chat.data

import org.json.JSONObject

/**
 * 解析 AstrBot 的结构化输出协议（如 {"speak":true,"reply":{...},"text":"..."}）。
 * 某些情况下协议 JSON 会被按换行拆成多条消息，这里支持把连续片段合并后再提取 text。
 */
object AstrbotMessageParser {
    data class Result(val text: String, val complete: Boolean)

    private val fencePrefix = Regex("^```(?:json)?\\s*", RegexOption.IGNORE_CASE)

    private fun normalize(raw: String): String {
        var s = raw.trim()
        if (s.startsWith("```")) {
            s = fencePrefix.replaceFirst(s, "")
            val end = s.lastIndexOf("```")
            if (end >= 0) s = s.substring(0, end).trim()
        }
        return s
    }

    private fun looksLikeAstrbot(s: String): Boolean {
        if (!s.startsWith("{") && !s.contains("{\"speak\"") && !s.contains("{ \"speak\"")) return false
        return s.contains("\"speak\"") ||
            s.contains("\"mood_update\"") ||
            s.contains("\"personality_update\"") ||
            (s.contains("\"text\"") && s.contains("\"reply\""))
    }

    private fun isAstrbotObject(obj: JSONObject): Boolean {
        if (obj.has("speak")) return true
        return obj.has("text") && (
            obj.has("reply") || obj.has("mood_update") ||
                obj.has("personality_update") || obj.has("target")
            )
    }

    private fun cleanupText(s: String): String = s.replace("\r\n", "\n").trim()

    fun parse(raw: String): Result? {
        val normalized = normalize(raw)
        if (!looksLikeAstrbot(normalized)) return null
        val start = normalized.indexOf('{')
        if (start < 0) return null
        val body = normalized.substring(start).trim()

        val obj = try {
            JSONObject(body)
        } catch (_: Exception) {
            null
        }
        if (obj != null && isAstrbotObject(obj)) {
            return Result(cleanupText(obj.optString("text", "")), true)
        }

        val extracted = extractTextField(body) ?: return null
        return Result(cleanupText(extracted), body.endsWith("}"))
    }

    fun displayText(raw: String): String? = parse(raw)?.text

    /** 从一个可能被截断的 JSON 字符串中尽量取出 "text" 字段内容 */
    private fun extractTextField(s: String): String? {
        val key = "\"text\""
        val idx = s.indexOf(key)
        if (idx < 0) return null
        val colon = s.indexOf(':', idx + key.length)
        if (colon < 0) return null
        var p = colon + 1
        while (p < s.length && s[p].isWhitespace()) p++
        if (p >= s.length || s[p] != '"') return null

        val out = StringBuilder()
        var i = p + 1
        var escaped = false
        while (i < s.length) {
            val c = s[i]
            if (escaped) {
                when (c) {
                    'n' -> out.append('\n')
                    'r' -> out.append('\r')
                    't' -> out.append('\t')
                    '"' -> out.append('"')
                    '\\' -> out.append('\\')
                    '/' -> out.append('/')
                    'u' -> {
                        if (i + 4 < s.length) {
                            val code = s.substring(i + 1, i + 5).toIntOrNull(16)
                            if (code != null) {
                                out.append(code.toChar())
                                i += 4
                            } else {
                                out.append('u')
                            }
                        } else {
                            out.append('u')
                        }
                    }
                    else -> out.append(c)
                }
                escaped = false
            } else if (c == '\\') {
                escaped = true
            } else if (c == '"') {
                break
            } else {
                out.append(c)
            }
            i++
        }
        return out.toString()
    }

    /**
     * 连续的同发送者消息中，如果第一条是未闭合的 AstrBot JSON 片段，
     * 则向后拼接后续文本消息直到 JSON 完整，并合并成一条只显示 text 的消息。
     */
    fun mergeMessages(
        messages: List<ChatMessage>,
        sameSender: (ChatMessage, ChatMessage) -> Boolean
    ): List<ChatMessage> {
        if (messages.isEmpty()) return messages
        var changed = false
        val out = ArrayList<ChatMessage>(messages.size)
        var i = 0
        while (i < messages.size) {
            val m = messages[i]
            val first = if (m.systemEventIcon == null) parse(m.displayText) else null
            if (first == null) {
                out.add(m)
                i++
                continue
            }
            if (first.complete) {
                if (first.text != m.displayText) {
                    out.add(m.copy(displayText = first.text, rawText = first.text))
                    changed = true
                } else {
                    out.add(m)
                }
                i++
                continue
            }

            var combined = m.displayText
            var parsed: Result = first
            var consumed = 1
            var j = i + 1
            while (j < messages.size && j - i <= 8) {
                val nxt = messages[j]
                if (nxt.systemEventIcon != null || !sameSender(m, nxt)) break
                if (nxt.segments.any { it.type != "text" }) break
                combined = combined + "\n" + nxt.displayText
                val candidate = parse(combined)
                if (candidate != null) {
                    parsed = candidate
                    consumed = j - i + 1
                    if (candidate.complete) break
                }
                j++
            }

            if (consumed > 1 && parsed.complete) {
                out.add(m.copy(displayText = parsed.text, rawText = parsed.text))
                changed = true
                i += consumed
            } else {
                out.add(m.copy(displayText = first.text, rawText = first.text))
                changed = true
                i++
            }
        }
        return if (changed) out else messages
    }
}