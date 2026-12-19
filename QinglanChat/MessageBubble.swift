import SwiftUI

struct MessageBubble: View {
    let message: ChatMessage
    let isGroup: Bool
    let conversationKey: ConversationKey
    @EnvironmentObject var app: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            if message.isMine { Spacer(minLength: 44) }
            if !message.isMine {
                AvatarView(urlString: message.sender?.avatar, size: 36)
            }
            VStack(alignment: message.isMine ? .trailing : .leading, spacing: 3) {
                if !message.isMine && isGroup {
                    Text(message.sender?.displayName ?? "")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 4)
                }
                bubbleContent
                Text(TimeFmt.chat(message.time))
                    .font(.system(size: 10))
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 4)
            }
            if !message.isMine { Spacer(minLength: 44) }
        }
        .contextMenu {
            Button {
                UIPasteboard.general.string = message.text ?? ""
            } label: {
                Label("复制文本", systemImage: "doc.on.doc")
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

    @ViewBuilder
    private var bubbleContent: some View {
        if let seg = message.imageSegment, let url = imageURL(seg) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 220, maxHeight: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                case .failure:
                    textBubble(message.displayText)
                case .empty:
                    ZStack {
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .fill(Color(.secondarySystemBackground))
                            .frame(width: 160, height: 120)
                        ProgressView()
                    }
                @unknown default:
                    textBubble(message.displayText)
                }
            }
        } else if let seg = message.fileSegment {
            fileBubble(seg)
        } else {
            textBubble(message.displayText)
        }
    }

    private func fileBubble(_ seg: MessageSegment) -> some View {
        let rawFile = seg.data.values["file"] ?? ""
        let name = seg.data.values["name"] ?? {
            if rawFile.hasPrefix("cpmedia:") { return "文件" }
            return (rawFile as NSString).lastPathComponent.isEmpty ? "文件" : (rawFile as NSString).lastPathComponent
        }()
        let fg = message.isMine ? Color.white : Color.primary
        let sub = message.isMine ? Color.white.opacity(0.75) : Color.secondary
        return Button {
            if let url = downloadURL(seg) { openExternal(url.absoluteString) }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "doc.fill")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(message.isMine ? Color.white : Theme.brand)
                VStack(alignment: .leading, spacing: 2) {
                    Text(name).font(.system(size: 14.5, weight: .medium)).foregroundStyle(fg).lineLimit(2)
                    Text("文件 · 点击下载").font(.system(size: 11)).foregroundStyle(sub)
                }
                Spacer(minLength: 4)
                Image(systemName: "arrow.down.circle").foregroundStyle(sub)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .frame(minWidth: 190, maxWidth: 250, alignment: .leading)
            .background(message.isMine ? Theme.bubbleMine : Theme.bubbleOther, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(message.isMine ? Color.clear : Color.black.opacity(0.07), lineWidth: 0.7)
            )
        }
        .buttonStyle(.plain)
    }

    private func downloadURL(_ seg: MessageSegment) -> URL? {
        if let f = seg.data.values["file"], f.hasPrefix("cpmedia:") {
            return app.api.mediaURL(for: String(f.dropFirst("cpmedia:".count)))
        }
        if let s = seg.data.values["url"], let u = URL(string: s) { return u }
        if let f = seg.data.values["file"], let u = URL(string: f) { return u }
        return nil
    }

    private func textBubble(_ text: String) -> some View {
        Text(text)
            .font(.system(size: 15.5))
            .foregroundStyle(message.isMine ? Color.white : Color.primary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(message.isMine ? Theme.bubbleMine : Theme.bubbleOther, in: RoundedRectangle(cornerRadius: 15, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 15, style: .continuous)
                    .stroke(message.isMine ? Color.clear : Color.black.opacity(0.07), lineWidth: 0.7)
            )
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
