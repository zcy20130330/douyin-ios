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
                if let err = app.bannerError {
                    errorBanner(err)
                }
                content
            }
            .background(Color(.systemBackground))
            .navigationTitle("消息")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    profileToolbarButton
                }
                ToolbarItem(placement: .topBarTrailing) {
                    plusToolbarMenu
                }
            }
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
        }
        .sheet(isPresented: $showFileTransfer) { FileTransferSheet().sheetDismissScope() }
        .fullScreenCover(isPresented: $showScanner) { QRScannerScreen() }
        .sheet(isPresented: $showProfile) { ProfileView().sheetDismissScope() }
    }

    /// 苹果官方顶部功能栏控件：个人主页入口
    private var profileToolbarButton: some View {
        Button {
            showProfile = true
        } label: {
            HStack(spacing: 8) {
                AvatarView(urlString: app.me?.avatar, size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(app.me?.nickname?.isEmpty == false ? (app.me?.nickname ?? "我") : "QQ")
                        .font(.system(size: 15, weight: .semibold))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    HStack(spacing: 4) {
                        Circle()
                            .fill(app.socketConnected ? Color.green : Color.orange)
                            .frame(width: 6, height: 6)
                        Text(statusText)
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .fixedSize(horizontal: true, vertical: false)
            .padding(.vertical, 2)
            .contentShape(Rectangle())
        }
        .accessibilityLabel("个人主页与设置")
    }

    /// 苹果官方顶部功能栏控件：更多操作
    private var plusToolbarMenu: some View {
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
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.primary)
        }
        .accessibilityLabel("更多操作")
    }

    private var statusText: String {
        if app.socketConnected {
            return app.onlineClients > 1 ? "在线 · \(app.onlineClients) 台设备" : "在线"
        }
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
        Group {
            if app.loading && app.conversations.isEmpty && app.bannerError == nil {
                LoadingIndicator()
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(.systemBackground))
            } else {
                List {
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
            }
        }
    }
}
