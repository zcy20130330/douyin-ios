import SwiftUI
import UIKit

enum BubbleRunPosition {
    case single, first, middle, last
}

struct MessageBubble: View {
    let message: ChatMessage
    let isGroup: Bool
    let conversationKey: ConversationKey
    var runPosition: BubbleRunPosition = .single
    let onLongPress: (ChatMessage) -> Void
    @EnvironmentObject var app: AppState
    @StateObject private var imageLoader = RetryableImageLoader()
    @State private var imageRetryToken = 0

    private var isIncomingGroup: Bool { !message.isMine && isGroup }

    private var isRunStart: Bool {
        guard isIncomingGroup else { return true }
        return runPosition == .single || runPosition == .first
    }

    private var hasAvatarSlot: Bool {
        isIncomingGroup && isRunStart
    }

    private var showsTail: Bool {
        guard isIncomingGroup else { return true }
        return runPosition == .single || runPosition == .last
    }

    /// 四个角半径（顺序：左上、左下、右上、右下；贴合侧更小，外侧更大）
    private var bubbleRadii: (tl: CGFloat, bl: CGFloat, tr: CGFloat, br: CGFloat) {
        guard isIncomingGroup else { return (18, 18, 18, 18) }
        switch runPosition {
        case .single: return (18, 18, 18, 18)
        case .first:  return (18, 6, 18, 6)
        case .middle: return (6, 6, 6, 6)
        case .last:   return (6, 1, 6, 18)
        }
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
        }
    }

    /// 群事件：居中系统提示（自适应浅色/深色，不使用第三方背景图）
    private var systemEventRow: some View {
        HStack(spacing: 5) {
            Image(systemName: message.systemEventIcon ?? "bell.fill")
                .font(.system(size: 11, weight: .semibold))
            Text(message.displayText)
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
        .accessibilityLabel(message.displayText)
    }

    private var normalBody: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.isMine { Spacer(minLength: 46) }
            if isIncomingGroup {
                if isRunStart {
                    AvatarView(urlString: message.sender?.avatar, size: 36)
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
            }
            if !message.isMine { Spacer(minLength: hasAvatarSlot ? 40 : 46) }
        }
        .padding(.bottom, reaction == nil ? 0 : 10)
        .contentShape(Rectangle())
        .onLongPressGesture(minimumDuration: 0.32) {
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            onLongPress(message)
        }
        .task(id: imageLoadKey) {
            guard let url = primaryImageURL else { return }
            await imageLoader.load(url)
        }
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

    private var imageLoadKey: String {
        let urlPart = primaryImageURL?.absoluteString ?? "none"
        return "\(urlPart)#\(imageRetryToken)"
    }

    @ViewBuilder
    private var bubbleContent: some View {
        if let url = primaryImageURL {
            imageBubble(url: url, fallback: message.displayText)
        } else if let seg = message.fileSegment {
            fileBubble(seg)
        } else {
            textBubble(message.displayText)
        }
    }

    private func textBubble(_ text: String) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        let meta = message.isMine ? Color.white.opacity(0.80) : Color.secondary
        return VStack(alignment: .leading, spacing: 5) {
            if let q = quotedMessage {
                replyQuote(q)
            }
            HStack(alignment: .bottom, spacing: 7) {
                Text(text)
                    .font(.system(size: 16))
                    .foregroundStyle(fg)
                    .fixedSize(horizontal: false, vertical: true)
                    .layoutPriority(1)
                metaView(meta)
            }
        }
        .padding(.leading, message.isMine ? 12 : 18)
        .padding(.trailing, message.isMine ? 18 : 12)
        .padding(.vertical, 8)
        .background(bubbleBackground)
        .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
            reactionBadge
        }
        .frame(maxWidth: 288, alignment: message.isMine ? .trailing : .leading)
    }

    @ViewBuilder
    private func replyQuote(_ q: ChatMessage) -> some View {
        let accent = message.isMine ? Color.white.opacity(0.85) : Theme.brand
        let nameColor = message.isMine ? Color.white.opacity(0.92) : Theme.brand
        let textColor = message.isMine ? Color.white.opacity(0.78) : Color.secondary
        let sender = q.sender?.displayName ?? (q.isMine ? "我" : "对方")
        VStack(alignment: .leading, spacing: 2) {
            Text(sender)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(nameColor)
            Text(q.displayText)
                .font(.system(size: 12.5))
                .foregroundStyle(textColor)
                .lineLimit(2)
        }
        .padding(.leading, 8)
        .padding(.vertical, 1)
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 1.5)
                .fill(accent)
                .frame(width: 3)
        }
    }

    @ViewBuilder
    private var reactionBadge: some View {
        if let r = reaction {
            Text(r)
                .font(.system(size: 15))
                .padding(.horizontal, 7)
                .padding(.vertical, 2)
                .background(Capsule().fill(Color(.systemBackground)))
                .overlay(Capsule().stroke(Color.black.opacity(0.06), lineWidth: 0.5))
                .shadow(color: Color.black.opacity(0.10), radius: 2, x: 0, y: 1)
                .offset(x: message.isMine ? -4 : 4, y: 8)
                .onTapGesture { app.toggleReaction(message, emoji: r) }
                .qlTapOnly()
        }
    }

    private func metaView(_ color: Color) -> some View {
        let delivered = !app.isMessagePending(message)
        return HStack(spacing: 3) {
            if app.starredMessageIds.contains(message.id) {
                Image(systemName: "star.fill")
                    .font(.system(size: 8.5))
                    .foregroundStyle(message.isMine ? Color.yellow : Color.orange)
            }
            Text(TimeFmt.chat(message.time))
                .font(.system(size: 10.5))
            if message.isMine {
                // 自己的消息只有一个勾：仅服务器确认后显示，并以弹入动画出现
                Image(systemName: "checkmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .scaleEffect(delivered ? 1 : 0.25, anchor: .center)
                    .opacity(delivered ? 1 : 0)
                    .rotationEffect(.degrees(delivered ? 0 : -35))
                    .animation(.spring(response: 0.38, dampingFraction: 0.56), value: delivered)
                    .padding(.leading, 1)
                    .accessibilityHidden(!delivered)
            }
        }
        .foregroundStyle(color)
        .fixedSize()
        .padding(.bottom, 1)
    }

    @ViewBuilder
    private func imageBubble(url: URL, fallback: String) -> some View {
        let meta = Color.white
        if let uiImage = imageLoader.image {
            Image(uiImage: uiImage)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: 220, maxHeight: 260)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(alignment: .bottomTrailing) {
                    metaView(meta)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.black.opacity(0.42), in: Capsule())
                        .padding(7)
                }
                .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                    reactionBadge
                }
        } else if imageLoader.didFail {
            Button {
                imageRetryToken += 1
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 12, weight: .semibold))
                    Text("图片加载失败，点击重试")
                        .font(.system(size: 13, weight: .medium))
                }
                .foregroundStyle(Theme.brand)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground)))
            }
            .buttonStyle(.plain)
            .qlTapOnly()
            .accessibilityLabel("图片加载失败，点击重试")
        } else {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemGroupedBackground))
                    .frame(width: 160, height: 120)
                VStack(spacing: 6) {
                    ProgressView()
                    Text("加载图片…")
                        .font(.system(size: 11))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private func fileBubble(_ seg: MessageSegment) -> some View {
        let rawFile = seg.data.values["file"] ?? ""
        let name = seg.data.values["name"] ?? {
            if rawFile.hasPrefix("cpmedia:") { return "文件" }
            return (rawFile as NSString).lastPathComponent.isEmpty ? "文件" : (rawFile as NSString).lastPathComponent
        }()
        let fg = message.isMine ? Color.white : Color.primary
        let sub = message.isMine ? Color.white.opacity(0.78) : Color.secondary
        let meta = message.isMine ? Color.white.opacity(0.80) : Color.secondary
        return Button {
            if let url = downloadURL(seg) { openExternal(url.absoluteString) }
        } label: {
            HStack(alignment: .bottom, spacing: 9) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.fill")
                        .font(.system(size: 24, weight: .semibold))
                        .foregroundStyle(message.isMine ? Color.white : Theme.brand)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(name).font(.system(size: 15, weight: .medium)).foregroundStyle(fg).lineLimit(2)
                        Text("文件 · 点击下载").font(.system(size: 11.5)).foregroundStyle(sub)
                    }
                }
                metaView(meta)
            }
            .padding(.leading, message.isMine ? 12 : 18)
            .padding(.trailing, message.isMine ? 18 : 12)
            .padding(.vertical, 10)
            .frame(minWidth: 202, maxWidth: 288, alignment: .leading)
            .background(bubbleBackground)
            .overlay(alignment: message.isMine ? .bottomLeading : .bottomTrailing) {
                reactionBadge
            }
        }
        .buttonStyle(.plain)
        .qlTapOnly()
    }

    // MARK: - 气泡外观

    private var bubbleFill: Color {
        message.isMine ? Theme.bubbleMine : Theme.bubbleOther
    }

    private var bubbleBackground: some View {
        let radii = bubbleRadii
        return ChatBubbleShape(isMine: message.isMine,
                               topLeading: radii.tl, bottomLeading: radii.bl,
                               topTrailing: radii.tr, bottomTrailing: radii.br,
                               showTail: showsTail)
            .fill(bubbleFill)
            .shadow(color: Color.black.opacity(0.05), radius: 1, x: 0, y: 1)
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

    func load(_ url: URL) async {
        generation += 1
        let gen = generation
        if let cached = ChatImageCache.cached(url) {
            image = cached
            isLoading = false
            didFail = false
            return
        }
        image = nil
        didFail = false
        isLoading = true
        for attempt in 0..<3 {
            if Task.isCancelled || gen != generation { return }
            do {
                let img = try await ChatImageCache.fetch(url)
                guard !Task.isCancelled, gen == generation else { return }
                image = img
                isLoading = false
                didFail = false
                return
            } catch {
                if attempt < 2 {
                    let delay = UInt64((attempt + 1) * 700) * 1_000_000
                    try? await Task.sleep(nanoseconds: delay)
                }
            }
        }
        guard !Task.isCancelled, gen == generation else { return }
        isLoading = false
        didFail = true
    }
}

