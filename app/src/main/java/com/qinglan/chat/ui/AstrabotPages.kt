package com.qinglan.chat.ui

import android.content.Context
import androidx.compose.foundation.clickable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.ColumnScope
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.RowScope
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.heightIn
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.automirrored.filled.ArrowBack
import androidx.compose.material.icons.filled.CheckCircle
import androidx.compose.material.icons.filled.CloudOff
import androidx.compose.material.icons.filled.ErrorOutline
import androidx.compose.material.icons.filled.Extension
import androidx.compose.material.icons.filled.Refresh
import androidx.compose.material.icons.filled.Tune
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.Card
import androidx.compose.material3.CardDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.DropdownMenuItem
import androidx.compose.material3.ElevatedCard
import androidx.compose.material3.ExperimentalMaterial3Api
import androidx.compose.material3.ExposedDropdownMenuBox
import androidx.compose.material3.ExposedDropdownMenuDefaults
import androidx.compose.material3.FilledTonalButton
import androidx.compose.material3.HorizontalDivider
import androidx.compose.material3.Icon
import androidx.compose.material3.IconButton
import androidx.compose.material3.ListItem
import androidx.compose.material3.ListItemDefaults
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
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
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
private fun SheetPageHeader(
    title: String,
    onBack: () -> Unit,
    actions: @Composable RowScope.() -> Unit = {}
) {
    Row(
        modifier = Modifier.fillMaxWidth().height(56.dp),
        verticalAlignment = Alignment.CenterVertically
    ) {
        IconButton(onClick = onBack) {
            Icon(Icons.AutoMirrored.Filled.ArrowBack, contentDescription = "返回")
        }
        Text(
            text = title,
            style = MaterialTheme.typography.titleLarge,
            modifier = Modifier.weight(1f)
        )
        actions()
    }
}

@Composable
private fun SectionCard(content: @Composable ColumnScope.() -> Unit) {
    Card(
        modifier = Modifier.fillMaxWidth(),
        shape = MaterialTheme.shapes.large,
        colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)
    ) {
        Column(
            modifier = Modifier.fillMaxWidth().padding(16.dp),
            content = content
        )
    }
}

@Composable
private fun StatusRow(ok: Boolean, message: String) {
    Row(
        verticalAlignment = Alignment.CenterVertically,
        horizontalArrangement = Arrangement.spacedBy(8.dp)
    ) {
        Icon(
            imageVector = if (ok) Icons.Filled.CheckCircle else Icons.Filled.ErrorOutline,
            contentDescription = null,
            tint = if (ok) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error,
            modifier = Modifier.size(18.dp)
        )
        Text(
            text = message,
            style = MaterialTheme.typography.bodyMedium,
            color = if (ok) MaterialTheme.colorScheme.primary else MaterialTheme.colorScheme.error
        )
    }
}

private fun errText(e: Exception): String = when (e) {
    is AstrabotException -> e.message ?: "操作失败"
    else -> e.message ?: "操作失败"
}

