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
        } else {
            textBubble(message.displayText)
        }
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
