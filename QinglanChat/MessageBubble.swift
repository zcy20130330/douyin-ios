import SwiftUI
import UIKit
import Photos
import AVFoundation
import UniformTypeIdentifiers
import QuickLook

struct FilePreviewItem: Identifiable {
    let id = UUID()
    let url: URL
}

struct FilePreviewController: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }
    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

enum BubbleRunPosition {
    case single, first, middle, last
}

extension Notification.Name {
    static let qinglanVoiceStopped = Notification.Name("qinglanVoiceStopped")
}

/// 保存文件到“文件”App 时交给系统文件选择器的文档包装
struct SaveFileDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.data] }
    var data: Data

    init(data: Data) { self.data = data }

    init(configuration: ReadConfiguration) throws {
        data = configuration.file.regularFileContents ?? Data()
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}

private func qlFormatFileSize(_ bytes: Int64) -> String {
    if bytes < 1024 { return "\(bytes) B" }
    let kb = Double(bytes) / 1024.0
    if kb < 1024 { return String(format: "%.1f KB", kb) }
    let mb = kb / 1024.0
    if mb < 1024 { return String(format: "%.1f MB", mb) }
    return String(format: "%.1f GB", mb / 1024.0)
}

final class VoicePlayerDelegate: NSObject, AVAudioPlayerDelegate {
    var id = UUID()
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        NotificationCenter.default.post(name: .qinglanVoiceStopped, object: id)
    }
}

struct VoiceBubbleContent: View {
    let message: ChatMessage
    let seg: MessageSegment
    let fg: Color
    @EnvironmentObject var app: AppState
    @State private var loading = false
    @State private var playing = false
    @State private var duration: TimeInterval = 0
    @State private var player: AVAudioPlayer?
    @State private var delegate = VoicePlayerDelegate()
    @State private var playerId = UUID()

    private var label: String {
        if duration > 0 { return "\(max(1, Int(duration.rounded())))″" }
        return "语音"
    }

    var body: some View {
        Button {
            toggle()
        } label: {
            HStack(spacing: 6) {
                if loading {
                    ProgressView()
                        .controlSize(.mini)
                        .tint(fg)
                        .frame(width: 14, height: 14)
                } else {
                    Image(systemName: playing ? "pause.fill" : "play.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(fg)
                }
                Text(label)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(fg)
            }
            .frame(minWidth: 46, alignment: .leading)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onReceive(NotificationCenter.default.publisher(for: .qinglanVoiceStopped)) { _ in
            stopLocal()
        }
        .onDisappear {
            stopLocal()
        }
    }

    private func stopLocal() {
        player?.stop()
        player = nil
        playing = false
        delegate.id = UUID()
    }

    private func toggle() {
        if let p = player {
            if p.isPlaying {
                p.pause()
                playing = false
            } else {
                p.play()
                playing = true
            }
            return
        }
        guard !loading else { return }
        loading = true
        let file = seg.data.values["file"]
        let url = message.recordURL ?? ChatMessage.normalizedMediaURL(seg.data.values["url"])
        Task {
            do {
                let data = try await app.api.recordAudio(file: file, url: url)
                guard let data, !data.isEmpty else { throw NSError(domain: "Voice", code: -1) }
                let key = Self.cacheKey(file ?? url ?? "")
                let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
                let dest = caches.appendingPathComponent("voice_\(key).wav")
                if !FileManager.default.fileExists(atPath: dest.path) {
                    try data.write(to: dest, options: .atomic)
                }
                await MainActor.run {
                    do {
                        try AVAudioSession.sharedInstance().setCategory(.playback, mode: .default)
                        try AVAudioSession.sharedInstance().setActive(true)
                        let p = try AVAudioPlayer(contentsOf: dest)
                        p.prepareToPlay()
                        duration = p.duration
                        delegate.id = playerId
                        p.delegate = delegate
                        NotificationCenter.default.post(name: .qinglanVoiceStopped, object: playerId)
                        player = p
                        loading = false
                        p.play()
                        playing = true
                    } catch {
                        loading = false
                        playing = false
                    }
                }
            } catch {
                await MainActor.run { loading = false }
            }
        }
    }

    private static func cacheKey(_ s: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for b in s.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 1099511628211
        }
        return String(hash, radix: 16)
    }
}

/// 官方 contextMenu 使用的消息操作集合
struct MessageContextMenuActions {
    let onReply: () -> Void
    let onForward: () -> Void
    let onCopy: () -> Void
    let onRecall: (() -> Void)?
    let onEssence: (() -> Void)?
    let onDelete: () -> Void
}

/// 与群事件同款的 10 分钟时间分隔胶囊
struct TimeSeparatorRow: View {
    let ts: Int

    var body: some View {
        Text(TimeFmt.chatSeparator(ts))
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(.secondary)
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(Capsule().fill(Color(.secondarySystemGroupedBackground)))
            .overlay(Capsule().stroke(Color.primary.opacity(0.05), lineWidth: 0.5))
            .frame(maxWidth: .infinity)
            .accessibilityLabel("消息时间 \(TimeFmt.chatSeparator(ts))")
    }
}

struct MessageBubble: View {
    let message: ChatMessage
    let isGroup: Bool
    let conversationKey: ConversationKey
    var runPosition: BubbleRunPosition = .single
    /// 群聊连续消息的头像被吸顶浮层接管时，隐藏首条消息里的原头像
    var hideAvatar: Bool = false
    /// 官方长按菜单操作（由 ChatView 注入）
    var contextActions: MessageContextMenuActions? = nil
    var onTapContact: ((QQContactCard) -> Void)? = nil
    var onTapQuote: ((ChatMessage) -> Void)? = nil
    var onTapForward: ((String) -> Void)? = nil
    /// 点击图片/表情后打开全屏预览
    var onTapImage: ((UIImage) -> Void)? = nil
    @EnvironmentObject var app: AppState
    @StateObject private var imageLoader = RetryableImageLoader()
    @StateObject private var cardImageLoader = RetryableImageLoader()
    @ObservedObject private var faceStore = QQFaceImageStore.shared
    @State private var imageRetryToken = 0
    @State private var markdownExpanded = false
    @State private var savingFile = false
    @State private var downloadingFile = false
    @State private var previewFileItem: FilePreviewItem?
    @State private var fileExportDocument: SaveFileDocument?
    @State private var fileExportName: String = "文件"
    @State private var showFileExporter = false