@OptIn(ExperimentalMaterial3Api::class)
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
    var profileExpanded by remember { mutableStateOf(false) }
    var personaExpanded by remember { mutableStateOf(false) }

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
                    resultText = errText(e)
                }
            } finally {
                loadingOptions = false
            }
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth().fillMaxHeight(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)
    ) {
        item {
            SheetPageHeader("Astrabot 配置项", onBack)
        }

        item {
            Text(
                "连接",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 8.dp, bottom = 8.dp)
            )
        }
        item {
            Column(Modifier.padding(horizontal = 16.dp)) {
                SectionCard {
                    OutlinedTextField(
                        value = base,
                        onValueChange = { base = it; AstrabotSettings.setBaseUrl(context, it) },
                        label = { Text("服务地址") },
                        placeholder = { Text("http://127.0.0.1:6185") },
                        singleLine = true,
                        keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Uri),
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(12.dp))
                    OutlinedTextField(
                        value = key,
                        onValueChange = { key = it; AstrabotSettings.setApiKey(context, it) },
                        label = { Text("API Key") },
                        placeholder = { Text("abk_...") },
                        singleLine = true,
                        visualTransformation = PasswordVisualTransformation(),
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(12.dp))
                    OutlinedTextField(
                        value = username,
                        onValueChange = { username = it; AstrabotSettings.setUsername(context, it) },
                        label = { Text("默认用户名") },
                        placeholder = { Text("qinglan") },
                        singleLine = true,
                        modifier = Modifier.fillMaxWidth()
                    )
                    Spacer(Modifier.height(16.dp))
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
                                    resultText = errText(e)
                                    testing = false
                                }
                            }
                        },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        if (testing) {
                            CircularProgressIndicator(
                                modifier = Modifier.size(18.dp),
                                strokeWidth = 2.dp,
                                color = MaterialTheme.colorScheme.onPrimary
                            )
                            Spacer(Modifier.size(8.dp))
                        }
                        Text(if (testing) "测试中…" else "测试连接")
                    }
                    resultText?.let {
                        Spacer(Modifier.height(12.dp))
                        StatusRow(ok = resultOk, message = it)
                    }
                }
            }
        }

        item {
            Text(
                "对话配置",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 16.dp, bottom = 8.dp)
            )
        }
        item {
            Column(Modifier.padding(horizontal = 16.dp)) {
                SectionCard {
                    // 配置文件下拉
                    ExposedDropdownMenuBox(
                        expanded = profileExpanded,
                        onExpandedChange = { profileExpanded = it }
                    ) {
                        OutlinedTextField(
                            value = profiles.firstOrNull { it.id == configId }?.name
                                ?: if (configId.isBlank()) "默认配置" else configId,
                            onValueChange = {},
                            readOnly = true,
                            label = { Text("配置文件") },
                            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = profileExpanded) },
                            modifier = Modifier.fillMaxWidth()
                                .menuAnchor(androidx.compose.material3.MenuAnchorType.PrimaryNotEditable, enabled = true)
                        )
                        ExposedDropdownMenu(
                            expanded = profileExpanded,
                            onDismissRequest = { profileExpanded = false }
                        ) {
                            DropdownMenuItem(
                                text = { Text("默认配置") },
                                onClick = {
                                    configId = ""
                                    AstrabotSettings.setConfigId(context, "")
                                    profileExpanded = false
                                }
                            )
                            profiles.forEach { o ->
                                OptionMenuItem(o) {
                                    configId = o.id
                                    AstrabotSettings.setConfigId(context, o.id)
                                    profileExpanded = false
                                }
                            }
                        }
                    }
                    Spacer(Modifier.height(12.dp))
                    // 人格下拉
                    ExposedDropdownMenuBox(
                        expanded = personaExpanded,
                        onExpandedChange = { personaExpanded = it }
                    ) {
                        OutlinedTextField(
                            value = personas.firstOrNull { it.id == personaId }?.name
                                ?: if (personaId.isBlank()) "默认人格" else personaId,
                            onValueChange = {},
                            readOnly = true,
                            label = { Text("人格") },
                            trailingIcon = { ExposedDropdownMenuDefaults.TrailingIcon(expanded = personaExpanded) },
                            modifier = Modifier.fillMaxWidth()
                                .menuAnchor(androidx.compose.material3.MenuAnchorType.PrimaryNotEditable, enabled = true)
                        )
                        ExposedDropdownMenu(
                            expanded = personaExpanded,
                            onDismissRequest = { personaExpanded = false }
                        ) {
                            DropdownMenuItem(
                                text = { Text("默认人格") },
                                onClick = {
                                    personaId = ""
                                    AstrabotSettings.setPersonaId(context, "")
                                    personaExpanded = false
                                }
                            )
                            personas.forEach { o ->
                                OptionMenuItem(o) {
                                    personaId = o.id
                                    AstrabotSettings.setPersonaId(context, o.id)
                                    personaExpanded = false
                                }
                            }
                        }
                    }
                    if (loadingOptions) {
                        Spacer(Modifier.height(12.dp))
                        Row(
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(8.dp)
                        ) {
                            CircularProgressIndicator(modifier = Modifier.size(16.dp), strokeWidth = 2.dp)
                            Text(
                                "正在读取配置文件与人格…",
                                style = MaterialTheme.typography.bodySmall,
                                color = MaterialTheme.colorScheme.onSurfaceVariant
                            )
                        }
                    } else if (!AstrabotSettings.isConfigured(context)) {
                        Spacer(Modifier.height(8.dp))
                        Text(
                            "请先在上方填写服务地址与 API Key",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant
                        )
                    }
                    Spacer(Modifier.height(16.dp))
                    OutlinedButton(
                        enabled = !loadingOptions,
                        onClick = { loadOptions(true) },
                        modifier = Modifier.fillMaxWidth()
                    ) {
                        Icon(Icons.Filled.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.size(8.dp))
                        Text("从 Astrabot 读取配置文件与人格")
                    }
                }
            }
        }

        item {
            Text(
                "当前状态",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.primary,
                modifier = Modifier.padding(start = 16.dp, top = 16.dp, bottom = 8.dp)
            )
        }
        item {
            Column(Modifier.padding(horizontal = 16.dp)) {
                Card(
                    modifier = Modifier.fillMaxWidth(),
                    shape = MaterialTheme.shapes.large,
                    colors = CardDefaults.cardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)
                ) {
                    StateRow("连接参数", if (AstrabotSettings.isConfigured(context)) "已配置" else "未配置")
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    StateRow("默认用户名", AstrabotSettings.username(context))
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    StateRow("配置文件", profiles.firstOrNull { it.id == configId }?.name ?: "默认配置")
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    StateRow("人格", personas.firstOrNull { it.id == personaId }?.name ?: "默认人格")
                    HorizontalDivider(Modifier.padding(horizontal = 16.dp))
                    ListItem(
                        headlineContent = { Text("插件管理", style = MaterialTheme.typography.bodyLarge) },
                        leadingContent = { Icon(Icons.Filled.Extension, contentDescription = null) },
                        trailingContent = { Icon(Icons.Filled.Tune, contentDescription = null) },
                        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                        modifier = Modifier.clickable(onClick = onOpenPlugins)
                    )
                }
            }
        }
    }
}

