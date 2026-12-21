import SwiftUI
import UIKit

enum BubbleRunPosition {
    case single, first, middle, last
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
    var onTapContact: ((QQContactCard) -> Void)? = nil
    var onTapQuote: ((ChatMessage) -> Void)? = nil
    let onLongPress: (ChatMessage) -> Void
    @EnvironmentObject var app: AppState
    @StateObject private var imageLoader = RetryableImageLoader()
    @StateObject private var cardImageLoader = RetryableImageLoader()
    @State private var imageRetryToken = 0
    @State private var markdownExpanded = false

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
        .task(id: cardLoadKey) {
            guard let url = message.card?.previewURL ?? message.markdownCard?.imageURL else { return }
            await cardImageLoader.load(url)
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
        } else if let url = primaryImageURL {
            imageBubble(url: url, fallback: message.displayText)
        } else if let seg = message.fileSegment {
            fileBubble(seg)
        } else {
            textBubble(app.displayText(for: message))
        }
    }

    private func textBubble(_ text: String) -> some View {
        let fg = message.isMine ? Color.white : Color.primary
        return VStack(alignment: .leading, spacing: 5) {
            if let q = quotedMessage {
                replyQuote(q)
            }
            HStack(alignment: .bottom, spacing: 5) {
                Text(text)
                    .font(.system(size: 16))
                    .foregroundStyle(fg)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minWidth: text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 8 : 0, alignment: .leading)
                    .layoutPriority(1)
                starBadge
            }
        }
        .padding(.horizontal, quotedMessage == nil ? 14 : 9)
        .padding(.vertical, quotedMessage == nil ? 8 : 9)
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
            Text(quoteText)
                .font(.system(size: 14.5))
                .foregroundStyle(bodyColor)
                .lineLimit(2)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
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
                .qlTapOnly()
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
        if let uiImage = imageLoader.image {
            let displaySize = imageDisplaySize(uiImage)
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
                .background(bubbleRadiusShape
                    .fill(Color(.secondarySystemGroupedBackground)))
            }
            .buttonStyle(.plain)
            .qlTapOnly()
            .accessibilityLabel("图片加载失败，点击重试")
        } else {
            ZStack {
                bubbleRadiusShape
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
        .qlTapOnly()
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
        let buttonCount = card.rows.reduce(0) { $0 + $1.count }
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
            markdownFooter(buttonCount: buttonCount, divider: divider, sub: sub)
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
            } else if cardImageLoader.isLoading {
                ProgressView().controlSize(.small)
            } else {
                Image(systemName: "photo")
                    .font(.system(size: 16))
                    .foregroundStyle(sub)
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

    private func markdownFooter(buttonCount: Int, divider: Color, sub: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Rectangle()
                .fill(divider)
                .frame(height: 0.5)
            HStack(spacing: 5) {
                Image(systemName: "sparkles")
                    .font(.system(size: 10.5, weight: .semibold))
                Text("机器人卡片")
                    .font(.system(size: 11.5))
                    .lineLimit(1)
                Spacer(minLength: 4)
                if buttonCount > 0 {
                    Text("\(buttonCount) 个按钮")
                        .font(.system(size: 11))
                }
            }
            .foregroundStyle(sub)
        }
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
                            } else if cardImageLoader.isLoading {
                                ProgressView().controlSize(.small)
                            } else {
                                Image(systemName: "photo")
                                    .font(.system(size: 16))
                                    .foregroundStyle(sub)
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
                    Spacer(minLength: 4)
                    if jump != nil {
                        Text("查看")
                            .font(.system(size: 11.5, weight: .medium))
                        Image(systemName: "chevron.right")
                            .font(.system(size: 9.5, weight: .semibold))
                    }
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
        .qlTapOnly()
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
        .qlTapOnly()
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

    /// 按原图比例自适应，限制在 220×260 内
    private func imageDisplaySize(_ image: UIImage) -> CGSize {
        let w = max(image.size.width, 1)
        let h = max(image.size.height, 1)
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
    static func cached(_ url: URL) -> UIImage? {
        ImageDiskCache.cached(url)
    }

    static func fetch(_ url: URL) async throws -> UIImage {
        try await ImageDiskCache.fetch(url)
    }
}
