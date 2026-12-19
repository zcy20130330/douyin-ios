import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ChatView: View {
    let target: ChatTarget
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var sending = false
    @State private var uploading = false
    @State private var loadingOlder = false
    @State private var photoItem: PhotosPickerItem?
    @State private var errorText: String?
    @State private var showInfo = false
    @State private var actionMessage: ChatMessage?
    @State private var replyTarget: ChatMessage?
    @State private var infoMessage: ChatMessage?
    @State private var shareItem: ShareItem?
    @State private var moreMessage: ChatMessage?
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

    /// 群聊中同一发送者连续发言（中间没有别人插话）时不重复显示头像/名字/尾巴
    private func isContinuation(at index: Int, in list: [ChatMessage]) -> Bool {
        guard target.isGroup, index > 0 else { return false }
        let cur = list[index]
        guard !cur.isMine else { return false }
        return isSameSender(list[index - 1], cur)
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
                                let cont = isContinuation(at: idx, in: messages)
                                let compactTop: Bool = {
                                    guard idx > 0 else { return false }
                                    if cont { return true }
                                    if target.isGroup && msg.isMine && messages[idx - 1].isMine { return true }
                                    return false
                                }()
                                MessageBubble(message: msg, isGroup: target.isGroup, conversationKey: target.key,
                                              isContinuation: cont) { tapped in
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
                    await app.loadConversationIfNeeded(target.key)
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    if let last = app.messages(for: target.key).last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                    if UserDefaults.standard.string(forKey: "QLPreview") == "chat-menu" {
                        try? await Task.sleep(nanoseconds: 500_000_000)
                        if actionMessage == nil {
                            let list = app.messages(for: target.key)
                            actionMessage = list.last(where: { $0.isMine }) ?? list.last
                        }
                    }
                }
            }
            composer
        }
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(target.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isPreviewMode)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if isPreviewMode {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                            Text("消息")
                        }
                    }
                }
            }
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
        .sheet(item: $infoMessage) { msg in
            MessageInfoSheet(message: msg, targetTitle: target.title, targetIsGroup: target.isGroup,
                             isStarred: app.starredMessageIds.contains(msg.id))
        }
        .sheet(item: $shareItem) { item in
            ShareSheetView(text: item.text)
        }
        .confirmationDialog("更多操作", isPresented: Binding(
            get: { moreMessage != nil },
            set: { if !$0 { moreMessage = nil } }
        ), titleVisibility: .visible) {
            if let msg = moreMessage {
                Button("复制消息 ID") {
                    UIPasteboard.general.string = msg.messageId.map(String.init) ?? String(msg.id)
                    showToast("已复制消息 ID")
                }
                Button("复制原始内容") {
                    let raw = msg.rawMessage ?? msg.text ?? msg.displayText
                    UIPasteboard.general.string = raw
                    showToast("已复制原始内容")
                }
            }
            Button("取消", role: .cancel) {}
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
                    isStarred: app.starredMessageIds.contains(msg.id),
                    currentReaction: app.messageReactions[msg.id],
                    onClose: { closeMenu() },
                    onReact: { emoji in
                        let removing = app.messageReactions[msg.id] == emoji
                        app.toggleReaction(msg, emoji: emoji)
                        closeMenu()
                        showToast(removing ? "已取消回应" : "已回应 \(emoji)")
                    },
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
                    onInfo: {
                        closeMenu()
                        infoMessage = msg
                    },
                    onStar: {
                        let wasStarred = app.starredMessageIds.contains(msg.id)
                        app.toggleStar(msg)
                        closeMenu()
                        showToast(wasStarred ? "已取消星标" : "已添加星标")
                    },
                    onDelete: {
                        let wasMine = msg.isMine
                        app.deleteMessage(msg, in: target.key)
                        closeMenu()
                        showToast(wasMine ? "已删除" : "已删除")
                    },
                    onMore: {
                        closeMenu()
                        moreMessage = msg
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
