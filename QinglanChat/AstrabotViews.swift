import SwiftUI

// MARK: - Astrabot 插件管理

struct AstrabotPluginsPage: View {
    @State private var plugins: [AstrabotPlugin]
    @State private var loading: Bool
    @State private var loadedOnce: Bool = false
    @State private var errorText: String? = nil
    @State private var busyIds: Set<String> = []
    @State private var detailPlugin: AstrabotPlugin? = nil

    init() {
        let cached = ClientCacheStore.read([AstrabotPlugin].self, "astrabot_plugins.json")
        _plugins = State(initialValue: cached ?? [])
        _loading = State(initialValue: cached == nil)
    }

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }

    var body: some View {
        List {
            if let errorText {
                Section {
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .foregroundStyle(.orange)
                        Text(errorText)
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 4)
                        Button("重试") { Task { await load() } }
                            .font(.footnote.weight(.semibold))
                    }
                }
            }

            if plugins.isEmpty && (loading || (!loadedOnce && errorText == nil)) {
                Section {
                    LoadingIndicator()
                        .frame(height: 180)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            } else if !plugins.isEmpty {
                Section {
                    ForEach(plugins) { plugin in
                        AstrabotPluginRow(
                            plugin: plugin,
                            busy: busyIds.contains(plugin.id),
                            onToggle: { enabled in Task { await toggle(plugin, to: enabled) } },
                            onReload: { Task { await reload(plugin) } },
                            onInfo: { detailPlugin = plugin }
                        )
                        .listRowBackground(Color(.secondarySystemGroupedBackground))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button {
                                Task { await reload(plugin) }
                            } label: {
                                Label("重载", systemImage: "arrow.clockwise")
                            }
                            .tint(Theme.brand)
                        }
                    }
                } header: {
                    Text("已安装 \(plugins.count) 个插件")
                }
            }
        }
        .listStyle(.insetGrouped)
        .qlScrollContentBackgroundHidden()
        .background(Theme.bg)
        .navigationTitle("插件管理")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                Button {
                    Task { await load() }
                } label: {
                    if loading && !plugins.isEmpty {
                        ProgressView()
                    } else {
                        Image(systemName: "arrow.clockwise")
                    }
                }
                .disabled(loading)
                .accessibilityLabel("刷新插件列表")
            }
        }
        .task { await autoLoad() }
        .sheet(item: $detailPlugin) { plugin in
            AstrabotPluginDetailSheet(plugin: plugin) {
                Task { await load() }
            }
        }
    }

    @MainActor
    private func autoLoad() async {
        await load()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && !loadedOnce && errorText == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await load()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    @MainActor
    private func load() async {
        if isDemoPreview {
            if plugins.isEmpty { plugins = AstrabotClient.demoPlugins }
            loadedOnce = true
            errorText = nil
            loading = false
            return
        }
        if plugins.isEmpty { loading = true }
        defer { loading = false }
        do {
            let fresh = try await AstrabotClient.shared.fetchPlugins()
            if fresh != plugins { plugins = fresh }
            ClientCacheStore.write(fresh, "astrabot_plugins.json")
            loadedOnce = true
            errorText = nil
        } catch {
            // 只有断网才显示失败；其他错误静默自动重试
            if plugins.isEmpty && error.isOfflineError { errorText = error.localizedDescription }
        }
    }

    @MainActor
    private func toggle(_ plugin: AstrabotPlugin, to enabled: Bool) async {
        guard let idx = plugins.firstIndex(where: { $0.id == plugin.id }) else { return }
        let old = plugins[idx].enabled
        guard old != enabled else { return }
        busyIds.insert(plugin.id)
        plugins[idx].enabled = enabled
        errorText = nil
        do {
            if isDemoPreview {
                try await Task.sleep(nanoseconds: 180_000_000)
            } else {
                try await AstrabotClient.shared.setPluginEnabled(pluginId: plugin.id, enabled: enabled)
            }
        } catch {
            if let i = plugins.firstIndex(where: { $0.id == plugin.id }) {
                plugins[i].enabled = old
            }
            if error.isOfflineError { errorText = "切换「\(plugin.name)」失败：\(error.localizedDescription)" }
        }
        busyIds.remove(plugin.id)
    }

    @MainActor
    private func reload(_ plugin: AstrabotPlugin) async {
        guard !busyIds.contains(plugin.id) else { return }
        busyIds.insert(plugin.id)
        errorText = nil
        defer { busyIds.remove(plugin.id) }
        do {
            if isDemoPreview {
                try await Task.sleep(nanoseconds: 180_000_000)
            } else {
                try await AstrabotClient.shared.reloadPlugin(pluginId: plugin.id)
            }
        } catch {
            if error.isOfflineError { errorText = "重载「\(plugin.name)」失败：\(error.localizedDescription)" }
        }
    }
}

