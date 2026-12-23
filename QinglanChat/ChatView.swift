import SwiftUI
import Combine
import PhotosUI
import UniformTypeIdentifiers

private struct ForwardChatItem: Identifiable, Hashable {
    let id: String
}

struct ChatView: View {
    let target: ChatTarget
    let initialMessageId: Int?
    @EnvironmentObject var app: AppState
    @State private var input = ""
    @State private var sending = false
    @State private var uploading = false
    @State private var uploadLabel = "上传中…"
    @State private var loadingOlder = false
    @State private var olderArmed = false
    @State private var pendingInitialLocate: Bool
    @State private var highlightedMessageId: Int? = nil
    @State private var photoItem: PhotosPickerItem? = nil
    @State private var showPhotoPicker = false
    @State private var showCamera = false
    @State private var showFileImporter = false
    @State private var errorText: String? = nil
    @State private var showInfo = false
    @State private var contactSheetTarget: ChatTarget? = nil
    @State private var replyTarget: ChatMessage? = nil
    @State private var forwardMessageTarget: ChatMessage? = nil
    @State private var forwardChatItem: ForwardChatItem? = nil
    @State private var previewImage: ImagePreviewItem? = nil
    @State private var entryAnimationEnabled = false
    @State private var rowFrames: [Int: CGRect] = [:]
    @State private var composerTopGlobal: CGFloat = .greatestFiniteMagnitude
    @State private var scrollRootTopGlobal: CGFloat = 0
    @State private var newMessagesAnchorId: Int? = nil
    @State private var newMessagesWhileAway = 0
    @State private var didFinishInitialScroll = false
    /// 聊天页忽略标签栏后自行补齐的 Home Indicator 底部安全区
    @State private var homeIndicatorInset: CGFloat = 0
    @State private var keyboardVisible = false
    @FocusState private var inputFocused: Bool

    init(target: ChatTarget, initialMessageId: Int? = nil) {
        self.target = target
        self.initialMessageId = initialMessageId
        _pendingInitialLocate = State(initialValue: initialMessageId != nil)
    }

