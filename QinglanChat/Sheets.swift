import SwiftUI

struct SettingsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @State private var testing = false
    @State private var testMessage: String?
    @State private var saving = false

    private var baseURLBinding: Binding<String> {
        Binding(get: { app.settings.baseURL }, set: { app.settings.baseURL = $0 })
    }
    private var edgeKeyBinding: Binding<String> {
        Binding(get: { app.settings.edgeKey }, set: { app.settings.edgeKey = $0 })
    }
    private var allowSelfSignedBinding: Binding<Bool> {
        Binding(get: { app.settings.allowSelfSigned }, set: { app.settings.allowSelfSigned = $0 })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("服务器") {
                    TextField("API 基础地址", text: baseURLBinding)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .keyboardType(.URL)
                    SecureField("边缘 Access Key", text: edgeKeyBinding)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    Toggle("允许自签证书", isOn: allowSelfSignedBinding)
                }

                Section("当前连接") {
                    HStack {
                        Text("登录账号")
                        Spacer()
                        Text(app.me?.nickname ?? "—")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("QQ 号")
                        Spacer()
                        Text(app.me?.userId.map { String($0) } ?? "—")
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("实时通道")
                        Spacer()
                        Text(app.socketConnected ? "WSS 已连接" : "未连接")
                            .foregroundStyle(app.socketConnected ? Theme.brand : .secondary)
                    }
                    HStack {
                        Text("最新消息序号")
                        Spacer()
                        Text(String(app.latestSeq))
                            .foregroundStyle(.secondary)
                    }
                }

                Section {
                    Button {
                        Task { await saveAndReconnect() }
                    } label: {
                        HStack(spacing: 8) {
                            if saving { ProgressView() }
                            Label(saving ? "正在重新连接…" : "保存并重新连接", systemImage: "arrow.clockwise")
                        }
                    }
                    .disabled(saving)
                    Button {
                        Task { await testConnection() }
                    } label: {
                        HStack(spacing: 8) {
                            Label("测试连接", systemImage: "bolt.horizontal")
                            if testing { Spacer(); ProgressView() }
                        }
                    }
                    .disabled(testing)
                    if let testMessage = testMessage {
                        Text(testMessage)
                            .font(.footnote)
                            .foregroundStyle(testMessage.hasPrefix("连接成功") ? Theme.brand : Color.red)
                    }
                } footer: {
                    Text("当前服务器使用自签证书，保持“允许自签证书”开启即可连接。点左上角头像也可以随时打开这个设置页。")
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }

    private func testConnection() async {
        testing = true
        defer { testing = false }
        do {
            let m = try await app.api.me()
            testMessage = "连接成功：\(m.nickname ?? "")（\(m.userId ?? 0)）· latest_seq=\(m.latestSeq ?? 0)"
        } catch {
            testMessage = "连接失败：\(error.localizedDescription)"
        }
    }

    private func saveAndReconnect() async {
        saving = true
        await app.reloadAfterSettingsChange()
        saving = false
        dismiss()
    }
}

struct CreateGroupSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var tip = ""

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(spacing: 12) {
                        Image(systemName: "person.3.fill")
                            .font(.system(size: 44))
                            .foregroundStyle(Theme.brand)
                        Text("创建 QQ 群聊")
                            .font(.headline)
                        Text("QQ 机器人接口不支持第三方直接建群。点击下方按钮会打开 QQ，在 QQ 里选择好友完成建群；建好后回到消息页下拉刷新即可看到新群。")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
                }
                Section {
                    Button {
                        openExternal("mqqapi://") { ok in
                            if !ok { tip = "无法打开 QQ，请确认已安装 QQ" }
                        }
                    } label: {
                        Label("打开 QQ 创建群聊", systemImage: "arrow.up.right.square.fill")
                    }
                    Button {
                        tip = "建群后回到消息页下拉刷新即可"
                    } label: {
                        Label("我知道了", systemImage: "checkmark.circle")
                    }
                }
                if !tip.isEmpty {
                    Section {
                        Text(tip).font(.footnote).foregroundStyle(Theme.brand)
                    }
                }
            }
            .navigationTitle("建群")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }
}

struct AddFriendSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @State private var qq = ""
    @State private var tip = ""

    private var trimmedQQ: String {
        qq.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var matchedFriend: FriendItem? {
        guard !trimmedQQ.isEmpty else { return nil }
        return app.friends.first(where: { String($0.userId) == trimmedQQ })
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("按 QQ 号添加好友") {
                    TextField("输入 QQ 号", text: $qq)
                        .keyboardType(.numberPad)
                    Button {
                        openQQProfile()
                    } label: {
                        Label("打开 QQ 资料卡", systemImage: "person.crop.circle.badge.plus")
                    }
                    .disabled(trimmedQQ.isEmpty)
                    Button {
                        UIPasteboard.general.string = trimmedQQ
                        tip = "已复制 QQ 号：\(trimmedQQ)"
                    } label: {
                        Label("复制 QQ 号", systemImage: "doc.on.doc")
                    }
                    .disabled(trimmedQQ.isEmpty)
                    if let found = matchedFriend {
                        HStack(spacing: 10) {
                            AvatarView(urlString: found.avatar, size: 38)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(found.displayName).font(.subheadline.weight(.semibold))
                                Text("已在好友列表中").font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                Section {
                    Text("QQ 暂不开放通过接口直接发起加好友请求，这里会跳转 QQ 资料卡；也可以在 QQ 内搜索该号码添加。")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
                if !tip.isEmpty {
                    Section {
                        Text(tip).font(.footnote).foregroundStyle(Theme.brand)
                    }
                }
            }
            .navigationTitle("加好友")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
    }

    private func openQQProfile() {
        let number = trimmedQQ
        guard !number.isEmpty else { return }
        openExternal("mqqapi://card/show_pslcard?src_type=internal&version=1&uin=\(number)&card_type=person") { ok in
            if !ok { tip = "无法打开 QQ，请确认已安装 QQ" }
        }
    }
}
