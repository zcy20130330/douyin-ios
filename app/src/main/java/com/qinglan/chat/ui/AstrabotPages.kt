package com.qinglan.chat.ui

import android.content.Context
import androidx.compose.foundation.background
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.filled.ArrowBack
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenu
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Surface
import androidx.compose.material3.Switch
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.compose.ui.unit.sp
import com.qinglan.chat.data.AstrabotClient
import com.qinglan.chat.data.AstrabotException
import com.qinglan.chat.data.AstrabotOption
import com.qinglan.chat.data.AstrabotPlugin
import com.qinglan.chat.data.AstrabotSettings
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch
import kotlinx.coroutines.withContext

@Composable
private fun SubHeader(title: String, onBack: () -> Unit, action: (@Composable () -> Unit)? = null) {
    Row(
        Modifier.fillMaxWidth().padding(top = 4.dp, bottom = 8.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onBack, modifier = Modifier.size(40.dp)) {
            Icon(Icons.Filled.ArrowBack, contentDescription = "返回")
        }
        Spacer(Modifier.width(4.dp))
        Text(title, fontSize = 19.sp, fontWeight = FontWeight.SemiBold, modifier = Modifier.weight(1f))
        action?.invoke()
    }
}

private fun errText(e: Exception): String? = when (e) {
    is AstrabotException -> e.message
    else -> e.message ?: "操作失败"
}