    /// 距底部不超过约 1~2 条消息时视为在底部，新消息继续自动跟随
    private static let bottomFollowThreshold: CGFloat = 24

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
        app.target(for: target.key).title
    }

    private var lastMessageId: Int? {
        messages.last?.id
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending
    }

    // MARK: - 群聊 @ 成员

    /// 输入框末尾处于 `@昵称前缀` 状态时返回 @ 的位置和查询文本
    private var activeMention: (range: Range<String.Index>, query: String)? {
        guard target.isGroup, inputFocused, let at = input.lastIndex(of: "@") else { return nil }
        let suffixStart = input.index(after: at)
        let suffix = input[suffixStart...]
        guard !suffix.contains(where: { $0.isWhitespace || $0.isNewline }) else { return nil }
        return (at..<input.endIndex, String(suffix))
    }

    private var mentionCandidates: [MemberItem] {
        guard let gid = groupIdValue else { return [] }
        let members = app.groupMembersByGroup[String(gid)] ?? []
        let myId = app.me?.userId
        let query = activeMention?.query ?? ""
        let filtered = members.filter { member in
            if let myId, member.userId == myId { return false }
            guard !query.isEmpty else { return true }
            let name = member.displayName
            let nickname = member.nickname ?? ""
            return name.localizedCaseInsensitiveContains(query)
                || nickname.localizedCaseInsensitiveContains(query)
                || String(member.userId).contains(query)
        }
        return filtered
    }

    private var showMentionPicker: Bool {
        activeMention != nil && !mentionCandidates.isEmpty
    }

    private var mentionPicker: some View {
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(mentionCandidates) { member in
                    Button {
                        insertMention(member)
                    } label: {
                        HStack(spacing: 10) {
                            AvatarView(urlString: member.avatar, size: 32)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(member.displayName)
                                    .font(.system(size: 14.5, weight: .medium))
                                    .foregroundStyle(.primary)
                                    .lineLimit(1)
                                Text("QQ \(member.userId)")
                                    .font(.system(size: 11.5))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 8)
                            if let badge = member.roleBadge {
                                Text(badge)
                                    .font(.system(size: 10.5, weight: .medium))
                                    .foregroundStyle(Theme.brand)
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(Theme.brand.opacity(0.10), in: Capsule())
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .frame(maxHeight: 220)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.primary.opacity(0.08), lineWidth: 0.5)
        )
        .padding(.horizontal, 12)
        .padding(.top, 6)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func insertMention(_ member: MemberItem) {
        guard let mention = activeMention else { return }
        let prefix = String(input[..<mention.range.lowerBound])
        input = prefix + "@\(member.displayName) "
        inputFocused = true
    }

    private var messageAnimationValue: [Int] {
        messages.map(\.id)
    }

    private var messageEntryTransition: AnyTransition {
        .asymmetric(
            insertion: .offset(y: 16)
                .combined(with: .opacity)
                .combined(with: .scale(scale: 0.95, anchor: .bottom)),
            removal: .opacity
        )
    }

    private func isSameSender(_ a: ChatMessage, _ b: ChatMessage) -> Bool {
        if a.isMine != b.isMine { return false }
        if a.isMine { return true }
        let ua = a.sender?.userId ?? a.userId
        let ub = b.sender?.userId ?? b.userId
        return ua != nil && ua == ub
    }

    /// 群聊中同一发送者连续发言的位置（single/first/middle/last），仅用于头像与昵称分组展示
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

    /// 10 分钟无消息后在普通消息前插入时间分隔；10 分钟内连续消息不显示时间
    private func shouldShowTimeSeparator(at index: Int, in list: [ChatMessage]) -> Bool {
        guard index < list.count else { return false }
        let cur = list[index]
        guard !cur.isSystemEvent, let curTs = cur.time, curTs > 0 else { return false }
        guard index > 0 else { return true }
        let prevTs = list[index - 1].time ?? 0
        return curTs - prevTs >= 600
    }

    private var hasLoadedConversation: Bool {
        app.messagesByConversation[target.key] != nil
    }

    /// 消息尚未就绪时不先渲染空的 ScrollView，等消息到位后 ScrollView 首次布局直接停在底部
    private var conversationLoadingView: some View {
        VStack(spacing: 10) {
            if let err = app.bannerError {
                Text(err)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Button("重试加载") {
                    Task { await app.reloadConversation(target.key) }
                }
                .buttonStyle(.bordered)
                .tint(Theme.brand)
            } else {
                LoadingIndicator()
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Theme.bg)
    }

    @ViewBuilder
    private func chatRow(at idx: Int, message msg: ChatMessage, proxy: ScrollViewProxy) -> some View {
                let pos = runPosition(at: idx, in: messages)
                let compactTop: Bool = {
                    guard idx > 0 else { return false }
                    if pos == .middle || pos == .last { return true }
                    if target.isGroup && msg.isMine && messages[idx - 1].isMine { return true }
                    return false
                }()
                let prevIsEvent = idx > 0 && messages[idx - 1].isSystemEvent
                let showTime = shouldShowTimeSeparator(at: idx, in: messages)
                let rowTopPadding: CGFloat = {
                    if showTime { return 0 }
                    guard idx > 0 else { return 0 }
                    if msg.isSystemEvent { return prevIsEvent ? 0 : 4 }
                    if prevIsEvent { return 4 }
                    return compactTop ? 3 : 10
                }()
                VStack(spacing: 0) {
                    if showTime, let ts = msg.time {
                        TimeSeparatorRow(ts: ts)
                            .padding(.top, idx == 0 ? 2 : 10)
                            .padding(.bottom, 6)
                    }
                    if newMessagesAnchorId == msg.id {
                        NewMessagesMarker()
                            .padding(.top, showTime ? 0 : 10)
                            .padding(.bottom, 4)
                    }
                    let menuActions = menuActions(for: msg)
                    MessageBubble(message: msg, isGroup: target.isGroup, conversationKey: target.key,
                                  runPosition: pos, hideAvatar: false,
                                  contextActions: menuActions,
                                  onTapContact: { card in
                                      let name = app.contactName(for: card, contextGroupId: groupIdValue)
                                      let avatar = app.contactAvatar(for: card)
                                      contactSheetTarget = ChatTarget(
                                          key: card.kind == .group ? .group(card.id) : .friend(card.id),
                                          title: name,
                                          avatar: avatar,
                                          isGroup: card.kind == .group
                                      )
                                  },
                                  onTapQuote: { quoted in
                                      withAnimation(.easeOut(duration: 0.2)) {
                                          proxy.scrollTo(quoted.id, anchor: .center)
                                      }
                                      highlightedMessageId = quoted.id
                                      let token = quoted.id
                                      DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) {
                                          if highlightedMessageId == token {
                                              withAnimation(.easeOut(duration: 0.35)) { highlightedMessageId = nil }
                                          }
                                      }
                                  },
                                  onTapForward: { fid in
                                      forwardChatItem = ForwardChatItem(id: fid)
                                  },
                                  onTapImage: { img in
                                      previewImage = ImagePreviewItem(image: img)
                                  })
                    .background(
                        GeometryReader { rowGeo in
                            Color.clear.preference(
                                key: ChatRowFramePreferenceKey.self,
                                value: [msg.id: rowGeo.frame(in: .named("chatRoot"))]
                            )
                        }
                    )
                    .padding(.top, rowTopPadding)
                }
                .id(msg.id)
                .transition(messageEntryTransition)
                .background(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(highlightedMessageId == msg.id ? Theme.brand.opacity(0.12) : Color.clear)
                        .padding(.horizontal, -6)
                        .padding(.vertical, -2)
                )
                .animation(.easeInOut(duration: 0.25), value: highlightedMessageId)
    }

    var body: some View {
        Group {
            if hasLoadedConversation {
                ScrollViewReader { proxy in
                    GeometryReader { scrollGeo in
                // 坐标全部换算到 ScrollView 自身的 "chatRoot" 坐标系。
                // safeAreaInsets.top 是全局安全区下缘；ScrollView 自身可能已经从导航栏下方开始，
                // 需要减去 scrollGeo 全局 minY，避免把安全区重复叠加成“半屏偏移”。
                let scrollGlobalMinY = scrollGeo.frame(in: .global).minY
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(Array(messages.enumerated()), id: \.element.id) { idx, msg in
                                chatRow(at: idx, message: msg, proxy: proxy)
                            }
                    }
                    .background(
                        GeometryReader { geo in
                            Color.clear.preference(key: ChatScrollOffsetKey.self,
                                                   value: geo.frame(in: .named("chatScroll")).minY)
                        }
                    )
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .animation(entryAnimationEnabled && !loadingOlder
                               ? .spring(response: 0.42, dampingFraction: 0.82, blendDuration: 0.12)
                               : nil,
                               value: messageAnimationValue)
                }
                .coordinateSpace(name: "chatScroll")
                .coordinateSpace(name: "chatRoot")
                .background(Theme.bg)
                // iOS 17+：首次打开聊天直接锚定在最底部，不满一屏也贴底；
                // 首屏定位完成后解除锚定，新消息是否跟随底部由下方 onChange 按“当前是否在底部”决定
                .defaultScrollAnchor(didFinishInitialScroll ? nil : UnitPoint.bottom)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await app.reloadConversation(target.key)
                }
                .onPreferenceChange(ChatScrollOffsetKey.self) { offset in
                    handleScrollOffset(offset)
                }
                .onPreferenceChange(ChatRowFramePreferenceKey.self) { frames in
                    if frames != rowFrames { rowFrames = frames }
                    resetNewMessageStateIfAtBottom(frames: frames)
                }
                .onChange(of: lastMessageId) { _, newId in
                    guard let newId = newId, !pendingInitialLocate, didFinishInitialScroll else { return }
                    let shouldFollow = isNearBottomBeforeAppend(newId: newId)
                    if shouldFollow {
                        newMessagesAnchorId = nil
                        newMessagesWhileAway = 0
                        withAnimation(.easeOut(duration: 0.18)) {
                            proxy.scrollTo(newId, anchor: .bottom)
                        }
                    } else {
                        if newMessagesAnchorId == nil { newMessagesAnchorId = newId }
                        newMessagesWhileAway += 1
                    }
                }
                .task {
                    try? await Task.sleep(nanoseconds: 80_000_000)

                    // 从搜索结果进入：确保目标消息已加载，再滚动定位并短暂高亮
                    var located = false
                    if let wanted = initialMessageId {
                        var attempts = 0
                        while !app.messages(for: target.key).contains(where: { $0.id == wanted }),
                              app.canLoadOlder(target.key), attempts < 30 {
                            attempts += 1
                            let before = app.messages(for: target.key).first?.id
                            await app.loadOlder(target.key)
                            if before == app.messages(for: target.key).first?.id { break }
                        }
                        if app.messages(for: target.key).contains(where: { $0.id == wanted }) {
                            located = true
                            try? await Task.sleep(nanoseconds: 180_000_000)
                            proxy.scrollTo(wanted, anchor: .center)
                            pendingInitialLocate = false
                            highlightedMessageId = wanted
                            let token = wanted
                            // 截图预览模式下保留高亮，方便核对定位结果；正常使用 2.4 秒后淡出
                            if (UserDefaults.standard.string(forKey: "QLPreview") ?? "") != "chat-locate" {
                                DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) {
                                    if highlightedMessageId == token {
                                        withAnimation(.easeOut(duration: 0.35)) { highlightedMessageId = nil }
                                    }
                                }
                            }
                        }
                    }
                    if !located {
                        pendingInitialLocate = false
                        // 首帧已通过 defaultScrollAnchor(.bottom) 贴在底部，不再二次滚动
                    }
                    didFinishInitialScroll = true
                    let previewPage = UserDefaults.standard.string(forKey: "QLPreview") ?? ""
                    if previewPage == "chat-sticky",
                       let anchor = app.messages(for: target.key).first(where: { ($0.text ?? "") == "连续消息 1" }) {
                        try? await Task.sleep(nanoseconds: 250_000_000)
                        proxy.scrollTo(anchor.id, anchor: .top)
                    }
                    entryAnimationEnabled = true
                }
                .safeAreaInset(edge: .bottom, spacing: 0) {
                    composer
                        .background(
                            GeometryReader { geo in
                                Color.clear.preference(key: ChatComposerTopKey.self,
                                                       value: geo.frame(in: .global).minY)
                            }
                        )
                        .onPreferenceChange(ChatComposerTopKey.self) { top in
                            if top.isFinite && top > 0 && top < 10_000 { composerTopGlobal = top }
                            resetNewMessageStateIfAtBottom(frames: rowFrames)
                        }
                }
                .onAppear { scrollRootTopGlobal = scrollGlobalMinY }
                .onChange(of: scrollGlobalMinY) { _, newValue in
                    scrollRootTopGlobal = newValue
                }
                    }
                }
            } else {
                conversationLoadingView
            }
        }
        .task(id: target.key) {
            if let gid = groupIdValue { await app.ensureGroupRole(groupId: gid) }
            await app.loadConversationIfNeeded(target.key)
            if let gid = groupIdValue {
                app.prefetchGroupNames(in: messages, groupId: gid)
            }
        }
        .onChange(of: target.key) { _, _ in
            rowFrames = [:]
            composerTopGlobal = .greatestFiniteMagnitude
            newMessagesAnchorId = nil
            newMessagesWhileAway = 0
            didFinishInitialScroll = false
        }
        .toolbar(.visible, for: .navigationBar)
        // 标签栏不再用系统隐藏：由 TabBarFadeHost 随转场渐隐/渐显
        .background(
            TabBarFadeHost()
                .frame(width: 0, height: 0)
                .allowsHitTesting(false)
        )
        .navigationTitle(displayTitle)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                chatMenuButton
            }
        }
        .sheet(isPresented: $showInfo) {
            ConversationInfoSheet(target: target)
                .sheetDismissScope()
        }
        .sheet(isPresented: Binding(
            get: { contactSheetTarget != nil },
            set: { if !$0 { contactSheetTarget = nil } }
        )) {
            if let t = contactSheetTarget {
                if t.isGroup {
                    ConversationInfoSheet(target: t)
                        .sheetDismissScope()
                } else {
                    FriendInfoSheet(target: t)
                        .sheetDismissScope()
                }
            }
        }
        .sheet(item: $forwardMessageTarget) { msg in
            ForwardMessageSheet(message: msg, sourceTitle: displayTitle)
                .sheetDismissScope()
        }
        .sheet(item: $forwardChatItem) { item in
            ForwardMessagesSheet(forwardId: item.id)
                .sheetDismissScope()
        }
        .photosPicker(isPresented: $showPhotoPicker, selection: $photoItem,
                      matching: .images, photoLibrary: .shared())
        .fullScreenCover(isPresented: $showCamera) {
            CameraPicker { image in
                showCamera = false
                handleCaptured(image)
            } onCancel: {
                showCamera = false
            }
            .ignoresSafeArea()
        }
        .fullScreenCover(item: $previewImage) { item in
            FullScreenImagePreview(image: item.image)
        }
        .fileImporter(isPresented: $showFileImporter,
                      allowedContentTypes: [.item],
                      allowsMultipleSelection: false) { result in
            handleFileImport(result)
        }
        .overlay {
            if uploading {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text(uploadLabel).font(.footnote)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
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
        // 标签栏只是透明度为 0 留在原位，聊天页需忽略它的底部安全区，改由输入栏自己补 Home Indicator 间距
        .ignoresSafeArea(.container, edges: .bottom)
        .onAppear {
            if homeIndicatorInset == 0 {
                homeIndicatorInset = QLSafeArea.homeIndicatorBottom
            }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            keyboardVisible = true
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            keyboardVisible = false
        }
    }

    private var replyBar: some View {
        Group {
            if let r = replyTarget {
                let name = r.sender?.displayName ?? (r.isMine ? "我" : target.title)
                HStack(alignment: .center, spacing: 8) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text("回复 \(name)")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(forwardText(r))
                            .font(.system(size: 15))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 6)
                    Button {
                        withAnimation(.easeOut(duration: 0.18)) { replyTarget = nil }
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 12.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: 28, height: 28)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("取消回复")
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .qlGlassCapsuleSurface()
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeOut(duration: 0.2), value: replyTarget?.id)
    }

    /// 聊天页右上角三个点：纯黑色三点，外层使用系统 Liquid Glass 工具栏圆底；点击直接进入群管理 / 好友管理
    private var chatMenuButton: some View {
        Button {
            showInfo = true
        } label: {
            Image(systemName: "ellipsis")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 36, height: 36)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .tint(Color.primary)
        .accessibilityLabel(target.isGroup ? "群管理" : "好友管理")
    }

    private var composer: some View {
        VStack(spacing: 0) {
            replyBar
            if showMentionPicker {
                mentionPicker
            }
#if compiler(>=6.2)
            if #available(iOS 26.0, *) {
                GlassEffectContainer(spacing: 8) {
                    composerRow
                }
                .padding(.horizontal, 12)
                .padding(.top, 6)
                .padding(.bottom, 8)
            } else {
                legacyComposerRow
            }
#else
            legacyComposerRow
#endif
        }
        .animation(.easeOut(duration: 0.18), value: showMentionPicker)
        .padding(.bottom, keyboardVisible ? 0 : homeIndicatorInset)
    }

    private var legacyComposerRow: some View {
        composerRow
            .padding(.horizontal, 12)
            .padding(.top, 6)
            .padding(.bottom, 8)
            .background(.bar)
    }

    /// 消息输入栏：iOS 26 原生 Liquid Glass（加号 / 输入框 / 发送均为玻璃控件）
    private var composerRow: some View {
        HStack(spacing: 8) {
            // 系统原生 Menu：点击加号弹出相机 / 相册 / 文件 附件菜单
            Menu {
                Button {
                    showPhotoPicker = true
                } label: {
                    Label("相册", systemImage: "photo.on.rectangle")
                }
                Button {
                    showCamera = true
                } label: {
                    Label("拍照", systemImage: "camera")
                }
                Button {
                    showFileImporter = true
                } label: {
                    Label("文件", systemImage: "folder")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
                    .qlGlassCircleSurface()
            }
            .qlTapOnly()
            .disabled(uploading || sending)
            .accessibilityLabel("添加附件")

            TextField(replyTarget == nil ? "发消息…" : "回复…", text: $input, axis: .vertical)
                .focused($inputFocused)
                .lineLimit(1...4)
                .font(.system(size: 15.5))
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .frame(minHeight: 40)
                .qlGlassCapsuleSurface()

            Button {
                sendCurrent()
            } label: {
                Image(systemName: "arrow.up")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(canSend ? Color.primary : Color.secondary)
                    .frame(width: 40, height: 40)
                    .contentShape(Circle())
                    .qlGlassCircleSurface()
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .accessibilityLabel("发送")
        }
    }

    private func sendCurrent() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        let reply = replyTarget
        sending = true
        // 乐观发送：立即清空输入框并插入待确认气泡，服务器回执后再弹入单个勾
        input = ""
        replyTarget = nil
        Task { @MainActor in
            do {
                try await app.sendText(text, replyTo: reply, to: target.key)
            } catch {
                if error.isOfflineError {
                    // 只有断网才把输入还原并提示；其他失败已静默自动重试
                    if input.isEmpty {
                        input = text
                        replyTarget = reply
                    }
                    errorText = error.localizedDescription
                }
            }
            sending = false
        }
    }

    private func menuActions(for msg: ChatMessage) -> MessageContextMenuActions {
        MessageContextMenuActions(
            onReply: {
                replyTarget = msg
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    inputFocused = true
                }
            },
            onForward: {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) {
                    forwardMessageTarget = msg
                }
            },
            onCopy: {
                UIPasteboard.general.string = forwardText(msg)
            },
            onRecall: recallAction(for: msg),
            onEssence: essenceAction(for: msg),
            onDelete: {
                app.deleteMessage(msg, in: target.key)
            }
        )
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
            Task { @MainActor in
                do {
                    try await app.recallMessage(msg, in: target.key)
                    showToast("已撤回")
                } catch {
                    if error.isOfflineError { errorText = "撤回失败：\(error.localizedDescription)" }
                }
            }
        }
    }

    private func essenceAction(for msg: ChatMessage) -> (() -> Void)? {
        guard target.isGroup, let gid = groupIdValue, let mid = msg.messageId,
              app.isGroupAdmin(groupId: gid) else { return nil }
        return {
            Task { @MainActor in
                do {
                    try await app.addEssenceMessage(messageId: mid)
                    showToast("已设为精华消息")
                } catch {
                    if error.isOfflineError { errorText = "设为精华失败：\(error.localizedDescription)" }
                }
            }
        }
    }

    private func forwardText(_ msg: ChatMessage) -> String {
        let resolved = app.displayText(for: msg)
        if !resolved.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return resolved }
        if msg.imageSegment != nil { return "[图片]" }
        if let seg = msg.fileSegment { return seg.data.values["name"] ?? "[文件]" }
        return msg.displayText
    }

    private func showToast(_ text: String) {
        // 不再使用自定义浮层提示，操作结果以界面本身变化为准
    }

    private func handlePicked(_ item: PhotosPickerItem?) {
        guard let item = item, !uploading else { return }
        uploading = true
        uploadLabel = "正在发送图片…"
        photoItem = nil
        Task { @MainActor in
            defer { uploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    return
                }
                let type = item.supportedContentTypes.first
                let mime = type?.preferredMIMEType ?? "image/jpeg"
                let ext = type?.preferredFilenameExtension ?? "jpg"
                let filename = "photo-\(Int(Date().timeIntervalSince1970)).\(ext)"
                try await app.sendImage(data: data, filename: filename, mime: mime, to: target.key)
            } catch {
                if error.isOfflineError { errorText = error.localizedDescription }
            }
        }
    }

    private func handleCaptured(_ image: UIImage) {
        guard !uploading else { return }
        uploading = true
        uploadLabel = "正在发送图片…"
        Task { @MainActor in
            defer { uploading = false }
            guard let data = image.jpegData(compressionQuality: 0.86) else {
                return
            }
            do {
                let filename = "camera-\(Int(Date().timeIntervalSince1970)).jpg"
                try await app.sendImage(data: data, filename: filename, mime: "image/jpeg", to: target.key)
            } catch {
                if error.isOfflineError { errorText = error.localizedDescription }
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first, !uploading else { return }
            uploading = true
            uploadLabel = "正在发送文件…"
            Task { @MainActor in
                defer { uploading = false }
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                do {
                    let data = try Data(contentsOf: url)
                    let type = UTType(filenameExtension: url.pathExtension)
                    let mime = type?.preferredMIMEType ?? "application/octet-stream"
                    try await app.sendFile(data: data, filename: url.lastPathComponent, mime: mime, to: target.key)
                } catch {
                    if error.isOfflineError { errorText = error.localizedDescription }
                }
            }
        case .failure(let error):
            if (error as NSError).code != NSUserCancelledError, error.isOfflineError {
                errorText = error.localizedDescription
            }
        }
    }

    // MARK: - 新消息跟随

    /// 输入栏顶边在 "chatRoot" 局部坐标系里的 y（与 rowFrames 一致）
    private var bottomVisibleLimit: CGFloat {
        if composerTopGlobal.isFinite && composerTopGlobal > 0 && composerTopGlobal < 10_000 {
            return composerTopGlobal - scrollRootTopGlobal
        }
        return UIScreen.main.bounds.height - scrollRootTopGlobal
    }

    private func isNearBottom(frames: [Int: CGRect]) -> Bool {
        guard let last = messages.last else { return true }
        guard let frame = frames[last.id] else { return false }
        return bottomVisibleLimit - frame.maxY <= Self.bottomFollowThreshold
    }

    /// 新消息刚追加、尚未完成布局时，用上一条消息的底部判断追加前是否在底部附近
    private func isNearBottomBeforeAppend(newId: Int) -> Bool {
        guard let idx = messages.firstIndex(where: { $0.id == newId }) else { return true }
        guard idx > 0 else { return true }
        let prevId = messages[idx - 1].id
        guard let prevFrame = rowFrames[prevId] else {
            // 上一条已被 LazyVStack 卸载说明已经离底部很远；尚未测到任何行时按首次布局处理
            return rowFrames.isEmpty
        }
        return bottomVisibleLimit - prevFrame.maxY <= Self.bottomFollowThreshold
    }

    private func resetNewMessageStateIfAtBottom(frames: [Int: CGRect]) {
        guard newMessagesWhileAway > 0 || newMessagesAnchorId != nil else { return }
        guard isNearBottom(frames: frames) else { return }
        newMessagesWhileAway = 0
        newMessagesAnchorId = nil
    }

    // MARK: - 向上滑接近顶部时自动加载更早消息

    private func handleScrollOffset(_ offset: CGFloat) {
        // 先离开顶部一段距离再“上膛”，避免刚进入页面或加载完成后立即连发请求
        if offset < -260 {
            olderArmed = true
        }
        guard olderArmed, !loadingOlder, !pendingInitialLocate,
              offset > -140, offset < 20,
              app.canLoadOlder(target.key) else { return }
        olderArmed = false
        loadOlderAutomatically()
    }

    private func loadOlderAutomatically() {
        guard !loadingOlder, app.canLoadOlder(target.key) else { return }
        loadingOlder = true
        Task { @MainActor in
            await app.loadOlder(target.key)
            loadingOlder = false
        }
    }
}

