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

/// 长按消息弹出的操作菜单：
/// - 背景全屏模糊，被长按的消息原地略微放大；
/// - 菜单出现在该消息正下方，左右跟随消息所在侧；
/// - 若消息离底部太近、菜单会超出屏幕，则消息与菜单一起上移，并在 Home Indicator 上方留出空隙；
/// - 消息位置保持不变（除上述底部避让外）。
struct MessageActionOverlay: View {
    let message: ChatMessage
    let isGroup: Bool
    /// 被长按消息所在行在屏幕全局坐标系中的位置
    let anchorFrame: CGRect
    let onClose: () -> Void
    let onReply: () -> Void
    let onForward: () -> Void
    let onCopy: () -> Void
    let onRecall: (() -> Void)?
    let onEssence: (() -> Void)?
    let onDelete: () -> Void

    private let menuWidth: CGFloat = 178
    private let rowHeight: CGFloat = 36
    private let menuVPad: CGFloat = 5

    private var rowCount: Int {
        3 + 1 + (onRecall != nil ? 1 : 0) + (onEssence != nil ? 1 : 0)
    }

    private var menuHeight: CGFloat {
        CGFloat(rowCount) * rowHeight + menuVPad * 2
    }

    var body: some View {
        GeometryReader { geo in
            let origin = geo.frame(in: .global).origin
            let anchor: CGRect = {
                if anchorFrame == .zero || anchorFrame.width <= 0 || anchorFrame.height <= 0 {
                    return CGRect(x: 16, y: geo.size.height * 0.3,
                                  width: geo.size.width - 32, height: 88)
                }
                return CGRect(x: anchorFrame.minX - origin.x,
                              y: anchorFrame.minY - origin.y,
                              width: anchorFrame.width,
                              height: anchorFrame.height)
            }()
            // 底部避让：Home Indicator 也算进安全区，避免菜单贴近或压到小横条
            let bottomInset = max(geo.safeAreaInsets.bottom, 34)
            let bottomLimit = geo.size.height - bottomInset - 16
            let desiredMenuTop = anchor.maxY + 10
            let overflow = max(0, desiredMenuTop + menuHeight - bottomLimit)
            // 上移量不超过消息顶部到安全区顶部的距离
            let shift = min(overflow, max(0, anchor.minY - geo.safeAreaInsets.top - 12))
            let previewCenterY = anchor.midY - shift
            let menuTop = desiredMenuTop - shift
            let menuX: CGFloat = {
                if message.isMine {
                    return geo.size.width - 16 - menuWidth / 2
                }
                let left = min(max(16, anchor.minX + 4), geo.size.width - 16 - menuWidth)
                return left + menuWidth / 2
            }()

            ZStack(alignment: .topLeading) {
                // 背景：全屏轻微模糊 + 极轻压暗，其他区域保持可辨认
                Rectangle()
                    .fill(.ultraThinMaterial)
                    .ignoresSafeArea()
                Color.black.opacity(0.08)
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { onClose() }

                // 被长按消息：在原位置略微放大
                previewBubble
                    .frame(width: geo.size.width - 32, alignment: message.isMine ? .trailing : .leading)
                    .scaleEffect(1.08)
                    .position(x: geo.size.width / 2, y: previewCenterY)

                // 操作菜单：紧贴消息底部
                menuCard
                    .frame(width: menuWidth)
                    .position(x: menuX, y: menuTop + menuHeight / 2)
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .transition(.opacity)
    }

    // MARK: 消息预览

    private var previewText: String {
        if let contact = message.contactCard { return "[\(contact.kindLabel)]" }
        if let card = message.card { return card.headline }
        if let md = message.markdownCard { return md.previewText }
        if message.isStickerImage { return "[表情]" }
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
                    .shadow(color: Color.black.opacity(0.14), radius: 10, x: 0, y: 4)
            )
        }
        .frame(maxWidth: .infinity, alignment: message.isMine ? .trailing : .leading)
        .padding(.horizontal, 2)
    }

    // MARK: 操作列表（紧凑版）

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
        .padding(.vertical, menuVPad)
        .frame(width: menuWidth)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .background(Color.white.opacity(0.42), in: RoundedRectangle(cornerRadius: 20, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .stroke(Color.white.opacity(0.62), lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.18), radius: 20, x: 0, y: 8)
    }

    private func menuRow(_ title: String, _ icon: String, tint: Color = .primary, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .frame(width: 20)
                Text(title)
                    .font(.system(size: 14.5))
                Spacer(minLength: 0)
            }
            .foregroundStyle(tint)
            .padding(.horizontal, 12)
            .frame(height: rowHeight)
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