    private var isIncomingGroup: Bool { !message.isMine && isGroup }

    private var isRunStart: Bool {
        guard isIncomingGroup else { return true }
        return runPosition == .single || runPosition == .first
    }

    private var hasAvatarSlot: Bool {
        isIncomingGroup && isRunStart
    }

    private var reaction: String? {
        app.messageReactions[message.id]
    }

    private var quotedMessage: ChatMessage? {
        guard let rid = message.replyTo else { return nil }
        return app.messagesByConversation[conversationKey]?.first(where: { $0.messageId == rid })
    }

    var body: some View {
        if message.isSystemEvent {
            systemEventRow
        } else {
            normalBody
                .fileExporter(isPresented: $showFileExporter,
                              document: fileExportDocument,
                              contentType: .data,
                              defaultFilename: fileExportName) { result in
                    fileExportDocument = nil
                    if case .failure = result {
                        // 用户取消或写入失败时不额外打断
                    }
                }
                .fullScreenCover(item: $previewFileItem) { item in
                    FilePreviewController(url: item.url)
                        .ignoresSafeArea()
                }
        }
    }

    /// 群事件：居中系统提示（自适应浅色/深色，不使用第三方背景图）
    private var systemEventRow: some View {
        let eventText = app.displayText(for: message)
        return HStack(spacing: 5) {
            Image(systemName: message.systemEventIcon ?? "bell.fill")
                .font(.system(size: 11, weight: .semibold))
            Text(eventText)
                .font(.system(size: 12.5, weight: .medium))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .foregroundStyle(.secondary)
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Capsule().fill(Color(.secondarySystemGroupedBackground)))
        .overlay(Capsule().stroke(Color.primary.opacity(0.05), lineWidth: 0.5))
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(eventText)
    }

    private var normalBody: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.isMine { Spacer(minLength: 46) }
            if isIncomingGroup {
                if isRunStart {
                    if hideAvatar {
                        Color.clear.frame(width: 36, height: 36)
                    } else {
                        AvatarView(urlString: message.sender?.avatar, size: 36)
                    }
                } else {
                    Color.clear.frame(width: 36, height: 1)
                }
            }
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                if hasAvatarSlot {
                    Text(message.sender?.displayName ?? "")
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .padding(.leading, 4)
                        .lineLimit(1)
                }
                bubbleContent
                    .contentShape(Rectangle())
                    .contextMenu {
                        if let actions = contextActions {
                            Button {
                                actions.onReply()
                            } label: {
                                Label("回复", systemImage: "arrowshape.turn.up.left")
                            }
                            Button {
                                actions.onForward()
                            } label: {
                                Label("转发", systemImage: "arrowshape.turn.up.right")
                            }
                            Button {
                                actions.onCopy()
                            } label: {
                                Label("复制", systemImage: "doc.on.doc")
                            }
                            if canSaveCurrentMedia {
                                Button {
                                    saveCurrentMediaToAlbum()
                                } label: {
                                    Label("保存", systemImage: "square.and.arrow.down")
                                }
                            }
                            if message.fileSegment != nil {
                                Button {
                                    saveCurrentFile()
                                } label: {
                                    Label("保存", systemImage: "square.and.arrow.down")
                                }
                            }
                            if let recall = actions.onRecall {
                                Button {
                                    recall()
                                } label: {
                                    Label("撤回", systemImage: "arrow.uturn.backward")
                                }
                            }
                            if let essence = actions.onEssence {
                                Button {
                                    essence()
                                } label: {
                                    Label("设为精华", systemImage: "star.bubble")
                                }
                            }
                            Button(role: .destructive) {
                                actions.onDelete()
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                    }
            }
            if !message.isMine { Spacer(minLength: hasAvatarSlot ? 40 : 46) }
        }
        .padding(.bottom, reaction == nil ? 0 : 10)
        .task(id: imageLoadKey) {
            guard let url = primaryImageURL else { return }
            await imageLoader.load(url)
        }
        .task(id: faceLoadKey) {
            faceStore.ensureLoaded(QQFaceTextBuilder.faceEms(in: app.displayText(for: message)))
        }
        .task(id: cardLoadKey) {
            guard let url = message.card?.previewURL ?? message.markdownCard?.imageURL else { return }
            await cardImageLoader.load(url)
        }
    }

    private var faceLoadKey: String {
        let text = app.displayText(for: message)
        return "\(message.id)#\(text)"
    }

    // MARK: - 内容

    private var primaryImageURL: URL? {
        if let seg = message.imageSegment, let url = imageURL(seg) { return url }
        if let raw = message.rawMessage, raw.contains("[CQ:image") {
            return parseCQImageURL(raw)
        }
        // 某些兼容实现会把图片直接放在 url 字段里但缺少 segments
        if let raw = message.rawMessage, raw.lowercased().hasPrefix("http") {
            return normalizedURL(raw)
        }
        return nil
    }

    private var primaryVideoURL: URL? {
        guard let seg = message.videoSegment else { return nil }
        if let s = seg.data.values["url"], let u = normalizedURL(s) { return u }
        if let f = seg.data.values["file"], let u = normalizedURL(f) { return u }
        return nil
    }

    private var canSaveCurrentMedia: Bool {
        primaryImageURL != nil || primaryVideoURL != nil
    }

    private var imageLoadKey: String {
        let urlPart = primaryImageURL?.absoluteString ?? "none"
        return "\(urlPart)#\(imageRetryToken)"
    }

    private var cardLoadKey: String {
        if let url = message.card?.previewURL { return url.absoluteString }
        if let url = message.markdownCard?.imageURL { return url.absoluteString }
        return "none"
    }

    @ViewBuilder
    private var bubbleContent: some View {
        if let contact = message.contactCard {
            contactBubble(contact)
        } else if let card = message.card {
            cardBubble(card)
        } else if let md = message.markdownCard {
            markdownBubble(md)
        } else if let fid = message.forwardId {
            forwardBubble(fid)
        } else if let seg = message.recordSegment {
            voiceBubble(seg)
        } else if let videoURL = primaryVideoURL {
            videoBubble(url: videoURL)
        } else if let url = primaryImageURL {
            imageBubble(url: url, fallback: message.displayText)
        } else if let seg = message.fileSegment {
            fileBubble(seg)
        } else {
            textBubble(app.displayText(for: message))
        }
    }

