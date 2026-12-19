import SwiftUI

struct MessageBubble: View {
    let message: ChatMessage
    let isGroup: Bool
    let conversationKey: ConversationKey
    @EnvironmentObject var app: AppState

    private var hasAvatarSlot: Bool {
        !message.isMine && isGroup
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.isMine { Spacer(minLength: 46) }
            if hasAvatarSlot {
                AvatarView(urlString: message.sender?.avatar, size: 36)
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
        .contextMenu {
            if let text = message.text, !text.isEmpty {
                Button {
                    UIPasteboard.general.string = text
                } label: {
                    Label("复制文本", systemImage: "doc.on.doc")
                }
            }
            if message.isMine && message.messageId != nil {
                Button(role: .destructive) {
                    app.recall(message, in: conversationKey)
                } label: {
                    Label("撤回消息", systemImage: "arrow.uturn.backward")
                }
            }
        }
    }

    // MARK: - 内容

    @ViewBuilder
    private var bubbleContent: some View {
        if let seg = message.imageSegment, let url = imageURL(seg) {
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
        return HStack(alignment: .bottom, spacing: 7) {
            Text(text)
                .font(.system(size: 16))
                .foregroundStyle(fg)
                .fixedSize(horizontal: false, vertical: true)
                .layoutPriority(1)
            metaView(meta)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(bubbleBackground)
        .frame(maxWidth: 288, alignment: message.isMine ? .trailing : .leading)
    }

    private func metaView(_ color: Color) -> some View {
        HStack(spacing: 3) {
            Text(TimeFmt.chat(message.time))
                .font(.system(size: 10.5))
            if message.isMine {
                HStack(spacing: -3.5) {
                    Image(systemName: "checkmark")
                    Image(systemName: "checkmark")
                }
                .font(.system(size: 8.5, weight: .bold))
                .padding(.leading, 1)
            }
        }
        .foregroundStyle(color)
        .fixedSize()
        .padding(.bottom, 1)
    }

    @ViewBuilder
    private func imageBubble(url: URL, fallback: String) -> some View {
        let meta = Color.white
        AsyncImage(url: url) { phase in
            switch phase {
            case .success(let image):
                image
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
            case .failure:
                textBubble(fallback)
            case .empty:
                ZStack {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(Color(.secondarySystemBackground))
                        .frame(width: 160, height: 120)
                    ProgressView()
                }
            @unknown default:
                textBubble(fallback)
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
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: 196, maxWidth: 288, alignment: .leading)
            .background(bubbleBackground)
        }
        .buttonStyle(.plain)
    }

    // MARK: - 气泡外观（时间/双勾在气泡内，带小尾巴）

    private var bubbleFill: Color {
        message.isMine ? Theme.bubbleMine : Theme.bubbleOther
    }

    private var bubbleBackground: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(bubbleFill)
            BubbleTail()
                .fill(bubbleFill)
                .frame(width: 8, height: 9)
                .scaleEffect(x: message.isMine ? -1 : 1, anchor: .center)
                .offset(x: message.isMine ? 5 : -5, y: 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: message.isMine ? .bottomTrailing : .bottomLeading)
        }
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
        if let s = seg.data.values["url"], !s.isEmpty, let u = URL(string: s) { return u }
        if let f = seg.data.values["file"] {
            if f.hasPrefix("cpmedia:") {
                let id = String(f.dropFirst("cpmedia:".count))
                return app.api.mediaURL(for: id)
            }
            if f.hasPrefix("http://") || f.hasPrefix("https://") { return URL(string: f) }
        }
        return nil
    }
}

/// 气泡底部的小尾巴
struct BubbleTail: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: 0, y: 0))
        p.addQuadCurve(to: CGPoint(x: rect.width, y: rect.height * 0.92),
                       control: CGPoint(x: rect.width * 0.30, y: rect.height * 0.55))
        p.addQuadCurve(to: CGPoint(x: 0, y: rect.height),
                       control: CGPoint(x: rect.width * 0.55, y: rect.height * 1.02))
        p.closeSubpath()
        return p
    }
}