@Composable
private fun OptionMenuItem(option: AstrabotOption, onClick: () -> Unit) {
    DropdownMenuItem(
        text = {
            Column {
                Text(option.name, style = MaterialTheme.typography.bodyLarge)
                if (option.detail.isNotBlank()) {
                    Text(
                        option.detail,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis
                    )
                }
            }
        },
        onClick = onClick
    )
}

@Composable
private fun StateRow(label: String, value: String) {
    ListItem(
        headlineContent = { Text(label, style = MaterialTheme.typography.bodyLarge) },
        trailingContent = {
            Text(
                value,
                style = MaterialTheme.typography.bodyMedium,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis
            )
        },
        colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent)
    )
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
                load()
                delayMs = (delayMs + 2000L).coerceAtMost(10000L)
            }
        }
    }

    LazyColumn(
        modifier = Modifier.fillMaxWidth().fillMaxHeight(),
        contentPadding = androidx.compose.foundation.layout.PaddingValues(bottom = 24.dp)
    ) {
        item {
            SheetPageHeader("插件管理", onBack) {
                IconButton(onClick = { load() }, enabled = !loading) {
                    if (loading) {
                        CircularProgressIndicator(modifier = Modifier.size(20.dp), strokeWidth = 2.dp)
                    } else {
                        Icon(Icons.Filled.Refresh, contentDescription = "刷新")
                    }
                }
            }
        }
        item {
            Text(
                "已安装 ${plugins.size} 个插件",
                style = MaterialTheme.typography.labelLarge,
                color = MaterialTheme.colorScheme.onSurfaceVariant,
                modifier = Modifier.padding(start = 16.dp, end = 16.dp, top = 4.dp, bottom = 8.dp)
            )
        }
        if (errorMsg != null && plugins.isEmpty()) {
            item {
                Column(
                    modifier = Modifier.fillMaxWidth().padding(horizontal = 24.dp, vertical = 40.dp),
                    horizontalAlignment = Alignment.CenterHorizontally
                ) {
                    Icon(
                        Icons.Filled.CloudOff,
                        contentDescription = null,
                        tint = MaterialTheme.colorScheme.onSurfaceVariant,
                        modifier = Modifier.size(40.dp)
                    )
                    Spacer(Modifier.height(12.dp))
                    Text(
                        errorMsg ?: "连接失败",
                        style = MaterialTheme.typography.bodyMedium,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center
                    )
                    Spacer(Modifier.height(16.dp))
                    FilledTonalButton(onClick = { load() }) {
                        Icon(Icons.Filled.Refresh, contentDescription = null, modifier = Modifier.size(18.dp))
                        Spacer(Modifier.size(8.dp))
                        Text("重试")
                    }
                }
            }
        }
        items(plugins, key = { it.id }) { p ->
            val busy = p.id in busyIds
            ElevatedCard(
                modifier = Modifier.fillMaxWidth().padding(horizontal = 16.dp, vertical = 4.dp),
                shape = MaterialTheme.shapes.large,
                colors = CardDefaults.elevatedCardColors(containerColor = MaterialTheme.colorScheme.surfaceContainerLow)
            ) {
                ListItem(
                    headlineContent = {
                        Row(verticalAlignment = Alignment.CenterVertically) {
                            Text(
                                p.name,
                                style = MaterialTheme.typography.titleMedium,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                modifier = Modifier.weight(1f, fill = false)
                            )
                            if (p.version.isNotBlank()) {
                                Spacer(Modifier.size(8.dp))
                                Surface(
                                    shape = RoundedCornerShape(6.dp),
                                    color = MaterialTheme.colorScheme.secondaryContainer
                                ) {
                                    Text(
                                        p.version,
                                        style = MaterialTheme.typography.labelSmall,
                                        color = MaterialTheme.colorScheme.onSecondaryContainer,
                                        modifier = Modifier.padding(horizontal = 6.dp, vertical = 2.dp)
                                    )
                                }
                            }
                        }
                    },
                    supportingContent = {
                        Column {
                            if (p.desc.isNotBlank()) {
                                Text(
                                    p.desc,
                                    style = MaterialTheme.typography.bodyMedium,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            }
                            if (p.failed) {
                                Text(
                                    p.error ?: "加载失败",
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.error,
                                    maxLines = 2,
                                    overflow = TextOverflow.Ellipsis
                                )
                            } else if (p.author.isNotBlank()) {
                                Text(
                                    p.author,
                                    style = MaterialTheme.typography.bodySmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant
                                )
                            }
                        }
                    },
                    leadingContent = {
                        Icon(
                            imageVector = if (p.failed) Icons.Filled.ErrorOutline else Icons.Filled.Extension,
                            contentDescription = null,
                            tint = if (p.failed) MaterialTheme.colorScheme.error else MaterialTheme.colorScheme.primary
                        )
                    },
                    trailingContent = {
                        if (busy) {
                            CircularProgressIndicator(modifier = Modifier.size(24.dp), strokeWidth = 2.dp)
                        } else {
                            Row(verticalAlignment = Alignment.CenterVertically) {
                                IconButton(
                                    onClick = {
                                        busyIds = busyIds + p.id
                                        scope.launch {
                                            try {
                                                withContext(Dispatchers.IO) { AstrabotClient.reloadPlugin(context, p.id) }
                                            } catch (_: Exception) {
                                            } finally {
                                                busyIds = busyIds - p.id
                                            }
                                            load()
                                        }
                                    }
                                ) {
                                    Icon(Icons.Filled.Refresh, contentDescription = "重载插件")
                                }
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
                    },
                    colors = ListItemDefaults.colors(containerColor = androidx.compose.ui.graphics.Color.Transparent),
                    modifier = Modifier.clickable { detail = p }
                )
            }
        }
    }

    val d = detail
    if (d != null) {
        AlertDialog(
            onDismissRequest = { detail = null },
            title = { Text(d.name, style = MaterialTheme.typography.headlineSmall) },
            text = {
                Column(verticalArrangement = Arrangement.spacedBy(6.dp)) {
                    DialogProperty("插件 ID", d.id)
                    DialogProperty("版本", d.version.ifBlank { "—" })
                    DialogProperty("作者", d.author.ifBlank { "—" })
                    DialogProperty(
                        "状态",
                        when {
                            d.failed -> "加载失败"
                            d.enabled -> "已启用"
                            else -> "已禁用"
                        }
                    )
                    if (d.desc.isNotBlank()) DialogProperty("简介", d.desc)
                    if (d.failed && !d.error.isNullOrBlank()) {
                        Text("错误信息", style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.error)
                        Text(d.error, style = MaterialTheme.typography.bodyMedium, color = MaterialTheme.colorScheme.error)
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
                        } catch (_: Exception) {
                        } finally {
                            busyIds = busyIds - id
                        }
                        load()
                    }
                }) { Text("重载插件") }
            }
        )
    }
}

@Composable
private fun DialogProperty(label: String, value: String) {
    Column {
        Text(label, style = MaterialTheme.typography.labelMedium, color = MaterialTheme.colorScheme.onSurfaceVariant)
        Text(value, style = MaterialTheme.typography.bodyMedium)
    }
}