private struct AstrabotPluginRow: View {
    let plugin: AstrabotPlugin
    let busy: Bool
    let onToggle: (Bool) -> Void
    let onReload: () -> Void
    let onInfo: () -> Void

    private var iconName: String {
        let key = (plugin.id + plugin.name).lowercased()
        if key.contains("video") || key.contains("视频") { return "play.rectangle.fill" }
        if key.contains("mc") || key.contains("server") || key.contains("mcsm") { return "server.rack" }
        if key.contains("weather") || key.contains("天气") { return "cloud.sun.fill" }
        if key.contains("music") || key.contains("点歌") { return "music.note" }
        if key.contains("guard") || key.contains("群管") { return "shield.lefthalf.filled" }
        return "puzzlepiece.extension.fill"
    }

    private var iconColor: Color {
        let key = (plugin.id + plugin.name).lowercased()
        if key.contains("video") || key.contains("视频") { return Color(red: 0.96, green: 0.36, blue: 0.42) }
        if key.contains("mc") || key.contains("server") { return Color(red: 0.20, green: 0.72, blue: 0.46) }
        if key.contains("weather") || key.contains("天气") { return Color(red: 0.99, green: 0.65, blue: 0.20) }
        if key.contains("music") || key.contains("点歌") { return Color(red: 0.62, green: 0.38, blue: 0.95) }
        if key.contains("guard") || key.contains("群管") { return Color(red: 0.20, green: 0.52, blue: 0.96) }
        return Theme.brand
    }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Button(action: onInfo) {
                HStack(alignment: .top, spacing: 12) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 11, style: .continuous)
                            .fill(iconColor.opacity(0.15))
                            .frame(width: 42, height: 42)
                        Image(systemName: iconName)
                            .font(.system(size: 19, weight: .semibold))
                            .foregroundStyle(iconColor)
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(plugin.name)
                                .font(.system(size: 16, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                            if !plugin.version.isEmpty {
                                Text(plugin.version)
                                    .font(.system(size: 11, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1.5)
                                    .background(Color.secondary.opacity(0.12), in: Capsule())
                            }
                        }
                        if !plugin.desc.isEmpty {
                            Text(plugin.desc)
                                .font(.system(size: 13))
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                        if plugin.failed {
                            Text(plugin.error.map { "加载失败：\($0)" } ?? "加载失败")
                                .font(.system(size: 12, weight: .medium))
                                .foregroundStyle(.red)
                                .lineLimit(2)
                        } else if !plugin.author.isEmpty {
                            Text(plugin.author)
                                .font(.system(size: 11.5))
                                .foregroundStyle(.tertiary)
                                .lineLimit(1)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if busy {
                ProgressView()
                    .frame(width: 51, height: 31)
            } else {
                Toggle("", isOn: Binding(get: { plugin.enabled }, set: { onToggle($0) }))
                    .labelsHidden()
                    .tint(Theme.brand)
                    .disabled(plugin.failed)
            }
        }
        .padding(.vertical, 4)
    }
}

private struct AstrabotPluginDetailSheet: View {
    @Environment(\.dismiss) private var dismiss
    let plugin: AstrabotPlugin
    let onChanged: () -> Void
    @State private var busy = false
    @State private var message: String? = nil

    var body: some View {
        QLNavigationStack {
            Form {
                Section("插件信息") {
                    QLabeledContent("名称", value: plugin.name)
                    QLabeledContent("插件 ID", value: plugin.id)
                    if !plugin.version.isEmpty { QLabeledContent("版本", value: plugin.version) }
                    if !plugin.author.isEmpty { QLabeledContent("作者", value: plugin.author) }
                    QLabeledContent("状态", value: plugin.failed ? "加载失败" : (plugin.enabled ? "已启用" : "已停用"))
                }
                if !plugin.desc.isEmpty {
                    Section("简介") {
                        Text(plugin.desc).font(.subheadline).foregroundStyle(.secondary)
                    }
                }
                if let err = plugin.error {
                    Section("错误信息") {
                        Text(err).font(.footnote).foregroundStyle(.red)
                    }
                }
                Section {
                    Button {
                        Task { await reload() }
                    } label: {
                        HStack(spacing: 8) {
                            if busy { ProgressView() }
                            Label("重载插件", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(busy)
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            }
            .navigationTitle("插件详情")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
        }
    }

    @MainActor
    private func reload() async {
        busy = true
        message = nil
        defer { busy = false }
        do {
            if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
                try await Task.sleep(nanoseconds: 180_000_000)
            } else {
                try await AstrabotClient.shared.reloadPlugin(pluginId: plugin.id)
            }
            message = "已重新加载插件"
            onChanged()
        } catch {
            if error.isOfflineError { message = "重载失败：\(error.localizedDescription)" }
        }
    }
}

// MARK: - Astrabot 配置项

private struct AstrabotOptionsCachePayload: Codable {
    let profiles: [AstrabotOption]
    let personas: [AstrabotOption]
}

struct AstrabotConfigPage: View {
    @EnvironmentObject var app: AppState
    @State private var testing = false
    @State private var testMessage: String? = nil
    @State private var profiles: [AstrabotOption]
    @State private var personas: [AstrabotOption]
    @State private var loadingOptions = false

    init() {
        let cached = ClientCacheStore.read(AstrabotOptionsCachePayload.self, "astrabot_options.json")
        _profiles = State(initialValue: cached?.profiles ?? [])
        _personas = State(initialValue: cached?.personas ?? [])
    }

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }

    private var baseBinding: Binding<String> {
        Binding(get: {
            let v = app.settings.astrabotBaseURL
            return v.isEmpty && isDemoPreview ? "http://localhost:6185" : v
        }, set: { app.settings.astrabotBaseURL = $0 })
    }

    private var keyBinding: Binding<String> {
        Binding(get: {
            let v = app.settings.astrabotAPIKey
            return v.isEmpty && isDemoPreview ? "abk_preview_only" : v
        }, set: { app.settings.astrabotAPIKey = $0 })
    }

    private var userBinding: Binding<String> {
        Binding(get: { app.settings.astrabotUsername }, set: { app.settings.astrabotUsername = $0 })
    }
    private var configIDBinding: Binding<String> {
        Binding(get: { app.settings.astrabotConfigID }, set: { app.settings.astrabotConfigID = $0 })
    }
    private var personaIDBinding: Binding<String> {
        Binding(get: { app.settings.astrabotPersonaID }, set: { app.settings.astrabotPersonaID = $0 })
    }

    var body: some View {
        Form {
            Section {
                TextField("服务地址", text: baseBinding, prompt: Text("http://127.0.0.1:6185"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .keyboardType(.URL)
                SecureField("API Key", text: keyBinding, prompt: Text("abk_..."))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                TextField("默认用户名", text: userBinding, prompt: Text("qinglan"))
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Button {
                    Task { await testConnection() }
                } label: {
                    HStack(spacing: 8) {
                        Label("测试连接", systemImage: "bolt.horizontal")
                        if testing { Spacer(); ProgressView() }
                    }
                }
                .disabled(testing)
                if let testMessage {
                    Text(testMessage)
                        .font(.footnote)
                        .foregroundStyle(testMessage.hasPrefix("连接成功") ? Theme.brand : Color.red)
                }
            } header: {
                Text("连接")
            }

            Section {
                Picker("配置文件", selection: configIDBinding) {
                    Text("默认配置").tag("")
                    if !app.settings.astrabotConfigID.isEmpty,
                       !profiles.contains(where: { $0.id == app.settings.astrabotConfigID }) {
                        Text(app.settings.astrabotConfigID).tag(app.settings.astrabotConfigID)
                    }
                    ForEach(profiles) { opt in
                        Text(opt.name).tag(opt.id)
                    }
                }
                Picker("人格", selection: personaIDBinding) {
                    Text("默认人格").tag("")
                    if !app.settings.astrabotPersonaID.isEmpty,
                       !personas.contains(where: { $0.id == app.settings.astrabotPersonaID }) {
                        Text(app.settings.astrabotPersonaID).tag(app.settings.astrabotPersonaID)
                    }
                    ForEach(personas) { opt in
                        Text(opt.name).tag(opt.id)
                    }
                }
                if loadingOptions && profiles.isEmpty && personas.isEmpty {
                    LoadingIndicator()
                        .frame(height: 100)
                } else if !isDemoPreview && profiles.isEmpty && personas.isEmpty {
                    Button {
                        Task { await loadOptions() }
                    } label: {
                        Label("从 Astrabot 读取配置文件与人格", systemImage: "arrow.down.circle")
                    }
                    .disabled(!app.settings.astrabotConfigured)
                }
            } header: {
                Text("对话配置")
            }

            Section("当前状态") {
                QLabeledContent("连接参数") {
                    Text((isDemoPreview || app.settings.astrabotConfigured) ? "已配置" : "未配置")
                        .foregroundStyle((isDemoPreview || app.settings.astrabotConfigured) ? Theme.brand : .secondary)
                }
                QLabeledContent("默认用户名") {
                    Text(app.settings.astrabotUsername.isEmpty ? "qinglan" : app.settings.astrabotUsername)
                        .foregroundStyle(.secondary)
                }
                QLabeledContent("配置文件") {
                    Text(selectedProfileName).foregroundStyle(.secondary)
                }
                QLabeledContent("人格") {
                    Text(selectedPersonaName).foregroundStyle(.secondary)
                }
                NavigationLink {
                    AstrabotPluginsPage()
                } label: {
                    Label("插件管理", systemImage: "puzzlepiece.extension.fill")
                }
            }
        }
        .qlScrollContentBackgroundHidden()
        .background(Theme.bg)
        .navigationTitle("Astrabot 配置项")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .task { await loadOptions() }
    }

    private var selectedProfileName: String {
        if app.settings.astrabotConfigID.isEmpty { return "默认配置" }
        return profiles.first(where: { $0.id == app.settings.astrabotConfigID })?.name ?? app.settings.astrabotConfigID
    }

    private var selectedPersonaName: String {
        if app.settings.astrabotPersonaID.isEmpty { return "默认人格" }
        return personas.first(where: { $0.id == app.settings.astrabotPersonaID })?.name ?? app.settings.astrabotPersonaID
    }

    @MainActor
    private func loadOptions() async {
        if isDemoPreview {
            profiles = AstrabotClient.demoConfigProfiles
            personas = AstrabotClient.demoPersonas
            if app.settings.astrabotConfigID.isEmpty { app.settings.astrabotConfigID = "default" }
            if app.settings.astrabotPersonaID.isEmpty { app.settings.astrabotPersonaID = "astra" }
            testMessage = "连接成功 · 读取到 2 个配置文件"
            return
        }
        guard app.settings.astrabotConfigured else { return }
        let hadCache = !profiles.isEmpty || !personas.isEmpty
        if !hadCache { loadingOptions = true }
        defer { loadingOptions = false }
        var changed = false
        if let p = try? await AstrabotClient.shared.fetchConfigProfiles(), p != profiles {
            profiles = p
            changed = true
        }
        if let h = try? await AstrabotClient.shared.fetchPersonas(), h != personas {
            personas = h
            changed = true
        }
        if changed || !hadCache {
            ClientCacheStore.write(AstrabotOptionsCachePayload(profiles: profiles, personas: personas),
                                   "astrabot_options.json")
        }
    }

    @MainActor
    private func testConnection() async {
        testing = true
        testMessage = nil
        defer { testing = false }
        if isDemoPreview {
            try? await Task.sleep(nanoseconds: 150_000_000)
            profiles = AstrabotClient.demoConfigProfiles
            personas = AstrabotClient.demoPersonas
            testMessage = "连接成功 · 读取到 2 个配置文件"
            return
        }
        do {
            testMessage = try await AstrabotClient.shared.testConnection()
            await loadOptions()
        } catch {
            testMessage = "连接失败：\(error.localizedDescription)"
        }
    }
}