    private func forwardBubble(_ forwardId: String) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        return Button {
            onTapForward?(forwardId)
        } label: {
            HStack(alignment: .bottom, spacing: 5) {
                HStack(spacing: 8) {
                    Image(systemName: "arrowshape.turn.up.right.fill")
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(fg)
                    Text("聊天记录")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(fg)
                }
                starBadge
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(bubbleBackground)
            .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
        }
        .buttonStyle(.plain)
    }

    private func voiceBubble(_ seg: MessageSegment) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        return HStack(alignment: .bottom, spacing: 5) {
            VoiceBubbleContent(message: message, seg: seg, fg: fg)
            starBadge
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(bubbleBackground)
        .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
            reactionBadge
        }
    }

    @MainActor
    private func downloadCurrentFileData(_ seg: MessageSegment) async -> Data? {
        let rawURL = seg.data.values["url"] ?? seg.data.values["file"]
        let fileId = seg.data.values["file_id"] ?? seg.data.values["id"]
        var data: Data?
        if let rawURL, let normalized = ChatMessage.normalizedMediaURL(rawURL) {
            data = try? await app.api.downloadBytes(urlString: normalized)
        }
        if data == nil, let fileId, !fileId.isEmpty {
            if let gid = message.groupId {
                if let fresh = try? await app.api.groupFileURL(groupId: gid, fileId: fileId) {
                    data = try? await app.api.downloadBytes(urlString: fresh)
                }
            } else if let uid = message.peerId ?? message.userId, uid != app.selfUserId {
                if let fresh = try? await app.api.privateFileURL(userId: uid, fileId: fileId) {
                    data = try? await app.api.downloadBytes(urlString: fresh)
                }
            }
        }
        return (data?.isEmpty == false) ? data : nil
    }

    @MainActor
    private func openCurrentFile(_ seg: MessageSegment) {
        guard !downloadingFile else { return }
        downloadingFile = true
        let fileName = (seg.data.values["name"] ?? "文件").components(separatedBy: "/").last ?? "文件"
        Task {
            let data = await downloadCurrentFileData(seg)
            let local: URL? = await Task.detached(priority: .userInitiated) {
                guard let data else { return nil }
                let dir = FileManager.default.temporaryDirectory.appendingPathComponent("qinglan_files", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                let dest = dir.appendingPathComponent(fileName.isEmpty ? "文件" : fileName)
                do {
                    try data.write(to: dest, options: .atomic)
                    return dest
                } catch {
                    return nil
                }
            }.value
            await MainActor.run {
                downloadingFile = false
                if let local { previewFileItem = FilePreviewItem(url: local) }
            }
        }
    }

    @MainActor
    private func saveCurrentFile() {
        guard !savingFile, let seg = message.fileSegment else { return }
        savingFile = true
        let fileName = seg.data.values["name"] ?? "文件"
        Task {
            let data = await downloadCurrentFileData(seg)
            await MainActor.run {
                savingFile = false
                guard let data else { return }
                fileExportName = fileName.components(separatedBy: "/").last ?? "文件"
                fileExportDocument = SaveFileDocument(data: data)
                showFileExporter = true
            }
        }
    }

    private func textBubble(_ text: String) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        let faceOnlyEm = quotedMessage == nil ? QQFaceTextBuilder.singleFaceEm(in: text) : nil
        return VStack(alignment: .leading, spacing: 5) {
            if let q = quotedMessage {
                replyQuote(q)
            }
            HStack(alignment: .bottom, spacing: 5) {
                if let em = faceOnlyEm {
                    QQFaceStandaloneView(em: em, images: faceStore.images)
                } else {
                    QQFaceTextBuilder.build(text, images: faceStore.images)
                        .font(.system(size: 16))
                        .foregroundStyle(fg)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(minWidth: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 8 : 0, alignment: .leading)
                        .layoutPriority(1)
                }
                starBadge
            }
        }
        .padding(.horizontal, faceOnlyEm != nil ? 6 : (quotedMessage == nil ? 14 : 9))
        .padding(.vertical, faceOnlyEm != nil ? 6 : (quotedMessage == nil ? 8 : 9))
        .background(bubbleBackground)
        .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
            reactionBadge
        }
        .frame(maxWidth: 288, alignment: message.isMine ? .trailing : .leading)
    }

    @ViewBuilder
    private func replyQuote(_ q: ChatMessage) -> some View {
        let mine = message.isMine
        let cardFill: Color = mine ? Color.white.opacity(0.18) : Color(.tertiarySystemFill)
        let nameColor: Color = mine ? Color.white.opacity(0.95) : Color.primary
        let metaColor: Color = mine ? Color.white.opacity(0.68) : Color.secondary
        let bodyColor: Color = mine ? Color.white.opacity(0.92) : Color.primary.opacity(0.88)
        let sender = q.sender?.displayName ?? (q.isMine ? "我" : "对方")
        let timeText = TimeFmt.chat(q.time)
        let quoteText: String = {
            if let contact = q.contactCard {
                return app.contactName(for: contact, contextGroupId: message.groupId)
            }
            if let card = q.card { return card.headline }
            if let md = q.markdownCard { return md.previewText }
            return app.displayText(for: q)
        }()
        // 外层气泡圆角 18，引用卡片四周内缩 9，内层圆角 9 与外层同心
        let quoteRadius = max(6, Theme.bubbleCornerRadius - 9)
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(sender)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(nameColor)
                    .lineLimit(1)
                    .truncationMode(.tail)
                if !timeText.isEmpty {
                    Text(timeText)
                        .font(.system(size: 12.5))
                        .foregroundStyle(metaColor)
                        .lineLimit(1)
                        .fixedSize(horizontal: true, vertical: false)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.up.to.line")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(metaColor)
            }
            QQFaceTextBuilder.build(quoteText, images: faceStore.images)
                .font(.system(size: 14.5))
                .foregroundStyle(bodyColor)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            RoundedRectangle(cornerRadius: quoteRadius, style: .continuous)
                .fill(cardFill)
        )
        .contentShape(RoundedRectangle(cornerRadius: quoteRadius, style: .continuous))
        .onTapGesture {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            onTapQuote?(q)
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint("轻点跳转到原消息")
    }

    @ViewBuilder
    private var reactionBadge: some View {
        if let r = reaction {
            Text(r)
                .font(.system(size: 15))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color(.systemBackground)))
                .overlay(Capsule().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
                .shadow(color: Color.black.opacity(0.10), radius: 2, x: 0, y: 1)
                .offset(x: message.isMine ? -4 : 4, y: 8)
                .onTapGesture { app.toggleReaction(message, emoji: r) }
        }
    }

    /// 收藏星标（消息时间和已读勾已移除）
    @ViewBuilder
    private var starBadge: some View {
        if app.starredMessageIds.contains(message.id) {
            Image(systemName: "star.fill")
                .font(.system(size: 9))
                .foregroundStyle(message.isMine ? Color.yellow : Color.orange)
                .padding(.bottom, 1)
        }
    }

    @ViewBuilder
    private func imageBubble(url: URL, fallback: String) -> some View {
        let isSticker = message.isStickerImage
        let placeholderShape = bubbleRadiusShape
        if let uiImage = imageLoader.image {
            let displaySize = imageDisplaySize(uiImage)
            Group {
                if isSticker {
                    // 表情 / 贴图：透明底直接展示，不套气泡底色，但仍使用统一圆角
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFit()
                        .frame(width: displaySize.width, height: displaySize.height)
                        .clipShape(bubbleRadiusShape)
                } else {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                        .frame(width: displaySize.width, height: displaySize.height)
                        .clipShape(bubbleRadiusShape)
                        .overlay(alignment: .topTrailing) {
                            if app.starredMessageIds.contains(message.id) {
                                Image(systemName: "star.fill")
                                    .font(.system(size: 11))
                                    .foregroundStyle(Color.yellow)
                                    .padding(5)
                                    .background(Color.black.opacity(0.38), in: Circle())
                                    .padding(7)
                            }
                        }
                }
            }
            .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
            .contentShape(RoundedRectangle(cornerRadius: Theme.bubbleCornerRadius, style: .continuous))
            .onTapGesture {
                onTapImage?(uiImage)
            }
            .accessibilityAddTraits(.isButton)
            .accessibilityLabel(isSticker ? "表情，点击全屏查看" : "图片，点击全屏查看")
        } else {
            // 加载失败不显示任何错误文案/失败图标：保留中性占位与加载动画，后台持续自动重试，点按可立即重试
            Button {
                imageRetryToken += 1
            } label: {
                ZStack {
                    placeholderShape.fill(Color(.secondarySystemGroupedBackground))
                    ProgressView()
                        .controlSize(.small)
                }
                .frame(width: isSticker ? 120 : 160, height: isSticker ? 120 : 120)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(isSticker ? "表情" : "图片")
        }
    }

    @ViewBuilder
    private func videoBubble(url: URL) -> some View {
        ZStack {
            bubbleRadiusShape
                .fill(Color(.secondarySystemGroupedBackground))
            LinearGradient(colors: [Color.black.opacity(0.12), Color.black.opacity(0.38)],
                           startPoint: .top, endPoint: .bottom)
                .clipShape(bubbleRadiusShape)
            VStack(spacing: 8) {
                Image(systemName: "play.circle.fill")
                    .font(.system(size: 42, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.94))
                    .shadow(color: Color.black.opacity(0.25), radius: 4, y: 1)
                Text("视频")
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.9))
            }
        }
        .frame(width: 200, height: 140)
        .clipShape(bubbleRadiusShape)
        .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
            reactionBadge
        }
        .contentShape(bubbleRadiusShape)
        .accessibilityLabel("视频，长按可保存到相册")
    }

    /// 保存当前图片 / 视频消息到系统相册（需要相册写入权限）
    private func saveCurrentMediaToAlbum() {
        Task { @MainActor in
            let status: PHAuthorizationStatus = await withCheckedContinuation { continuation in
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { value in
                    continuation.resume(returning: value)
                }
            }
            guard status == .authorized || status == .limited else { return }

            if primaryImageURL != nil {
                var image = imageLoader.image
                if image == nil, let url = primaryImageURL {
                    image = try? await ChatImageCache.fetch(url)
                }
                guard let image else { return }
                PHPhotoLibrary.shared().performChanges({
                    _ = PHAssetChangeRequest.creationRequestForAsset(from: image)
                }, completionHandler: nil)
                return
            }

            guard let videoURL = primaryVideoURL,
                  let localFile = try? await downloadVideoFile(videoURL) else { return }
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: localFile)
            }, completionHandler: { _, _ in
                try? FileManager.default.removeItem(at: localFile)
            })
        }
    }

    private func downloadVideoFile(_ url: URL) async throws -> URL {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 90)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148",
                     forHTTPHeaderField: "User-Agent")
        if let host = url.host?.lowercased(),
           host.contains("qlogo") || host.contains("qpic") || host.hasSuffix("qq.com")
            || host.hasSuffix("qq.com.cn") || host.contains("gtimg.cn") {
            req.setValue("https://qzone.qq.com/", forHTTPHeaderField: "Referer")
        }
        if url.path.contains("/edge/v1/client/media/"),
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let key = comps.queryItems?.first(where: { $0.name == "key" })?.value, !key.isEmpty {
            req.setValue(key, forHTTPHeaderField: "X-Access-Key")
        }
        req.setValue("video/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")

        let session = URLSession(configuration: .default,
                                 delegate: SelfSignedTrustDelegate(),
                                 delegateQueue: nil)
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        let tmp = FileManager.default.temporaryDirectory
            .appendingPathComponent("qinglan-video-\(UUID().uuidString).\(ext)")
        try data.write(to: tmp, options: .atomic)
        return tmp
    }

    private func contactBubble(_ card: QQContactCard) -> some View {
        let mine = message.isMine
        let fg = mine ? Color.white : Color.primary
        let sub = mine ? Color.white.opacity(0.76) : Color.secondary
        let divider = mine ? Color.white.opacity(0.18) : Color.primary.opacity(0.08)
        let name = app.contactName(for: card, contextGroupId: message.groupId)
        let avatar = app.contactAvatar(for: card)
        let icon = card.kind == .group ? "person.3.fill" : "person.crop.circle.fill"
        return Button {
            onTapContact?(card)
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let q = quotedMessage {
                    replyQuote(q)
                }
                HStack(spacing: 10) {
                    AvatarView(urlString: avatar, size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(name)
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(fg)
                            .lineLimit(1)
                        Text(card.subtitle)
                            .font(.system(size: 12.5))
                            .foregroundStyle(sub)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                }
                Rectangle()
                    .fill(divider)
                    .frame(height: 0.5)
                HStack(spacing: 5) {
                    Image(systemName: icon)
                        .font(.system(size: 11, weight: .semibold))
                    Text(card.kindLabel)
                        .font(.system(size: 11.5))
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right")
                        .font(.system(size: 9.5, weight: .semibold))
                }
                .foregroundStyle(sub)
            }
            .padding(.horizontal, quotedMessage == nil ? 12 : 9)
            .padding(.vertical, quotedMessage == nil ? 10 : 9)
            .frame(minWidth: 205, maxWidth: 288, alignment: .leading)
            .background(bubbleBackground)
            .overlay(alignment: mine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 288, alignment: mine ? .trailing : .leading)
    }

    private func markdownBubble(_ card: QQMarkdownCard) -> some View {
        let mine = message.isMine
        let fg: Color = mine ? .white : .primary
        let sub: Color = mine ? Color.white.opacity(0.76) : Color.secondary
        let divider: Color = mine ? Color.white.opacity(0.18) : Color.primary.opacity(0.08)
        let full = card.content
        let fullLines = full.components(separatedBy: "\n")
        let isLong = full.count > 360 || fullLines.count > 12
        let shown = markdownCollapsedText(full, fullLines: fullLines, isLong: isLong)
        let lines = shown.components(separatedBy: "\n")
        return VStack(alignment: .leading, spacing: 8) {
            if let q = quotedMessage {
                replyQuote(q)
            }
            markdownBody(card, lines: lines, fg: fg, sub: sub)
            if isLong {
                markdownExpandButton(mine: mine)
            }
            if !card.rows.isEmpty {
                Rectangle()
                    .fill(divider)
                    .frame(height: 0.5)
                markdownRows(card, mine: mine)
            }
        }
        .padding(.horizontal, quotedMessage == nil ? 12 : 9)
        .padding(.vertical, quotedMessage == nil ? 10 : 9)
        .frame(minWidth: 220, maxWidth: 288, alignment: .leading)
        .background(bubbleBackground)
        .overlay(alignment: mine ? .bottomLeading : .bottomTrailing) {
            reactionBadge
        }
        .frame(maxWidth: 288, alignment: mine ? .trailing : .leading)
    }

    private func markdownCollapsedText(_ full: String, fullLines: [String], isLong: Bool) -> String {
        if !isLong || markdownExpanded { return full }
        var lines = fullLines
        if lines.count > 12 { lines = Array(lines.prefix(12)) }
        var out = lines.joined(separator: "\n")
        if out.count > 360 { out = String(out.prefix(360)) }
        if out.count < full.count { out += "…" }
        return out
    }

    private func markdownBody(_ card: QQMarkdownCard, lines: [String], fg: Color, sub: Color) -> some View {
        HStack(alignment: .top, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                    markdownLine(line, fg: fg, sub: sub)
                }
            }
            Spacer(minLength: 0)
            if card.imageURL != nil {
                markdownPreviewImage(sub: sub)
            }
        }
    }

    private func markdownPreviewImage(sub: Color) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        return ZStack {
            shape.fill(Color.primary.opacity(0.08))
            if let uiImage = cardImageLoader.image {
                Image(uiImage: uiImage).resizable().scaledToFill()
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .frame(width: 64, height: 64)
        .clipShape(shape)
    }

    private func markdownExpandButton(mine: Bool) -> some View {
        let tint: Color = mine ? Color.white.opacity(0.9) : Theme.brand
        return Button {
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
            markdownExpanded.toggle()
        } label: {
            HStack(spacing: 4) {
                Text(markdownExpanded ? "收起" : "展开全部")
                    .font(.system(size: 12.5, weight: .semibold))
                Image(systemName: markdownExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
            }
            .foregroundStyle(tint)
        }
        .buttonStyle(.plain)
    }

    private func markdownRows(_ card: QQMarkdownCard, mine: Bool) -> some View {
        VStack(spacing: 6) {
            ForEach(Array(card.rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: 6) {
                    ForEach(row) { btn in
                        markdownButton(btn, mine: mine)
                    }
                }
            }
        }
    }

    private func markdownButton(_ btn: QQMarkdownButton, mine: Bool) -> some View {
        let shape = RoundedRectangle(cornerRadius: 8, style: .continuous)
        let fg: Color = mine ? .white : Theme.brand
        let fill: Color = mine ? Color.white.opacity(0.16) : Theme.brand.opacity(0.10)
        let stroke: Color = mine ? Color.white.opacity(0.22) : Theme.brand.opacity(0.20)
        return Text(btn.label)
            .font(.system(size: 12.5, weight: .medium))
            .foregroundStyle(fg)
            .lineLimit(1)
            .minimumScaleFactor(0.68)
            .padding(.horizontal, 7)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .background(shape.fill(fill))
            .overlay(shape.stroke(stroke, lineWidth: 0.5))
    }

    @ViewBuilder
    private func markdownLine(_ raw: String, fg: Color, sub: Color) -> some View {
        let trimmed = raw.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            Spacer().frame(height: 4)
        } else if trimmed.hasPrefix(">") {
            let content = String(trimmed.dropFirst()).trimmingCharacters(in: .whitespaces)
            Text(inlineMarkdown(content))
                .font(.system(size: 13))
                .foregroundStyle(sub)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        } else {
            let hashes = trimmed.prefix(while: { $0 == "#" }).count
            let heading = hashes > 0 && hashes <= 6 && trimmed.dropFirst(hashes).hasPrefix(" ")
            let body = heading ? String(trimmed.dropFirst(hashes)).trimmingCharacters(in: .whitespaces) : trimmed
            let size: CGFloat = heading ? (hashes <= 3 ? 16.5 : 15) : 14.5
            let weight: Font.Weight = heading ? .bold : .regular
            Text(inlineMarkdown(body))
                .font(.system(size: size, weight: weight))
                .foregroundStyle(fg)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func inlineMarkdown(_ s: String) -> AttributedString {
        var opts = AttributedString.MarkdownParsingOptions()
        opts.interpretedSyntax = .inlineOnlyPreservingWhitespace
        if let a = try? AttributedString(markdown: s, options: opts) { return a }
        return AttributedString(s)
    }

    private func cardBubble(_ card: QQCard) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        let sub = message.isMine ? Color.white.opacity(0.76) : Color.secondary
        let divider = message.isMine ? Color.white.opacity(0.18) : Color.primary.opacity(0.08)
        let jump = card.jumpURL
        return Button {
            if let url = jump { openExternal(url.absoluteString) }
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let q = quotedMessage {
                    replyQuote(q)
                }
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !card.title.isEmpty {
                            Text(card.title)
                                .font(.system(size: 15.5, weight: .semibold))
                                .foregroundStyle(fg)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if !card.desc.isEmpty {
                            Text(card.desc)
                                .font(.system(size: 13))
                                .foregroundStyle(sub)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 0)
                    if card.previewURL != nil {
                        ZStack {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .fill(Color.primary.opacity(0.08))
                            if let uiImage = cardImageLoader.image {
                                Image(uiImage: uiImage)
                                    .resizable()
                                    .scaledToFill()
                            } else {
                                ProgressView().controlSize(.small)
                            }
                        }
                        .frame(width: 64, height: 64)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                Rectangle()
                    .fill(divider)
                    .frame(height: 0.5)
                HStack(spacing: 5) {
                    Image(systemName: "link")
                        .font(.system(size: 10.5, weight: .semibold))
                    Text(card.tag.isEmpty ? "卡片消息" : card.tag)
                        .font(.system(size: 11.5))
                        .lineLimit(1)
                }
                .foregroundStyle(sub)
            }
            .padding(.horizontal, quotedMessage == nil ? 12 : 9)
            .padding(.vertical, quotedMessage == nil ? 10 : 9)
            .frame(minWidth: 210, maxWidth: 288, alignment: .leading)
            .background(bubbleBackground)
            .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
        }
        .buttonStyle(.plain)
        .frame(maxWidth: 288, alignment: message.isMine ? .trailing : .leading)
    }

    private func fileBubble(_ seg: MessageSegment) -> some View {
        let rawFile = seg.data.values["file"] ?? ""
        let name = seg.data.values["name"] ?? {
            if rawFile.hasPrefix("cpmedia:") { return "文件" }
            return (rawFile as NSString).lastPathComponent.isEmpty ? "文件" : (rawFile as NSString).lastPathComponent
        }()
        let fg = message.isMine ? Color.white : Color.primary
        let sub = message.isMine ? Color.white.opacity(0.78) : Color.secondary
        return Button {
            openCurrentFile(seg)
        } label: {
            HStack(alignment: .bottom, spacing: 9) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(message.isMine ? Color.white : Theme.brand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.system(size: 15, weight: .medium)).foregroundStyle(fg).lineLimit(2)
                        let size = seg.data.values["size"].flatMap { Int64($0) } ?? 0
                        Text(size > 0 ? "文件 · \(qlFormatFileSize(size))" : "文件").font(.system(size: 11.5)).foregroundStyle(sub)
                    }
                }
                starBadge
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minWidth: 202, maxWidth: 288, alignment: .leading)
            .background(bubbleBackground)
            .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: - 气泡外观

    private var bubbleFill: Color {
        message.isMine ? Theme.bubbleMine : Theme.bubbleOther
    }

    private var bubbleBackground: some View {
        bubbleRadiusShape
            .fill(bubbleFill)
            .shadow(color: Color.black.opacity(0.05), radius: 1, x: 0, y: 1)
    }

    /// 按原图比例自适应：表情/贴图最长边写死 190pt（不超过手机屏幕宽度一半，不动态计算）；
    /// 普通图片限制在 220×260 内
    private func imageDisplaySize(_ image: UIImage) -> CGSize {
        let w = max(image.size.width, 1)
        let h = max(image.size.height, 1)
        if message.isStickerImage {
            let maxSide: CGFloat = 190
            let scale = min(1, maxSide / max(w, h))
            return CGSize(width: max(32, (w * scale).rounded()),
                          height: max(32, (h * scale).rounded()))
        }
        let scale = min(220 / w, 260 / h)
        return CGSize(width: max(44, (w * scale).rounded()),
                      height: max(44, (h * scale).rounded()))
    }

    private var bubbleRadiusShape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Theme.bubbleCornerRadius, style: .continuous)
    }

    private func downloadURL(_ seg: MessageSegment) -> URL? {
        if let f = seg.data.values["file"], f.hasPrefix("cpmedia:") {
            return app.api.mediaURL(for: String(f.dropFirst("cpmedia:".count)))
        }
        if let s = seg.data.values["url"], let u = URL(string: s) { return u }
        if let f = seg.data.values["file"], let u = URL(string: f) { return u }
        return nil
    }

    private func imageURL(_ seg: MessageSegment) -> URL? {
        if let s = seg.data.values["url"], !s.isEmpty, let u = normalizedURL(s) { return u }
        if let f = seg.data.values["file"] {
            if f.hasPrefix("cpmedia:") {
                let id = String(f.dropFirst("cpmedia:".count))
                return app.api.mediaURL(for: id)
            }
            return normalizedURL(f)
        }
        return nil
    }

    /// 解码并规范化图片链接：HTML 实体、协议相对地址、网关相对地址
    private func normalizedURL(_ raw: String) -> URL? {
        let s = decodeHTMLEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("cpmedia:") {
            return app.api.mediaURL(for: String(s.dropFirst("cpmedia:".count)))
        }
        if s.hasPrefix("//") { return URL(string: "https:" + s) }
        if s.hasPrefix("/edge/v1/client/media/") {
            let id = String(s.dropFirst("/edge/v1/client/media/".count)).components(separatedBy: "?").first ?? ""
            if !id.isEmpty { return app.api.mediaURL(for: id) }
        }
        if s.hasPrefix("/"), let base = URL(string: SettingsStore.shared.normalizedBase) {
            return URL(string: s, relativeTo: base)?.absoluteURL
        }
        if s.lowercased().hasPrefix("http://") || s.lowercased().hasPrefix("https://") {
            return URL(string: s)
        }
        return nil
    }

    /// 兜底从原始 CQ 码解析 `[CQ:image,file=...,url=...]`
    private func parseCQImageURL(_ raw: String) -> URL? {
        var searchRange = raw.startIndex..<raw.endIndex
        while let start = raw.range(of: "[CQ:image,", range: searchRange) {
            let tailStart = start.upperBound
            let tailEnd = raw[tailStart...].firstIndex(of: "]") ?? raw.endIndex
            let body = String(raw[tailStart..<tailEnd])
            var urlValue: String?
            var fileValue: String?
            for pair in body.components(separatedBy: ",") {
                guard let eq = pair.firstIndex(of: "=") else { continue }
                let key = pair[..<eq].trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                let value = String(pair[pair.index(after: eq)...])
                if key == "url" { urlValue = value }
                if key == "file" { fileValue = value }
            }
            if let u = urlValue, let parsed = normalizedURL(u) { return parsed }
            if let f = fileValue, let parsed = normalizedURL(f) { return parsed }
            if tailEnd == raw.endIndex { break }
            searchRange = raw.index(after: tailEnd)..<raw.endIndex
        }
        return nil
    }
}

