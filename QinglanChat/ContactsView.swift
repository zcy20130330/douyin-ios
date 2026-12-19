import SwiftUI

struct ContactsView: View {
    @EnvironmentObject var app: AppState
    @State private var query = ""
    @State private var showSettings = false

    private var filtered: [FriendItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let list = app.friends
        if q.isEmpty { return list }
        return list.filter { f in
            let fields = [f.displayName, f.nickname ?? "", f.remark ?? "", String(f.userId)]
            return fields.contains { $0.lowercased().contains(q) }
        }
    }

    var body: some View {
        NavigationStack {
            List {
                if filtered.isEmpty {
                    if app.friends.isEmpty {
                        ContentUnavailableView("暂无好友", systemImage: "person.2", description: Text("下拉刷新或检查服务器连接"))
                            .listRowSeparator(.hidden)
                    } else {
                        ContentUnavailableView("没有匹配的好友", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                            .listRowSeparator(.hidden)
                    }
                } else {
                    ForEach(filtered) { f in
                        NavigationLink(value: ChatTarget(key: .friend(f.userId), title: f.displayName, avatar: f.avatar, isGroup: false)) {
                            FriendRow(friend: f)
                        }
                        .listRowBackground(Color(.systemBackground))
                    }
                }
            }
            .listStyle(.plain)
            .scrollContentBackground(.hidden)
            .background(Theme.bg)
            .searchable(text: $query, prompt: "搜索昵称、备注或 QQ 号")
            .navigationTitle("联系人")
            .navigationBarTitleDisplayMode(.large)
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                    }
                    .accessibilityLabel("设置")
                }
            }
            .sheet(isPresented: $showSettings) { SettingsSheet() }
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
        .padding(.vertical, 2)
    }
}