private enum ChatImageCache {
    static let cache = NSCache<NSURL, UIImage>()
    private static let trustDelegate = SelfSignedTrustDelegate()
    static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 15
        cfg.timeoutIntervalForResource = 30
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.urlCache = URLCache(memoryCapacity: 16 * 1024 * 1024,
                                diskCapacity: 64 * 1024 * 1024,
                                diskPath: "qinglan_chat_images")
        return URLSession(configuration: cfg, delegate: trustDelegate, delegateQueue: nil)
    }()

    static func cached(_ url: URL) -> UIImage? {
        cache.object(forKey: url as NSURL)
    }

    static func fetch(_ url: URL) async throws -> UIImage {
        if let hit = cached(url) { return hit }
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")
        req.setValue("https://qzone.qq.com/", forHTTPHeaderField: "Referer")
        req.setValue("image/avif,image/webp,image/apng,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        guard let img = UIImage(data: data) else {
            throw URLError(.cannotDecodeContentData)
        }
        cache.setObject(img, forKey: url as NSURL)
        return img
    }
}

/// 气泡形状：支持四角独立圆角（continuous 平滑过渡）与一体小尾巴
struct ChatBubbleShape: Shape {
    let isMine: Bool
    var topLeading: CGFloat = 18
    var bottomLeading: CGFloat = 18
    var topTrailing: CGFloat = 18
    var bottomTrailing: CGFloat = 18
    var showTail: Bool = true