// MARK: - 图片下载（支持鉴权头/自签证书、缓存、失败自动重试）

@MainActor
final class RetryableImageLoader: ObservableObject {
    @Published private(set) var image: UIImage?
    @Published private(set) var isLoading = false
    @Published private(set) var didFail = false
    private var generation = 0
    private var retryTask: Task<Void, Never>?
    private var currentURL: URL?

    func load(_ url: URL) async {
        generation += 1
        let gen = generation
        retryTask?.cancel()
        currentURL = url
        if let cached = ChatImageCache.cached(url) {
            image = cached
            isLoading = false
            didFail = false
            return
        }
        // 已有旧图时继续显示旧图，静默换新，避免闪白
        if image == nil {
            didFail = false
            isLoading = true
        }
        await attemptLoad(url, gen: gen)
    }

    private func attemptLoad(_ url: URL, gen: Int) async {
        for attempt in 0..<4 {
            if Task.isCancelled || gen != generation { return }
            do {
                let img = try await ChatImageCache.fetch(url)
                guard !Task.isCancelled, gen == generation else { return }
                image = img
                isLoading = false
                didFail = false
                return
            } catch {
                if attempt < 3 {
                    let delay = UInt64(400 + attempt * 600) * 1_000_000
                    try? await Task.sleep(nanoseconds: delay)
                }
            }
        }
        guard !Task.isCancelled, gen == generation else { return }
        isLoading = false
        didFail = image == nil
        // 失败不打扰用户：后台静默继续重试
        scheduleSilentRetry(url, gen: gen, round: 1)
    }