/// 苹果「信息」式的新消息起始标记
private struct ForwardMessagesSheet: View {
    let forwardId: String
    @Environment(\.dismiss) private var dismiss
    @State private var nodes: [QQForwardNode] = []
    @State private var loading = true
    @State private var errorText: String?

    var body: some View {
        NavigationStack {
            Group {
                if loading {
                    VStack(spacing: 10) {
                        LoadingIndicator()
                        Text("正在加载聊天记录").font(.footnote).foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if let errorText {
                    VStack(spacing: 10) {
                        Text(errorText).font(.footnote).foregroundStyle(.secondary)
                        Button("重试") { Task { await load() } }
                            .buttonStyle(.bordered)
                            .tint(Theme.brand)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if nodes.isEmpty {
                    Text("暂无聊天记录").font(.footnote).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            ForEach(Array(nodes.enumerated()), id: \.offset) { _, node in
                                VStack(alignment: .leading, spacing: 4) {
                                    HStack(spacing: 6) {
                                        if let avatar = node.senderAvatar, let url = URL(string: avatar) {
                                            AsyncImage(url: url) { img in
                                                img.resizable().scaledToFill()
                                            } placeholder: {
                                                Color.secondary.opacity(0.15)
                                            }
                                            .frame(width: 24, height: 24)
                                            .clipShape(Circle())
                                        }
                                        Text(node.senderName)
                                            .font(.system(size: 12.5, weight: .medium))
                                            .foregroundStyle(.secondary)
                                        if node.time > 0 {
                                            Text(TimeFmt.chat(node.time))
                                                .font(.system(size: 11.5))
                                                .foregroundStyle(.tertiary)
                                        }
                                    }
                                    Text(node.text)
                                        .font(.system(size: 15))
                                        .foregroundStyle(.primary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                .padding(.horizontal, 12)
                                .padding(.vertical, 8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                            }
                        }
                        .padding(14)
                    }
                }
            }
            .background(Theme.bg)
            .navigationTitle("聊天记录")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
            .task { await load() }
        }
    }

    private func load() async {
        loading = true
        errorText = nil
        do {
            let list = try await APIClient.shared.forwardMessages(id: forwardId)
            nodes = list
            loading = false
        } catch {
            loading = false
            errorText = error.localizedDescription
        }
    }
}

private struct NewMessagesMarker: View {
    var body: some View {
        Text("以下为新消息")
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(Theme.brand)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .accessibilityLabel("以下为新消息")
    }
}

private struct ChatRowFramePreferenceKey: PreferenceKey {
    static var defaultValue: [Int: CGRect] = [:]
    static func reduce(value: inout [Int: CGRect], nextValue: () -> [Int: CGRect]) {
        value.merge(nextValue(), uniquingKeysWith: { _, new in new })
    }
}

private struct ChatScrollOffsetKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = nextValue()
    }
}

private struct ChatComposerTopKey: PreferenceKey {
    static var defaultValue: CGFloat = .greatestFiniteMagnitude
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        let next = nextValue()
        if next.isFinite { value = next }
    }
}

// MARK: - 系统相机（UIImagePickerController 原生相机界面）

struct CameraPicker: UIViewControllerRepresentable {
    let onCaptured: (UIImage) -> Void
    let onCancel: () -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.delegate = context.coordinator
        picker.sourceType = UIImagePickerController.isSourceTypeAvailable(.camera) ? .camera : .photoLibrary
        picker.mediaTypes = ["public.image"]
        picker.allowsEditing = false
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: CameraPicker
        init(_ parent: CameraPicker) { self.parent = parent }

        func imagePickerController(_ picker: UIImagePickerController,
                                   didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage {
                parent.onCaptured(image)
            } else {
                parent.onCancel()
            }
        }

        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) {
            parent.onCancel()
        }
    }
}


private extension View {
    /// iOS 26 官方 Liquid Glass 胶囊；旧系统回退到系统分组背景
    @ViewBuilder
    func qlGlassCapsuleSurface() -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Capsule())
        } else {
            background(Color(.secondarySystemBackground), in: Capsule())
        }
#else
        background(Color(.secondarySystemBackground), in: Capsule())
#endif
    }

    /// 回复提示条等输入框同款圆角玻璃面；旧系统回退到系统分组背景
    @ViewBuilder
    func qlGlassRoundedInputSurface(cornerRadius: CGFloat) -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(.regular, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        } else {
            background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
#else
        background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
#endif
    }

    /// iOS 26 官方 Liquid Glass 圆形；旧系统回退到系统分组背景
    @ViewBuilder
    func qlGlassCircleSurface() -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            glassEffect(.regular.interactive(), in: Circle())
        } else {
            background(Color(.secondarySystemBackground), in: Circle())
        }
#else
        background(Color(.secondarySystemBackground), in: Circle())
#endif
    }
}
