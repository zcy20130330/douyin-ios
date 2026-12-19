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
                            VStack(alignment: .leading, spacing: 2) {
                                Text("配置项")
                                Text("默认用户名、配置文件与人格")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    NavigationLink {
                        AstrabotPluginsPage()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "puzzlepiece.extension.fill")
                                .foregroundStyle(Theme.brand)
                                .frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("插件管理")
                                Text(isDemoPreview ? "5 个已安装插件" : "启用、停用与重载插件")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    Text("Astrabot")
                } footer: {
                    Text("API Key 在 Astrabot 面板「设置 → OpenAPI」创建，建议授予 config 与 plugin 权限。")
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
            .chevronBackButton()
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

/// 好友管理页（沿用原有只读资料）
struct FriendInfoSheet: View {
    let target: ChatTarget
    @EnvironmentObject private var app: AppState
    @State private var copyTip: String?

    private var friendIdValue: Int64? {
        if case .friend(let id) = target.key { return id }
        return nil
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
                        AvatarView(urlString: target.avatar ?? friendItem?.avatar, size: 60)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(target.title).font(.headline).lineLimit(2)
                            if let uid = friendIdValue {
                                Text(verbatim: "QQ \(uid)").font(.footnote).foregroundStyle(.secondary)
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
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
            .listStyle(.insetGrouped)
            .navigationTitle("好友管理")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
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
            out.append(ChatTarget(key: .group(g.groupId), title: app.groupTitle(g), avatar: g.avatar, isGroup: true))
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
            .chevronBackButton()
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

// MARK: - 群聊「聊天信息」页

struct GroupChatInfoView: View {
    let target: ChatTarget
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var members: [MemberItem] = []
    @State private var loadingMembers = false
    @State private var memberError: String?
    @State private var showInvite = false
    @State private var showRemoveSheet = false
    @State private var showFileTransfer = false
    @State private var showAlbum = false
    @State private var showEssence = false
    @State private var showLeaveConfirm = false
    @State private var notices: [GroupNoticeItem] = []
    @State private var leaving = false
    @State private var errorText: String?
    @State private var toast: String?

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
    private var currentTitleText: String {
        let t = (myMember?.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "未设置" : t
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

    var body: some View {
        NavigationStack {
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
                        if isAdmin {
                            NavigationLink {
                                GroupNameEditPage(groupId: gid, initialName: groupName)
                            } label: {
                                LabeledContent("群名称", value: groupName)
                            }
                        } else {
                            LabeledContent("群名称", value: groupName)
                        }
                        NavigationLink {
                            GroupRemarkEditPage(groupId: gid,
                                                initialRemark: app.groupRemarkValue(groupId: gid))
                        } label: {
                            LabeledContent("群备注", value: remarkDisplay)
                        }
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
                        appButton("文件", "folder.fill", Color.orange) { showFileTransfer = true }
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
                    if let gid = groupId, let uid = myId {
                        NavigationLink {
                            GroupCardEditPage(groupId: gid, userId: uid,
                                              initialCard: myMember?.card ?? "", members: $members)
                        } label: {
                            HStack {
                                Text("我在本群的昵称")
                                Spacer(minLength: 10)
                                Text(currentCardText)
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }
                    LabeledContent("我的群头衔", value: currentTitleText)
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
            .chevronBackButton()
            .task {
                await loadMembers()
                await loadNotices()
            }
            .refreshable {
                await loadMembers()
                await loadNotices()
            }
            .sheet(isPresented: $showInvite) {
                if let gid = groupId {
                    GroupInviteSheet(groupId: gid, groupName: groupName, avatar: groupAvatar)
                }
            }
            .sheet(isPresented: $showRemoveSheet) {
                if let gid = groupId {
                    GroupMemberRemoveSheet(groupId: gid, groupName: groupName, members: $members)
                }
            }
            .sheet(isPresented: $showFileTransfer) { FileTransferSheet() }
            .sheet(isPresented: $showAlbum) { GroupAlbumSheet(conversationKey: target.key) }
            .sheet(isPresented: $showEssence) {
                if let gid = groupId {
                    GroupEssenceSheet(groupId: gid, groupName: groupName,
                                      canManage: isAdmin, myId: myId)
                }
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
            .overlay(alignment: .top) {
                if let t = toast {
                    Text(t)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.78)))
                        .padding(.top, 8)
                        .transition(.opacity)
                }
            }
        }
    }

    // MARK: 头部

    private var headerRow: some View {
        HStack(alignment: .center, spacing: 14) {
            AvatarView(urlString: groupAvatar, size: 64, isGroup: true)
            VStack(alignment: .leading, spacing: 5) {
                Text(groupName)
                    .font(.system(size: 22, weight: .bold))
                    .lineLimit(2)
                HStack(spacing: 8) {
                    if let gid = groupId {
                        Text(verbatim: "群号 \(gid)")
                            .font(.system(size: 14))
                            .foregroundStyle(.secondary)
                    }
                    Button {
                        if let gid = groupId {
                            UIPasteboard.general.string = String(gid)
                            showToast("已复制群号")
                        }
                    } label: {
                        Image(systemName: "qrcode")
                            .font(.system(size: 16))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("复制群号")
                }
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 群成员

    @ViewBuilder
    private var memberSection: some View {
        Section {
            if let gid = groupId {
                NavigationLink {
                    GroupMemberListPage(groupId: gid, groupName: groupName, members: members)
                } label: {
                    HStack {
                        Text("群成员")
                        Spacer()
                        if loadingMembers {
                            ProgressView().controlSize(.small)
                        } else {
                            Text(verbatim: "\(memberTotal)人")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }
            if let err = memberError {
                Text(err).font(.footnote).foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 14) {
                    LazyVGrid(columns: gridCols, spacing: 14) {
                        ForEach(Array(members.prefix(14))) { member in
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
                    if members.isEmpty && loadingMembers {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载群成员…").font(.footnote).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                .padding(.vertical, 6)
                .listRowSeparator(.hidden)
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
        if members.isEmpty { loadingMembers = true }
        memberError = nil
        defer { loadingMembers = false }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            members = ConversationInfoSheet.demoMembers
            if let uid = myId, let m = members.first(where: { $0.userId == uid }) {
                app.groupRoles[gid] = m.role ?? "member"
            }
            return
        }
        do {
            let data = try await app.api.groupMembers(groupId: gid)
            members = data.members
            if let uid = myId, let m = members.first(where: { $0.userId == uid }) {
                app.groupRoles[gid] = m.role ?? "member"
            }
        } catch {
            memberError = "加载群成员失败：\(error.localizedDescription)"
        }
    }

    private func loadNotices() async {
        guard let gid = groupId else { return }
        do {
            notices = try await app.fetchGroupNotices(groupId: gid)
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
                errorText = "退出群聊失败：\(error.localizedDescription)"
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
                ForEach(members) { MemberRow(member: $0) }
            } header: {
                Text(verbatim: "群成员（\(members.count)）")
            }
        }
        .listStyle(.insetGrouped)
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
    @State private var allShut = false
    @State private var infoLoaded = false
    @State private var loadingInfo = true
    @State private var infoError: String?
    @State private var selectedMember: MemberItem?
    @State private var pendingKick: MemberItem?
    @State private var errorText: String?
    @State private var busy = false
    @State private var toast: String?

    private var myId: Int64? { app.me?.userId }
    private var manageable: [MemberItem] {
        members.filter { $0.role != "owner" && $0.userId != myId }
    }

    var body: some View {
        List {
            Section {
                if loadingInfo && !infoLoaded {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在加载群设置…").foregroundStyle(.secondary)
                    }
                } else if infoLoaded {
                    Toggle("全员禁言", isOn: Binding(
                        get: { allShut },
                        set: { newValue in setWholeBan(newValue) }
                    ))
                    .disabled(busy)
                } else {
                    Button {
                        Task { await loadInfo() }
                    } label: {
                        Label("加载群设置失败，点击重试", systemImage: "arrow.clockwise")
                    }
                    if let e = infoError {
                        Text(e).font(.footnote).foregroundStyle(.secondary)
                    }
                }
            } header: {
                Text("群设置")
            } footer: {
                Text("开启全员禁言后，仅群主和管理员可以发言。")
            }

            Section {
                if manageable.isEmpty {
                    Text("暂无可管理的成员").foregroundStyle(.secondary)
                } else {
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
                        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                            Button(role: .destructive) {
                                pendingKick = member
                            } label: {
                                Label("移出群聊", systemImage: "person.badge.minus")
                            }
                        }
                    }
                }
            } header: {
                Text("成员管理")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("群管理")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .task { await loadInfo() }
        .sheet(item: $selectedMember) { member in
            GroupMemberActionSheet(groupId: groupId, groupName: groupName,
                                   member: member, isOwner: isOwner, members: $members)
        }
        .confirmationDialog("移出群聊", isPresented: Binding(
            get: { pendingKick != nil },
            set: { if !$0 { pendingKick = nil } }
        ), titleVisibility: .visible) {
            if let m = pendingKick {
                Button("移出 \(m.displayName)", role: .destructive) { kick(m) }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("移出后对方将不再位于「\(groupName)」中。")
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
        .overlay(alignment: .top) {
            if let t = toast {
                Text(t)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .padding(.top, 8)
            }
        }
    }

    private func loadInfo() async {
        loadingInfo = true
        infoError = nil
        defer { loadingInfo = false }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            allShut = false
            infoLoaded = true
            return
        }
        do {
            let detail = try await app.fetchGroupDetail(groupId: groupId)
            allShut = detail.allShut
            infoLoaded = true
        } catch {
            infoLoaded = false
            infoError = error.localizedDescription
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
                errorText = "设置全员禁言失败：\(error.localizedDescription)"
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
                errorText = "移出失败：\(error.localizedDescription)"
            }
            busy = false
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
    @State private var busyAction: String?
    @State private var errorText: String?
    @State private var toast: String?
    @State private var confirmKick = false

    init(groupId: Int64, groupName: String, member: MemberItem, isOwner: Bool, members: Binding<[MemberItem]>) {
        self.groupId = groupId
        self.groupName = groupName
        self.isOwner = isOwner
        self._members = members
        self._current = State(initialValue: member)
        self._titleDraft = State(initialValue: member.title ?? "")
    }

    private var myId: Int64? { app.me?.userId }
    private var canModerate: Bool {
        if current.role == "owner" || current.userId == myId { return false }
        if current.role == "admin" && !isOwner { return false }
        return true
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    MemberRow(member: current)
                }

                if canModerate {
                    Section("禁言") {
                        banButton("禁言 10 分钟", duration: 600, icon: "clock")
                        banButton("禁言 1 小时", duration: 3600, icon: "clock")
                        banButton("禁言 1 天", duration: 86400, icon: "clock")
                        Button {
                            setBan(duration: 0, label: "解除禁言")
                        } label: {
                            Label("解除禁言", systemImage: "speaker.wave.2")
                        }
                        .disabled(busyAction != nil)
                    }
                }

                if isOwner && current.userId != myId {
                    Section("管理员") {
                        Button {
                            setAdmin(enable: current.role != "admin")
                        } label: {
                            Label(current.role == "admin" ? "取消管理员" : "设为管理员",
                                  systemImage: current.role == "admin" ? "person.badge.minus" : "person.badge.plus")
                        }
                        .disabled(busyAction != nil)
                    }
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
                    } footer: {
                        Text("移出后对方将不再位于「\(groupName)」中。")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("成员管理")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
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
            .overlay(alignment: .top) {
                if let t = toast {
                    Text(t)
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Capsule().fill(Color.black.opacity(0.78)))
                        .padding(.top, 8)
                }
            }
        }
    }

    private func banButton(_ title: String, duration: Int, icon: String) -> some View {
        Button {
            setBan(duration: duration, label: title)
        } label: {
            Label(title, systemImage: icon)
        }
        .disabled(busyAction != nil)
    }

    private func setBan(duration: Int, label: String) {
        guard busyAction == nil else { return }
        busyAction = "正在设置禁言…"
        Task { @MainActor in
            do {
                try await app.setGroupBan(groupId: groupId, userId: current.userId, duration: duration)
                toast = "\(label)：\(current.displayName)"
            } catch {
                errorText = "禁言设置失败：\(error.localizedDescription)"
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
                                         avatar: current.avatar, role: enable ? "admin" : "member", title: current.title)
                apply(updated)
                toast = enable ? "已设为管理员" : "已取消管理员"
            } catch {
                errorText = "设置管理员失败：\(error.localizedDescription)"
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
                                         avatar: current.avatar, role: current.role, title: t.isEmpty ? nil : t)
                apply(updated)
                toast = t.isEmpty ? "已清除群头衔" : "已更新群头衔"
            } catch {
                errorText = "修改头衔失败：\(error.localizedDescription)"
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
                errorText = "移出失败：\(error.localizedDescription)"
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

struct GroupMemberRemoveSheet: View {
    let groupId: Int64
    let groupName: String
    @Binding var members: [MemberItem]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var selected: Set<Int64> = []
    @State private var confirming = false
    @State private var busy = false
    @State private var errorText: String?

    private var candidates: [MemberItem] {
        members.filter { $0.role != "owner" && $0.userId != app.me?.userId }
    }
    private var selectedMembers: [MemberItem] {
        candidates.filter { selected.contains($0.userId) }
    }

    var body: some View {
        NavigationStack {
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
                    }
                } header: {
                    Text("选择要移出的成员")
                } footer: {
                    Text("移出后对方将不在「\(groupName)」中，此操作仅群主和管理员可用。")
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("移除成员")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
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

    private var shareText: String {
        "加入 QQ 群「\(groupName)」\n群号：\(groupId)"
    }

    var body: some View {
        NavigationStack {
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
                    ShareLink(item: shareText) {
                        Label("分享群名片", systemImage: "square.and.arrow.up")
                    }
                } footer: {
                    Text("QQ 机器人接口不支持直接拉人入群，可复制群号或分享群名片给好友，让对方在 QQ 中搜索加入。")
                }
            }
            .navigationTitle("邀请好友")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
        }
    }
}

struct GroupCardEditPage: View {
    let groupId: Int64
    let userId: Int64
    @Binding var members: [MemberItem]
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var card: String
    @State private var saving = false
    @State private var errorText: String?

    init(groupId: Int64, userId: Int64, initialCard: String, members: Binding<[MemberItem]>) {
        self.groupId = groupId
        self.userId = userId
        self._members = members
        self._card = State(initialValue: initialCard)
    }

    var body: some View {
        Form {
            Section {
                TextField("输入群昵称", text: $card)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("留空保存会恢复为你的 QQ 昵称。")
            }
        }
        .navigationTitle("我在本群的昵称")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if saving {
                    ProgressView()
                } else {
                    Button("保存") { save() }
                }
            }
        }
        .alert("保存失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func save() {
        let trimmed = card.trimmingCharacters(in: .whitespacesAndNewlines)
        saving = true
        Task { @MainActor in
            do {
                try await app.setGroupCard(groupId: groupId, userId: userId, card: trimmed)
                if let idx = members.firstIndex(where: { $0.userId == userId }) {
                    let m = members[idx]
                    let newCard: String? = trimmed.isEmpty ? m.nickname : trimmed
                    members[idx] = MemberItem(userId: m.userId, nickname: m.nickname, card: newCard,
                                              avatar: m.avatar, role: m.role, title: m.title)
                }
                saving = false
                dismiss()
            } catch {
                saving = false
                errorText = "修改群昵称失败：\(error.localizedDescription)"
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

    private var results: [ChatMessage] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let all = app.messages(for: conversationKey).reversed()
        guard !q.isEmpty else { return Array(all) }
        return all.filter { m in
            let text = (m.text ?? m.displayText).lowercased()
            let sender = (m.sender?.displayName ?? "").lowercased()
            return text.contains(q) || sender.contains(q)
        }
    }

    var body: some View {
        List {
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
        .listStyle(.plain)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索聊天记录")
        .overlay {
            if results.isEmpty {
                ContentUnavailableView.search(text: query)
            }
        }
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
        NavigationStack {
            Group {
                if photos.isEmpty {
                    ContentUnavailableView("暂无图片", systemImage: "photo.on.rectangle", description: Text("当前会话里还没有图片消息"))
                } else {
                    ScrollView {
                        LazyVGrid(columns: cols, spacing: 3) {
                            ForEach(photos) { p in
                                Color.clear
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay(
                                        AsyncImage(url: p.url) { phase in
                                            switch phase {
                                            case .success(let img):
                                                img.resizable().scaledToFill()
                                            case .failure:
                                                Image(systemName: "photo").foregroundStyle(.secondary)
                                            default:
                                                ProgressView()
                                            }
                                        }
                                    )
                                    .clipped()
                            }
                        }
                    }
                }
            }
            .navigationTitle("相册")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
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

struct GroupRemarkEditPage: View {
    let groupId: Int64
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var remark: String

    init(groupId: Int64, initialRemark: String) {
        self.groupId = groupId
        self._remark = State(initialValue: initialRemark)
    }

    var body: some View {
        Form {
            Section {
                TextField("输入群备注", text: $remark)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("群备注仅保存在本机，会用于消息列表、聊天页标题和搜索；留空保存恢复为群名称。")
            }
        }
        .navigationTitle("群备注")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("保存") {
                    app.setGroupRemark(groupId: groupId, remark: remark)
                    dismiss()
                }
            }
        }
    }
}

struct GroupNameEditPage: View {
    let groupId: Int64
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var app: AppState
    @State private var name: String
    @State private var saving = false
    @State private var errorText: String?

    init(groupId: Int64, initialName: String) {
        self.groupId = groupId
        self._name = State(initialValue: initialName)
    }

    var body: some View {
        Form {
            Section {
                TextField("输入群名称", text: $name)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
            } footer: {
                Text("仅群主和管理员可以修改群名称。")
            }
        }
        .navigationTitle("群名称")
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if saving {
                    ProgressView()
                } else {
                    Button("保存") { save() }
                        .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .alert("保存失败", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private func save() {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !saving else { return }
        saving = true
        Task { @MainActor in
            do {
                try await app.renameGroup(groupId: groupId, newName: t)
                saving = false
                dismiss()
            } catch {
                saving = false
                errorText = "修改群名称失败：\(error.localizedDescription)"
            }
        }
    }
}

struct GroupNoticePage: View {
    let groupId: Int64
    let groupName: String
    let canPublish: Bool
    @Binding var notices: [GroupNoticeItem]
    @EnvironmentObject private var app: AppState
    @State private var loading = false
    @State private var loadError: String?
    @State private var composing = false
    @State private var draft = ""
    @State private var sending = false
    @State private var composeError: String?

    var body: some View {
        List {
            if let err = loadError {
                Section {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.footnote)
                        .foregroundStyle(.orange)
                }
            }
            if loading && notices.isEmpty {
                Section {
                    HStack(spacing: 8) {
                        ProgressView()
                        Text("正在加载群公告…").foregroundStyle(.secondary)
                    }
                }
            } else if notices.isEmpty {
                Section {
                    ContentUnavailableView("暂无群公告", systemImage: "megaphone",
                                           description: Text(canPublish ? "点击右上角「发布」写第一条群公告" : "群主或管理员发布后会显示在这里"))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 30)
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                }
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
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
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
        .task { await load() }
        .refreshable { await load() }
        .sheet(isPresented: $composing) {
            NavigationStack {
                Form {
                    Section {
                        TextEditor(text: $draft)
                            .frame(minHeight: 170)
                    } header: {
                        Text("公告内容")
                    } footer: {
                        Text("发布后群成员可在群公告中看到这条内容。")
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
                .chevronBackButton()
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

    private func load() async {
        if notices.isEmpty { loading = true }
        loadError = nil
        defer { loading = false }
        do {
            notices = try await app.fetchGroupNotices(groupId: groupId)
        } catch {
            loadError = "加载群公告失败：\(error.localizedDescription)"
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
                composeError = "发布失败：\(error.localizedDescription)"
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
    @State private var items: [EssenceMessageItem] = []
    @State private var loading = false
    @State private var errorText: String?
    @State private var busyId: Int64?

    var body: some View {
        NavigationStack {
            List {
                if loading && items.isEmpty {
                    Section {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("正在加载精华消息…").foregroundStyle(.secondary)
                        }
                    }
                } else if items.isEmpty {
                    Section {
                        ContentUnavailableView("暂无精华消息", systemImage: "star.bubble",
                                               description: Text("群主或管理员可在群聊中长按消息，选择「设为精华」"))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 36)
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                    }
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
                    } footer: {
                        Text("在群聊中长按消息，选择「设为精华」即可加入这里；左滑可移出精华。")
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("精华消息")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
            .task { await load() }
            .refreshable { await load() }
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

    private func load() async {
        if items.isEmpty { loading = true }
        defer { loading = false }
        do {
            items = try await app.fetchEssenceMessages(groupId: groupId)
        } catch {
            errorText = "加载精华消息失败：\(error.localizedDescription)"
        }
    }

    private func remove(_ item: EssenceMessageItem) {
        guard busyId == nil else { return }
        busyId = item.id
        Task { @MainActor in
            do {
                try await app.removeEssenceMessage(messageId: item.id)
                items.removeAll { $0.id == item.id }
            } catch {
                errorText = "移出精华失败：\(error.localizedDescription)"
            }
            busyId = nil
        }
    }
}