    private func scheduleSilentRetry(_ url: URL, gen: Int, round: Int) {
        retryTask?.cancel()
        retryTask = Task { @MainActor [weak self] in
            // 持续静默重试：间隔逐步拉长但不超过约 12 秒，直到加载成功或 URL 变化
            let seconds = Double(min(round, 8)) * 1.5
            try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
            guard !Task.isCancelled, let self, gen == self.generation, self.currentURL == url else { return }
            do {
                let img = try await ChatImageCache.fetch(url)
                guard !Task.isCancelled, gen == self.generation else { return }
                self.image = img
                self.isLoading = false
                self.didFail = false
            } catch {
                guard !Task.isCancelled, gen == self.generation else { return }
                self.scheduleSilentRetry(url, gen: gen, round: round + 1)
            }
        }
    }
}

private enum ChatImageCache {
    static func cached(_ url: URL) -> UIImage? {
        ImageDiskCache.cached(url)
    }

    static func fetch(_ url: URL) async throws -> UIImage {
        try await ImageDiskCache.fetch(url)
    }
}

// MARK: - QQ 系统表情图片存储（qzonestyle.gtimg.cn）

final class QQFaceImageStore: ObservableObject {
    static let shared = QQFaceImageStore()
    @Published private(set) var images: [String: UIImage] = [:]
    private var inFlight: Set<String> = []