    func path(in rect: CGRect) -> Path {
        let tw: CGFloat = 6      // 尾巴宽度
        let H = rect.maxY
        let bodyRect = CGRect(x: isMine ? rect.minX : rect.minX + tw,
                              y: rect.minY,
                              width: rect.width - tw,
                              height: rect.height)
        // 有尾巴的一侧底角约为 1px，方便与尾巴自然衔接
        let effBL = (showTail && !isMine) ? min(bottomLeading, 1) : bottomLeading
        let effBR = (showTail && isMine) ? min(bottomTrailing, 1) : bottomTrailing
        var p = UnevenRoundedRectangle(topLeadingRadius: topLeading,
                                       bottomLeadingRadius: effBL,
                                       bottomTrailingRadius: effBR,
                                       topTrailingRadius: topTrailing,
                                       style: .continuous).path(in: bodyRect)
        guard showTail else { return p }

        var tail = Path()
        if isMine {
            let bx = bodyRect.maxX
            tail.move(to: CGPoint(x: bx, y: H - 14))
            tail.addQuadCurve(to: CGPoint(x: rect.maxX, y: H),
                              control: CGPoint(x: bx + 1.2, y: H - 3))
            tail.addQuadCurve(to: CGPoint(x: bx - 12, y: H),
                              control: CGPoint(x: bx - 3, y: H))
            tail.closeSubpath()
        } else {
            let bx = bodyRect.minX
            tail.move(to: CGPoint(x: bx + 12, y: H))
            tail.addQuadCurve(to: CGPoint(x: rect.minX, y: H),
                              control: CGPoint(x: bx + 3, y: H))
            tail.addQuadCurve(to: CGPoint(x: bx, y: H - 14),
                              control: CGPoint(x: bx - 1.2, y: H - 3))
            tail.closeSubpath()
        }
        p.addPath(tail)
        return p
    }
}
