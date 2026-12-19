import SwiftUI
import UniformTypeIdentifiers

// MARK: - 个人主页（含设置）

struct ProfileView: View {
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
                Section {
                    VStack(spacing: 10) {
                        AvatarView(urlString: app.me?.avatar, size: 84)
                        Text(app.me?.nickname?.isEmpty == false ? (app.me?.nickname ?? "我") : "青岚聊天")
                            .font(.title3.weight(.semibold))
                            .lineLimit(1)
                        HStack(spacing: 6) {
                            Circle()
                                .fill(app.socketConnected ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(app.socketConnected ? "在线" : "离线")
                                .font(.footnote)
                                .foregroundStyle(.secondary)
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

                Section("服务器设置") {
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
                        Text("最新消息序号")
                        Spacer()
                        Text(verbatim: String(app.latestSeq))
                            .foregroundStyle(.secondary)
                    }
                    HStack {
                        Text("实时通道")
                        Spacer()
                        Text(app.socketConnected ? "WSS 已连接" : "未连接")
                            .foregroundStyle(app.socketConnected ? Theme.brand : .secondary)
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
                    Text("当前服务器使用自签证书，保持“允许自签证书”开启即可连接。边缘 Access Key 的值见 212 的 /etc/nginx/cloudpeak-relay.key。")
                }
            }
            .navigationTitle("个人主页")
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
            testMessage = "连接成功：\(m.nickname ?? "")（\(String(m.userId ?? 0))）· latest_seq=\(String(m.latestSeq ?? 0))"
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

// MARK: - 对话信息与管理

struct ConversationInfoSheet: View {
    let target: ChatTarget
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var members: [MemberItem] = []
    @State private var loadingMembers = false
    @State private var memberError: String?
    @State private var copyTip: String?

    private var groupIdValue: Int64? {
        if case .group(let id) = target.key { return id }
        return nil
    }
    private var friendIdValue: Int64? {
        if case .friend(let id) = target.key { return id }
        return nil
    }
    private var groupItem: GroupItem? {
        guard let gid = groupIdValue else { return nil }
        return app.groups.first(where: { $0.groupId == gid })
    }
    private var friendItem: FriendItem? {
        guard let uid = friendIdValue else { return nil }
        return app.friends.first(where: { $0.userId == uid })
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: 14) {
                        AvatarView(urlString: target.avatar ?? groupItem?.avatar ?? friendItem?.avatar, size: 60, isGroup: target.isGroup)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(target.title)
                                .font(.headline)
                                .lineLimit(2)
                            if let gid = groupIdValue {
                                Text(verbatim: "群号 \(gid)")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                            if let uid = friendIdValue {
                                Text(verbatim: "QQ \(uid)")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }

                if target.isGroup {
                    Section("群管理") {
                        LabeledContent("群名称", value: groupItem?.displayName ?? target.title)
                        if let count = groupItem?.memberCount {
                            LabeledContent("群成员", value: "\(String(count)) / \(String(groupItem?.maxMemberCount ?? 0))")
                        }
                        Button {
                            if let gid = groupIdValue {
                                UIPasteboard.general.string = String(gid)
                                copyTip = "已复制群号"
                            }
                        } label: {
                            Label("复制群号", systemImage: "doc.on.doc")
                        }
                        if let tip = copyTip {
                            Text(tip).font(.footnote).foregroundStyle(.secondary)
                        }
                    }

                    Section {
                        if loadingMembers {
                            HStack(spacing: 8) {
                                ProgressView()
                                Text("正在加载群成员…").foregroundStyle(.secondary)
                            }
                        } else if let err = memberError {
                            Text(err).font(.footnote).foregroundStyle(.secondary)
                        } else if members.isEmpty {
                            Text("暂无成员信息").font(.footnote).foregroundStyle(.secondary)
                        } else {
                            ForEach(members) { member in
                                MemberRow(member: member)
                            }
                        }
                    } header: {
                        Text(verbatim: "群成员（\(members.count)）")
                    }
                } else {
                    Section("好友管理") {
                        if let f = friendItem {
                            LabeledContent("昵称", value: f.nickname ?? "—")
                            if let remark = f.remark, !remark.isEmpty {
                                LabeledContent("备注", value: remark)
                            }
                        }
                        if let uid = friendIdValue {
                            LabeledContent("QQ 号", value: String(uid))
                            Button {
                                UIPasteboard.general.string = String(uid)
                                copyTip = "已复制 QQ 号"
                            } label: {
                                Label("复制 QQ 号", systemImage: "doc.on.doc")
                            }
                        }
                        if let tip = copyTip {
                            Text(tip).font(.footnote).foregroundStyle(.secondary)
                        }
                    }
                }
            }
            .navigationTitle(target.isGroup ? "群管理" : "好友管理")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .task {
                if target.isGroup { await loadMembers() }
            }
        }
    }

    private func loadMembers() async {
        guard let gid = groupIdValue else { return }
        loadingMembers = true
        memberError = nil
        defer { loadingMembers = false }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            members = ConversationInfoSheet.demoMembers
            return
        }
        do {
            let data = try await app.api.groupMembers(groupId: gid)
            members = data.members
        } catch {
            memberError = "加载群成员失败：\(error.localizedDescription)"
        }
    }

    static let demoMembers: [MemberItem] = [
        MemberItem(userId: 193415929, nickname: "晚风", card: "晚风", avatar: "https://q1.qlogo.cn/g?b=qq&nk=193415929&s=100", role: "owner", title: "腐竹"),
        MemberItem(userId: 921400473, nickname: "星野", card: "星野", avatar: "https://q1.qlogo.cn/g?b=qq&nk=921400473&s=100", role: "admin", title: "建筑师"),
        MemberItem(userId: 473204883, nickname: "阿哲", card: "阿哲", avatar: "https://q1.qlogo.cn/g?b=qq&nk=473204883&s=100", role: "member", title: "萌新"),
        MemberItem(userId: 1848307616, nickname: "橘子", card: "橘子", avatar: "https://q1.qlogo.cn/g?b=qq&nk=1848307616&s=100", role: "member", title: nil),
        MemberItem(userId: 3136560962, nickname: "小北", card: "小北", avatar: "https://q1.qlogo.cn/g?b=qq&nk=3136560962&s=100", role: "member", title: "水群"),
        MemberItem(userId: 3319085316, nickname: "松饼", card: "松饼", avatar: "https://q1.qlogo.cn/g?b=qq&nk=3319085316&s=100", role: "member", title: nil)
    ]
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
        .padding(.vertical, 2)
    }
}

// MARK: - 传文件

struct FileTransferSheet: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject var app: AppState
    @State private var pickedTarget: ChatTarget?
    @State private var showPicker = false
    @State private var sending = false
    @State private var sentFileName: String?
    @State private var sentToTitle: String?
    @State private var errorText: String?

    private var targets: [ChatTarget] {
        var out: [ChatTarget] = []
        for g in app.groups {
            out.append(ChatTarget(key: .group(g.groupId), title: g.displayName, avatar: g.avatar, isGroup: true))
        }
        for f in app.friends {
            out.append(ChatTarget(key: .friend(f.userId), title: f.displayName, avatar: f.avatar, isGroup: false))
        }
        return out
    }

    var body: some View {
        NavigationStack {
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
                        } footer: {
                            Text("单个文件上限 20 MB，支持文档、压缩包、音视频等任意类型。")
                        }
                    }
                    .listStyle(.insetGrouped)
                }
            }
            .navigationTitle("传文件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showPicker, allowedContentTypes: [.item], allowsMultipleSelection: false) { result in
                switch result {
                case .success(let urls):
                    guard let url = urls.first, let target = pickedTarget else { return }
                    handlePicked(url: url, target: target)
                case .failure(let err):
                    errorText = "选择文件失败：\(err.localizedDescription)"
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
                errorText = "发送失败：\(error.localizedDescription)"
            }
        }
    }
}
