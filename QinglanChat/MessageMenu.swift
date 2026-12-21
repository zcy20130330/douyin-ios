import SwiftUI
import UIKit

struct ShareItem: Identifiable {
    let id = UUID()
    let text: String
}

struct ShareSheetView: UIViewControllerRepresentable {
    let items: [Any]

    init(text: String) {
        self.items = [text]
    }

    init(items: [Any]) {
        self.items = items
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

/// 长按消息弹出的操作菜单（消息预览 + 操作卡片）
struct MessageActionOverlay: View {
    let message: ChatMessage
    let isGroup: Bool
    let onClose: () -> Void
    let onReply: () -> Void
    let onForward: () -> Void
    let onCopy: () -> Void
    let onRecall: (() -> Void)?
    let onEssence: (() -> Void)?
    let onDelete: () -> Void

    var body: some View {
        ZStack {
            ZStack {
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
                Color.black.opacity(0.12)
                    .ignoresSafeArea()
            }
            .contentShape(Rectangle())
            .onTapGesture { onClose() }

            VStack(spacing: 10) {
                previewBubble
                menuCard
            }
            .padding(.horizontal, 18)
            .frame(maxWidth: 430)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            .padding(.top, 4)
        }
        .transition(.opacity)
    }

    // MARK: 消息预览

    private var previewText: String {
        if let contact = message.contactCard { return "[\(contact.kindLabel)]" }
        if let card = message.card { return card.headline }
        if let md = message.markdownCard { return md.previewText }
        if message.imageSegment != nil { return "[图片]" }
        if let seg = message.fileSegment {
            return seg.data.values["name"] ?? "文件"
        }
        return message.displayText
    }

    private var previewBubble: some View {
        VStack(alignment: message.isMine ? .trailing : .leading, spacing: 2) {
            if !message.isMine && isGroup {
                Text(message.sender?.displayName ?? "")
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .padding(.leading, 4)
            }
            HStack(alignment: .bottom, spacing: 7) {
                Text(previewText)
                    .font(.system(size: 16))
                    .foregroundStyle(message.isMine ? Color.white : Color.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                Text(TimeFmt.chat(message.time))
                    .font(.system(size: 10.5))
                    .foregroundStyle(message.isMine ? Color.white.opacity(0.80) : Color.secondary)
                    .fixedSize()
                    .padding(.bottom, 1)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                RoundedRectangle(cornerRadius: Theme.bubbleCornerRadius, style: .continuous)
                    .fill(message.isMine ? Theme.bubbleMine : Color(.secondarySystemGroupedBackground))
                    .shadow(color: Color.black.opacity(0.10), radius: 8, x: 0, y: 3)
            )
        }
        .frame(maxWidth: .infinity, alignment: message.isMine ? .trailing : .leading)
        .padding(.horizontal, 2)
    }

    // MARK: 操作列表

    private var menuCard: some View {
        VStack(spacing: 0) {
            menuRow("回复", "arrowshape.turn.up.left", action: onReply)
            menuRow("转发", "arrowshape.turn.up.right", action: onForward)
            menuRow("复制", "doc.on.doc", action: onCopy)
            if let onRecall = onRecall {
                menuRow("撤回", "arrow.uturn.backward", action: onRecall)
            }
            if let onEssence = onEssence {
                menuRow("设为精华", "star.bubble", action: onEssence)
            }
            menuRow("删除", "trash", tint: .red, action: onDelete)
        }
        .padding(.vertical, 6)
        .frame(maxWidth: 286)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .background(Color.white.opacity(0.45), in: RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .stroke(Color.white.opacity(0.65), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.16), radius: 24, x: 0, y: 10)
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.trailing, 2)
    }

    private func menuRow(_ title: String, _ icon: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .frame(width: 26)
                Text(title)
                    .font(.system(size: 17))
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 20)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 消息详情页
struct MessageInfoSheet: View {
    let message: ChatMessage
    let targetTitle: String
    let targetIsGroup: Bool
    let isStarred: Bool

    private static let fullFmt: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private var timeString: String {
        guard let ts = message.time, ts > 0 else { return "未知" }
        return Self.fullFmt.string(from: Date(timeIntervalSince1970: TimeInterval(ts)))
    }

    private var senderName: String {
        if let s = message.sender?.displayName { return s }
        if message.isMine { return "我" }
        return "未知"
    }

    private var senderQQ: String {
        if let uid = message.sender?.userId { return "QQ \(uid)" }
        if let uid = message.userId { return "QQ \(uid)" }
        return "QQ 未知"
    }

    private var messageKind: String {
        if message.imageSegment != nil { return "图片" }
        if message.fileSegment != nil { return "文件" }
        return "文本"
    }

    var body: some View {
        NavigationStack {
            List {
                Section("发送者") {
                    HStack(spacing: 12) {
                        AvatarView(urlString: message.sender?.avatar, size: 44)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(senderName).font(.system(size: 16, weight: .semibold))
                            Text(verbatim: senderQQ).font(.caption).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("消息") {
                    infoRow("内容", message.displayText)
                    infoRow("类型", messageKind)
                    infoRow("时间", timeString)
                    infoRow("会话", "\(targetTitle)（\(targetIsGroup ? "群聊" : "私聊")）")
                    infoRow("消息 ID", message.messageId.map(String.init) ?? "—")
                    infoRow("序号", message.seq.map(String.init) ?? "—")
                    infoRow("星标", isStarred ? "已添加星标" : "未添加")
                }
                if let raw = message.rawMessage, !raw.isEmpty {
                    Section("原始内容") {
                        Text(raw)
                            .font(.footnote)
                            .textSelection(.enabled)
                    }
                }
            }
            .navigationTitle("消息信息")
            .navigationBarTitleDisplayMode(.inline)
            .chevronBackButton()
        }
    }

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .top) {
            Text(title).foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .multilineTextAlignment(.trailing)
        }
        .font(.subheadline)
    }
}
