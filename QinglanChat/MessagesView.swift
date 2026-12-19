import SwiftUI

struct MessagesView: View {
    @EnvironmentObject var app: AppState
    @State private var expanded = UserDefaults.standard.bool(forKey: "QLPreviewExpanded")
    @State private var showCreateGroup = false
    @State private var showAddFriend = false
    @State private var showScanner = false
    @State private var showSettings = false

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                header
                if expanded {
                    actionRow
                }
                Divider()
                if let err = app.bannerError {
                    errorBanner(err)
                }
                content
            }
            .background(Theme.bg)
            .toolbar(.hidden, for: .navigationBar)
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
        }
        .sheet(isPresented: $showCreateGroup) { CreateGroupSheet() }
        .sheet(isPresented: $showAddFriend) { AddFriendSheet() }
        .fullScreenCover(isPresented: $showScanner) { QRScannerScreen() }
        .sheet(isPresented: $showSettings) { SettingsSheet() }
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                showSettings = true
            } label: {
                AvatarView(urlString: app.me?.avatar, size: 42)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("我的头像与设置")

            VStack(alignment: .leading, spacing: 2) {
                Text(app.me?.nickname?.isEmpty == false ? (app.me?.nickname ?? "我") : "青岚聊天")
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

            Spacer(minLength: 8)

            Button {
                withAnimation(.spring(response: 0.34, dampingFraction: 0.78)) {
                    expanded.toggle()
                }
            } label: {
                Image(systemName: expanded ? "xmark" : "plus")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(Theme.brand)
                    .frame(width: 40, height: 40)
                    .background(Color(.secondarySystemBackground), in: Circle())
                    .rotationEffect(.degrees(expanded ? 90 : 0))
            }
            .buttonStyle(.plain)
            .accessibilityLabel(expanded ? "收起操作" : "展开操作")
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
        .padding(.bottom, 10)
        .background(Color(.systemBackground))
    }

    private var statusText: String {
        if app.socketConnected { return "在线 · 实时同步" }
        if let err = app.socketError, !err.isEmpty { return "重连中 · \(err)" }
        if app.me?.online == true { return "在线" }
        return "离线"
    }

    private var actionRow: some View {
        HStack(spacing: 18) {
            actionButton(title: "建群", icon: "person.3.fill") {
                withAnimation { expanded = false }
                showCreateGroup = true
            }
            actionButton(title: "加好友", icon: "person.badge.plus") {
                withAnimation { expanded = false }
                showAddFriend = true
            }
            actionButton(title: "扫一扫", icon: "qrcode.viewfinder") {
                withAnimation { expanded = false }
                showScanner = true
            }
        }
        .frame(maxWidth: .infinity, alignment: .trailing)
        .padding(.horizontal, 18)
        .padding(.bottom, 12)
        .background(Color(.systemBackground))
        .transition(.move(edge: .top).combined(with: .opacity))
    }

    private func actionButton(title: String, icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 5) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: .medium))
                    .foregroundStyle(Theme.brand)
                    .frame(width: 46, height: 46)
                    .background(Theme.brand.opacity(0.10), in: Circle())
                Text(title)
                    .font(.caption)
                    .foregroundStyle(.primary)
            }
        }
        .buttonStyle(.plain)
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
                NavigationLink(value: app.target(for: conv.key)) {
                    ConversationRow(conv: conv)
                }
                .listRowBackground(Color(.systemBackground))
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .refreshable { await app.refreshAll() }
        .overlay {
            if app.conversations.isEmpty && !app.loading {
                ContentUnavailableView("暂无会话", systemImage: "bubble.left.and.bubble.right", description: Text("下拉刷新，或点右上角 + 建群 / 加好友"))
            }
        }
    }
}