    @MainActor
    func ensureLoaded(_ ems: Set<String>) {
        for em in ems where images[em] == nil && !inFlight.contains(em) {
            inFlight.insert(em)
            Task { @MainActor [weak self] in
                var attempt = 0
                while self?.images[em] == nil {
                    do {
                        let raw = try await Self.loadFaceImage(em: em)
                        // 保留 56/64px 的原始像素，逻辑尺寸按 19pt 绘制，
                        // 与 16pt 正文里的系统彩色 emoji 可见圆脸大小对齐
                        self?.images[em] = Self.normalizedFaceImage(raw, logicalSide: 19)
                        break
                    } catch {
                        attempt += 1
                        let delay = min(attempt, 8) * 1_500_000_000
                        try? await Task.sleep(nanoseconds: UInt64(delay))
                    }
                }
                self?.inFlight.remove(em)
            }
        }
    }

    private static func loadFaceImage(em: String) async throws -> UIImage {
        if let hd = QQFaceCatalog.imageURL(forEm: em),
           let img = try? await ImageDiskCache.fetch(hd) {
            return img
        }
        if let sd = QQFaceCatalog.fallbackImageURL(forEm: em),
           let img = try? await ImageDiskCache.fetch(sd) {
            return img
        }
        throw URLError(.badServerResponse)
    }

