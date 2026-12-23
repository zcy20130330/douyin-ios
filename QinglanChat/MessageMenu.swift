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
        if message.recordSegment != nil { return "语音" }
        if message.forwardId != nil { return "聊天记录" }
        if message.card != nil { return "卡片" }
        if message.markdownCard != nil { return "Markdown 卡片" }
        if message.imageSegment != nil { return "图片" }
        if message.videoSegment != nil { return "视频" }
        if message.fileSegment != nil { return "文件" }
        return "文本"
    }

    var body: some View {
        QLNavigationStack {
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
