import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ChatView: View {
    let target: ChatTarget
    @EnvironmentObject var app: AppState
    @State private var input = ""
    @State private var sending = false
    @State private var uploading = false
    @State private var loadingOlder = false
    @State private var photoItem: PhotosPickerItem?
    @State private var errorText: String?
    @State private var showInfo = false
    @State private var actionMessage: ChatMessage?
    @State private var replyTarget: ChatMessage?
    @State private var shareItem: ShareItem?
    @State private var toastText: String?
    @FocusState private var inputFocused: Bool

    private var isPreviewMode: Bool {
        let p = UserDefaults.standard.string(forKey: "QLPreview") ?? ""
        return p == "chat-group" || p == "chat-friend" || p == "chat-menu"
    }

    private var groupIdValue: Int64? {
        if case .group(let gid) = target.key { return gid }
        return nil
    }

    private var friendIdValue: Int64? {
        if case .friend(let uid) = target.key { return uid }
        return nil
    }

    private var messages: [ChatMessage] {
        app.messages(for: target.key)
    }

    private var displayTitle: String {
        if target.isGroup { return app.target(for: target.key).title }
        return target.title
    }

    private var lastMessageId: Int? {
        messages.last?.id
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending
    }

    private func isSameSender(_ a: ChatMessage, _ b: ChatMessage) -> Bool {
        if a.isMine != b.isMine { return false }
        if a.isMine { return true }
        let ua = a.sender?.userId ?? a.userId
        let ub = b.sender?.userId ?? b.userId
        return ua != nil && ua == ub
    }

    /// 群聊中同一发送者连续发言的位置（single/first/middle/last），用于头像、尾巴和贴边圆角
    private func runPosition(at index: Int, in list: [ChatMessage]) -> BubbleRunPosition {
        guard target.isGroup, index < list.count else { return .single }
        let cur = list[index]
        guard !cur.isMine else { return .single }
        let prevSame = index > 0 && isSameSender(list[index - 1], cur)
        let nextSame = index + 1 < list.count && isSameSender(cur, list[index + 1])
        switch (prevSame, nextSame) {
        case (false, false): return .single
        case (false, true): return .first
        case (true, true): return .middle
        case (true, false): return .last
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 0) {
                        if app.messagesByConversation[target.key] == nil {
                            if let err = app.bannerError {
                                VStack(spacing: 8) {
                                    Text(err).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                    Button("重试加载") {
                                        Task { await app.reloadConversation(target.key) }
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(Theme.brand)
                                }
                                .padding(.top, 60)
                            } else {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("加载消息…").font(.footnote).foregroundStyle(.secondary)
                                }
                                .padding(.top, 60)
                            }
                        } else {
                            if app.canLoadOlder(target.key) {
                                Button {
                                    loadingOlder = true
                                    Task {
                                        await app.loadOlder(target.key)
                                        loadingOlder = false
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        if loadingOlder { ProgressView() }
                                        Text(loadingOlder ? "加载中…" : "加载更早消息")
                                    }
                                    .font(.footnote)
                                }
                                .buttonStyle(.borderless)
                                .tint(Theme.brand)
                                .padding(.vertical, 4)
                            }
                            if messages.isEmpty {
                                Text("还没有消息，打个招呼吧 👋")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 60)
                            }
                            ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                let pos = runPosition(at: idx, in: messages)
                                let compactTop: Bool = {
                                    guard idx > 0 else { return false }
                                    if pos == .middle || pos == .last { return true }
                                    if target.isGroup && msg.isMine && messages[idx - 1].isMine { return true }
                                    return false
                                }()
                                MessageBubble(message: msg, isGroup: target.isGroup, conversationKey: target.key,
                                              runPosition: pos) { tapped in
                                    withAnimation(.easeOut(duration: 0.15)) {
                                        actionMessage = tapped
                                    }
                                }
                                .id(msg.id)
                                .padding(.top, idx == 0 ? 0 : (compactTop ? 3 : 10))
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .background(Theme.bg)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await app.reloadConversation(target.key)
                }
                .onChange(of: lastMessageId) { _, newId in
                    guard let newId = newId else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(newId, anchor: .bottom)
                    }
                }
                .task {
                    if let gid = groupIdValue { await app.ensureGroupRole(groupId: gid) }
                    await app.loadConversationIfNeeded(target.key)
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    if let last = app.messages(for: target.key).last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                    let previewPage = UserDefaults.standard.string(forKey: "QLPreview") ?? ""
                    if ["chat-menu", "chat-menu-group", "chat-menu-member", "chat-menu-admin"].contains(previewPage) {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        if actionMessage == nil {
                            let list = app.messages(for: target.key)
                            switch previewPage {
                            case "chat-menu-member":
                                actionMessage = list.last(where: { !$0.isMine && app.groupMemberRole(groupId: groupIdValue ?? 0, userId: $0.sender?.userId ?? $0.userId) == "member" })
                            case "chat-menu-admin":
                                actionMessage = list.last(where: { !$0.isMine && app.groupMemberRole(groupId: groupIdValue ?? 0, userId: $0.sender?.userId ?? $0.userId) == "admin" })
                            default:
                                actionMessage = list.last(where: { $0.isMine }) ?? list.last
                            }
                        }
                    }
                }
            }
            composer
        }
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showInfo = true
                    } label: {
                        Label(target.isGroup ? "群管理" : "好友管理",
                              systemImage: target.isGroup ? "person.2" : "person.crop.circle")
                    }
                    if let gid = groupIdValue {
                        Button {
                            UIPasteboard.general.string = String(gid)
                        } label: {
                            Label("复制群号", systemImage: "doc.on.doc")
                        }
                    }
                    if let uid = friendIdValue {
                        Button {
                            UIPasteboard.general.string = String(uid)
                        } label: {
                            Label("复制 QQ 号", systemImage: "doc.on.doc")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .medium))
                }
                .accessibilityLabel("对话菜单")
            }
        }
        .sheet(isPresented: $showInfo) {
            ConversationInfoSheet(target: target)
        }
        .sheet(item: $shareItem) { item in
            ShareSheetView(text: item.text)
        }
        .overlay {
            if uploading {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("上传图片中…").font(.footnote)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .overlay {
            if let msg = actionMessage {
                MessageActionOverlay(
                    message: msg,
                    isGroup: target.isGroup,
                    onClose: { closeMenu() },
                    onReply: {
                        replyTarget = msg
                        closeMenu()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                            inputFocused = true
                        }
                    },
                    onForward: {
                        let text = forwardText(msg)
                        closeMenu()
                        shareItem = ShareItem(text: text)
                    },
                    onCopy: {
                        UIPasteboard.general.string = forwardText(msg)
                        closeMenu()
                        showToast("已复制")
                    },
                    onRecall: recallAction(for: msg),
                    onEssence: essenceAction(for: msg),
                    onDelete: {
                        let wasMine = msg.isMine
                        app.deleteMessage(msg, in: target.key)
                        closeMenu()
                        showToast(wasMine ? "已删除" : "已删除")
                    }
                )
                .zIndex(60)
            }
        }
        .overlay(alignment: .top) {
            if let t = toastText {
                Text(t)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Capsule().fill(Color.black.opacity(0.78)))
                    .padding(.top, 8)
                    .transition(.opacity)
                    .zIndex(70)
            }
        }
        .onChange(of: photoItem) { _, newItem in
            handlePicked(newItem)
        }
        .alert("提示", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var replyBar: some View {
        if let r = replyTarget {
            let name = r.sender?.displayName ?? (r.isMine ? "我" : target.title)
            return AnyView(
                HStack(spacing: 8) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(Theme.brand)
                        .frame(width: 3, height: 32)
                    VStack(alignment: .leading, spacing: 1) {
                        Text("回复 \(name)")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(Theme.brand)
                        Text(forwardText(r))
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Button {
                        replyTarget = nil
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 18))
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, 14)
                .padding(.top, 8)
                .padding(.bottom, 2)
                .background(Color(.secondarySystemBackground).opacity(0.6))
            )
        }
        return AnyView(EmptyView())
    }

    private var composer: some View {
        VStack(spacing: 0) {
            replyBar
            HStack(spacing: 8) {
                PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                    Image(systemName: "photo.on.rectangle")
                        .font(.system(size: 22))
                        .foregroundStyle(Theme.brand)
                        .frame(width: 36, height: 36)
                }
                .disabled(uploading || sending)

                TextField(replyTarget == nil ? "发消息…" : "回复…", text: $input, axis: .vertical)
                    .focused($inputFocused)
                    .lineLimit(1...4)
                    .font(.system(size: 15.5))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

                Button {
                    sendCurrent()
                } label: {
                    Image(systemName: "arrow.up.circle.fill")
                        .font(.system(size: 28))
                        .foregroundStyle(canSend ? Theme.brand : Color(.systemGray3))
                }
                .disabled(!canSend)
                .accessibilityLabel("发送")
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
        .background(.bar)
    }

    private func sendCurrent() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        let reply = replyTarget
        sending = true
        Task { @MainActor in
            do {
                try await app.sendText(text, replyTo: reply, to: target.key)
                input = ""
                replyTarget = nil
            } catch {
                errorText = error.localizedDescription
            }
            sending = false
        }
    }

    private func closeMenu() {
        withAnimation(.easeOut(duration: 0.14)) {
            actionMessage = nil
        }
    }

    /// 撤回权限：
    /// - 群主：可撤回群内所有人的消息
    /// - 管理员：无时间限制撤回自己的消息和普通成员的消息，不能撤回群主或其他管理员的消息
    /// - 普通成员 / 私聊：只能撤回自己发出的、2 分钟内的消息
    private func canRecall(_ msg: ChatMessage) -> Bool {
        let hasMessageId = msg.messageId != nil || UserDefaults.standard.bool(forKey: "QLPreviewDemo")
        guard hasMessageId else { return false }
        if target.isGroup, let gid = groupIdValue {
            let myRole = app.groupRoles[gid] ?? "member"
            if myRole == "owner" {
                return true
            }
            if myRole == "admin" {
                if msg.isMine { return true }
                let uid = msg.sender?.userId ?? msg.userId
                let role = app.groupMemberRole(groupId: gid, userId: uid) ?? msg.sender?.role ?? "member"
                return role == "member"
            }
        }
        guard msg.isMine, let ts = msg.time else { return false }
        let elapsed = Date().timeIntervalSince1970 - TimeInterval(ts)
        return elapsed >= -5 && elapsed <= 120
    }

    private func recallAction(for msg: ChatMessage) -> (() -> Void)? {
        guard canRecall(msg) else { return nil }
        return {
            closeMenu()
            Task { @MainActor in
                do {
                    try await app.recallMessage(msg, in: target.key)
                    showToast("已撤回")
                } catch {
                    errorText = "撤回失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func essenceAction(for msg: ChatMessage) -> (() -> Void)? {
        guard target.isGroup, let gid = groupIdValue, let mid = msg.messageId,
              app.isGroupAdmin(groupId: gid) else { return nil }
        return {
            closeMenu()
            Task { @MainActor in
                do {
                    try await app.addEssenceMessage(messageId: mid)
                    showToast("已设为精华消息")
                } catch {
                    errorText = "设为精华失败：\(error.localizedDescription)"
                }
            }
        }
    }

    private func forwardText(_ msg: ChatMessage) -> String {
        if let t = msg.text, !t.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return t }
        if msg.imageSegment != nil { return "[图片]" }
        if let seg = msg.fileSegment { return seg.data.values["name"] ?? "[文件]" }
        return msg.displayText
    }

    private func showToast(_ text: String) {
        withAnimation(.easeOut(duration: 0.15)) { toastText = text }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
            if toastText == text {
                withAnimation(.easeIn(duration: 0.2)) { toastText = nil }
            }
        }
    }

    private func handlePicked(_ item: PhotosPickerItem?) {
        guard let item = item, !uploading else { return }
        uploading = true
        photoItem = nil
        Task { @MainActor in
            defer { uploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorText = "读取图片失败"
                    return
                }
                let type = item.supportedContentTypes.first
                let mime = type?.preferredMIMEType ?? "image/jpeg"
                let ext = type?.preferredFilenameExtension ?? "jpg"
                let filename = "photo-\(Int(Date().timeIntervalSince1970)).\(ext)"
                try await app.sendImage(data: data, filename: filename, mime: mime, to: target.key)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
