import SwiftUI
import UniformTypeIdentifiers

// MARK: - 个人主页（含设置）

private struct ConsoleCachePayload: Codable {
    let overview: ConsoleOverview
    let updatedAt: Date
}

struct ProfileView: View {
    @EnvironmentObject var app: AppState
    @State private var console: ConsoleOverview? = nil
    @State private var consoleLoading = false
    @State private var consoleError: String? = nil
    @State private var consoleUpdatedAt: Date? = nil
    @State private var editingProvider: ConsoleProvider? = nil
    @State private var toast: String? = nil

    init() {
        if let cached = ClientCacheStore.read(ConsoleCachePayload.self, "console_overview.json") {
            _console = State(initialValue: cached.overview)
            _consoleUpdatedAt = State(initialValue: cached.updatedAt)
            _consoleLoading = State(initialValue: false)
        } else {
            _consoleLoading = State(initialValue: true)
        }
    }

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }
    private var astrabotBaseBinding: Binding<String> {
        Binding(get: {
            let v = app.settings.astrabotBaseURL
            return v.isEmpty && isDemoPreview ? "http://localhost:6185" : v
        }, set: { app.settings.astrabotBaseURL = $0 })
    }
    private var astrabotKeyBinding: Binding<String> {
        Binding(get: {
            let v = app.settings.astrabotAPIKey
            return v.isEmpty && isDemoPreview ? "abk_preview_only" : v
        }, set: { app.settings.astrabotAPIKey = $0 })
    }

    var body: some View {
        QLNavigationStack {
            List {
                profileSection
                consoleSection
                if let c = console {
                    tokenSection(c)
                    messageSection(c)
                    if !c.providers.isEmpty { providerSection(c) }
                }
                astrabotSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("个人主页")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .task { await loadConsoleIfNeeded() }
            .sheet(item: $editingProvider) { provider in
                ConsoleProviderKeySheet(provider: provider) { message in
                    withAnimation { toast = message }
                    Task { await loadConsole() }
                }
                .sheetDismissScope()
            }
        }
    }

    // MARK: 头部资料

    private var profileSection: some View {
        Section {
            VStack(spacing: 10) {
                AvatarView(urlString: app.me?.avatar, size: 84)
                Text(app.me?.nickname?.isEmpty == false ? (app.me?.nickname ?? "我") : "QQ")
                    .font(.title3.weight(.semibold))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Circle()
                        .fill(app.socketConnected ? Color.green : Color.orange)
                        .frame(width: 7, height: 7)
                    Text(app.socketConnected ? (app.onlineClients > 1 ? "在线 · 同时 \(app.onlineClients) 台设备" : "在线") : "离线")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if app.socketConnected && !app.onlineClientDevices.isEmpty {
                    Text(app.onlineClientDevices.joined(separator: " · "))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .lineLimit(3)
                        .padding(.horizontal, 12)
                }
                if let uid = app.me?.userId {
                    Text(verbatim: "QQ \(uid)")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .listRowBackground(Color.clear)
        }
    }

    // MARK: 控制台概览

    private var consoleSection: some View {
        Section {
            if let c = console {
                HStack(spacing: 12) {
                    Circle()
                        .fill(c.bot.online == true ? Color.green : Color.orange)
                        .frame(width: 10, height: 10)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(c.bot.online == true ? "机器人在线" : "机器人离线")
                            .font(.system(size: 16, weight: .semibold))
                        Text(verbatim: "QQ \(c.bot.userId ?? 0) · \(c.bot.nickname ?? "—") · OneBot \(c.bot.onebotOk == true ? "正常" : "异常")")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 6)
                }
                consoleInfoRow("AstrBot 服务",
                               value: "\(c.bot.astrbot.state ?? "unknown") · \(self.duration(c.bot.astrbot.uptimeS))",
                               detail: "内存 \(self.memoryText(c.bot.astrbot.memoryMb)) · PID \(c.bot.astrbot.pid.map(String.init) ?? "—")")
                consoleInfoRow("SnowLuma 容器",
                               value: c.bot.astrbot.snowluma?.status ?? "unknown",
                               detail: nil)
                consoleInfoRow("客户端网关",
                               value: "运行 \(self.duration(c.bot.gateway.uptimeS)) · WS \(c.bot.gateway.wsClients ?? 0)",
                               detail: "最新消息序号 \(c.bot.gateway.latestSeq ?? 0) · 上游 \(c.bot.gateway.upstreamConnected == true ? "已连接" : "断开")")
                consoleInfoRow("群缓存与归档",
                               value: "\(c.messages.gatewayGroups ?? 0) 个群 · \(self.num(c.messages.gatewayTotal)) 条消息",
                               detail: "今日新增 \(self.num(c.messages.gatewayToday)) 条 · 客户端发出 \(self.num(c.messages.gatewayApiSent)) 条")
            } else if let e = consoleError {
                Button {
                    Task { await loadConsole() }
                } label: {
                    Label("读取控制台失败，点击重试", systemImage: "arrow.clockwise")
                }
                Text(e).font(.footnote).foregroundStyle(.secondary)
            } else {
                // 非断网失败不显示错误，后台持续静默重试
                LoadingIndicator()
                    .frame(height: 170)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            }
        } header: {
            HStack {
                Text("控制台")
                Spacer()
                if let t = consoleUpdatedAt {
                    Text("更新于 \(t.formatted(date: .omitted, time: .shortened))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .textCase(nil)
                }
            }
        }
    }

    private func consoleInfoRow(_ title: String, value: String, detail: String?) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(title)
            Spacer(minLength: 10)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value)
                    .font(.subheadline.weight(.medium))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                if let detail, !detail.isEmpty {
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }

    // MARK: Token 消耗

    private func tokenSection(_ c: ConsoleOverview) -> some View {
        Section {
            if let today = c.tokens.today {
                consoleInfoRow("今日 Token", value: self.num(today.total),
                               detail: "调用 \(self.num(today.calls)) 次")
                consoleInfoRow("今日输入", value: self.num(today.input),
                               detail: "未缓存 \(self.num(today.inputUncached)) · 缓存 \(self.num(today.inputCached))")
                consoleInfoRow("今日输出", value: self.num(today.output), detail: nil)
            }
            if let total = c.tokens.total {
                consoleInfoRow("累计 Token", value: self.num(total.total),
                               detail: "调用 \(self.num(total.calls)) 次")
                consoleInfoRow("累计输入 / 输出", value: "\(self.num(total.input)) / \(self.num(total.output))",
                               detail: "缓存命中 \(self.num(total.inputCached))")
            }
            if let days = c.tokens.last7, !days.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("最近 7 天")
                        .font(.subheadline.weight(.semibold))
                    ForEach(days.reversed()) { day in
                        HStack(spacing: 10) {
                            Text(day.date)
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text("\(self.num(day.total))")
                                .font(.caption.weight(.medium).monospacedDigit())
                            Text("· \(self.num(day.calls)) 次")
                                .font(.caption2.monospacedDigit())
                                .foregroundStyle(.secondary)
                                .frame(width: 54, alignment: .trailing)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            Text("Token 消耗")
        }
    }

    // MARK: 消息统计

    private func messageSection(_ c: ConsoleOverview) -> some View {
        let m = c.messages
        return Section {
            consoleInfoRow("今日回复消息", value: "\(self.num(m.repliesBotToday)) 条",
                           detail: "累计 \(self.num(m.repliesBotTotal)) 条")
            consoleInfoRow("今日模型调用", value: "\(self.num(m.llmCompletedToday)) 次",
                           detail: "累计 \(self.num(m.llmCompletedTotal)) 次 · 异常 \(self.num(m.llmErrorTotal)) 次")
            consoleInfoRow("今日接收消息", value: "\(self.num(m.incomingPlatformToday)) 条",
                           detail: "累计 \(self.num(m.incomingPlatformTotal)) 条")
            consoleInfoRow("网关归档消息", value: "\(self.num(m.gatewayTotal)) 条",
                           detail: "今日 \(self.num(m.gatewayToday)) 条 · 最新序号 \(m.latestSeq ?? 0)")
        } header: {
            Text("消息统计")
        }
    }

    // MARK: API Key 配置

    private func providerSection(_ c: ConsoleOverview) -> some View {
        Section {
            ForEach(c.providers) { p in
                    Button {
                        editingProvider = p
                    } label: {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 3) {
                                HStack(spacing: 6) {
                                    Text(p.displayLabel)
                                        .font(.system(size: 15.5, weight: .semibold))
                                        .foregroundStyle(.primary)
                                    if p.enable == false {
                                        Text("已禁用")
                                            .font(.caption2.weight(.medium))
                                            .foregroundStyle(.secondary)
                                            .padding(.horizontal, 5)
                                            .padding(.vertical, 1.5)
                                            .background(Color(.tertiarySystemFill), in: RoundedRectangle(cornerRadius: 4))
                                    }
                                }
                                Text(self.providerMeta(p))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Text("当前 \(p.fieldLabel)：\(p.keyMasked ?? "（未设置）")")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            Text("修改")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.primary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Color(.tertiarySystemFill), in: Capsule())
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
            }
        } header: {
            Text("API Key 配置")
        }
    }

    // MARK: Astrabot 面板接口

    private var astrabotSection: some View {
        Section {
            SecureField("API Key", text: astrabotKeyBinding, prompt: Text("abk_..."))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
            TextField("服务地址", text: astrabotBaseBinding, prompt: Text("http://127.0.0.1:6185"))
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
                .keyboardType(.URL)
            NavigationLink {
                AstrabotConfigPage()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "slider.horizontal.3")
                        .foregroundStyle(Theme.brand)
                        .frame(width: 24)
                    Text("配置项")
                }
            }
            NavigationLink {
                AstrabotPluginsPage()
            } label: {
                HStack(spacing: 12) {
                    Image(systemName: "puzzlepiece.extension.fill")
                        .foregroundStyle(Theme.brand)
                        .frame(width: 24)
                    Text("插件管理")
                }
            }
        } header: {
            Text("Astrabot 面板")
        }
    }

    // MARK: 数据加载与格式化

    private func loadConsoleIfNeeded() async {
        await loadConsole()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && console == nil && consoleError == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await loadConsole()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func loadConsole() async {
        if isDemoPreview {
            console = .demo
            consoleUpdatedAt = Date()
            consoleError = nil
            return
        }
        let hadData = console != nil
        if !hadData { consoleLoading = true }
        consoleError = nil
        defer { consoleLoading = false }
        do {
            let data = try await app.api.consoleOverview()
            let now = Date()
            if console != data {
                withAnimation { console = data }
                ClientCacheStore.write(ConsoleCachePayload(overview: data, updatedAt: now), "console_overview.json")
            }
            consoleUpdatedAt = now
            consoleError = nil
        } catch {
            if error.isOfflineError && console == nil { consoleError = error.localizedDescription }

        }
    }

    private func num(_ value: Int?) -> String {
        num(Int64(value ?? 0))
    }

    private func num(_ value: Int64?) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.groupingSeparator = ","
        let n = NSNumber(value: value ?? 0)
        return f.string(from: n) ?? "\(value ?? 0)"
    }

    private func duration(_ seconds: Int?) -> String {
        guard let seconds, seconds >= 0 else { return "—" }
        let d = seconds / 86400
        let h = (seconds % 86400) / 3600
        let m = (seconds % 3600) / 60
        if d > 0 { return "\(d)天\(h)小时" }
        if h > 0 { return "\(h)小时\(m)分" }
        if m > 0 { return "\(m)分" }
        return "\(seconds)秒"
    }

    private func memoryText(_ mb: Double?) -> String {
        guard let mb else { return "—" }
        return String(format: "%.1f MB", mb)
    }

    private func providerMeta(_ p: ConsoleProvider) -> String {
        var parts: [String] = []
        if let t = p.type, !t.isEmpty { parts.append(t) }
        if let m = p.model, !m.isEmpty { parts.append(m) }
        if let b = p.apiBase, !b.isEmpty { parts.append(b) }
        if parts.isEmpty { parts.append(p.kind == "provider_source" ? "provider source" : "provider") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - 修改 Provider API Key

struct ConsoleProviderKeySheet: View {
    let provider: ConsoleProvider
    var onSaved: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var key = ""
    @State private var saving = false
    @State private var errorText: String? = nil
    @State private var savedMessage: String? = nil
    @State private var showSavedAlert = false

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }

    var body: some View {
        QLNavigationStack {
            Form {
                Section {
                    QLabeledContent("配置项", value: provider.displayLabel)
                    if let t = provider.type, !t.isEmpty {
                        QLabeledContent("类型", value: t)
                    }
                    if let m = provider.model, !m.isEmpty {
                        QLabeledContent("模型", value: m)
                    }
                    if let b = provider.apiBase, !b.isEmpty {
                        QLabeledContent("接口", value: b)
                    }
                    QLabeledContent("字段", value: provider.field ?? "key")
                    QLabeledContent("当前 Key", value: provider.keyMasked ?? "（未设置）")
                } header: {
                    Text("当前配置")
                }

                Section {
                    SecureField("输入新的 \(provider.fieldLabel)", text: $key)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                } header: {
                    Text("新的 API Key")
                }

                if let e = errorText {
                    Section {
                        Text(e).font(.footnote).foregroundStyle(.red)
                    }
                }

                Section {
                    Button {
                        Task { await save() }
                    } label: {
                        HStack(spacing: 8) {
                            if saving { ProgressView() }
                            Text(saving ? "正在保存并重启机器人…" : "保存并重启机器人")
                                .font(.body.weight(.semibold))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .disabled(saving || key.trimmingCharacters(in: .whitespacesAndNewlines).count < 4)
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("修改 \(provider.displayLabel)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }.disabled(saving)
                }
            }
            .alert("已保存", isPresented: $showSavedAlert) {
                Button("好") {
                    onSaved(savedMessage ?? "API Key 已更新")
                    dismiss()
                }
            } message: {
                Text(savedMessage ?? "")
            }
        }
    }

    private func save() async {
        let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 4 else {
            errorText = "请输入有效的新 Key（至少 4 位）"
            return
        }
        if isDemoPreview {
            savedMessage = "演示模式：已模拟保存 \(provider.displayLabel) 的新 Key，并重启 AstrBot。"
            showSavedAlert = true
            return
        }
        saving = true
        errorText = nil
        defer { saving = false }
        do {
            let res = try await APIClient.shared.setConsoleProviderKey(target: provider.target, key: trimmed)
            var msg = "已更新 \(res.keyMasked ?? provider.displayLabel)"
            if res.restarted == true {
                msg += "，AstrBot 已重启"
            } else if let rm = res.restartMessage, !rm.isEmpty {
                msg += "，重启状态：\(rm)"
            }
            if let b = res.backup, !b.isEmpty { msg += "（备份 \(b)）" }
            savedMessage = msg
            showSavedAlert = true
        } catch {
            if error.isOfflineError { errorText = error.localizedDescription }
        }
    }
}

// MARK: - 对话信息与管理

struct ConversationInfoSheet: View {
    let target: ChatTarget

    var body: some View {
        if target.isGroup {
            GroupChatInfoView(target: target)
        } else {
            FriendInfoSheet(target: target)
        }
    }

    static let demoMembers: [MemberItem] = [
        MemberItem(userId: 193415929, nickname: "晚风", card: "晚风", avatar: "https://q1.qlogo.cn/g?b=qq&nk=193415929&s=100", role: "owner", title: "腐竹"),
        MemberItem(userId: 2681167798, nickname: "可乐味の雷碧", card: "可乐味の雷碧", avatar: "https://q1.qlogo.cn/g?b=qq&nk=2681167798&s=100", role: "admin", title: "管理员"),
        MemberItem(userId: 921400473, nickname: "星野", card: "星野", avatar: "https://q1.qlogo.cn/g?b=qq&nk=921400473&s=100", role: "admin", title: "建筑师"),
        MemberItem(userId: 473204883, nickname: "阿哲", card: "阿哲", avatar: "https://q1.qlogo.cn/g?b=qq&nk=473204883&s=100", role: "member", title: "萌新"),
        MemberItem(userId: 1848307616, nickname: "橘子", card: "橘子", avatar: "https://q1.qlogo.cn/g?b=qq&nk=1848307616&s=100", role: "member", title: nil),
        MemberItem(userId: 3136560962, nickname: "小北", card: "小北", avatar: "https://q1.qlogo.cn/g?b=qq&nk=3136560962&s=100", role: "member", title: "水群"),
        MemberItem(userId: 3319085316, nickname: "松饼", card: "松饼", avatar: "https://q1.qlogo.cn/g?b=qq&nk=3319085316&s=100", role: "member", title: nil)
    ]
}

/// 好友信息页：资料缓存优先展示，昵称/备注点击可修改
struct FriendInfoSheet: View {
    let target: ChatTarget
    @EnvironmentObject private var app: AppState
    @State private var profile: FriendProfile? = nil
    @State private var showRemarkEditor = false
    @State private var showSendPicker = false
    @State private var copyTip: String? = nil
    @State private var copyToken = UUID()

    private var friendIdValue: Int64? {
        if case .friend(let id) = target.key { return id }
        return nil
    }
    private var friendItem: FriendItem? {
        guard let uid = friendIdValue else { return nil }
        return app.friends.first(where: { $0.userId == uid })
    }
    private var displayProfile: FriendProfile? {
        if let p = profile { return p }
        guard let uid = friendIdValue else { return nil }
        return app.cachedFriendProfile(uid)
    }
    private func trimmed(_ s: String?) -> String {
        (s ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }
    private var nicknameText: String {
        let n = trimmed(displayProfile?.nickname)
        if !n.isEmpty { return n }
        let fallback = trimmed(friendItem?.nickname)
        return fallback.isEmpty ? "—" : fallback
    }
    private var remarkText: String {
        if let f = friendItem { return trimmed(f.remark) }
        return trimmed(displayProfile?.remark)
    }
    private var headerName: String {
        if !remarkText.isEmpty { return remarkText }
        if nicknameText != "—" { return nicknameText }
        return target.title
    }
    private var shouldShowRemarkRow: Bool {
        !remarkText.isEmpty && remarkText != nicknameText
    }
    private var sendContactCard: QQContactCard? {
        guard let uid = friendIdValue else { return nil }
        return QQContactCard(kind: .qq, id: uid, name: headerName,
                             avatar: target.avatar ?? friendItem?.avatar)
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(urlString: target.avatar ?? friendItem?.avatar, size: 60)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(headerName).font(.headline).lineLimit(2)
                            if let uid = friendIdValue {
                                Button {
                                    copyQQ(uid)
                                } label: {
                                    Text(verbatim: "QQ \(uid)")
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                }
                                .buttonStyle(.plain)
                                .accessibilityLabel("复制 QQ 号")
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                Section {
                    if friendIdValue != nil {
                        Button {
                            showRemarkEditor = true
                        } label: {
                            HStack(spacing: 8) {
                                Text("昵称").foregroundStyle(.primary)
                                Spacer(minLength: 10)
                                Text(nicknameText)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("昵称 \(nicknameText)，点击修改备注")

                        if shouldShowRemarkRow {
                            Button {
                                showRemarkEditor = true
                            } label: {
                                HStack(spacing: 8) {
                                    Text("备注").foregroundStyle(.primary)
                                    Spacer(minLength: 10)
                                    Text(remarkText)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("备注 \(remarkText)，点击修改备注")
                        }
                    }
                    if let uid = friendIdValue {
                        Button {
                            copyQQ(uid)
                        } label: {
                            HStack(spacing: 8) {
                                Text("QQ 号").foregroundStyle(.primary)
                                Spacer(minLength: 10)
                                Text(verbatim: String(uid))
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("点击复制 QQ 号")
                    }
                }

                profileSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("好友信息")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSendPicker = true } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tint(Color.primary)
                    .disabled(sendContactCard == nil)
                    .accessibilityLabel("发送个人名片")
                }
            }
            .task(id: friendIdValue) {
                guard let uid = friendIdValue else { return }
                if let cached = app.cachedFriendProfile(uid) { profile = cached }
                if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
                if let fresh = await app.refreshFriendProfile(uid) {
                    if profile != fresh { profile = fresh }
                }
            }
            .sheet(isPresented: $showRemarkEditor) {
                if let uid = friendIdValue {
                    FriendRemarkEditorSheet(userId: uid, initialRemark: remarkText, nickname: nicknameText)
                        .environmentObject(app)
                        .sheetDismissScope()
                }
            }
            .sheet(isPresented: $showSendPicker) {
                if let card = sendContactCard {
                    SendToConversationSheet(card: card)
                        .environmentObject(app)
                        .sheetDismissScope()
                }
            }
        }
    }

    @ViewBuilder
    private var profileSection: some View {
        if let p = displayProfile {
            let sex = p.sexText
            let age = p.validAge
            let birthday = p.birthdayText
            let constellation = p.constellationText
            if sex != nil || age != nil || birthday != nil || constellation != nil {
                Section("资料") {
                    if let sex = sex {
                        QLabeledContent("性别", value: sex)
                    }
                    if let age = age {
                        QLabeledContent("年龄", value: "\(age)")
                    }
                    if let birthday = birthday {
                        QLabeledContent("生日", value: birthday)
                    }
                    if let constellation = constellation {
                        QLabeledContent("星座", value: constellation)
                    }
                }
            }
        }
    }

    private func copyQQ(_ uid: Int64) {
        UIPasteboard.general.string = String(uid)
        let token = UUID()
        copyToken = token
        withAnimation(.easeOut(duration: 0.18)) { copyTip = "已复制 QQ 号" }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            if copyToken == token {
                withAnimation(.easeIn(duration: 0.2)) { copyTip = nil }
            }
        }
    }
}

/// 修改好友备注：使用统一的单字段编辑弹窗
struct FriendRemarkEditorSheet: View {
    let userId: Int64
    let initialRemark: String
    let nickname: String
    @EnvironmentObject private var app: AppState

    var body: some View {
        QLTextEditSheet(
            title: "修改备注",
            placeholder: "输入备注（留空则清除）",
            headerText: "昵称：\(nickname)",
            initialText: initialRemark,
            allowEmpty: true
        ) { value in
            try await app.setFriendRemark(userId: userId, remark: value)
        }
    }
}

/// 统一风格的单字段编辑弹窗：好友备注、群备注、群名称、群昵称共用同一套布局与交互。
/// 左上角「取消」放弃修改直接关闭，右上角「保存」显式提交；不做自动保存，也不堆叠多余提示文案。
struct QLTextEditSheet: View {
    let title: String
    let placeholder: String
    var headerText: String? = nil
    let initialText: String
    var canEdit: Bool = true
    var allowEmpty: Bool = true
    var emptyErrorText: String = "内容不能为空"
    let onSave: (String) async throws -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var text: String = ""
    @State private var saving = false
    @State private var errorText: String? = nil

    @FocusState private var focused: Bool

    private var trimmedText: String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var initialTrimmed: String {
        initialText.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var hasChanges: Bool {
        trimmedText != initialTrimmed
    }

    private var canTapSave: Bool {
        canEdit && !saving && hasChanges
    }

    var body: some View {
        QLNavigationStack {
            Form {
                Section {
                    if canEdit {
                        TextField(placeholder, text: $text)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                            .submitLabel(.done)
                            .focused($focused)
                            .disabled(saving)
                            .onSubmit { save() }
                    } else {
                        Text(initialText)
                            .font(.system(size: 17))
                            .foregroundStyle(.primary)
                            .fixedSize(horizontal: false, vertical: true)
                            .textSelection(.enabled)
                            .padding(.vertical, 2)
                    }
                } header: {
                    if let headerText, !headerText.isEmpty {
                        Text(headerText)
                    }
                } footer: {
                    if let errorText {
                        Text(errorText).foregroundStyle(.red)
                    }
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    if canEdit {
                        Button("取消") { dismiss() }
                            .tint(Color.primary)
                            .disabled(saving)
                    }
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if canEdit {
                        if saving {
                            ProgressView()
                        } else {
                            Button("保存") { save() }
                                .font(.body.weight(.semibold))
                                .tint(Color.primary)
                                .disabled(!canTapSave)
                        }
                    }
                }
            }
        }
        .qlSheetHeight(210)
        .onAppear {
            text = initialText
            if canEdit {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true }
            }
        }
        .onChange(of: text) { _ in
            if errorText != nil { errorText = nil }

        }
    }

    private func save() {
        guard canEdit, !saving else { return }
        let value = trimmedText
        if !allowEmpty && value.isEmpty {
            errorText = emptyErrorText
            return
        }
        guard value != initialTrimmed else {
            dismiss()
            return
        }
        saving = true
        errorText = nil
        let saveAction = onSave
        Task { @MainActor in
            do {
                try await saveAction(value)
                saving = false
                dismiss()
            } catch {
                saving = false
                if error.isOfflineError { errorText = "保存失败：\(error.localizedDescription)" }
            }
        }
    }
}

struct MemberRow: View {
    let member: MemberItem

    private var badgeColor: Color {
        switch member.role {
        case "owner": return Color(red: 0.86, green: 0.57, blue: 0.0)   // 群主：黄色
        case "admin": return Color(red: 0.0, green: 0.64, blue: 0.68)   // 管理员：青色
        default: return Color(red: 0.55, green: 0.30, blue: 0.86)        // 普通成员：紫色
        }
    }

    private var badgeText: String {
        if let t = member.title?.trimmingCharacters(in: .whitespacesAndNewlines), !t.isEmpty {
            return t
        }
        switch member.role {
        case "owner": return "群主"
        case "admin": return "管理员"
        default: return "成员"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: member.avatar, size: 40)
            Text(member.displayName)
                .font(.system(size: 16, weight: .medium))
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(badgeText)
                .font(.system(size: 12.5, weight: .semibold))
                .foregroundStyle(badgeColor)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(badgeColor.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
        .padding(.vertical, 0)
    }
}

// MARK: - 传文件

struct FileTransferSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @State private var pickedTarget: ChatTarget? = nil
    @State private var showPicker = false
    @State private var sending = false
    @State private var sentFileName: String? = nil
    @State private var sentToTitle: String? = nil
    @State private var errorText: String? = nil

    private var targets: [ChatTarget] {
        var out: [ChatTarget] = []
        for g in app.groups {
            out.append(ChatTarget(key: .group(g.groupId), title: app.groupTitle(g), avatar: g.avatar, isGroup: true))
        }
        for f in app.friends {
            out.append(ChatTarget(key: .friend(f.userId), title: f.displayName, avatar: f.avatar, isGroup: false))
        }
        return out
    }

    var body: some View {
        QLNavigationStack {
            Group {
                if sending {
                    VStack(spacing: 14) {
                        ProgressView()
                        Text("正在上传并发送…").font(.footnote).foregroundStyle(.secondary)
                        if let target = pickedTarget {
                            Text("发送给 \(target.title)").font(.subheadline.weight(.medium))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let name = sentFileName {
                    VStack(spacing: 14) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 54))
                            .foregroundStyle(.green)
                        Text("文件已发送").font(.title3.weight(.semibold))
                        VStack(spacing: 4) {
                            Text(name).font(.subheadline.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
                            if let to = sentToTitle {
                                Text("发送给 \(to)").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                        .padding(.horizontal, 24)
                        HStack(spacing: 12) {
                            Button("再传一个") {
                                sentFileName = nil
                                sentToTitle = nil
                                pickedTarget = nil
                            }
                            .buttonStyle(.bordered)
                            Button("完成") { dismiss() }
                                .buttonStyle(.borderedProminent)
                                .tint(Theme.brand)
                        }
                        .padding(.top, 6)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        if let err = errorText {
                            Section {
                                Label(err, systemImage: "exclamationmark.triangle.fill")
                                    .font(.footnote)
                                    .foregroundStyle(.orange)
                            }
                        }
                        Section {
                            ForEach(targets, id: \.key) { target in
                                Button {
                                    pickedTarget = target
                                    errorText = nil
                                    showPicker = true
                                } label: {
                                    HStack(spacing: 12) {
                                        AvatarView(urlString: target.avatar, size: 44)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(target.title).font(.system(size: 16, weight: .medium)).foregroundStyle(.primary).lineLimit(1)
                                            Text(target.isGroup ? "群聊" : "好友").font(.caption).foregroundStyle(.secondary)
                                        }
                                        Spacer()
                                        Image(systemName: "chevron.right")
                                            .font(.caption.weight(.semibold))
                                            .foregroundStyle(Color(.tertiaryLabel))
                                    }
                                }
                                .buttonStyle(.plain)
                            }
                        } header: {
                            Text("选择要发送到的会话")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("传文件")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first, let target = pickedTarget else { return }
                    handlePicked(url: url, target: target)
                case .failure(let err):
                    if err.isOfflineError { errorText = "选择文件失败：\(err.localizedDescription)" }
                }
            }
        }
    }

    private func handlePicked(url: URL, target: ChatTarget) {
        sending = true
        errorText = nil
        Task { @MainActor in
            let scoped = url.startAccessingSecurityScopedResource()
            defer {
                if scoped { url.stopAccessingSecurityScopedResource() }
                sending = false
            }
            do {
                let data = try Data(contentsOf: url)
                guard !data.isEmpty else {
                    errorText = "文件为空，无法发送"
                    return
                }
                let mime = UTType(filenameExtension: url.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
                try await app.sendFile(data: data, filename: url.lastPathComponent, mime: mime, to: target.key)
                sentFileName = url.lastPathComponent
                sentToTitle = target.title
            } catch {
                if error.isOfflineError { errorText = "发送失败：\(error.localizedDescription)" }
            }
        }
    }
}

// MARK: - 群聊「聊天信息」页

private enum GroupTextEditKind: String, Identifiable {
    case name, remark, card
    var id: String { rawValue }
}

struct GroupChatInfoView: View {
    let target: ChatTarget
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var members: [MemberItem]
    @State private var loadingMembers: Bool
    @State private var memberError: String? = nil
    @State private var showSendPicker = false
    @State private var showInvite = false
    @State private var showRemoveSheet = false
    @State private var showGroupFiles = false
    @State private var showAlbum = false
    @State private var showEssence = false
    @State private var showLeaveConfirm = false
    @State private var activeTextEdit: GroupTextEditKind? = nil
    @State private var notices: [GroupNoticeItem]
    @State private var leaving = false
    @State private var errorText: String? = nil
    @State private var toast: String? = nil

    init(target: ChatTarget) {
        self.target = target
        let gid: Int64? = {
            if case .group(let id) = target.key { return id }
            return nil
        }()
        let cachedMembers: [MemberItem]? = gid.flatMap { id in
            ClientCacheStore.read([String: [MemberItem]].self, "group_members.json")?[String(id)]
        }
        _members = State(initialValue: cachedMembers ?? [])
        _loadingMembers = State(initialValue: cachedMembers == nil)
        let cachedNotices: [GroupNoticeItem]? = gid.flatMap { id in
            ClientCacheStore.read([GroupNoticeItem].self, "group_notices_\(id).json")
        }
        _notices = State(initialValue: cachedNotices ?? [])
    }

    private var groupId: Int64? {
        if case .group(let id) = target.key { return id }
        return nil
    }
    private var groupItem: GroupItem? {
        guard let gid = groupId else { return nil }
        return app.groups.first(where: { $0.groupId == gid })
    }
    private var groupName: String {
        let n = (groupItem?.groupName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return n.isEmpty ? target.title : n
    }
    private var groupAvatar: String? { groupItem?.avatar ?? target.avatar }
    private var sendContactCard: QQContactCard? {
        guard let gid = groupId else { return nil }
        return QQContactCard(kind: .group, id: gid, name: groupItem?.displayName ?? groupName, avatar: groupAvatar)
    }
    private var myId: Int64? { app.me?.userId }
    private var myMember: MemberItem? {
        guard let uid = myId else { return nil }
        return members.first(where: { $0.userId == uid })
    }
    private var myRole: String { myMember?.role ?? "member" }
    private var isOwner: Bool { myRole == "owner" }
    private var isAdmin: Bool { myRole == "owner" || myRole == "admin" }
    private var memberTotal: Int {
        if !members.isEmpty { return members.count }
        return groupItem?.memberCount ?? 0
    }
    private var currentCardText: String {
        let c = (myMember?.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return c.isEmpty ? "未设置" : c
    }
    private var remarkDisplay: String {
        guard let gid = groupId else { return "未设置" }
        let r = app.groupRemarkValue(groupId: gid)
        return r.isEmpty ? "未设置" : r
    }
    private var noticePreview: String {
        guard let first = notices.first else { return "未设置" }
        let line = first.text.replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty { return "[图片公告]" }
        let sentenceEndings: Set<Character> = ["。", "？", "！", ".", "?", "!"]
        if let end = line.firstIndex(where: { sentenceEndings.contains($0) }) {
            let cut = line.index(after: end)
            return String(line[..<cut]).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return line
    }
    private let gridCols = Array(repeating: GridItem(.flexible(), spacing: 6), count: 5)

    /// 概览中固定保留的“邀请 / 移除”操作格数量
    private var actionTileCount: Int { isAdmin ? 2 : 1 }

    /// 群成员概览最多 3 行、每行排满（仅单行时允许不满）：
    /// 先按总格数向下取整到列数的整数倍，再为“邀请 / 移除”预留最后一行的位置。
    private var visibleMembers: [MemberItem] {
        guard !members.isEmpty else { return [] }
        let columns = gridCols.count
        let total = members.count + actionTileCount
        if total <= columns { return members }
        let targetSlots = min((total / columns) * columns, columns * 3)
        let memberSlots = max(0, targetSlots - actionTileCount)
        return Array(members.prefix(memberSlots))
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section {
                    headerRow
                }
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 4, leading: 10, bottom: 2, trailing: 10))

                memberSection

                Section {
                    if let gid = groupId {
                        Button {
                            activeTextEdit = .name
                        } label: {
                            HStack(spacing: 8) {
                                Text("群名称").foregroundStyle(.primary)
                                Spacer(minLength: 10)
                                Text(groupName)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color(.tertiaryLabel))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("群名称 \(groupName)，点击查看或修改")

                        Button {
                            activeTextEdit = .remark
                        } label: {
                            HStack(spacing: 8) {
                                Text("群备注").foregroundStyle(.primary)
                                Spacer(minLength: 10)
                                Text(remarkDisplay)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color(.tertiaryLabel))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("群备注 \(remarkDisplay)，点击修改")
                        NavigationLink {
                            GroupNoticePage(groupId: gid, groupName: groupName,
                                            canPublish: isAdmin, notices: $notices)
                        } label: {
                            HStack {
                                Text("群公告")
                                Spacer(minLength: 10)
                                Text(noticePreview)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .truncationMode(.tail)
                            }
                        }
                        if isAdmin {
                            NavigationLink {
                                GroupAdminPage(groupId: gid, groupName: groupName,
                                               members: $members, isOwner: isOwner)
                            } label: {
                                HStack {
                                    Text("群管理")
                                    Spacer(minLength: 10)
                                    Text("全员禁言、成员管理")
                                        .foregroundStyle(.secondary)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.85)
                                }
                            }
                        }
                    }
                }

                Section {
                    HStack(spacing: 0) {
                        appButton("文件", "folder.fill", Color.orange) { showGroupFiles = true }
                        appButton("相册", "photo.fill", Theme.brand) { showAlbum = true }
                        appButton("精华消息", "star.bubble.fill", Color.green) { showEssence = true }
                    }
                    .padding(.vertical, 6)
                } header: {
                    Text("群应用")
                }

                Section {
                    if let gid = groupId {
                        NavigationLink {
                            ChatHistorySearchPage(conversationKey: target.key, title: "查找聊天记录")
                        } label: {
                            HStack {
                                Text("查找聊天记录")
                                Spacer(minLength: 10)
                                Text("图片、视频、文件等")
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.85)
                            }
                        }
                    }
                }

                Section {
                    Toggle("设为置顶", isOn: Binding(
                        get: { app.isPinned(target.key) },
                        set: { _ in app.togglePin(target.key) }
                    ))
                    Toggle("消息免打扰", isOn: Binding(
                        get: { app.isMuted(target.key) },
                        set: { _ in app.toggleMute(target.key) }
                    ))
                }

                Section {
                    if let gid = groupId, myId != nil {
                        Button {
                            activeTextEdit = .card
                        } label: {
                            HStack(spacing: 8) {
                                Text("我在本群的昵称").foregroundStyle(.primary)
                                Spacer(minLength: 10)
                                Text(currentCardText)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 13, weight: .semibold))
                                    .foregroundStyle(Color(.tertiaryLabel))
                            }
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("我在本群的昵称 \(currentCardText)，点击修改")
                    }
                }

                if !isOwner {
                    Section {
                        Button(role: .destructive) {
                            showLeaveConfirm = true
                        } label: {
                            HStack {
                                if leaving { ProgressView() }
                                Text(leaving ? "正在退出…" : "退出群聊")
                            }
                        }
                        .disabled(leaving)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("聊天信息")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    Button { showSendPicker = true } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.primary)
                            .frame(width: 32, height: 32)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tint(Color.primary)
                    .disabled(sendContactCard == nil)
                    .accessibilityLabel("发送群名片")
                }
            }
            .task {
                await loadMembers()
                var delay: UInt64 = 2_000_000_000
                while !Task.isCancelled && members.isEmpty && memberError == nil {
                    try? await Task.sleep(nanoseconds: delay)
                    if Task.isCancelled { break }
                    await loadMembers()
                    delay = min(delay + 2_000_000_000, 10_000_000_000)
                }
                await loadNotices()
            }
            .onDisappear {
                if let gid = groupId, !members.isEmpty {
                    app.storeGroupMembers(gid, members)
                }
            }
            .sheet(isPresented: $showSendPicker) {
                if let card = sendContactCard {
                    SendToConversationSheet(card: card)
                        .environmentObject(app)
                        .sheetDismissScope()
                }
            }
            .sheet(isPresented: $showInvite) {
                if let gid = groupId {
                    GroupInviteSheet(groupId: gid, groupName: groupName, avatar: groupAvatar)
                        .sheetDismissScope()
                }
            }
            .sheet(isPresented: $showRemoveSheet) {
                if let gid = groupId {
                    GroupMemberRemoveSheet(groupId: gid, groupName: groupName, members: $members)
                        .sheetDismissScope()
                }
            }
            .sheet(isPresented: $showGroupFiles) {
                if let gid = groupId {
                    GroupFilesSheet(groupId: gid, groupName: groupName)
                        .sheetDismissScope()
                }
            }
            .sheet(isPresented: $showAlbum) {
                GroupAlbumSheet(conversationKey: target.key).sheetDismissScope()
            }
            .sheet(isPresented: $showEssence) {
                if let gid = groupId {
                    GroupEssenceSheet(groupId: gid, groupName: groupName,
                                      canManage: isAdmin, myId: myId)
                        .sheetDismissScope()
                }
            }
            .sheet(item: $activeTextEdit) { kind in
                groupTextEditSheet(kind).sheetDismissScope()
            }
            .confirmationDialog("确定退出该群聊？", isPresented: $showLeaveConfirm, titleVisibility: .visible) {
                Button("退出群聊", role: .destructive) { leaveGroup() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("退出后将不再接收该群消息，可在 QQ 中重新加入。")
            }
            .alert("操作失败", isPresented: Binding(
                get: { errorText != nil },
                set: { if !$0 { errorText = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    @ViewBuilder
    private func groupTextEditSheet(_ kind: GroupTextEditKind) -> some View {
        if let gid = groupId {
            switch kind {
            case .name:
                QLTextEditSheet(
                    title: "群名称",
                    placeholder: "输入群名称",
                    initialText: groupName,
                    canEdit: isAdmin,
                    allowEmpty: false,
                    emptyErrorText: "群名称不能为空"
                ) { value in
                    try await app.renameGroup(groupId: gid, newName: value)
                }
            case .remark:
                QLTextEditSheet(
                    title: "群备注",
                    placeholder: "输入群备注",
                    initialText: app.groupRemarkValue(groupId: gid),
                    allowEmpty: true
                ) { value in
                    app.setGroupRemark(groupId: gid, remark: value)
                }
            case .card:
                if let uid = myId {
                    QLTextEditSheet(
                        title: "我在本群的昵称",
                        placeholder: "输入群昵称",
                        initialText: myMember?.card ?? "",
                        allowEmpty: true
                    ) { value in
                        try await app.setGroupCard(groupId: gid, userId: uid, card: value)
                        if let idx = members.firstIndex(where: { $0.userId == uid }) {
                            let m = members[idx]
                            members[idx] = MemberItem(userId: m.userId,
                                                      nickname: m.nickname,
                                                      card: value.isEmpty ? nil : value,
                                                      avatar: m.avatar,
                                                      role: m.role,
                                                      title: m.title,
                                                      shutUpTimestamp: m.shutUpTimestamp)
                        }
                    }
                }
            }
        }
    }

    // MARK: 头部

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 14) {
            AvatarView(urlString: groupAvatar, size: 64, isGroup: true)
            VStack(alignment: .leading, spacing: 5) {
                if groupId != nil {
                    Button {
                        activeTextEdit = .name
                    } label: {
                        HStack(spacing: 6) {
                            Text(groupName)
                                .font(.system(size: 22, weight: .bold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .truncationMode(.tail)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("群名称 \(groupName)，点击查看或修改")
                } else {
                    Text(groupName)
                        .font(.system(size: 22, weight: .bold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                HStack(spacing: 8) {
                    if let gid = groupId {
                        Text(verbatim: "群号 \(gid)")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 群成员

    @ViewBuilder
    private var memberSection: some View {
        Section {
            if members.isEmpty && (loadingMembers || memberError == nil) {
                LoadingIndicator()
                    .frame(height: 170)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else {
                if let gid = groupId {
                    NavigationLink {
                        GroupMemberListPage(groupId: gid, groupName: groupName, members: members)
                    } label: {
                        HStack {
                            Text("群成员")
                            Spacer()
                            Text(verbatim: "\(memberTotal)人")
                                .foregroundStyle(.secondary)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 2, trailing: 16))
                }
                if let err = memberError {
                    Text(err).font(.footnote).foregroundStyle(.secondary)
                } else {
                    VStack(alignment: .leading, spacing: 10) {
                        LazyVGrid(columns: gridCols, spacing: 8) {
                            ForEach(visibleMembers) { member in
                                VStack(spacing: 5) {
                                    AvatarView(urlString: member.avatar, size: 48)
                                    Text(member.displayName)
                                        .font(.system(size: 11.5))
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.8)
                                        .foregroundStyle(.primary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            Button {
                                showInvite = true
                            } label: {
                                VStack(spacing: 5) {
                                    Image(systemName: "plus")
                                        .font(.system(size: 21, weight: .medium))
                                        .foregroundStyle(.secondary)
                                        .frame(width: 48, height: 48)
                                        .background(Color(.secondarySystemFill), in: Circle())
                                    Text("邀请")
                                        .font(.system(size: 11.5))
                                        .foregroundStyle(.secondary)
                                }
                                .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.plain)

                            if isAdmin {
                                Button {
                                    showRemoveSheet = true
                                } label: {
                                    VStack(spacing: 5) {
                                        Image(systemName: "minus")
                                            .font(.system(size: 21, weight: .medium))
                                            .foregroundStyle(.secondary)
                                            .frame(width: 48, height: 48)
                                            .background(Color(.secondarySystemFill), in: Circle())
                                        Text("移除")
                                            .font(.system(size: 11.5))
                                            .foregroundStyle(.secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    .padding(.vertical, 0)
                    .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 12, trailing: 16))
                    .listRowSeparator(.hidden)
                }
            }
        }
    }

    private func appButton(_ title: String, _ icon: String, _ color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 25, weight: .semibold))
                    .foregroundStyle(color)
                    .frame(height: 32)
                Text(title)
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private func loadMembers() async {
        guard let gid = groupId else { return }
        if members.isEmpty, let cached = app.cachedGroupMembers(gid) {
            members = cached
            loadingMembers = false
        }
        if members.isEmpty && loadingMembers == false { loadingMembers = true }
        memberError = nil
        defer { loadingMembers = false }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            members = ConversationInfoSheet.demoMembers
            app.storeGroupMembers(gid, members)
            if let uid = myId, let m = members.first(where: { $0.userId == uid }) {
                app.groupRoles[gid] = m.role ?? "member"
            }
            return
        }
        do {
            let data = try await app.api.groupMembers(groupId: gid)
            if members != data.members {
                members = data.members
            }
            app.storeGroupMembers(gid, data.members)
            if let uid = myId, let m = members.first(where: { $0.userId == uid }) {
                app.groupRoles[gid] = m.role ?? "member"
            }
        } catch {
            // 有缓存成员时继续显示，不覆盖成错误
            if members.isEmpty {
                if error.isOfflineError { memberError = "加载群成员失败：\(error.localizedDescription)" }
            }
        }
    }

    private func loadNotices() async {
        guard let gid = groupId else { return }
        if notices.isEmpty, let cached = ClientCacheStore.read([GroupNoticeItem].self, "group_notices_\(gid).json") {
            notices = cached
        }
        do {
            let fresh = try await app.fetchGroupNotices(groupId: gid)
            if notices != fresh {
                notices = fresh
                ClientCacheStore.write(fresh, "group_notices_\(gid).json")
            }
        } catch {
            // 保留已有公告列表；进入公告页时可重试
        }
    }

    private func leaveGroup() {
        guard let gid = groupId else { return }
        leaving = true
        Task { @MainActor in
            do {
                try await app.leaveGroup(groupId: gid)
                leaving = false
                dismiss()
            } catch {
                leaving = false
                if error.isOfflineError { errorText = "退出群聊失败：\(error.localizedDescription)" }
            }
        }
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toast = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.4) {
            withAnimation(.easeIn(duration: 0.2)) {
                if toast == text { toast = nil }
            }
        }
    }
}

// MARK: - 群成员列表 / 群管理 / 批量移除

struct GroupMemberListPage: View {
    let groupId: Int64
    let groupName: String
    var members: [MemberItem]

    var body: some View {
        List {
            Section {
                ForEach(members) { member in
                    MemberRow(member: member)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                }
            } header: {
                Text(verbatim: "群成员（\(members.count)）")
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 40)
        .navigationTitle("群成员")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
    }
}

struct GroupAdminPage: View {
    let groupId: Int64
    let groupName: String
    @Binding var members: [MemberItem]
    let isOwner: Bool
    @EnvironmentObject private var app: AppState
    @State private var allShut: Bool
    @State private var infoLoaded: Bool
    @State private var loadingInfo: Bool
    @State private var infoError: String? = nil
    @State private var selectedMember: MemberItem? = nil
    @State private var pendingKick: MemberItem? = nil
    @State private var errorText: String? = nil
    @State private var busy = false
    @State private var toast: String? = nil

    init(groupId: Int64, groupName: String, members: Binding<[MemberItem]>, isOwner: Bool) {
        self.groupId = groupId
        self.groupName = groupName
        self._members = members
        self.isOwner = isOwner
        let cached = ClientCacheStore.read(GroupExtraInfo.self, "group_detail_\(groupId).json")
        _allShut = State(initialValue: cached?.allShut ?? false)
        _infoLoaded = State(initialValue: cached != nil)
        _loadingInfo = State(initialValue: cached == nil)
    }

    private var myId: Int64? { app.me?.userId }
    private var manageable: [MemberItem] {
        members.filter { m in
            if m.userId == myId { return isOwner }
            return m.role != "owner"
        }
    }

    var body: some View {
        List {
            Section {
                NavigationLink {
                    GroupJoinRequestsPage(groupId: groupId, groupName: groupName)
                } label: {
                    Text("入群申请")
                }
            } header: {
                Text("审核")
            }

            Section {
                if loadingInfo && !infoLoaded {
                    LoadingIndicator()
                        .frame(height: 120)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                } else if infoLoaded {
                    Toggle("全员禁言", isOn: Binding(
                        get: { allShut },
                        set: { newValue in setWholeBan(newValue) }
                    ))
                    .disabled(busy)
                } else if let e = infoError {
                    Button {
                        Task { await loadInfo() }
                    } label: {
                        Label("加载群设置失败，点击重试", systemImage: "arrow.clockwise")
                    }
                    Text(e).font(.footnote).foregroundStyle(.secondary)
                } else {
                    LoadingIndicator()
                        .frame(height: 120)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            } header: {
                Text("群设置")
            }

            if !manageable.isEmpty {
                Section {
                    ForEach(manageable) { member in
                        Button {
                            selectedMember = member
                        } label: {
                            HStack(spacing: 8) {
                                MemberRow(member: member)
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Color(.tertiaryLabel))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingKick = member
                            } label: {
                                Label("移出群聊", systemImage: "person.badge.minus")
                            }
                        }
                    }
                } header: {
                    Text("成员管理")
                }
            }
        }
        .listStyle(.insetGrouped)
        .environment(\.defaultMinListRowHeight, 40)
        .navigationTitle("群管理")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .task { await autoLoadInfo() }
        .sheet(item: $selectedMember) { member in
            GroupMemberActionSheet(groupId: groupId, groupName: groupName,
                                   member: member, isOwner: isOwner, members: $members)
                .sheetDismissScope()
        }
        .confirmationDialog("移出群聊", isPresented: Binding(
            get: { pendingKick != nil },
            set: { if !$0 { pendingKick = nil } }
        ), titleVisibility: .visible) {
            if let m = pendingKick {
                Button("移出 \(m.displayName)", role: .destructive) { kick(m) }
            }
            Button("取消", role: .cancel) {}
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
        .overlay {
            if busy {
                ZStack {
                    Color.black.opacity(0.12).ignoresSafeArea()
                    ProgressView().padding(18)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
    }

    private func autoLoadInfo() async {
        await loadInfo()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && !infoLoaded && infoError == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await loadInfo()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func loadInfo() async {
        if !infoLoaded { loadingInfo = true }
        infoError = nil
        defer { loadingInfo = false }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            allShut = false
            infoLoaded = true
            return
        }
        do {
            let detail = try await app.fetchGroupDetail(groupId: groupId)
            if !infoLoaded || allShut != detail.allShut {
                allShut = detail.allShut
                infoLoaded = true
            }
            ClientCacheStore.write(detail, "group_detail_\(groupId).json")
        } catch {
            if !infoLoaded && error.isOfflineError { infoError = error.localizedDescription }

        }
    }

    private func setWholeBan(_ enable: Bool) {
        guard !busy else { return }
        busy = true
        let old = allShut
        allShut = enable
        Task { @MainActor in
            do {
                try await app.setGroupWholeBan(groupId: groupId, enable: enable)
                withAnimation { toast = enable ? "已开启全员禁言" : "已关闭全员禁言" }
            } catch {
                allShut = old
                if error.isOfflineError { errorText = "设置全员禁言失败：\(error.localizedDescription)" }
            }
            busy = false
        }
    }

    private func kick(_ m: MemberItem) {
        guard !busy else { return }
        busy = true
        pendingKick = nil
        Task { @MainActor in
            do {
                try await app.kickGroupMember(groupId: groupId, userId: m.userId)
                members.removeAll { $0.userId == m.userId }
                withAnimation { toast = "已将 \(m.displayName) 移出群聊" }
            } catch {
                if error.isOfflineError { errorText = "移出失败：\(error.localizedDescription)" }
            }
            busy = false
        }
    }
}

// MARK: - 入群申请审核

struct GroupJoinRequestsPage: View {
    let groupId: Int64
    let groupName: String
    @EnvironmentObject private var app: AppState
    @State private var requests: [GroupJoinRequestItem]
    @State private var loading: Bool
    @State private var loadedOnce: Bool = false
    @State private var errorText: String? = nil
    @State private var processingFlag: String? = nil
    @State private var toast: String? = nil
    @State private var detailRequest: GroupJoinRequestItem? = nil

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }
    private var cacheKey: String { "group_join_requests_\(groupId).json" }

    init(groupId: Int64, groupName: String) {
        self.groupId = groupId
        self.groupName = groupName
        let cached = ClientCacheStore.read([GroupJoinRequestItem].self, "group_join_requests_\(groupId).json")
        _requests = State(initialValue: cached ?? [])
        _loading = State(initialValue: cached == nil)
    }

    var body: some View {
        List {
            if (loading || (!loadedOnce && errorText == nil)) && requests.isEmpty {
                LoadingIndicator()
                    .frame(height: 220)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if let e = errorText, requests.isEmpty {
                Section {
                    Button {
                        Task { await load() }
                    } label: {
                        Label("加载失败，点击重试", systemImage: "arrow.clockwise")
                    }
                    Text(e).font(.footnote).foregroundStyle(.secondary)
                }
            } else if !requests.isEmpty {
                Section {
                    ForEach(requests) { req in
                        GroupJoinRequestRow(
                            request: req,
                            processing: processingFlag == req.flag,
                            disabled: processingFlag != nil,
                            onOpen: { detailRequest = req },
                            onDecision: { approve in decide(req, approve: approve) }
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 9))
                        .transition(.asymmetric(insertion: .opacity,
                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("入群申请")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .background(QLItemNavigationLink(item: $detailRequest) { req in
            GroupJoinRequestDetailPage(request: req)
        })
        .task { await autoLoad() }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil && !requests.isEmpty },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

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

    private func load() async {
        if requests.isEmpty && loading == false { loading = true }
        if isDemoPreview {
            requests = GroupJoinRequestItem.demo
            ClientCacheStore.write(requests, cacheKey)
            loadedOnce = true
            errorText = nil
            loading = false
            return
        }
        defer { loading = false }
        do {
            let data = try await app.api.groupJoinRequests(groupId: groupId)
            if data.requests != requests {
                withAnimation { requests = data.requests }
            }
            ClientCacheStore.write(data.requests, cacheKey)
            loadedOnce = true
            errorText = nil
        } catch {
            if error.isOfflineError { errorText = error.localizedDescription }
        }
    }

    private func decide(_ req: GroupJoinRequestItem, approve: Bool) {
        guard processingFlag == nil else { return }
        processingFlag = req.flag
        Task { @MainActor in
            do {
                if isDemoPreview {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                } else {
                    _ = try await app.api.decideGroupJoinRequest(groupId: groupId, flag: req.flag, approve: approve)
                }
                withAnimation(.snappy) {
                    requests.removeAll { $0.flag == req.flag }
                    toast = approve ? "已同意 \(req.displayName) 的申请" : "已拒绝 \(req.displayName) 的申请"
                }
                ClientCacheStore.write(requests, cacheKey)
            } catch {
                if error.isOfflineError { errorText = error.localizedDescription }
            }
            processingFlag = nil
        }
    }
}

private struct GroupJoinRequestDetailPage: View {
    let request: GroupJoinRequestItem

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AvatarView(urlString: request.avatar, size: 60)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(request.displayName)
                            .font(.headline)
                        Text(verbatim: "QQ \(request.userId)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("申请信息") {
                Text(request.applicationText)
                    .font(.system(size: 15))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let t = request.time {
                Section("时间") {
                    Text(TimeFmt.chat(t))
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("申请详情")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
    }
}

private struct GroupJoinRequestRow: View {
    let request: GroupJoinRequestItem
    let processing: Bool
    let disabled: Bool
    var onOpen: () -> Void
    var onDecision: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    AvatarView(urlString: request.avatar, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(request.displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(verbatim: "QQ \(request.userId)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if processing {
                ProgressView()
                    .frame(width: 32, height: 32)
            } else {
                Menu {
                    Button {
                        onDecision(true)
                    } label: {
                        Label("同意", systemImage: "checkmark.circle")
                    }
                    Button(role: .destructive) {
                        onDecision(false)
                    } label: {
                        Label("拒绝", systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 30, height: 30)
                        .background(Color(.secondarySystemFill), in: Circle())
                } primaryAction: {
                    onDecision(true)
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel("同意入群申请，长按可选择拒绝")
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .padding(.trailing, 8)
    }
}

// MARK: - 好友申请审核

struct FriendRequestsPage: View {
    @EnvironmentObject private var app: AppState
    @State private var requests: [FriendRequestItem]
    @State private var loading: Bool
    @State private var loadedOnce: Bool = false
    @State private var errorText: String? = nil
    @State private var processingFlag: String? = nil
    @State private var toast: String? = nil
    @State private var detailRequest: FriendRequestItem? = nil

    private var isDemoPreview: Bool {
        UserDefaults.standard.bool(forKey: "QLPreviewDemo")
    }
    private let cacheKey = "friend_requests.json"

    init() {
        let cached = ClientCacheStore.read([FriendRequestItem].self, "friend_requests.json")
        _requests = State(initialValue: cached ?? [])
        _loading = State(initialValue: cached == nil)
    }

    var body: some View {
        List {
            if (loading || (!loadedOnce && errorText == nil)) && requests.isEmpty {
                LoadingIndicator()
                    .frame(height: 220)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if let e = errorText, requests.isEmpty {
                Section {
                    Button {
                        Task { await load() }
                    } label: {
                        Label("加载失败，点击重试", systemImage: "arrow.clockwise")
                    }
                    Text(e).font(.footnote).foregroundStyle(.secondary)
                }
            } else if !requests.isEmpty {
                Section {
                    ForEach(requests) { req in
                        FriendRequestRow(
                            request: req,
                            processing: processingFlag == req.flag,
                            disabled: processingFlag != nil,
                            onOpen: { detailRequest = req },
                            onDecision: { approve in decide(req, approve: approve) }
                        )
                        .listRowInsets(EdgeInsets(top: 0, leading: 16, bottom: 0, trailing: 9))
                        .transition(.asymmetric(insertion: .opacity,
                                                removal: .move(edge: .trailing).combined(with: .opacity)))
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("好友申请")
        .navigationBarTitleDisplayMode(.inline)
        .sheetCloseButton()
        .background(QLItemNavigationLink(item: $detailRequest) { req in
            FriendRequestDetailPage(request: req)
        })
        .task { await autoLoad() }
        .onChange(of: app.friendRequestsRevision) { _ in
            Task { await load() }
        }
        .alert("操作失败", isPresented: Binding(
            get: { errorText != nil && !requests.isEmpty },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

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

    private func load() async {
        if requests.isEmpty && loading == false { loading = true }
        if isDemoPreview {
            requests = FriendRequestItem.demo
            ClientCacheStore.write(requests, cacheKey)
            loadedOnce = true
            errorText = nil
            loading = false
            return
        }
        defer { loading = false }
        do {
            let data = try await app.api.friendRequests()
            if data.requests != requests {
                withAnimation { requests = data.requests }
            }
            ClientCacheStore.write(data.requests, cacheKey)
            loadedOnce = true
            errorText = nil
        } catch {
            if error.isOfflineError { errorText = error.localizedDescription }
        }
    }

    private func decide(_ req: FriendRequestItem, approve: Bool) {
        guard processingFlag == nil else { return }
        processingFlag = req.flag
        Task { @MainActor in
            do {
                if isDemoPreview {
                    try? await Task.sleep(nanoseconds: 250_000_000)
                } else {
                    _ = try await app.api.decideFriendRequest(flag: req.flag, approve: approve)
                }
                withAnimation(.snappy) {
                    requests.removeAll { $0.flag == req.flag }
                    toast = approve ? "已同意 \(req.displayName) 的好友申请" : "已拒绝 \(req.displayName) 的好友申请"
                }
                ClientCacheStore.write(requests, cacheKey)
                if approve && !isDemoPreview {
                    await app.refreshAll()
                }
            } catch {
                if error.isOfflineError { errorText = error.localizedDescription }
            }
            processingFlag = nil
        }
    }
}

private struct FriendRequestDetailPage: View {
    let request: FriendRequestItem

    var body: some View {
        List {
            Section {
                HStack(spacing: 14) {
                    AvatarView(urlString: request.avatar, size: 60)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(request.displayName)
                            .font(.headline)
                        Text(verbatim: "QQ \(request.userId)")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
            Section("申请信息") {
                Text(request.applicationText)
                    .font(.system(size: 15))
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let source = request.source?.trimmingCharacters(in: .whitespacesAndNewlines), !source.isEmpty {
                Section("来源") {
                    Text(source)
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
            }
            if let t = request.time {
                Section("时间") {
                    Text(TimeFmt.chat(t))
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("申请详情")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
    }
}

private struct FriendRequestRow: View {
    let request: FriendRequestItem
    let processing: Bool
    let disabled: Bool
    var onOpen: () -> Void
    var onDecision: (Bool) -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Button(action: onOpen) {
                HStack(spacing: 12) {
                    AvatarView(urlString: request.avatar, size: 48)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(request.displayName)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                        Text(verbatim: "QQ \(request.userId)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if processing {
                ProgressView()
                    .frame(width: 32, height: 32)
            } else {
                Menu {
                    Button {
                        onDecision(true)
                    } label: {
                        Label("同意", systemImage: "checkmark.circle")
                    }
                    Button(role: .destructive) {
                        onDecision(false)
                    } label: {
                        Label("拒绝", systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "checkmark")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(Color.primary)
                        .frame(width: 30, height: 30)
                        .background(Color(.secondarySystemFill), in: Circle())
                } primaryAction: {
                    onDecision(true)
                }
                .buttonStyle(.plain)
                .disabled(disabled)
                .accessibilityLabel("同意好友申请，长按可选择拒绝")
            }
        }
    }
}

struct GroupMemberActionSheet: View {
    let groupId: Int64
    let groupName: String
    let isOwner: Bool
    @Binding var members: [MemberItem]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var current: MemberItem
    @State private var titleDraft: String
    @State private var busyAction: String? = nil
    @State private var errorText: String? = nil
    @State private var toast: String? = nil
    @State private var confirmKick = false
    @State private var showBanPicker = false

    init(groupId: Int64, groupName: String, member: MemberItem, isOwner: Bool, members: Binding<[MemberItem]>) {
        self.groupId = groupId
        self.groupName = groupName
        self.isOwner = isOwner
        self._members = members
        self._current = State(initialValue: member)
        self._titleDraft = State(initialValue: member.title ?? "")
    }

    private var myId: Int64? { app.me?.userId }
    private var isSelf: Bool { current.userId == myId }
    private var isBanned: Bool { current.isBanned }
    private var canModerate: Bool {
        if current.role == "owner" || isSelf { return false }
        if current.role == "admin" && !isOwner { return false }
        return true
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section {
                    MemberRow(member: current)
                }

                if canModerate {
                    Section("禁言") {
                        if isBanned {
                            Button {
                                setBan(duration: 0, label: "解除禁言")
                            } label: {
                                Label("解除禁言", systemImage: "speaker.wave.2.fill")
                            }
                            .disabled(busyAction != nil)
                        } else {
                            Button {
                                showBanPicker = true
                            } label: {
                                Label("禁言", systemImage: "clock")
                            }
                            .disabled(busyAction != nil)
                        }
                    }
                }

                if isOwner && !isSelf {
                    Section("管理员") {
                        Button {
                            setAdmin(enable: current.role != "admin")
                        } label: {
                            Label(current.role == "admin" ? "取消管理员" : "设为管理员",
                                  systemImage: current.role == "admin" ? "person.badge.minus" : "person.badge.plus")
                        }
                        .disabled(busyAction != nil)
                    }
                }

                if isOwner {
                    Section {
                        TextField("输入群头衔，留空清除", text: $titleDraft)
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                        Button {
                            saveTitle()
                        } label: {
                            Label("保存头衔", systemImage: "checkmark.circle")
                        }
                        .disabled(busyAction != nil || titleDraft.trimmingCharacters(in: .whitespacesAndNewlines) == (current.title ?? ""))
                    } header: {
                        Text("群头衔")
                    }
                }

                if canModerate {
                    Section {
                        Button(role: .destructive) {
                            confirmKick = true
                        } label: {
                            Label("移出群聊", systemImage: "person.badge.minus")
                        }
                        .disabled(busyAction != nil)
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("成员管理")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .sheet(isPresented: $showBanPicker) {
                BanDurationPickerSheet(memberName: current.displayName) { seconds in
                    setBan(duration: seconds, label: "已禁言 \(Self.formatDuration(seconds))")
                }
                .sheetDismissScope()
            }
            .confirmationDialog("移出群聊", isPresented: $confirmKick, titleVisibility: .visible) {
                Button("移出 \(current.displayName)", role: .destructive) { kick() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("该成员将不再位于本群中。")
            }
            .alert("操作失败", isPresented: Binding(
                get: { errorText != nil },
                set: { if !$0 { errorText = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
            .overlay {
                if busyAction != nil {
                    ZStack {
                        Color.black.opacity(0.12).ignoresSafeArea()
                        ProgressView().padding(18)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    static func formatDuration(_ seconds: Int) -> String {
        let d = seconds / 86400
        let h = (seconds % 86400) / 3600
        let m = (seconds % 3600) / 60
        var parts: [String] = []
        if d > 0 { parts.append("\(d)天") }
        if h > 0 { parts.append("\(h)小时") }
        if m > 0 { parts.append("\(m)分钟") }
        return parts.isEmpty ? "0分钟" : parts.joined()
    }

    private func setBan(duration: Int, label: String) {
        guard busyAction == nil else { return }
        busyAction = "正在设置禁言…"
        Task { @MainActor in
            do {
                try await app.setGroupBan(groupId: groupId, userId: current.userId, duration: duration)
                let until: Int64 = duration > 0 ? Int64(Date().timeIntervalSince1970) + Int64(duration) : 0
                let updated = MemberItem(userId: current.userId, nickname: current.nickname, card: current.card,
                                         avatar: current.avatar, role: current.role, title: current.title,
                                         shutUpTimestamp: until)
                apply(updated)
                toast = "\(label)：\(current.displayName)"
            } catch {
                if error.isOfflineError { errorText = "禁言设置失败：\(error.localizedDescription)" }
            }
            busyAction = nil
        }
    }

    private func setAdmin(enable: Bool) {
        guard busyAction == nil else { return }
        busyAction = enable ? "正在设为管理员…" : "正在取消管理员…"
        Task { @MainActor in
            do {
                try await app.setGroupAdmin(groupId: groupId, userId: current.userId, enable: enable)
                let updated = MemberItem(userId: current.userId, nickname: current.nickname, card: current.card,
                                         avatar: current.avatar, role: enable ? "admin" : "member",
                                         title: current.title, shutUpTimestamp: current.shutUpTimestamp)
                apply(updated)
                toast = enable ? "已设为管理员" : "已取消管理员"
            } catch {
                if error.isOfflineError { errorText = "设置管理员失败：\(error.localizedDescription)" }
            }
            busyAction = nil
        }
    }

    private func saveTitle() {
        guard isOwner, busyAction == nil else { return }
        let t = titleDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        busyAction = "正在保存头衔…"
        Task { @MainActor in
            do {
                try await app.setGroupSpecialTitle(groupId: groupId, userId: current.userId, title: t)
                let updated = MemberItem(userId: current.userId, nickname: current.nickname, card: current.card,
                                         avatar: current.avatar, role: current.role, title: t.isEmpty ? nil : t,
                                         shutUpTimestamp: current.shutUpTimestamp)
                apply(updated)
                toast = t.isEmpty ? "已清除群头衔" : "已更新群头衔"
            } catch {
                if error.isOfflineError { errorText = "修改头衔失败：\(error.localizedDescription)" }
            }
            busyAction = nil
        }
    }

    private func kick() {
        guard busyAction == nil else { return }
        busyAction = "正在移出群聊…"
        Task { @MainActor in
            do {
                try await app.kickGroupMember(groupId: groupId, userId: current.userId)
                members.removeAll { $0.userId == current.userId }
                busyAction = nil
                dismiss()
            } catch {
                if error.isOfflineError { errorText = "移出失败：\(error.localizedDescription)" }
                busyAction = nil
            }
        }
    }

    private func apply(_ updated: MemberItem) {
        current = updated
        if let idx = members.firstIndex(where: { $0.userId == updated.userId }) {
            members[idx] = updated
        }
    }
}

/// 禁言时长轮盘：最大 29 天 23 小时 59 分
struct BanDurationPickerSheet: View {
    let memberName: String
    let onConfirm: (Int) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var days = 0
    @State private var hours = 0
    @State private var minutes = 10

    private var hourRange: [Int] {
        Array(0...23)
    }

    private var totalSeconds: Int {
        days * 86400 + hours * 3600 + minutes * 60
    }

    var body: some View {
        QLNavigationStack {
            VStack(spacing: 14) {
                Text("禁言 \(memberName)")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.secondary)
                    .padding(.top, 10)

                HStack(spacing: 0) {
                    Picker("天", selection: $days) {
                        ForEach(0...29, id: \.self) { d in
                            Text("\(d)天").tag(d)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()

                    Picker("小时", selection: $hours) {
                        ForEach(hourRange, id: \.self) { h in
                            Text("\(h)小时").tag(h)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()

                    Picker("分钟", selection: $minutes) {
                        ForEach(0...59, id: \.self) { m in
                            Text("\(m)分钟").tag(m)
                        }
                    }
                    .pickerStyle(.wheel)
                    .frame(maxWidth: .infinity)
                    .clipped()
                }
                .frame(height: 216)

                Text("将禁言 \(GroupMemberActionSheet.formatDuration(totalSeconds))（上限 29天23小时59分）")
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Button {
                    onConfirm(totalSeconds)
                    dismiss()
                } label: {
                    Text("确定禁言")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.brand)
                .disabled(totalSeconds <= 0)
                .padding(.horizontal, 20)
                .padding(.bottom, 10)
                Spacer(minLength: 0)
            }
            .navigationTitle("禁言时长")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
        }
        .qlSheetHeight(420)
        .onAppear {
            days = 0
            hours = 0
            minutes = 10
        }
    }
}

struct GroupMemberRemoveSheet: View {
    let groupId: Int64
    let groupName: String
    @Binding var members: [MemberItem]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var selected: Set<Int64> = []
    @State private var confirming = false
    @State private var busy = false
    @State private var errorText: String? = nil

    private var candidates: [MemberItem] {
        members.filter { $0.role != "owner" && $0.userId != app.me?.userId }
    }
    private var selectedMembers: [MemberItem] {
        candidates.filter { selected.contains($0.userId) }
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section {
                    ForEach(candidates) { m in
                        Button {
                            if selected.contains(m.userId) { selected.remove(m.userId) } else { selected.insert(m.userId) }
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: selected.contains(m.userId) ? "checkmark.circle.fill" : "circle")
                                    .font(.system(size: 21))
                                    .foregroundStyle(selected.contains(m.userId) ? Color.red : Color.secondary)
                                MemberRow(member: m)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowInsets(EdgeInsets(top: 4, leading: 16, bottom: 4, trailing: 16))
                    }
                } header: {
                    Text("选择要移出的成员")
                }
            }
            .listStyle(.insetGrouped)
            .environment(\.defaultMinListRowHeight, 40)
            .navigationTitle("移除成员")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(selected.isEmpty ? "移出" : "移出(\(selected.count))") {
                        confirming = true
                    }
                    .disabled(selected.isEmpty || busy)
                    .tint(.red)
                }
            }
            .confirmationDialog("移出所选成员？", isPresented: $confirming, titleVisibility: .visible) {
                Button("移出 \(selected.count) 人", role: .destructive) { kickSelected() }
                Button("取消", role: .cancel) {}
            } message: {
                Text("被移出的成员将不再位于本群。")
            }
            .alert("操作失败", isPresented: Binding(
                get: { errorText != nil },
                set: { if !$0 { errorText = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
            .overlay {
                if busy {
                    ZStack {
                        Color.black.opacity(0.15).ignoresSafeArea()
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("正在移出…").font(.footnote)
                        }
                        .padding(18)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
            }
        }
    }

    private func kickSelected() {
        let targets = selectedMembers
        guard !targets.isEmpty else { return }
        busy = true
        Task { @MainActor in
            var failed: [String] = []
            for m in targets {
                do {
                    try await app.kickGroupMember(groupId: groupId, userId: m.userId)
                    members.removeAll { $0.userId == m.userId }
                    selected.remove(m.userId)
                } catch {
                    failed.append("\(m.displayName)：\(error.localizedDescription)")
                }
            }
            busy = false
            if failed.isEmpty {
                dismiss()
            } else {
                errorText = "部分成员移出失败：\n" + failed.joined(separator: "\n")
            }
        }
    }
}

// MARK: - 邀请 / 改群昵称

struct GroupInviteSheet: View {
    let groupId: Int64
    let groupName: String
    let avatar: String?
    @State private var copied = false
    @State private var showShare = false

    private var shareText: String {
        "加入 QQ 群「\(groupName)」\n群号：\(groupId)"
    }

    var body: some View {
        QLNavigationStack {
            Form {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(urlString: avatar, size: 56, isGroup: true)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(groupName).font(.headline).lineLimit(2)
                            Text(verbatim: "群号 \(groupId)").font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 2)
                }
                Section {
                    Button {
                        UIPasteboard.general.string = String(groupId)
                        copied = true
                    } label: {
                        Label(copied ? "已复制群号" : "复制群号", systemImage: copied ? "checkmark.circle.fill" : "doc.on.doc")
                    }
                    Button {
                        showShare = true
                    } label: {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 19, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .contentShape(Rectangle())
                    }
                    .accessibilityLabel("分享群名片")

                }
            }
            .navigationTitle("邀请好友")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
        }
        .sheet(isPresented: $showShare) {
            ShareSheetView(text: shareText)
        }
    }
}

// MARK: - 群文件查询与下载

private struct DownloadedGroupFile: Identifiable {
    let id = UUID()
    let url: URL
}

private struct GroupFilesCachePayload: Codable {
    let files: [GroupFileItem]
    let folders: [GroupFolderItem]
}

private func qlFormatFileSize(_ bytes: Int64) -> String {
    if bytes <= 0 { return "0 B" }
    return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
}

struct GroupFilesSheet: View {
    let groupId: Int64
    let groupName: String
    @EnvironmentObject private var app: AppState
    @State private var files: [GroupFileItem]
    @State private var folders: [GroupFolderItem]
    @State private var loading: Bool
    @State private var hasSnapshot: Bool
    @State private var errorText: String? = nil
    @State private var downloadError: String? = nil
    @State private var downloadingId: String? = nil
    @State private var downloaded: DownloadedGroupFile? = nil

    init(groupId: Int64, groupName: String) {
        self.groupId = groupId
        self.groupName = groupName
        let cached = ClientCacheStore.read(GroupFilesCachePayload.self, "group_files_root_\(groupId).json")
        _files = State(initialValue: cached?.files ?? [])
        _folders = State(initialValue: cached?.folders ?? [])
        _loading = State(initialValue: cached == nil)
        _hasSnapshot = State(initialValue: cached != nil)
    }

    var body: some View {
        QLNavigationStack {
            Group {
                if !hasSnapshot && (loading || errorText == nil) {
                    LoadingIndicator()
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let e = errorText, files.isEmpty && folders.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "exclamationmark.triangle.fill")
                            .font(.system(size: 34))
                            .foregroundStyle(.orange)
                        Text("加载群文件失败").font(.headline)
                        Text(e).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                        Button {
                            Task { await load() }
                        } label: {
                            Label("重试", systemImage: "arrow.clockwise")
                        }
                        .buttonStyle(.bordered)
                    }
                    .padding(.horizontal, 24)
                } else if files.isEmpty && folders.isEmpty {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                } else {
                    List {
                        if !folders.isEmpty {
                            Section("文件夹") {
                                ForEach(folders) { folder in
                                    NavigationLink {
                                        GroupFolderFilesPage(groupId: groupId, folder: folder)
                                    } label: {
                                        HStack(spacing: 12) {
                                            Image(systemName: "folder.fill")
                                                .font(.system(size: 22))
                                                .foregroundStyle(Color.orange)
                                            VStack(alignment: .leading, spacing: 2) {
                                                Text(folder.name).lineLimit(2)
                                                Text(verbatim: "\(max(folder.totalFileCount, 0)) 个文件")
                                                    .font(.caption)
                                                    .foregroundStyle(.secondary)
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        if !files.isEmpty {
                            Section("文件") {
                                ForEach(files) { file in
                                    fileRow(file)
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("群文件")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .task { await autoLoad() }
            .sheet(item: $downloaded) { item in
                ShareSheetView(items: [item.url])
            }
            .alert("下载失败", isPresented: Binding(
                get: { downloadError != nil },
                set: { if !$0 { downloadError = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(downloadError ?? "")
            }
        }
    }

    private func fileRow(_ file: GroupFileItem) -> some View {
        Button {
            startDownload(file)
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.brand)
                VStack(alignment: .leading, spacing: 3) {
                    Text(file.name)
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(verbatim: "\(qlFormatFileSize(file.size)) · \(TimeFmt.relative(file.uploadTime))" + (file.uploaderName.isEmpty ? "" : " · \(file.uploaderName)"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                if downloadingId == file.id {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "arrow.down.circle")
                        .font(.system(size: 20))
                        .foregroundStyle(Theme.brand)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(downloadingId != nil)
    }

    private func autoLoad() async {
        await load()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && !hasSnapshot && errorText == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await load()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func load() async {
        if !hasSnapshot { loading = true }
        errorText = nil
        defer { loading = false }
        do {
            let data = try await app.fetchGroupRootFiles(groupId: groupId)
            if files != data.files { files = data.files }
            if folders != data.folders { folders = data.folders }
            hasSnapshot = true
            ClientCacheStore.write(GroupFilesCachePayload(files: data.files, folders: data.folders),
                                   "group_files_root_\(groupId).json")
        } catch {
            if !hasSnapshot && error.isOfflineError { errorText = error.localizedDescription }

        }
    }

    private func startDownload(_ file: GroupFileItem) {
        guard downloadingId == nil else { return }
        downloadingId = file.id
        Task { @MainActor in
            defer { downloadingId = nil }
            do {
                let url = try await app.groupFileDownloadURL(groupId: groupId, fileId: file.fileId, busid: file.busid)
                let (tmp, _) = try await URLSession.shared.download(from: url)
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("QinglanDownloads", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let bad = CharacterSet(charactersIn: "/\\:\0")
                let safeName = file.name.components(separatedBy: bad).joined(separator: "_")
                let dest = dir.appendingPathComponent(safeName.isEmpty ? file.id.replacingOccurrences(of: "/", with: "_") : safeName)
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.moveItem(at: tmp, to: dest)
                downloaded = DownloadedGroupFile(url: dest)
            } catch {
                if error.isOfflineError { downloadError = "下载群文件失败：\(error.localizedDescription)" }
            }
        }
    }
}

struct GroupFolderFilesPage: View {
    let groupId: Int64
    let folder: GroupFolderItem
    @EnvironmentObject private var app: AppState
    @State private var files: [GroupFileItem]
    @State private var folders: [GroupFolderItem]
    @State private var loading: Bool
    @State private var hasSnapshot: Bool
    @State private var errorText: String? = nil
    @State private var downloadError: String? = nil
    @State private var downloadingId: String? = nil
    @State private var downloaded: DownloadedGroupFile? = nil

    init(groupId: Int64, folder: GroupFolderItem) {
        self.groupId = groupId
        self.folder = folder
        let key = "group_files_folder_\(ClientCacheStore.safeKey("\(groupId)-\(folder.folderId)")).json"
        let cached = ClientCacheStore.read(GroupFilesCachePayload.self, key)
        _files = State(initialValue: cached?.files ?? [])
        _folders = State(initialValue: cached?.folders ?? [])
        _loading = State(initialValue: cached == nil)
        _hasSnapshot = State(initialValue: cached != nil)
    }

    var body: some View {
        List {
            if !hasSnapshot && (loading || errorText == nil) {
                LoadingIndicator()
                    .frame(height: 220)
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)
            } else if let e = errorText, files.isEmpty && folders.isEmpty {
                Section {
                    Button {
                        Task { await load() }
                    } label: {
                        Label("加载失败，点击重试", systemImage: "arrow.clockwise")
                    }
                    Text(e).font(.footnote).foregroundStyle(.secondary)
                }
            } else if files.isEmpty && folders.isEmpty {
                EmptyView()
            } else {
                if !folders.isEmpty {
                    Section("文件夹") {
                        ForEach(folders) { f in
                            NavigationLink {
                                GroupFolderFilesPage(groupId: groupId, folder: f)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "folder.fill")
                                        .font(.system(size: 21))
                                        .foregroundStyle(Color.orange)
                                    Text(f.name).lineLimit(2)
                                }
                            }
                        }
                    }
                }
                if !files.isEmpty {
                    Section("文件") {
                        ForEach(files) { file in
                            Button {
                                startDownload(file)
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: "doc.fill")
                                        .font(.system(size: 21))
                                        .foregroundStyle(Theme.brand)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(file.name)
                                            .font(.system(size: 15, weight: .medium))
                                            .foregroundStyle(.primary)
                                            .lineLimit(2)
                                        Text(verbatim: "\(qlFormatFileSize(file.size)) · \(TimeFmt.relative(file.uploadTime))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 6)
                                    if downloadingId == file.id {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Image(systemName: "arrow.down.circle")
                                            .font(.system(size: 20))
                                            .foregroundStyle(Theme.brand)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(downloadingId != nil)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle(folder.name)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .task { await autoLoad() }
        .sheet(item: $downloaded) { item in
            ShareSheetView(items: [item.url])
        }
        .alert("下载失败", isPresented: Binding(
            get: { downloadError != nil },
            set: { if !$0 { downloadError = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(downloadError ?? "")
        }
    }

    private func autoLoad() async {
        await load()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && !hasSnapshot && errorText == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await load()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func load() async {
        if !hasSnapshot { loading = true }
        errorText = nil
        defer { loading = false }
        do {
            let data = try await app.fetchGroupFolderFiles(groupId: groupId, folderId: folder.folderId)
            if files != data.files { files = data.files }
            if folders != data.folders { folders = data.folders }
            hasSnapshot = true
            let key = "group_files_folder_\(ClientCacheStore.safeKey("\(groupId)-\(folder.folderId)")).json"
            ClientCacheStore.write(GroupFilesCachePayload(files: data.files, folders: data.folders), key)
        } catch {
            if !hasSnapshot && error.isOfflineError { errorText = error.localizedDescription }

        }
    }

    private func startDownload(_ file: GroupFileItem) {
        guard downloadingId == nil else { return }
        downloadingId = file.id
        Task { @MainActor in
            defer { downloadingId = nil }
            do {
                let url = try await app.groupFileDownloadURL(groupId: groupId, fileId: file.fileId, busid: file.busid)
                let (tmp, _) = try await URLSession.shared.download(from: url)
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("QinglanDownloads", isDirectory: true)
                try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let bad = CharacterSet(charactersIn: "/\\:\0")
                let safeName = file.name.components(separatedBy: bad).joined(separator: "_")
                let dest = dir.appendingPathComponent(safeName.isEmpty ? file.id.replacingOccurrences(of: "/", with: "_") : safeName)
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.moveItem(at: tmp, to: dest)
                downloaded = DownloadedGroupFile(url: dest)
            } catch {
                if error.isOfflineError { downloadError = "下载群文件失败：\(error.localizedDescription)" }
            }
        }
    }
}

// MARK: - 聊天记录搜索 / 相册 / 精华消息

struct ChatHistorySearchPage: View {
    let conversationKey: ConversationKey
    let title: String
    @EnvironmentObject private var app: AppState
    @State private var query = ""

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var results: [ChatMessage] {
        let q = trimmedQuery.lowercased()
        guard !q.isEmpty else { return [] }
        let all = app.messages(for: conversationKey).reversed()
        return all.filter { m in
            let text = (m.text ?? m.displayText).lowercased()
            let sender = (m.sender?.displayName ?? "").lowercased()
            return text.contains(q) || sender.contains(q)
        }
    }

    var body: some View {
        List {
            if !trimmedQuery.isEmpty {
                ForEach(results) { m in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(m.isMine ? "我" : (m.sender?.displayName ?? "成员"))
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.secondary)
                            Spacer()
                            Text(TimeFmt.chat(m.time))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(m.displayText)
                            .font(.system(size: 15))
                            .lineLimit(3)
                    }
                    .padding(.vertical, 2)
                }
            }
        }
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索聊天记录")
    }
}

struct GroupAlbumSheet: View {
    let conversationKey: ConversationKey
    @EnvironmentObject private var app: AppState

    private struct Photo: Identifiable {
        let id: Int
        let url: URL
    }

    private var photos: [Photo] {
        var out: [Photo] = []
        for m in app.messages(for: conversationKey) {
            guard let seg = m.imageSegment, let url = resolveURL(seg) else { continue }
            out.append(Photo(id: m.id, url: url))
        }
        return out.reversed()
    }

    private let cols = Array(repeating: GridItem(.flexible(), spacing: 3), count: 3)

    var body: some View {
        QLNavigationStack {
            Group {
                if photos.isEmpty {
                    Color(.systemGroupedBackground).ignoresSafeArea()
                } else {
                    ScrollView {
                        LazyVGrid(columns: cols, spacing: 3) {
                            ForEach(photos) { p in
                                Color.clear
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(
                                        AutoRetryImage(url: p.url)
                                    )
                                    .clipped()
                            }
                        }
                    }
                }
            }
            .navigationTitle("相册")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
        }
    }

    private func resolveURL(_ seg: MessageSegment) -> URL? {
        if let s = seg.data.values["url"], !s.isEmpty, let u = URL(string: s) { return u }
        if let f = seg.data.values["file"] {
            if f.hasPrefix("cpmedia:") {
                return app.api.mediaURL(for: String(f.dropFirst("cpmedia:".count)))
            }
            if f.hasPrefix("http://") || f.hasPrefix("https://") { return URL(string: f) }
        }
        return nil
    }
}

// MARK: - 群名称 / 群备注 / 群公告 / 精华消息

struct GroupNoticePage: View {
    let groupId: Int64
    let groupName: String
    let canPublish: Bool
    @Binding var notices: [GroupNoticeItem]
    @EnvironmentObject private var app: AppState
    @State private var loading = true
    @State private var didLoad = false
    @State private var loadError: String? = nil
    @State private var composing = false
    @State private var draft = ""
    @State private var sending = false
    @State private var composeError: String? = nil

    init(groupId: Int64, groupName: String, canPublish: Bool, notices: Binding<[GroupNoticeItem]>) {
        self.groupId = groupId
        self.groupName = groupName
        self.canPublish = canPublish
        self._notices = notices
        let cached = ClientCacheStore.read([GroupNoticeItem].self, "group_notices_\(groupId).json")
        _loading = State(initialValue: notices.wrappedValue.isEmpty && cached == nil)
    }

    var body: some View {
        List {
            if let err = loadError {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            if notices.isEmpty && (loading || (!didLoad && loadError == nil)) {
                Section {
                    LoadingIndicator()
                        .frame(height: 180)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
            } else if notices.isEmpty {
                EmptyView()
            } else {
                Section {
                    ForEach(notices) { notice in
                        noticeRow(notice)
                    }
                } header: {
                    Text(verbatim: "\(groupName) · 共 \(notices.count) 条")
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("群公告")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .navigationBarTrailing) {
                if canPublish {
                    Button {
                        draft = ""
                        composeError = nil
                        composing = true
                    } label: {
                        Label("发布", systemImage: "square.and.pencil")
                    }
                }
            }
        }
        .chevronBackButton()
        .task { await autoLoad() }
        .sheet(isPresented: $composing) {
            QLNavigationStack {
                Form {
                    Section {
                        TextEditor(text: $draft)
                            .frame(minHeight: 170)
                    } header: {
                        Text("公告内容")
                    }
                    if sending {
                        Section {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("正在发布…").foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .navigationTitle("发布群公告")
                .navigationBarTitleDisplayMode(.inline)
                .sheetCloseButton()
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("发布") { publish() }
                            .disabled(sending || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }
                .alert("发布失败", isPresented: Binding(
                    get: { composeError != nil },
                    set: { if !$0 { composeError = nil } }
                )) {
                    Button("好", role: .cancel) {}
                } message: {
                    Text(composeError ?? "")
                }
            }
            .sheetDismissScope()
        }
    }

    @ViewBuilder
    private func noticeRow(_ notice: GroupNoticeItem) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if !notice.text.isEmpty {
                Text(notice.text)
                    .font(.system(size: 15))
                    .textSelection(.enabled)
            }
            if !notice.imageURLs.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(notice.imageURLs, id: \.self) { urlString in
                            if let url = URL(string: urlString) {
                                AsyncImage(url: url) { phase in
                                    switch phase {
                                    case .success(let img):
                                        img.resizable().scaledToFill()
                                    case .failure:
                                        Image(systemName: "photo").foregroundStyle(.secondary)
                                    default:
                                        ProgressView()
                                    }
                                }
                                .frame(width: 112, height: 168)
                                .background(Color(.secondarySystemFill))
                                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .clipped()
                            }
                        }
                    }
                }
            }
            HStack {
                Text(TimeFmt.relative(notice.publishTime))
                Spacer()
                if let sid = notice.senderId {
                    Text(verbatim: "发布者 \(sid)")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding(.vertical, 3)
    }

    private func autoLoad() async {
        await load()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && notices.isEmpty && !didLoad && loadError == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await load()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func load() async {
        if notices.isEmpty, let cached = ClientCacheStore.read([GroupNoticeItem].self, "group_notices_\(groupId).json") {
            notices = cached
            loading = false
        }
        if notices.isEmpty { loading = true }
        loadError = nil
        defer { loading = false }
        do {
            let fresh = try await app.fetchGroupNotices(groupId: groupId)
            if notices != fresh { notices = fresh }
            ClientCacheStore.write(fresh, "group_notices_\(groupId).json")
            didLoad = true
            loadError = nil
        } catch {
            if notices.isEmpty && error.isOfflineError { loadError = "加载群公告失败：\(error.localizedDescription)" }

        }
    }

    private func publish() {
        let t = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !sending else { return }
        sending = true
        composeError = nil
        Task { @MainActor in
            do {
                try await app.publishGroupNotice(groupId: groupId, content: t)
                draft = ""
                composing = false
                sending = false
                await load()
            } catch {
                sending = false
                if error.isOfflineError { composeError = "发布失败：\(error.localizedDescription)" }
            }
        }
    }
}

struct GroupEssenceSheet: View {
    let groupId: Int64
    let groupName: String
    let canManage: Bool
    let myId: Int64?
    @EnvironmentObject private var app: AppState
    @State private var items: [EssenceMessageItem]
    @State private var loading: Bool
    @State private var hasSnapshot: Bool
    @State private var errorText: String? = nil
    @State private var busyId: Int64? = nil

    private var cacheKey: String { "group_essence_\(groupId).json" }

    init(groupId: Int64, groupName: String, canManage: Bool, myId: Int64?) {
        self.groupId = groupId
        self.groupName = groupName
        self.canManage = canManage
        self.myId = myId
        let cached = ClientCacheStore.read([EssenceMessageItem].self, "group_essence_\(groupId).json")
        _items = State(initialValue: cached ?? [])
        _loading = State(initialValue: cached == nil)
        _hasSnapshot = State(initialValue: cached != nil)
    }

    var body: some View {
        QLNavigationStack {
            List {
                if !hasSnapshot && (loading || errorText == nil) {
                    Section {
                        LoadingIndicator()
                            .frame(height: 180)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
                } else if items.isEmpty {
                    EmptyView()
                } else {
                    Section {
                        ForEach(items) { item in
                            let canDelete = canManage || item.senderId == myId
                            VStack(alignment: .leading, spacing: 6) {
                                HStack(spacing: 6) {
                                    Text(item.senderNick)
                                        .font(.system(size: 13, weight: .semibold))
                                        .foregroundStyle(.secondary)
                                    Spacer()
                                    if busyId == item.id {
                                        ProgressView().controlSize(.small)
                                    } else {
                                        Text(TimeFmt.relative(item.time))
                                            .font(.caption2)
                                            .foregroundStyle(.secondary)
                                    }
                                }
                                Text(item.text)
                                    .font(.system(size: 15))
                                    .lineLimit(6)
                                if let u = item.imageURL, let url = URL(string: u) {
                                    AutoRetryImage(url: url)
                                        .frame(width: 120, height: 160)
                                        .background(Color(.secondarySystemFill))
                                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                        .clipped()
                                }
                            }
                            .padding(.vertical, 3)
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                if canDelete {
                                    Button(role: .destructive) {
                                        remove(item)
                                    } label: {
                                        Label("移出精华", systemImage: "star.slash")
                                    }
                                    .disabled(busyId != nil)
                                }
                            }
                        }
                    } header: {
                        Text(verbatim: "\(groupName) · 共 \(items.count) 条")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("精华消息")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .task { await autoLoad() }
            .alert("操作失败", isPresented: Binding(
                get: { errorText != nil },
                set: { if !$0 { errorText = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(errorText ?? "")
            }
        }
    }

    private func autoLoad() async {
        await load()
        var delay: UInt64 = 2_000_000_000
        while !Task.isCancelled && !hasSnapshot && errorText == nil {
            try? await Task.sleep(nanoseconds: delay)
            if Task.isCancelled { return }
            await load()
            delay = min(delay + 2_000_000_000, 10_000_000_000)
        }
    }

    private func load() async {
        if !hasSnapshot { loading = true; errorText = nil }
        defer { loading = false }
        do {
            let fresh = try await app.fetchEssenceMessages(groupId: groupId)
            if items != fresh { items = fresh }
            hasSnapshot = true
            ClientCacheStore.write(fresh, cacheKey)
        } catch {
            if !hasSnapshot && error.isOfflineError { errorText = "加载精华消息失败：\(error.localizedDescription)" }

        }
    }

    private func remove(_ item: EssenceMessageItem) {
        guard busyId == nil else { return }
        busyId = item.id
        Task { @MainActor in
            do {
                try await app.removeEssenceMessage(messageId: item.id)
                items.removeAll { $0.id == item.id }
                ClientCacheStore.write(items, cacheKey)
            } catch {
                if error.isOfflineError { errorText = "移出精华失败：\(error.localizedDescription)" }
            }
            busyId = nil
        }
    }
}

// MARK: - 发送个人名片 / 群名片：选择会话

private struct SendPickerAlertInfo: Identifiable {
    let id = UUID()
    let title: String
    let message: String
    let dismissOnConfirm: Bool
}

struct SendToConversationSheet: View {
    let card: QQContactCard
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var sendingKey: ConversationKey? = nil
    @State private var alertInfo: SendPickerAlertInfo? = nil

    private var filteredGroups: [GroupItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return app.groups }
        return app.groups.filter {
            $0.displayName.lowercased().contains(q) || String($0.groupId).contains(q)
        }
    }

    private var filteredFriends: [FriendItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return app.friends }
        return app.friends.filter { f in
            f.displayName.lowercased().contains(q)
                || (f.nickname ?? "").lowercased().contains(q)
                || (f.remark ?? "").lowercased().contains(q)
                || String(f.userId).contains(q)
        }
    }

    private var cardTitle: String {
        app.contactName(for: card)
    }

    private var cardAvatar: String? {
        app.contactAvatar(for: card)
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section {
                    HStack(spacing: 12) {
                        AvatarView(urlString: cardAvatar, size: 42)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(cardTitle)
                                .font(.system(size: 16, weight: .semibold))
                                .lineLimit(1)
                            Text("\(card.kindLabel) · \(card.subtitle)")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                if !filteredGroups.isEmpty {
                    Section("群聊") {
                        ForEach(filteredGroups) { group in
                            conversationRow(
                                title: group.displayName,
                                subtitle: "群聊 · 群号 \(group.groupId)",
                                avatar: group.avatar,
                                key: .group(group.groupId)
                            )
                        }
                    }
                }

                if !filteredFriends.isEmpty {
                    Section("好友") {
                        ForEach(filteredFriends) { friend in
                            let nick = (friend.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let sub = (!nick.isEmpty && nick != friend.displayName)
                                ? "QQ \(friend.userId) · \(nick)"
                                : "QQ \(friend.userId)"
                            conversationRow(
                                title: friend.displayName,
                                subtitle: sub,
                                avatar: friend.avatar,
                                key: .friend(friend.userId)
                            )
                        }
                    }
                }


            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索群聊或好友")
            .navigationTitle("发送到")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .interactiveDismissDisabled(sendingKey != nil)
            .alert(alertInfo?.title ?? "", isPresented: Binding(
                get: { alertInfo != nil },
                set: { if !$0 { alertInfo = nil } }
            )) {
                Button("好") {
                    let shouldDismiss = alertInfo?.dismissOnConfirm ?? false
                    alertInfo = nil
                    if shouldDismiss { dismiss() }
                }
            } message: {
                Text(alertInfo?.message ?? "")
            }
        }
    }

    private func conversationRow(title: String, subtitle: String, avatar: String?,
                                 key: ConversationKey) -> some View {
        Button {
            send(to: key, title: title)
        } label: {
            HStack(spacing: 12) {
                AvatarView(urlString: avatar, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if sendingKey == key {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(sendingKey != nil)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    private func send(to key: ConversationKey, title: String) {
        guard sendingKey == nil else { return }
        sendingKey = key
        Task { @MainActor in
            do {
                try await app.sendContactCard(card, to: key)
                sendingKey = nil
                // 发送成功直接关闭，不再弹额外提示
                dismiss()
            } catch {
                sendingKey = nil
                // 失败提示隐藏：只有断网才提示，其余失败已自动重试
                if error.isOfflineError {
                    alertInfo = SendPickerAlertInfo(
                        title: "网络已断开",
                        message: error.localizedDescription,
                        dismissOnConfirm: false
                    )
                }
            }
        }
    }
}

// MARK: - 转发消息到其他会话

struct ForwardMessageSheet: View {
    let message: ChatMessage
    let sourceTitle: String
    @EnvironmentObject private var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var sendingKey: ConversationKey? = nil
    @State private var offlineError: String? = nil

    private var filteredGroups: [GroupItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return app.groups }
        return app.groups.filter {
            $0.displayName.lowercased().contains(q) || String($0.groupId).contains(q)
        }
    }

    private var filteredFriends: [FriendItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return app.friends }
        return app.friends.filter { f in
            f.displayName.lowercased().contains(q)
                || (f.nickname ?? "").lowercased().contains(q)
                || (f.remark ?? "").lowercased().contains(q)
                || String(f.userId).contains(q)
        }
    }

    private var previewText: String {
        if message.isStickerImage { return "[表情]" }
        if message.imageSegment != nil { return "[图片]" }
        if let seg = message.fileSegment { return seg.data.values["name"] ?? "[文件]" }
        if let card = message.contactCard { return "[\(card.kindLabel)]" }
        if let card = message.card { return card.headline }
        if let md = message.markdownCard { return md.previewText }
        let t = app.displayText(for: message).trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? message.displayText : t
    }

    var body: some View {
        QLNavigationStack {
            List {
                Section("转发内容") {
                    HStack(spacing: 10) {
                        Image(systemName: "arrowshape.turn.up.right.fill")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(Theme.brand)
                            .frame(width: 26)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(previewText)
                                .font(.system(size: 15))
                                .foregroundStyle(.primary)
                                .lineLimit(2)
                            Text("来自「\(sourceTitle)」")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                        Spacer(minLength: 0)
                    }
                    .listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16))
                }

                if !filteredGroups.isEmpty {
                    Section("群聊") {
                        ForEach(filteredGroups) { group in
                            conversationRow(
                                title: group.displayName,
                                subtitle: "群聊 · 群号 \(group.groupId)",
                                avatar: group.avatar,
                                key: .group(group.groupId)
                            )
                        }
                    }
                }

                if !filteredFriends.isEmpty {
                    Section("好友") {
                        ForEach(filteredFriends) { friend in
                            let nick = (friend.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                            let sub = (!nick.isEmpty && nick != friend.displayName)
                                ? "QQ \(friend.userId) · \(nick)"
                                : "QQ \(friend.userId)"
                            conversationRow(
                                title: friend.displayName,
                                subtitle: sub,
                                avatar: friend.avatar,
                                key: .friend(friend.userId)
                            )
                        }
                    }
                }


            }
            .listStyle(.insetGrouped)
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索群聊或好友")
            .navigationTitle("转发到")
            .navigationBarTitleDisplayMode(.inline)
            .sheetCloseButton()
            .interactiveDismissDisabled(sendingKey != nil)
            .alert("网络已断开", isPresented: Binding(
                get: { offlineError != nil },
                set: { if !$0 { offlineError = nil } }
            )) {
                Button("好", role: .cancel) {}
            } message: {
                Text(offlineError ?? "")
            }
        }
    }

    private func conversationRow(title: String, subtitle: String, avatar: String?,
                                 key: ConversationKey) -> some View {
        Button {
            forward(to: key)
        } label: {
            HStack(spacing: 12) {
                AvatarView(urlString: avatar, size: 42)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if sendingKey == key {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(Color(.tertiaryLabel))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(sendingKey != nil)
        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
    }

    private func forward(to key: ConversationKey) {
        guard sendingKey == nil else { return }
        sendingKey = key
        Task { @MainActor in
            do {
                try await app.forwardMessage(message, to: key)
                sendingKey = nil
                dismiss()
            } catch {
                sendingKey = nil
                // 失败提示隐藏：只有断网才提示
                if error.isOfflineError { offlineError = error.localizedDescription }
            }
        }
    }
}