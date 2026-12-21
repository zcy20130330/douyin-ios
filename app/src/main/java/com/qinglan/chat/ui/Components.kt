package com.qinglan.chat.ui

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.Text
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.layout.ContentScale
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.Dp
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import coil.compose.AsyncImage
import com.qinglan.chat.data.HttpClient
import com.qinglan.chat.data.OnlineClient
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Date
import java.util.Locale

@Composable
fun Avatar(url: String?, name: String, size: Dp = 46.dp) {
    val colors = listOf(
        Color(0xFF7B61FF), Color(0xFF4F8DFF), Color(0xFF36B7A5),
        Color(0xFFFF8A5B), Color(0xFFE05C8A), Color(0xFF8E6CEF)
    )
    val bg = colors[(name.hashCode() and 0x7fffffff) % colors.size]
    Box(
        modifier = Modifier.size(size).clip(CircleShape).background(bg),
        contentAlignment = Alignment.Center
    ) {
        Text(
            text = name.take(1).ifBlank { "?" },
            color = Color.White,
            fontWeight = FontWeight.SemiBold,
            fontSize = (size.value * 0.4f).sp
        )
        val model = HttpClient.avatarUrl(url)
        if (!model.isNullOrEmpty()) {
            AsyncImage(
                model = model,
                contentDescription = null,
                contentScale = ContentScale.Crop,
                modifier = Modifier.fillMaxSize().clip(CircleShape)
            )
        }
    }
}

fun formatChatTime(epochSeconds: Int): String {
    if (epochSeconds <= 0) return ""
    val now = Calendar.getInstance()
    val date = Calendar.getInstance().apply { timeInMillis = epochSeconds * 1000L }
    val sameYear = now.get(Calendar.YEAR) == date.get(Calendar.YEAR)
    if (sameYear && now.get(Calendar.DAY_OF_YEAR) == date.get(Calendar.DAY_OF_YEAR)) {
        return SimpleDateFormat("HH:mm", Locale.CHINA).format(Date(epochSeconds * 1000L))
    }
    val yesterday = Calendar.getInstance().apply { add(Calendar.DAY_OF_YEAR, -1) }
    if (sameYear && yesterday.get(Calendar.DAY_OF_YEAR) == date.get(Calendar.DAY_OF_YEAR)) return "昨天"
    return if (sameYear) {
        SimpleDateFormat("MM-dd", Locale.CHINA).format(Date(epochSeconds * 1000L))
    } else {
        SimpleDateFormat("yyyy-MM-dd", Locale.CHINA).format(Date(epochSeconds * 1000L))
    }
}

fun formatFullTime(epochSeconds: Int): String {
    if (epochSeconds <= 0) return ""
    return SimpleDateFormat("HH:mm", Locale.CHINA).format(Date(epochSeconds * 1000L))
}

@Composable
fun LoadingCenter(text: String = "正在载入") {
    Box(modifier = Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally, verticalArrangement = Arrangement.spacedBy(10.dp)) {
            CircularProgressIndicator(modifier = Modifier.size(30.dp), strokeWidth = 3.dp)
            Text(text, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        }
    }
}

@Composable
fun ChatRowDivider(startPadding: Dp = 72.dp) {
    HorizontalDivider(
        modifier = Modifier.padding(start = startPadding),
        thickness = 0.5.dp,
        color = MaterialTheme.colorScheme.outline.copy(alpha = 0.45f)
    )
}

@Composable
fun EmptyHint(text: String, modifier: Modifier = Modifier) {
    Box(modifier = modifier.fillMaxWidth().padding(vertical = 36.dp), contentAlignment = Alignment.Center) {
        Text(text, color = MaterialTheme.colorScheme.onSurfaceVariant, fontSize = 14.sp)
    }
}

@Composable
fun SectionTitle(text: String) {
    Text(
        text = text,
        modifier = Modifier.fillMaxWidth().padding(start = 16.dp, end = 16.dp, top = 14.dp, bottom = 6.dp),
        fontSize = 13.sp,
        fontWeight = FontWeight.Medium,
        color = MaterialTheme.colorScheme.onSurfaceVariant,
        maxLines = 1,
        overflow = TextOverflow.Ellipsis
    )
}

@Composable
fun OnlineDot(online: Boolean, modifier: Modifier = Modifier) {
    Box(
        modifier = modifier.size(9.dp).clip(CircleShape)
            .background(if (online) Color(0xFF32C759) else Color(0xFFB8B6C0))
    )
}

@Composable
fun VerticalSpace(height: Dp) {
    Spacer(Modifier.height(height))
}

fun onlineClientLabel(c: OnlineClient): String {
    val dev = c.device.trim()
    if (dev.isNotEmpty()) return dev
    return when (c.platform.lowercase()) {
        "ios" -> "iPhone / iPad"
        "android" -> "Android 设备"
        "web" -> "网页端"
        else -> "客户端"
    }
}

@Composable
fun HorizontalSpace(width: Dp) {
    Spacer(Modifier.width(width))
}