    private static func normalizedFaceImage(_ raw: UIImage, logicalSide: CGFloat) -> UIImage {
        guard let original = raw.cgImage else { return raw }
        let cg = croppedToOpaque(original)
        let pixelSide = CGFloat(max(cg.width, cg.height))
        guard pixelSide > 0 else { return raw }
        return UIImage(cgImage: cg, scale: pixelSide / logicalSide, orientation: raw.imageOrientation)
    }

    /// 不同 QQ 表情源图的透明边距和画布大小不一致（多套 56/64px 图混用），
    /// 先裁到实际不透明内容，再按固定 19pt 显示，保证所有表情和系统 emoji 的可见圆脸一样大。
    ///
    /// 注意：不能直接按 `cg.alphaInfo` 从 `dataProvider` 里取 alpha 字节。
    /// iOS 解码出的 CGImage 常见是 `premultipliedFirst + byteOrder32Little`（BGRA 内存布局），
    /// 此时 alpha 在内存里其实是最后一个字节；按 alphaInfo 去读 offset 0 会读到蓝色通道，
    /// 导致透明边完全裁不掉，表情四周留白、气泡里看起来又小又空。
    /// 这里统一重绘到已知的 RGBA(premultipliedLast) 缓冲区，再按第 4 个字节做裁边。
    private static func croppedToOpaque(_ cg: CGImage) -> CGImage {
        let width = cg.width, height = cg.height
        guard width > 0, height > 0 else { return cg }
        let bytesPerRow = width * 4
        var pixels = [UInt8](repeating: 0, count: bytesPerRow * height)
        return pixels.withUnsafeMutableBytes { raw -> CGImage in
            guard let ctx = CGContext(
                data: raw.baseAddress,
                width: width,
                height: height,
                bitsPerComponent: 8,
                bytesPerRow: bytesPerRow,
                space: CGColorSpaceCreateDeviceRGB(),
                bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return cg }
            ctx.interpolationQuality = .none
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            let ptr = raw.bindMemory(to: UInt8.self)
            var minX = width, minY = height, maxX = -1, maxY = -1
            for y in 0..<height {
                let row = y * bytesPerRow
                for x in 0..<width {
                    if ptr[row + x * 4 + 3] > 20 {
                        if x < minX { minX = x }
                        if x > maxX { maxX = x }
                        if y < minY { minY = y }
                        if y > maxY { maxY = y }
                    }
                }
            }
            guard maxX >= minX, maxY >= minY, let normalized = ctx.makeImage() else { return cg }
            let rect = CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)
            return normalized.cropping(to: rect) ?? cg
        }
    }
}

