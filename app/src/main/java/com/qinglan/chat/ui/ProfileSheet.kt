package com.qinglan.chat.ui

import android.widget.Toast
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.Button
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.Icon
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.rememberModalBottomSheetState
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.platform.LocalClipboardManager
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.text.AnnotatedString
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.AppConfig
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.ConsoleOverviewLite
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.launch
import java.text.NumberFormat
import java.util.Locale

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun ProfileSheet(state: UiState, vm: ChatViewModel, onDismiss: () -> Unit) {
    val context = LocalContext.current
    val clipboard = LocalClipboardManager.current
    val scope = rememberCoroutineScope()
    var overview by remember { mutableStateOf<ConsoleOverviewLite?>(null) }
    var refreshing by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        overview = vm.loadConsoleOverview()
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true)
    ) {
        LazyColumn(
            modifier = Modifier.fillMaxWidth().heightIn(max = 740.dp).padding(bottom = 26.dp),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 18.dp)
        ) {
            item {
                val me = state.me
                Column(
                    Modifier.fillMaxWidth().padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Avatar(me?.avatar, me?.displayName ?: "QQ", 84.dp)
                    Spacer(Modifier.height(10.dp))
                    Text(me?.displayName ?: "QQ", fontWeight = FontWeight.SemiBold, fontSize = 20.sp)
                    Spacer(Modifier.height(5.dp))
                    Row(verticalAlignment = Alignment.CenterVertically) {
                        OnlineDot(online = state.connected)
                        Spacer(Modifier.width(6.dp))
                        Text(
                            text = when {
                                state.connected && state.onlineClients > 1 -> "在线 · 同时 ${state.onlineClients} 台设备"
                                state.connected -> "在线"
                                else -> "离线"
                            },
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    if (state.connected && state.onlineClientList.isNotEmpty()) {
                        Spacer(Modifier.height(4.dp))
                        Text(
                            state.onlineClientList.joinToString(" · ") { onlineClientLabel(it) },
                            fontSize = 11.5.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = TextAlign.Center,
                            maxLines = 3,
                            modifier = Modifier.padding(horizontal = 12.dp)
                        )
                    }
                    if ((me?.userId ?: 0) > 0) {
                        Spacer(Modifier.height(6.dp))
                        Text(
                            "QQ ${me?.userId}",
                            fontSize = 13.sp,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            modifier = Modifier.clickable {
                                clipboard.setText(AnnotatedString(me?.userId.toString()))
                                Toast.makeText(context, "已复制 QQ 号", Toast.LENGTH_SHORT).show()
                            }
                        )
                    }
                    Spacer(Modifier.height(14.dp))
                    Row(horizontalArrangement = Arrangement.spacedBy(10.dp)) {
                        OutlinedButton(onClick = {
                            me?.let {
                                if (it.userId > 0) {
                                    clipboard.setText(AnnotatedString(it.userId.toString()))
                                    Toast.makeText(context, "已复制 QQ 号", Toast.LENGTH_SHORT).show()
                                }
                            }
                        }) { Text("复制 QQ 号") }
                        Button(onClick = {
                            scope.launch {
                                refreshing = true
                                vm.refreshAll()
                                overview = vm.loadConsoleOverview()
                                refreshing = false
                            }
                        }) {
                            Icon(Icons.Filled.Refresh, contentDescription = null, modifier = Modifier.width(16.dp).height(16.dp))
                            Spacer(Modifier.width(5.dp))
                            Text(if (refreshing) "刷新中…" else "刷新数据")
                        }
                    }
                }
            }

            item { SectionTitle("控制台") }
            item {
                val c = overview
                if (c == null) {
                    Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                        Row(Modifier.fillMaxWidth().padding(18.dp), horizontalArrangement = Arrangement.Center, verticalAlignment = Alignment.CenterVertically) {
                            LoadingCenter()
                        }
                    }
                } else {
                    Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                OnlineDot(online = c.botOnline)
                                Spacer(Modifier.width(8.dp))
                                Column(Modifier.weight(1f)) {
                                    Text(if (c.botOnline) "机器人在线" else "机器人离线", fontWeight = FontWeight.SemiBold, fontSize = 15.5.sp)
                                    Text(
                                        "QQ ${c.botUserId} · ${c.botNickname.ifBlank { "—" }} · OneBot ${if (c.onebotOk) "正常" else "异常"}",
                                        fontSize = 12.sp,
                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis
                                    )
                                }
                            }
                            InfoRow("AstrBot 服务", "${c.astrbotState} · ${formatDuration(c.astrbotUptime)}", c.astrbotMemoryMb?.let { "内存 %.1f MB".format(Locale.US, it) })
                            InfoRow("客户端网关", "运行 ${formatDuration(c.gatewayUptime)} · WS ${c.gatewayWsClients}", "最新消息序号 ${c.gatewayLatestSeq} · 上游 ${if (c.gatewayUpstream) "已连接" else "断开"}")
                            InfoRow("群缓存与归档", "${c.gatewayGroups} 个群 · ${formatNumber(c.gatewayTotal)} 条消息", "今日新增 ${formatNumber(c.gatewayToday)} 条 · 客户端发出 ${formatNumber(c.gatewayApiSent)} 条")
                        }
                    }
                }
            }

            if (overview != null) {
                val c = overview!!
                item { SectionTitle("Token 消耗") }
                item {
                    Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
                            if (c.tokenTodayTotal != null) {
                                InfoRow("今日 Token", formatNumber(c.tokenTodayTotal), "调用 ${formatNumber(c.tokenTodayCalls ?: 0)} 次")
                            }
                            if (c.tokenTotalTotal != null) {
                                InfoRow("累计 Token", formatNumber(c.tokenTotalTotal), "调用 ${formatNumber(c.tokenTotalCalls ?: 0)} 次")
                            }
                        }
                    }
                }
                item { SectionTitle("消息统计") }
                item {
                    Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                        Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 10.dp)) {
                            InfoRow("今日回复消息", "${formatNumber(c.repliesBotToday)} 条", "累计 ${formatNumber(c.repliesBotTotal)} 条")
                            InfoRow("今日模型调用", "${formatNumber(c.llmCompletedToday)} 次", "累计 ${formatNumber(c.llmCompletedTotal)} 次 · 异常 ${formatNumber(c.llmErrorTotal)} 次")
                            InfoRow("今日接收消息", "${formatNumber(c.incomingPlatformToday)} 条", "累计 ${formatNumber(c.incomingPlatformTotal)} 条")
                            InfoRow("网关归档消息", "${formatNumber(c.gatewayTotal)} 条", "今日 ${formatNumber(c.gatewayToday)} 条 · 最新序号 ${c.gatewayLatestSeq}")
                        }
                    }
                }
            }

            item { SectionTitle("连接与设置") }
            item {
                Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                    Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)) {
                        SettingsValueRow("服务器", AppConfig.API_HOST + ":38443")
                        SettingsValueRow("连接状态", if (state.connected) "WebSocket 已连接" else "正在连接 / 重连中")
                        SettingsValueRow("实时序列", state.latestSeq.toString())
                        SettingsValueRow("版本", "青岚 QQ Android 1.0（原生 Compose）")
                    }
                }
            }
            item { Spacer(Modifier.height(8.dp)) }
        }
    }
}

