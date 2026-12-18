import SwiftUI

// MARK: - 配色

private let chatPurple = LinearGradient(
    colors: [Color(red: 0.60, green: 0.32, blue: 0.98), Color(red: 0.86, green: 0.30, blue: 0.74)],
    startPoint: .topLeading,
    endPoint: .bottomTrailing
)

// MARK: - 会话列表

struct ChatListView: View {
    @Environment(\.dismiss) private var dismiss
    @EnvironmentObject private var store: FeedStore
    @State private var conversations: [ChatConversation] = []
    @State private var loading = true
    @State private var errorText: String?

    private var client: APIClient { store.client }

    var body: some View {
        NavigationStack {
            Group {
                if loading && conversations.isEmpty {
                    VStack(spacing: 12) {
                        ProgressView()
                        Text("正在打开抖音私信...\n首次加载约需 10 秒")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if conversations.isEmpty {
                    VStack(spacing: 12) {
                        Image(systemName: "bubble.left.and.bubble.right")
                            .font(.system(size: 38))
                            .foregroundStyle(.secondary)
                        Text(errorText ?? "还没有会话")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal, 28)
                        Button("重试") { Task { await reload() } }
                            .buttonStyle(.borderedProminent)
                            .tint(.purple)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        ForEach(conversations) { c in
                            NavigationLink {
                                ChatDetailView(conversation: c)
                                    .environmentObject(store)
                            } label: {
                                row(c)
                            }
                            .listRowBackground(Color(.secondarySystemBackground))
                        }
                    }
                    .listStyle(.plain)
                    .refreshable { await reload() }
                    .overlay(alignment: .top) {
                        if loading {
                            ProgressView()
                                .padding(.top, 8)
                        }
                    }
                }
            }
            .navigationTitle("私信")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        Task { await reload() }
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .disabled(loading)
                }
            }
            .task {
                if conversations.isEmpty {
                    await reload()
                }
            }
        }
        .preferredColorScheme(.dark)
    }

    private func row(_ c: ChatConversation) -> some View {
        HStack(spacing: 12) {
            ChatAvatarView(url: c.avatar, name: c.name, size: 48)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.name.isEmpty ? "（未命名会话）" : c.name)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    if let t = c.time, !t.isEmpty {
                        Text(t)
                            .font(.system(size: 12))
                            .foregroundStyle(.secondary)
                    }
                }
                Text((c.last_message?.isEmpty == false) ? (c.last_message ?? "") : "（无消息）")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }

    private func reload() async {
        if loading && !conversations.isEmpty { return }
        loading = true
        errorText = nil
        defer { loading = false }
        do {
            let resp = try await client.chatConversations(limit: 30)
            conversations = resp.items
        } catch {
            errorText = error.localizedDescription
        }
    }
}

// MARK: - 头像

struct ChatAvatarView: View {
    let url: String?
    let name: String
    var size: CGFloat = 48