/// 单条消息只有一个 QQ 表情时，展示成比正文内联表情略大的独立表情，并收紧气泡
struct QQFaceStandaloneView: View {
    let em: String
    let images: [String: UIImage]

    var body: some View {
        if let img = images[em] {
            Image(uiImage: img)
                .resizable()
                .interpolation(.high)
                .scaledToFit()
                .frame(width: 28, height: 28)
        } else if let face = QQFaceCatalog.face(id: em) {
            Text("[\(face.name)]")
                .font(.system(size: 16))
                .fixedSize()
        } else {
            Text("[表情]")
                .font(.system(size: 16))
                .fixedSize()
        }
    }
}

/// 把文本里的 [表情名] 替换成内联 QQ 表情图片，和正文一起参与换行排版
enum QQFaceTextBuilder {
    /// 整条文本恰好只包含一个 QQ 表情时返回对应 em，用于单独表情气泡的紧凑排版
    static func singleFaceEm(in text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.count >= 3, trimmed.hasPrefix("["), trimmed.hasSuffix("]") else { return nil }
        let name = String(trimmed.dropFirst().dropLast())
        guard !name.contains("["), !name.contains("]") else { return nil }
        return QQFaceCatalog.face(name: name)?.em
    }

    static func faceEms(in text: String) -> Set<String> {
        var ems = Set<String>()
        guard text.contains("[") else { return ems }
        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "[", let close = text[idx...].firstIndex(of: "]"),
               text.distance(from: idx, to: close) <= 9 {
                let name = String(text[text.index(after: idx)..<close])
                if let f = QQFaceCatalog.face(name: name) { ems.insert(f.em) }
                idx = text.index(after: close)
            } else {
                idx = text.index(after: idx)
            }
        }
        return ems
    }

    /// 按最长边重新指定逻辑尺寸（像素不变，只改 UIImage.scale）
    private static func resizedFaceImage(_ img: UIImage, logicalSide: CGFloat) -> UIImage {
        guard let cg = img.cgImage else { return img }
        let pixelSide = CGFloat(max(cg.width, cg.height))
        guard pixelSide > 0 else { return img }
        return UIImage(cgImage: cg, scale: pixelSide / logicalSide, orientation: img.imageOrientation)
    }

    static func build(_ text: String, images: [String: UIImage]) -> Text {
        guard text.contains("[") else { return Text(text) }
        var out = Text("")
        var buffer = ""
        func flush() {
            if !buffer.isEmpty {
                out = out + Text(buffer)
                buffer = ""
            }
        }
        var idx = text.startIndex
        while idx < text.endIndex {
            if text[idx] == "[", let close = text[idx...].firstIndex(of: "]"),
               text.distance(from: idx, to: close) <= 9 {
                let name = String(text[text.index(after: idx)..<close])
                if let f = QQFaceCatalog.face(name: name), let img = images[f.em] {
                    flush()
                    // 内联图片默认坐在基线上会偏高；裁掉透明边后按 19pt 显示，往下压 4.25pt 与系统 emoji 的圆脸中心对齐
                    if #available(iOS 16.0, *) {
                        out = out + Text(Image(uiImage: img)).baselineOffset(-4.25)
                    } else {
                        // iOS 15 没有 Text.baselineOffset：改用 16pt 的小图，避免默认基线把行高撑大、表情与文字脱节
                        out = out + Text(Image(uiImage: resizedFaceImage(img, logicalSide: 16)))
                    }
                    idx = text.index(after: close)
                    continue
                }
            }
            buffer.append(text[idx])
            idx = text.index(after: idx)
        }
        flush()
        return out
    }
}

// MARK: - 全屏图片预览

struct ImagePreviewItem: Identifiable {
    let id = UUID()
    let image: UIImage
}

struct FullScreenImagePreview: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    @State private var scale: CGFloat = 1
    @State private var lastScale: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero

    var body: some View {
        ZStack {
            Color.black
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { dismiss() }

            GeometryReader { geo in
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .frame(width: geo.size.width, height: geo.size.height)
                    .scaleEffect(scale)
                    .offset(offset)
                    .gesture(
                        MagnificationGesture()
                            .onChanged { v in
                                scale = min(max(lastScale * v, 1), 5)
                            }
                            .onEnded { _ in
                                lastScale = scale
                                if scale <= 1 {
                                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                                        offset = .zero
                                        lastOffset = .zero
                                    }
                                }
                            }
                    )
                    .simultaneousGesture(
                        DragGesture()
                            .onChanged { v in
                                guard scale > 1 else { return }
                                offset = CGSize(width: lastOffset.width + v.translation.width,
                                                height: lastOffset.height + v.translation.height)
                            }
                            .onEnded { _ in lastOffset = offset }
                    )
                    .onTapGesture(count: 2) {
                        withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                            if scale > 1 {
                                scale = 1
                                lastScale = 1
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                scale = 2.2
                                lastScale = 2.2
                            }
                        }
                    }
            }
            .ignoresSafeArea()

            VStack {
                HStack {
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: 36, height: 36)
                            .background(.ultraThinMaterial, in: Circle())
                            .overlay(Circle().stroke(Color.white.opacity(0.25), lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("关闭")
                    .padding(.trailing, 16)
                    .padding(.top, 8)
                }
                Spacer()
            }
        }
        .statusBarHidden(true)
    }
}