@Composable
private fun InfoRow(title: String, value: String, detail: String?) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 7.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(title, fontSize = 14.sp)
        Spacer(Modifier.weight(1f))
        Column(horizontalAlignment = Alignment.End, modifier = Modifier.padding(start = 10.dp)) {
            Text(value, fontSize = 13.5.sp, fontWeight = FontWeight.Medium, maxLines = 1, overflow = TextOverflow.Ellipsis)
            if (!detail.isNullOrBlank()) {
                Text(detail, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 1, overflow = TextOverflow.Ellipsis)
            }
        }
    }
}

@Composable
fun SettingsValueRow(label: String, value: String) {
    Row(
        modifier = Modifier.fillMaxWidth().padding(vertical = 9.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        Text(label, fontSize = 14.5.sp)
        Spacer(Modifier.weight(1f))
        Text(
            value,
            fontSize = 13.5.sp,
            color = MaterialTheme.colorScheme.onSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Ellipsis,
            modifier = Modifier.padding(start = 12.dp)
        )
    }
}

private fun formatNumber(v: Long): String = NumberFormat.getIntegerInstance(Locale.US).format(v)

private fun formatDuration(seconds: Long): String {
    if (seconds < 0) return "—"
    val d = seconds / 86400
    val h = (seconds % 86400) / 3600
    val m = (seconds % 3600) / 60
    return when {
        d > 0 -> "${d}天${h}小时"
        h > 0 -> "${h}小时${m}分"
        m > 0 -> "${m}分"
        else -> "${seconds}秒"
    }
}