    private var initial: String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.first.map { String($0) } ?? "?"
    }

    var body: some View {
        ZStack {
            Circle().fill(chatPurple)
            Text(initial)
                .font(.system(size: size * 0.4, weight: .bold))
                .foregroundStyle(.white)
            if let s = url, let u = URL(string: s) {
                AsyncImage(url: u) { phase in
                    if let img = phase.image {
                        img.resizable().scaledToFill()
                    } else {
                        Color.clear
                    }
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
    }
}

// MARK: - 聊天详情

struct ChatDetailView: View {
    let conversation: ChatConversation
    @EnvironmentObject private var store: FeedStore
    @State private var messages: [ChatMessage] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var draft = ""
    @State private var sending = false
    @State private var sendError: String?
    @FocusState private var inputFocused: Bool

    private var client: APIClient { store.client }
    private var convKey: String {
        conversation.name.isEmpty ? String(conversation.index ?? 0) : conversation.name
    }
    private var canSend: Bool {
        !sending && !draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        VStack(spacing: 0) {
            messageArea
            if let sendError {
                Text(sendError)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 4)
            }
            inputBar
        }
        .background(Color(.systemGroupedBackground))
        .navigationTitle(convKey)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    Task { await load(silent: false) }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .disabled(loading || sending)
            }
        }
        .task {
            await load(silent: false)
        }
        .task {
            // 每 6 秒静默刷新一次；发送/加载期间跳过
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6_000_000_000)
                if Task.isCancelled { break }
                if !sending && !loading {
                    await load(silent: true)
                }
            }
        }
    }

    // MARK: 消息区

    private var messageArea: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 10) {
                    if loading && messages.isEmpty {
                        HStack {
                            Spacer()
                            ProgressView("加载聊天记录...")
                            Spacer()
                        }
                        .padding(.top, 40)
                    } else if messages.isEmpty {
                        Text(errorText ?? "还没有消息，发一条打个招呼吧")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 40)
                    }
                    ForEach(messages) { m in
                        MessageBubble(message: m, peerName: conversation.name)
                            .id(m.id)
                    }
                    if let errorText, !messages.isEmpty {
                        Text(errorText)
                            .font(.caption2)
                            .foregroundStyle(.orange)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 4)
                    }
                    Color.clear.frame(height: 1).id("chat-bottom")
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .background(Color(.systemGroupedBackground))
            .onChange(of: messages.count) { _, _ in
                withAnimation(.easeOut(duration: 0.2)) {
                    proxy.scrollTo("chat-bottom", anchor: .bottom)
                }
            }
        }
    }

    // MARK: 输入栏

    private var inputBar: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("发消息...", text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .focused($inputFocused)
                .disabled(sending)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            Button {
                Task { await send() }
            } label: {
                ZStack {
                    Circle()
                        .fill(canSend ? chatPurple : LinearGradient(colors: [Color.gray.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 38, height: 38)
                    if sending {
                        ProgressView()
                            .tint(.white)
                            .scaleEffect(0.8)
                    } else {
                        Image(systemName: "arrow.up")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                    }
                }
            }
            .disabled(!canSend)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(.ultraThinMaterial)
    }

    // MARK: 网络

    private func load(silent: Bool) async {
        if loading && silent { return }
        if silent && sending { return }
        loading = true
        if !silent {
            errorText = nil
            sendError = nil
        }
        defer { loading = false }
        do {
            let resp = try await client.chatMessages(conv: convKey, limit: 40)
            if resp.messages != messages {
                messages = resp.messages
            }
            errorText = nil
        } catch {
            if !silent || messages.isEmpty {
                errorText = error.localizedDescription
            }
        }
    }

    private func send() async {
        let text = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        sendError = nil
        draft = ""
        let temp = ChatMessage(id: "local-\(UUID().uuidString)", from_me: true, type: "text", text: text, author: nil, cover: nil)
        messages.append(temp)
        do {
            let res = try await client.chatSend(conv: convKey, text: text)
            let real = ChatMessage(
                id: res.message_id ?? temp.id,
                from_me: res.from_me ?? true,
                type: res.type ?? "text",
                text: res.text ?? text,
                author: nil,
                cover: nil
            )
            if let idx = messages.firstIndex(where: { $0.id == temp.id }) {
                messages[idx] = real
            } else if !messages.contains(where: { $0.id == real.id }) {
                messages.append(real)
            }
        } catch {
            messages.removeAll { $0.id == temp.id }
            draft = text
            sendError = "发送失败：\(error.localizedDescription)"
        }
        sending = false
    }
}

// MARK: - 消息气泡

struct MessageBubble: View {
    let message: ChatMessage
    let peerName: String

    private var isMe: Bool { message.from_me == true }
    private var kind: String { message.type ?? "text" }

    private var initial: String {
        let t = peerName.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.first.map { String($0) } ?? "?"
    }

    var body: some View {
        HStack(alignment: .bottom, spacing: 8) {
            if isMe {
                Spacer(minLength: 44)
            } else {
                ZStack {
                    Circle().fill(chatPurple)
                    Text(initial)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)
            }
            bubbleContent
            if !isMe {
                Spacer(minLength: 44)
            }
        }
    }

    @ViewBuilder
    private var bubbleContent: some View {
        if kind == "share" {
            VStack(alignment: .leading, spacing: 4) {
                Label("分享视频", systemImage: "play.rectangle.fill")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(isMe ? Color.white.opacity(0.85) : Color.secondary)
                Text((message.author?.isEmpty == false) ? (message.author ?? "") : (message.text ?? "[分享]"))
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(isMe ? Color.white : Color.primary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(bubbleBackground)
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if kind == "emoji" {
            Text(message.text?.isEmpty == false ? (message.text ?? "[表情]") : "[表情]")
                .font(.system(size: 20))
                .foregroundStyle(isMe ? Color.white : Color.primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(bubbleBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else if (message.text ?? "").isEmpty {
            Text("[非文本消息]")
                .font(.system(size: 14))
                .italic()
                .foregroundStyle(isMe ? Color.white.opacity(0.9) : Color.secondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(bubbleBackground)
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        } else {
            Text(message.text ?? "")
                .font(.system(size: 16))
                .foregroundStyle(isMe ? Color.white : Color.primary)
                .padding(.horizontal, 12)
                .padding(.vertical, 9)
                .background(bubbleBackground)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .textSelection(.enabled)
        }
    }

    private var bubbleBackground: LinearGradient {
        if isMe {
            return chatPurple
        }
        return LinearGradient(
            colors: [Color(.secondarySystemBackground)],
            startPoint: .top,
            endPoint: .bottom
        )
    }
}