@Composable
fun AstrabotConfigContent(
    context: Context,
    onBack: () -> Unit,
    onOpenPlugins: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var base by remember { mutableStateOf(AstrabotSettings.baseUrl(context)) }
    var key by remember { mutableStateOf(AstrabotSettings.apiKey(context)) }
    var username by remember { mutableStateOf(AstrabotSettings.username(context)) }
    var configId by remember { mutableStateOf(AstrabotSettings.configId(context)) }
    var personaId by remember { mutableStateOf(AstrabotSettings.personaId(context)) }
    var profiles by remember { mutableStateOf(AstrabotSettings.cachedOptions(context, "profiles")) }
    var personas by remember { mutableStateOf(AstrabotSettings.cachedOptions(context, "personas")) }
    var testing by remember { mutableStateOf(false) }
    var loadingOptions by remember { mutableStateOf(false) }
    var resultText by remember { mutableStateOf<String?>(null) }
    var resultOk by remember { mutableStateOf(true) }
    var profileMenu by remember { mutableStateOf(false) }
    var personaMenu by remember { mutableStateOf(false) }

    fun loadOptions(showResult: Boolean) {
        if (!AstrabotSettings.isConfigured(context)) {
            resultText = "请先填写服务地址和 API Key"
            resultOk = false
            return
        }
        loadingOptions = true
        scope.launch {
            try {
                val (p, ps) = withContext(Dispatchers.IO) {
                    val a = AstrabotClient.fetchConfigProfiles(context)
                    val b = AstrabotClient.fetchPersonas(context)
                    a to b
                }
                profiles = p
                personas = ps
                AstrabotSettings.saveOptions(context, "profiles", p)
                AstrabotSettings.saveOptions(context, "personas", ps)
                if (showResult) {
                    resultOk = true
                    resultText = "已读取 ${p.size} 个配置文件、${ps.size} 个人格"
                }
            } catch (e: Exception) {
                if (showResult) {
                    resultOk = false
                    resultText = errText(e) ?: "读取失败"
                }
            } finally {
                loadingOptions = false
            }
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth().heightIn(max = 740.dp).padding(bottom = 26.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 18.dp)
    ) {
        item { SubHeader("Astrabot 配置项", onBack) }

        item { SectionTitle("连接") }
        item {
            Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 12.dp)) {
                    OutlinedTextField(
                        value = base,
                        onValueChange = { base = it; AstrabotSettings.setBaseUrl(context, it) },
                        label = { Text("服务地址") },
                        placeholder = { Text("http://127.0.0.1:6185", fontSize = 13.sp) },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(8.dp))
                    OutlinedTextField(
                        value = key,
                        onValueChange = { key = it; AstrabotSettings.setApiKey(context, it) },
                        label = { Text("API Key") },
                        placeholder = { Text("abk_...", fontSize = 13.sp) },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(8.dp))
                    OutlinedTextField(
                        value = username,
                        onValueChange = { username = it; AstrabotSettings.setUsername(context, it) },
                        label = { Text("默认用户名") },
                        placeholder = { Text("qinglan", fontSize = 13.sp) },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(10.dp))
                    Button(
                        enabled = !testing,
                        onClick = {
                            testing = true
                            resultText = null
                            scope.launch {
                                try {
                                    val msg = withContext(Dispatchers.IO) { AstrabotClient.testConnection(context) }
                                    resultOk = true
                                    resultText = msg
                                    testing = false
                                    loadOptions(false)
                                } catch (e: Exception) {
                                    resultOk = false
                                    resultText = errText(e) ?: "连接失败"
                                    testing = false
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text(if (testing) "测试中…" else "测试连接") }
                    resultText?.let {
                        Spacer(Modifier.height(8.dp))
                        Text(
                            it,
                            fontSize = 13.sp,
                            color = if (resultOk) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error
                        )
                    }
                }
            }
        }

        item { SectionTitle("对话配置") }
        item {
            Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)) {
                    // 配置文件
                    Box(Modifier.fillMaxWidth()) {
                        Row(
                            Modifier.fillMaxWidth().clickable { profileMenu = true }.padding(vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("配置文件", fontSize = 14.5.sp)
                            Spacer(Modifier.weight(1f))
                            val cur = profiles.firstOrNull { it.id == configId }
                            Text(
                                cur?.name ?: if (configId.isBlank()) "默认配置" else configId,
                                fontSize = 13.5.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(start = 12.dp)
                            )
                            Text("  ›", fontSize = 15.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        DropdownMenu(expanded = profileMenu, onDismissRequest = { profileMenu = false }) {
                            DropdownMenuItem(text = { Text("默认配置") }, onClick = {
                                configId = ""; AstrabotSettings.setConfigId(context, ""); profileMenu = false
                            })
                            profiles.forEach { o ->
                                DropdownMenuItem(
                                    text = { Column { Text(o.name); if (o.detail.isNotBlank()) Text(o.detail, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) } },
                                    onClick = { configId = o.id; AstrabotSettings.setConfigId(context, o.id); profileMenu = false }
                                )
                            }
                        }
                    }
                    ChatRowDivider(startPadding = 0.dp)
                    Box(Modifier.fillMaxWidth()) {
                        Row(
                            Modifier.fillMaxWidth().clickable { personaMenu = true }.padding(vertical = 11.dp),
                            verticalAlignment = Alignment.CenterVertically
                        ) {
                            Text("人格", fontSize = 14.5.sp)
                            Spacer(Modifier.weight(1f))
                            val cur = personas.firstOrNull { it.id == personaId }
                            Text(
                                cur?.name ?: if (personaId.isBlank()) "默认人格" else personaId,
                                fontSize = 13.5.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.padding(start = 12.dp)
                            )
                            Text("  ›", fontSize = 15.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                        DropdownMenu(expanded = personaMenu, onDismissRequest = { personaMenu = false }) {
                            DropdownMenuItem(text = { Text("默认人格") }, onClick = {
                                personaId = ""; AstrabotSettings.setPersonaId(context, ""); personaMenu = false
                            })
                            personas.forEach { o ->
                                DropdownMenuItem(
                                    text = { Column { Text(o.name); if (o.detail.isNotBlank()) Text(o.detail, fontSize = 11.sp, color = MaterialTheme.colorScheme.onSurfaceVariant) } },
                                    onClick = { personaId = o.id; AstrabotSettings.setPersonaId(context, o.id); personaMenu = false }
                                )
                            }
                        }
                    }
                    if (loadingOptions) {
                        Row(Modifier.padding(vertical = 6.dp), verticalAlignment = Alignment.CenterVertically) {
                            CircularProgressIndicator(modifier = Modifier.size(15.dp), strokeWidth = 2.dp)
                            Spacer(Modifier.width(8.dp))
                            Text("正在读取配置文件与人格…", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                        }
                    } else if (!AstrabotSettings.isConfigured(context)) {
                        Text("请先在上方填写服务地址与 API Key", fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, modifier = Modifier.padding(vertical = 6.dp))
                    }
                    Spacer(Modifier.height(6.dp))
                    OutlinedButton(
                        enabled = !loadingOptions,
                        onClick = { loadOptions(true) },
                        modifier = Modifier.fillMaxWidth()
                    ) { Text("从 Astrabot 读取配置文件与人格") }
                    Spacer(Modifier.height(4.dp))
                }
            }
        }

        item { SectionTitle("当前状态") }
        item {
            Surface(shape = RoundedCornerShape(14.dp), color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.45f), modifier = Modifier.fillMaxWidth()) {
                Column(Modifier.fillMaxWidth().padding(horizontal = 14.dp, vertical = 8.dp)) {
                    SettingsValueRow("连接参数", if (AstrabotSettings.isConfigured(context)) "已配置" else "未配置")
                    SettingsValueRow("默认用户名", AstrabotSettings.username(context))
                    SettingsValueRow("配置文件", profiles.firstOrNull { it.id == configId }?.name ?: "默认配置")
                    SettingsValueRow("人格", personas.firstOrNull { it.id == personaId }?.name ?: "默认人格")
                    ChatRowDivider(startPadding = 0.dp)
                    Row(
                        Modifier.fillMaxWidth().clickable(onClick = onOpenPlugins).padding(vertical = 11.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Text("插件管理", fontSize = 15.sp, modifier = Modifier.weight(1f))
                        Text("›", fontSize = 20.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    }
                }
            }
        }
        item { Spacer(Modifier.height(8.dp)) }
    }
}

@Composable
fun AstrabotPluginsContent(
    context: Context,
    onBack: () -> Unit,
    onOpenConfig: () -> Unit
) {
    val scope = rememberCoroutineScope()
    var plugins by remember { mutableStateOf(AstrabotSettings.cachedPlugins(context)) }
    var loading by remember { mutableStateOf(false) }
    var errorMsg by remember { mutableStateOf<String?>(null) }
    var offline by remember { mutableStateOf(false) }
    var busyIds by remember { mutableStateOf(setOf<String>()) }
    var detail by remember { mutableStateOf<AstrabotPlugin?>(null) }
    var retryTick by remember { mutableStateOf(0) }

    fun load() {
        if (!AstrabotSettings.isConfigured(context)) {
            errorMsg = "请先配置服务地址和 API Key"
            offline = false
            return
        }
        loading = true
        scope.launch {
            try {
                val list = withContext(Dispatchers.IO) { AstrabotClient.fetchPlugins(context) }
                plugins = list
                AstrabotSettings.savePlugins(context, list)
                errorMsg = null
                offline = false
            } catch (e: Exception) {
                if (e is AstrabotException && e.offline) {
                    offline = true
                    errorMsg = e.message
                } else {
                    offline = false
                    errorMsg = null
                }
            } finally {
                loading = false
            }
        }
    }

    LaunchedEffect(Unit) {
        if (plugins.isEmpty()) load()
    }
    // 断网且没有缓存时自动重试：2s 起递增到 10s
    LaunchedEffect(offline, plugins.isEmpty()) {
        if (offline && plugins.isEmpty()) {
            var delayMs = 2000L
            while (offline && plugins.isEmpty()) {
                delay(delayMs)
                retryTick += 1
                load()
                delayMs = (delayMs + 2000L).coerceAtMost(10000L)
            }
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth().heightIn(max = 740.dp).padding(bottom = 26.dp),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(horizontal = 18.dp)
    ) {
        item {
            SubHeader("插件管理", onBack) {
                IconButton(onClick = { load() }, enabled = !loading) {
                    if (loading) CircularProgressIndicator(modifier = Modifier.size(18.dp), strokeWidth = 2.dp)
                    else Icon(Icons.Filled.Refresh, contentDescription = "刷新")
                }
            }
        }
        item {
            Text(
                "已安装 ${plugins.size} 个插件",
                fontSize = 12.5.sp,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(bottom = 8.dp)
            )
        }
        if (errorMsg != null && plugins.isEmpty()) {
            item {
                Column(
                    Modifier.fillMaxWidth().padding(vertical = 26.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Text(errorMsg ?: "连接失败", fontSize = 13.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant)
                    Spacer(Modifier.height(8.dp))
                    OutlinedButton(onClick = { retryTick += 1; load() }) { Text("重试") }
                }
            }
        }
        items(plugins, key = { it.id }) { p ->
            val busy = p.id in busyIds
            Surface(
                shape = RoundedCornerShape(14.dp),
                color = MaterialTheme.colorScheme.surfaceVariant.copy(alpha = 0.42f),
                modifier = Modifier.fillMaxWidth().padding(bottom = 8.dp)
            ) {
                Row(
                    Modifier.fillMaxWidth().clickable { detail = p }.padding(horizontal = 12.dp, vertical = 11.dp),
                    verticalAlignment = Alignment.CenterVertically
                ) {
                    Column(Modifier.weight(1f)) {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(p.name, fontWeight = FontWeight.SemiBold, fontSize = 15.sp, maxLines = 1, overflow = TextOverflow.Ellipsis, modifier = Modifier.weight(1f, fill = false))
                            if (p.version.isNotBlank()) {
                                Spacer(Modifier.width(6.dp))
                                Surface(shape = RoundedCornerShape(6.dp), color = MaterialTheme.colorScheme.primary.copy(alpha = 0.15f)) {
                                    Text(p.version, fontSize = 10.5.sp, color = MaterialTheme.colorScheme.primary, modifier = Modifier.padding(horizontal = 5.dp, vertical = 1.5.dp))
                                }
                            }
                        }
                        if (p.desc.isNotBlank()) {
                            Spacer(Modifier.height(3.dp))
                            Text(p.desc, fontSize = 12.5.sp, color = MaterialTheme.colorScheme.onSurfaceVariant, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        }
                        Spacer(Modifier.height(4.dp))
                        if (p.failed) {
                            Text(p.error ?: "加载失败", fontSize = 11.5.sp, color = MaterialTheme.colorScheme.error, maxLines = 2, overflow = TextOverflow.Ellipsis)
                        } else {
                            Text(
                                if (p.author.isNotBlank()) p.author else "—",
                                fontSize = 11.5.sp,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                        Row(Modifier.padding(top = 4.dp)) {
                            Text(
                                "重载",
                                fontSize = 12.sp,
                                fontWeight = FontWeight.Medium,
                                color = MaterialTheme.colorScheme.primary,
                                modifier = Modifier.clickable(enabled = !busy) {
                                    busyIds = busyIds + p.id
                                    scope.launch {
                                        try {
                                            withContext(Dispatchers.IO) { AstrabotClient.reloadPlugin(context, p.id) }
                                        } catch (_: Exception) {}
                                        busyIds = busyIds - p.id
                                        load()
                                    }
                                }.padding(vertical = 2.dp, horizontal = 2.dp)
                            )
                        }
                    }
                    Spacer(Modifier.width(8.dp))
                    if (busy) {
                        CircularProgressIndicator(modifier = Modifier.size(22.dp), strokeWidth = 2.dp)
                    } else {
                        Switch(
                            checked = p.enabled,
                            enabled = !p.failed,
                            onCheckedChange = { want ->
                                busyIds = busyIds + p.id
                                scope.launch {
                                    try {
                                        withContext(Dispatchers.IO) { AstrabotClient.setPluginEnabled(context, p.id, want) }
                                        plugins = plugins.map { if (it.id == p.id) it.copy(enabled = want) else it }
                                        AstrabotSettings.savePlugins(context, plugins)
                                    } catch (_: Exception) {
                                    } finally {
                                        busyIds = busyIds - p.id
                                    }
                                    load()
                                }
                            }
                        )
                    }
                }
            }
        }
        item { Spacer(Modifier.height(8.dp)) }
    }

    val d = detail
    if (d != null) {
        AlertDialog(
            onDismissRequest = { detail = null },
            title = { Text(d.name) },
            text = {
                Column {
                    Text("插件 ID：${d.id}", fontSize = 13.sp)
                    Text("版本：${d.version.ifBlank { "—" }}", fontSize = 13.sp)
                    Text("作者：${d.author.ifBlank { "—" }}", fontSize = 13.sp)
                    Text("状态：${if (d.failed) "加载失败" else if (d.enabled) "已启用" else "已禁用"}", fontSize = 13.sp)
                    if (d.desc.isNotBlank()) {
                        Spacer(Modifier.height(6.dp))
                        Text("简介：${d.desc}", fontSize = 13.sp)
                    }
                    if (d.failed && !d.error.isNullOrBlank()) {
                        Spacer(Modifier.height(6.dp))
                        Text("错误信息：${d.error}", fontSize = 13.sp, color = MaterialTheme.colorScheme.error)
                    }
                }
            },
            confirmButton = {
                TextButton(onClick = { detail = null }) { Text("关闭") }
            },
            dismissButton = {
                TextButton(onClick = {
                    val id = d.id
                    detail = null
                    busyIds = busyIds + id
                    scope.launch {
                        try {
                            withContext(Dispatchers.IO) { AstrabotClient.reloadPlugin(context, id) }
                        } catch (_: Exception) {}
                        busyIds = busyIds - id
                        load()
                    }
                }) { Text("重载插件") }
            }
        )
    }
}