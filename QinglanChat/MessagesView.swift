import SwiftUI

struct MessagesView: View {
    @EnvironmentObject var app: AppState
    @State private var showFileTransfer = false
    @State private var showScanner = false
    @State private var showProfile = false
    @State private var path: [ChatTarget] = []

    var body: some View {
        NavigationStack(path: $path) {
            VStack(spacing: 0) {
                header
                if let err = app.bannerError {
                    errorBanner(err)
                }
                content
            }
            .background(Color(.systemBackground))
            .navigationTitle("消息")
            .toolbar(.hidden, for: .navigationBar)
            .toolbar(.visible, for: .tabBar)
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
        }
        .sheet(isPresented: $showFileTransfer) { FileTransferSheet() }
        .fullScreenCover(isPresented: $showScanner) { QRScannerScreen() }
        .sheet(isPresented: $showProfile) { ProfileView() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                showProfile = true
            } label: {
                HStack(spacing: 10) {
                    AvatarView(urlString: app.me?.avatar, size: 38)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(app.me?.nickname?.isEmpty == false ? (app.me?.nickname ?? "我") : "QQ")
                            .font(.system(size: 17, weight: .semibold))
                            .lineLimit(1)
                        HStack(spacing: 5) {
                            Circle()
                                .fill(app.socketConnected ? Color.green : Color.orange)
                                .frame(width: 7, height: 7)
                            Text(statusText)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .foregroundStyle(.primary)
                }
                .padding(.leading, 5)
                .padding(.trailing, 14)
                .padding(.vertical, 5)
                .contentShape(Capsule())
                .qlGlass(in: Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("个人主页与设置")

            Spacer(minLength: 8)

            Menu {
                Button {
                    showFileTransfer = true
                } label: {
                    Label("传文件", systemImage: "folder")
                }
                Button {
                    showScanner = true
                } label: {
                    Label("扫一扫", systemImage: "qrcode.viewfinder")
                }
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(Color.primary)
                    .frame(width: 42, height: 42)
                    .contentShape(Circle())
                    .qlGlass(in: Circle())
            }
            .qlTapOnly()
            .accessibilityLabel("更多操作")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        // 让玻璃控件及其下方阴影盖在会话列表之上，避免列表白底把阴影拦腰截断
        .zIndex(1)
    }

    private var statusText: String {
        if app.socketConnected { return "在线" }
        if let err = app.socketError, !err.isEmpty { return "重连中" }
        if app.me?.online == true { return "在线" }
        return "离线"
    }

    private func errorBanner(_ err: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(.orange)
            Text(err).font(.footnote).lineLimit(2)
            Spacer(minLength: 4)
            Button("重试") {
                Task { await app.refreshAll() }
            }
            .font(.footnote.weight(.medium))
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(Color.orange.opacity(0.12))
    }

    private var content: some View {
        List {
            if app.loading && app.conversations.isEmpty {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("正在加载会话…").foregroundStyle(.secondary)
                }
                .listRowSeparator(.hidden)
            }
            ForEach(app.conversations) { conv in
                Button {
                    path.append(app.target(for: conv.key))
                } label: {
                    ConversationRow(conv: conv)
                }
                .buttonStyle(.plain)
                .listRowSeparator(.hidden)
                .listRowInsets(EdgeInsets(top: 9, leading: 18, bottom: 9, trailing: 16))
                .listRowBackground(Color.clear)
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .background(Color(.systemBackground))
        .refreshable { await app.refreshAll() }
        .overlay {
            if app.conversations.isEmpty && !app.loading {
                ContentUnavailableView("暂无会话", systemImage: "bubble.left.and.bubble.right", description: Text("下拉刷新，或点右上角 + 扫一扫 / 传文件"))
            }
        }
    }
}
