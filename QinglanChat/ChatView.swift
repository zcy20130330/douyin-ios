import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

struct ChatView: View {
    let target: ChatTarget
    @EnvironmentObject var app: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var input = ""
    @State private var sending = false
    @State private var uploading = false
    @State private var loadingOlder = false
    @State private var photoItem: PhotosPickerItem?
    @State private var errorText: String?
    @State private var showInfo = false

    private var isPreviewMode: Bool {
        let p = UserDefaults.standard.string(forKey: "QLPreview") ?? ""
        return p == "chat-group" || p == "chat-friend"
    }

    private var groupIdValue: Int64? {
        if case .group(let gid) = target.key { return gid }
        return nil
    }

    private var friendIdValue: Int64? {
        if case .friend(let uid) = target.key { return uid }
        return nil
    }

    private var messages: [ChatMessage] {
        app.messages(for: target.key)
    }

    private var lastMessageId: Int? {
        messages.last?.id
    }

    private var canSend: Bool {
        !input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !sending
    }

    var body: some View {
        VStack(spacing: 0) {
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 10) {
                        if app.messagesByConversation[target.key] == nil {
                            if let err = app.bannerError {
                                VStack(spacing: 8) {
                                    Text(err).font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
                                    Button("重试加载") {
                                        Task { await app.reloadConversation(target.key) }
                                    }
                                    .buttonStyle(.bordered)
                                    .tint(Theme.brand)
                                }
                                .padding(.top, 60)
                            } else {
                                HStack(spacing: 8) {
                                    ProgressView()
                                    Text("加载消息…").font(.footnote).foregroundStyle(.secondary)
                                }
                                .padding(.top, 60)
                            }
                        } else {
                            if app.canLoadOlder(target.key) {
                                Button {
                                    loadingOlder = true
                                    Task {
                                        await app.loadOlder(target.key)
                                        loadingOlder = false
                                    }
                                } label: {
                                    HStack(spacing: 6) {
                                        if loadingOlder { ProgressView() }
                                        Text(loadingOlder ? "加载中…" : "加载更早消息")
                                    }
                                    .font(.footnote)
                                }
                                .buttonStyle(.borderless)
                                .tint(Theme.brand)
                                .padding(.vertical, 4)
                            }
                            if messages.isEmpty {
                                Text("还没有消息，打个招呼吧 👋")
                                    .font(.footnote)
                                    .foregroundStyle(.secondary)
                                    .padding(.top, 60)
                            }
                            ForEach(messages) { msg in
                                MessageBubble(message: msg, isGroup: target.isGroup, conversationKey: target.key)
                                    .id(msg.id)
                            }
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                }
                .background(Theme.bg)
                .scrollDismissesKeyboard(.interactively)
                .refreshable {
                    await app.reloadConversation(target.key)
                }
                .onChange(of: lastMessageId) { _, newId in
                    guard let newId = newId else { return }
                    withAnimation(.easeOut(duration: 0.18)) {
                        proxy.scrollTo(newId, anchor: .bottom)
                    }
                }
                .task {
                    await app.loadConversationIfNeeded(target.key)
                    try? await Task.sleep(nanoseconds: 80_000_000)
                    if let last = app.messages(for: target.key).last {
                        proxy.scrollTo(last.id, anchor: .bottom)
                    }
                }
            }
            composer
        }
        .toolbar(.visible, for: .navigationBar)
        .toolbar(.hidden, for: .tabBar)
        .navigationTitle(target.title)
        .navigationBarTitleDisplayMode(.inline)
        .navigationBarBackButtonHidden(isPreviewMode)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                if isPreviewMode {
                    Button {
                        dismiss()
                    } label: {
                        HStack(spacing: 3) {
                            Image(systemName: "chevron.left")
                                .font(.system(size: 17, weight: .semibold))
                            Text("消息")
                        }
                    }
                }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        showInfo = true
                    } label: {
                        Label(target.isGroup ? "群管理" : "好友管理",
                              systemImage: target.isGroup ? "person.2" : "person.crop.circle")
                    }
                    if let gid = groupIdValue {
                        Button {
                            UIPasteboard.general.string = String(gid)
                        } label: {
                            Label("复制群号", systemImage: "doc.on.doc")
                        }
                    }
                    if let uid = friendIdValue {
                        Button {
                            UIPasteboard.general.string = String(uid)
                        } label: {
                            Label("复制 QQ 号", systemImage: "doc.on.doc")
                        }
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.system(size: 18, weight: .medium))
                }
                .accessibilityLabel("对话菜单")
            }
        }
        .sheet(isPresented: $showInfo) {
            ConversationInfoSheet(target: target)
        }
        .overlay {
            if uploading {
                ZStack {
                    Color.black.opacity(0.15).ignoresSafeArea()
                    VStack(spacing: 10) {
                        ProgressView()
                        Text("上传图片中…").font(.footnote)
                    }
                    .padding(18)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
            }
        }
        .onChange(of: photoItem) { _, newItem in
            handlePicked(newItem)
        }
        .alert("提示", isPresented: Binding(
            get: { errorText != nil },
            set: { if !$0 { errorText = nil } }
        )) {
            Button("好", role: .cancel) {}
        } message: {
            Text(errorText ?? "")
        }
    }

    private var composer: some View {
        HStack(spacing: 8) {
            PhotosPicker(selection: $photoItem, matching: .images, photoLibrary: .shared()) {
                Image(systemName: "photo.on.rectangle")
                    .font(.system(size: 22))
                    .foregroundStyle(Theme.brand)
                    .frame(width: 36, height: 36)
            }
            .disabled(uploading || sending)

            TextField("发消息…", text: $input, axis: .vertical)
                .lineLimit(1...4)
                .font(.system(size: 15.5))
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 18, style: .continuous))

            Button {
                sendCurrent()
            } label: {
                Image(systemName: "arrow.up.circle.fill")
                    .font(.system(size: 28))
                    .foregroundStyle(canSend ? Theme.brand : Color(.systemGray3))
            }
            .disabled(!canSend)
            .accessibilityLabel("发送")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(.bar)
    }

    private func sendCurrent() {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !sending else { return }
        sending = true
        Task { @MainActor in
            do {
                try await app.sendText(text, to: target.key)
                input = ""
            } catch {
                errorText = error.localizedDescription
            }
            sending = false
        }
    }

    private func handlePicked(_ item: PhotosPickerItem?) {
        guard let item = item, !uploading else { return }
        uploading = true
        photoItem = nil
        Task { @MainActor in
            defer { uploading = false }
            do {
                guard let data = try await item.loadTransferable(type: Data.self) else {
                    errorText = "读取图片失败"
                    return
                }
                let type = item.supportedContentTypes.first
                let mime = type?.preferredMIMEType ?? "image/jpeg"
                let ext = type?.preferredFilenameExtension ?? "jpg"
                let filename = "photo-\(Int(Date().timeIntervalSince1970)).\(ext)"
                try await app.sendImage(data: data, filename: filename, mime: mime, to: target.key)
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}
