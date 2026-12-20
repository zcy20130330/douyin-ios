import SwiftUI

struct ContactsView: View {
    @EnvironmentObject var app: AppState
    @State private var showFriendRequests = false

    var body: some View {
        NavigationStack {
            List {
                if app.friends.isEmpty {
                    ContentUnavailableView("暂无好友", systemImage: "person.2", description: Text("下拉刷新或检查服务器连接"))
                        .listRowSeparator(.hidden)
                } else {
                    ForEach(app.friends) { f in
                        NavigationLink(value: ChatTarget(key: .friend(f.userId), title: f.displayName, avatar: f.avatar, isGroup: false)) {
                            FriendRow(friend: f)
                        }
                        .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparatorTint(Color.primary.opacity(0.08))
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Color(.systemBackground))
            .navigationTitle("联系人")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showFriendRequests = true
                    } label: {
                        Image(systemName: "person.2.fill")
                            .font(.system(size: 17, weight: .semibold))
                            .foregroundStyle(Color.primary)
                    }
                    .tint(Color.primary)
                    .accessibilityLabel("好友申请")
                }
            }
            .sheet(isPresented: $showFriendRequests) {
                NavigationStack {
                    FriendRequestsPage()
                }
                .sheetDismissScope()
            }
            .refreshable { await app.refreshAll() }
        }
    }
}

struct FriendRow: View {
    let friend: FriendItem

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: friend.avatar, size: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(friend.displayName)
                    .font(.system(size: 16, weight: .medium))
                    .lineLimit(1)
                HStack(spacing: 6) {
                    Text(verbatim: "QQ \(friend.userId)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let nickname = friend.nickname, !nickname.isEmpty, nickname != friend.displayName {
                        Text("· \(nickname)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }
            Spacer()
            if let t = friend.lastMessageAt {
                Text(TimeFmt.relative(t))
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 0)
    }
}
