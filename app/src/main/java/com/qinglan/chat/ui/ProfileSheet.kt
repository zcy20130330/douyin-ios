package com.qinglan.chat.ui

import android.widget.Toast
import androidx.activity.compose.BackHandler
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.statusBarsPadding
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.verticalScroll
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.KeyboardArrowRight
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.Close
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Extension
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material.icons.filled.VpnKey
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.ModalBottomSheet
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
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
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.AppConfig
import com.qinglan.chat.data.AstrabotSettings
import com.qinglan.chat.data.ChatViewModel
import com.qinglan.chat.data.ConsoleOverviewLite
import com.qinglan.chat.data.ConsoleProviderLite
import com.qinglan.chat.data.UiState
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext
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
    var page by remember { mutableStateOf(0) } // 0 主页，1 Astrabot 配置项，2 插件管理
    var subReturnPage by remember { mutableStateOf(0) }
    var editingProvider by remember { mutableStateOf<ConsoleProviderLite?>(null) }
    var providerKey by remember { mutableStateOf("") }
    var savingProvider by remember { mutableStateOf(false) }
    var providerMessage by remember { mutableStateOf<String?>(null) }
    var astraBase by remember { mutableStateOf(AstrabotSettings.baseUrl(context)) }
    var astraKey by remember { mutableStateOf(AstrabotSettings.apiKey(context)) }

    LaunchedEffect(Unit) {
        overview = vm.loadConsoleOverview()
    }

    BackHandler(enabled = page != 0) {
        page = if (page == 2) subReturnPage else 0
    }

    ModalBottomSheet(
        onDismissRequest = onDismiss,
        modifier = Modifier.statusBarsPadding(),
        sheetState = rememberModalBottomSheetState(skipPartiallyExpanded = true),
        dragHandle = null
    ) {
        if (page == 1) {
            AstrabotConfigContent(
                context = context,
                onBack = { page = 0 },
                onOpenPlugins = { subReturnPage = 1; page = 2 }
            )
        } else if (page == 2) {
            AstrabotPluginsContent(
                context = context,
                onBack = { page = subReturnPage },
                onOpenConfig = { subReturnPage = 0; page = 1 }
            )
        } else {
        LazyColumn(
            modifier = Modifier.fillMaxWidth().fillMaxHeight().padding(bottom = 26.dp),
            contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 18.dp)
        ) {
            item {
                val me = state.me
                Box(Modifier.fillMaxWidth()) {
                Column(
                    Modifier.fillMaxWidth().padding(vertical = 8.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Avatar(me?.avatar, me?.displayName ?: "QQ", 84.dp)
                    Spacer(Modifier.height(10.dp))
                    Text(me?.displayName ?: "QQ", fontWeight = FontWeight.SemiBold, fontSize = 20.sp, lineHeight = 23.sp)
                    Spacer(Modifier.height(3.dp))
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
                            lineHeight = 15.sp,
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
                IconButton(onClick = onDismiss, modifier = Modifier.align(Alignment.TopEnd)) {
                    Icon(Icons.Filled.Close, contentDescription = "关闭")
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
                if (c.providers.isNotEmpty()) {
                    item { SectionTitle("API Key 配置") }
                    item {
                        Card(
                            shape = MaterialTheme.shapes.large,
                            colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow),
                            modifier = Modifier.fillMaxWidth()
                        ) {
                            c.providers.forEachIndexed { index, p ->
                                ListItem(
                                    leadingContent = { Icon(Icons.Filled.VpnKey, contentDescription = null) },
                                    headlineContent = {
                                        Row(verticalAlignment = Alignment.CenterVertically) {
                                            Text(
                                                p.displayLabel,
                                                style = MaterialTheme.typography.titleMedium,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis,
                                                modifier = Modifier.weight(1f, fill = false)
                                            )
                                            if (p.enable == false) {
                                                Spacer(Modifier.width(8.dp))
                                                Surface(
                                                    shape = RoundedCornerShape(6.dp),
                                                    color = MaterialTheme.colorScheme.surfaceVariant
                                                ) {
                                                    Text(
                                                        "已禁用",
                                                        style = MaterialTheme.typography.labelSmall,
                                                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                                    )
                                                }
                                            }
                                        }
                                    },
                                    supportingContent = {
                                        Column {
                                            if (p.meta.isNotBlank()) {
                                                Text(
                                                    p.meta,
                                                    style = MaterialTheme.typography.bodySmall,
                                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                    maxLines = 1,
                                                    overflow = TextOverflow.Ellipsis
                                                )
                                            }
                                            Text(
                                                "当前 ${p.fieldLabel}：${p.keyMasked ?: "（未设置）"}",
                                                style = MaterialTheme.typography.bodySmall,
                                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                                maxLines = 1,
                                                overflow = TextOverflow.Ellipsis
                                            )
                                        }
                                    },
                                    trailingContent = {
                                        FilledTonalButton(
                                            onClick = {
                                                editingProvider = p
                                                providerKey = ""
                                                providerMessage = null
                                            }
                                        ) { Text("修改") }
                                    },
                                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent)
                                )
                                if (index < c.providers.lastIndex) {
                                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                                }
                            }
                        }
                    }
                }
            }

            item { SectionTitle("Astrabot 面板") }
            item {
                Card(
                    shape = MaterialTheme.shapes.large,
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow),
                    modifier = Modifier.fillMaxWidth()
                ) {
                    Column(Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 12.dp)) {
                        OutlinedTextField(
                            value = astraKey,
                            onValueChange = {
                                astraKey = it
                                AstrabotSettings.setApiKey(context, it)
                            },
                            label = { Text("API Key") },
                            placeholder = { Text("abk_...") },
                            singleLine = true,
                            visualTransformation = PasswordVisualTransformation(),
                            modifier = Modifier.fillMaxWidth()
                        )
                        Spacer(Modifier.height(12.dp))
                        OutlinedTextField(
                            value = astraBase,
                            onValueChange = {
                                astraBase = it
                                AstrabotSettings.setBaseUrl(context, it)
                            },
                            label = { Text("服务地址") },
                            placeholder = { Text("http://127.0.0.1:6185") },
                            singleLine = true,
                            keyboardOptions = androidx.compose.foundation.text.KeyboardOptions(keyboardType = KeyboardType.Uri),
                            modifier = Modifier.fillMaxWidth()
                        )
                    }
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    ListItem(
                        headlineContent = { Text("配置项", style = MaterialTheme.typography.bodyLarge) },
                        leadingContent = { Icon(Icons.Filled.Tune, contentDescription = null) },
                        trailingContent = { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null) },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                        modifier = Modifier.clickable { page = 1 }
                    )
                    ListItem(
                        headlineContent = { Text("插件管理", style = MaterialTheme.typography.bodyLarge) },
                        leadingContent = { Icon(Icons.Filled.Extension, contentDescription = null) },
                        trailingContent = { Icon(Icons.AutoMirrored.Filled.KeyboardArrowRight, contentDescription = null) },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                        modifier = Modifier.clickable { subReturnPage = 0; page = 2 }
                    )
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

    val ep = editingProvider
    if (ep != null) {
        AlertDialog(
            onDismissRequest = { if (!savingProvider) editingProvider = null },
            title = { Text("修改 ${ep.displayLabel}", style = MaterialTheme.typography.headlineSmall) },
            text = {
                Column(
                    verticalArrangement = Arrangement.spacedBy(6.dp),
                    modifier = Modifier.verticalScroll(rememberScrollState())
                ) {
                    DialogField("配置项", ep.displayLabel)
                    if (!ep.type.isNullOrBlank()) DialogField("类型", ep.type)
                    if (!ep.model.isNullOrBlank()) DialogField("模型", ep.model)
                    if (!ep.apiBase.isNullOrBlank()) DialogField("API 地址", ep.apiBase)
                    DialogField("字段", ep.field ?: "key")
                    DialogField("当前 Key", ep.keyMasked ?: "（未设置）")
                    Spacer(Modifier.height(6.dp))
                    OutlinedTextField(
                        value = providerKey,
                        onValueChange = { providerKey = it },
                        label = { Text("新的 ${ep.fieldLabel}") },
                        placeholder = { Text(ep.keyMasked ?: "输入新的 Key") },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        modifier = Modifier.fillMaxWidth()
                    )
                    providerMessage?.let {
                        Spacer(Modifier.height(4.dp))
                        val ok = it.startsWith("已更新")
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            Icon(
                                imageVector = if (ok) Icons.Filled.CheckCircle else Icons.Filled.ErrorOutline,
                                contentDescription = null,
                                tint = if (ok) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error,
                                modifier = Modifier.width(18.dp).height(18.dp)
                            )
                            Text(
                                it,
                                style = MaterialTheme.typography.bodySmall,
                                color = if (ok) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error
                            )
                        }
                    }
                }
            },
            confirmButton = {
                TextButton(
                    enabled = !savingProvider && providerKey.isNotBlank(),
                    onClick = {
                        val k = providerKey.trim()
                        savingProvider = true
                        providerMessage = null
                        scope.launch {
                            val res = vm.updateProviderKey(ep.target, k)
                            savingProvider = false
                            if (res != null) {
                                val msg = buildString {
                                    append("已更新 ${res.keyMasked ?: ep.displayLabel}")
                                    if (res.restarted == true) append("，并重启 AstrBot")
                                    if (!res.restartMessage.isNullOrBlank()) append("：${res.restartMessage}")
                                }
                                providerMessage = msg
                                providerKey = ""
                                overview = vm.loadConsoleOverview()
                            } else {
                                providerMessage = "更新失败，请检查 Key 或稍后重试"
                            }
                        }
                    }
                ) { Text(if (savingProvider) "保存中…" else "保存") }
            },
            dismissButton = { TextButton(enabled = !savingProvider, onClick = { editingProvider = null }) { Text(if (providerMessage != null) "完成" else "取消") } }
        )
    }
}

@Composable
private fun DialogField(label: String, value: String) {
    Column {
        Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, style = MaterialTheme.typography.bodyMedium)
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