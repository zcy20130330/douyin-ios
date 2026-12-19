import SwiftUI
import UIKit

private enum WindowChrome {
    static func dumpWindows() {
        for scene in UIApplication.shared.connectedScenes {
            guard let ws = scene as? UIWindowScene else { continue }
            for w in ws.windows {
                print("QLWIN win=\(type(of: w)) lvl=\(w.windowLevel.rawValue) frame=\(w.frame) bg=\(String(describing: w.backgroundColor)) hidden=\(w.isHidden) key=\(w.isKeyWindow) root=\(String(describing: w.rootViewController.map { type(of: $0) }))")
                if let root = w.rootViewController?.view {
                    func dump(_ v: UIView, _ d: Int) {
                        guard d <= 6 else { return }
                        print("QLWIN \(String(repeating: " ", count: d))\(type(of: v)) frame=\(v.frame) bg=\(String(describing: v.backgroundColor)) alpha=\(v.alpha) hidden=\(v.isHidden)")
                        for s in v.subviews { dump(s, d + 1) }
                    }
                    dump(root, 0)
                }
            }
        }
    }

    static func paintContainers(_ color: UIColor) {
        dumpWindows()
        DispatchQueue.main.async {
            let screen = UIScreen.main.bounds
            for scene in UIApplication.shared.connectedScenes {
                guard let ws = scene as? UIWindowScene else { continue }
                for window in ws.windows where window.windowLevel == .normal {
                    window.backgroundColor = color
                    guard let root = window.rootViewController?.view else { continue }
                    root.backgroundColor = color
                    func walk(_ view: UIView, depth: Int) {
                        guard depth <= 2 else { return }
                        if view.bounds.width >= screen.width * 0.9 && view.bounds.height >= screen.height * 0.35 {
                            view.backgroundColor = color
                        }
                        for sub in view.subviews { walk(sub, depth: depth + 1) }
                    }
                    for sub in root.subviews { walk(sub, depth: 1) }
                }
            }
        }
    }
}

struct SearchView: View {
    @EnvironmentObject var app: AppState
    @State private var query = UserDefaults.standard.string(forKey: "QLPreviewQuery") ?? ""

    private var q: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var matchedGroups: [GroupItem] {
        guard !q.isEmpty else { return [] }
        return app.groups.filter { g in
            let fields = [app.groupTitle(g), g.groupName ?? "", g.remark ?? "", app.groupRemarkValue(groupId: g.groupId), String(g.groupId)]
            return fields.contains { $0.lowercased().contains(q) }
        }
    }

    private var matchedFriends: [FriendItem] {
        guard !q.isEmpty else { return [] }
        return app.friends.filter { f in
            let fields = [f.displayName, f.nickname ?? "", f.remark ?? "", String(f.userId)]
            return fields.contains { $0.lowercased().contains(q) }
        }
    }

    private var matchedMessages: [ChatMessage] {
        guard !q.isEmpty else { return [] }
        let filtered = app.searchMessages.filter { msg in
            let text = msg.text ?? ""
            if text.lowercased().contains(q) { return true }
            let sender = msg.sender?.displayName ?? ""
            return sender.lowercased().contains(q)
        }
        let sorted = filtered.sorted { ($0.time ?? 0) > ($1.time ?? 0) }
        return Array(sorted.prefix(80))
    }

    private var hasNoResults: Bool {
        !q.isEmpty && matchedGroups.isEmpty && matchedFriends.isEmpty && matchedMessages.isEmpty
    }

    var body: some View {
        NavigationStack {
            Group {
                if q.isEmpty {
                    ContentUnavailableView("搜索", systemImage: "magnifyingglass", description: Text("搜索聊天记录、好友和群聊"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.bg)
                } else if hasNoResults {
                    ContentUnavailableView("没有找到结果", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.bg)
                } else {
                    List {
                        if !matchedGroups.isEmpty {
                            Section("群聊（\(matchedGroups.count)）") {
                                ForEach(matchedGroups) { g in
                                    NavigationLink(value: app.target(for: .group(g.groupId))) {
                                        SearchGroupRow(group: g)
                                    }
                                    .listRowBackground(Color(.systemBackground))
                                }
                            }
                        }
                        if !matchedFriends.isEmpty {
                            Section("好友（\(matchedFriends.count)）") {
                                ForEach(matchedFriends) { f in
                                    NavigationLink(value: app.target(for: .friend(f.userId))) {
                                        FriendRow(friend: f)
                                    }
                                    .listRowBackground(Color(.systemBackground))
                                }
                            }
                        }
                        if !matchedMessages.isEmpty {
                            Section("聊天记录（\(matchedMessages.count)）") {
                                ForEach(matchedMessages) { msg in
                                    NavigationLink(value: app.target(for: msg)) {
                                        MessageSearchRow(message: msg)
                                    }
                                    .listRowBackground(Color(.systemBackground))
                                }
                            }
                        }
                    }
                    .listStyle(.insetGrouped)
                    .scrollContentBackground(.hidden)
                    .background(Theme.bg)
                    .refreshable { await app.refreshSearchIndex(showError: true) }
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .navigationTitle("搜索")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索聊天记录、用户和群")
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
            .task { await app.refreshSearchIndex(showError: false) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    if app.isLoadingSearch {
                        ProgressView()
                    }
                }
            }
        }
        .background(Theme.bg.ignoresSafeArea(.all))
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .onAppear { WindowChrome.paintContainers(.systemGroupedBackground) }
        .onDisappear { WindowChrome.paintContainers(.systemBackground) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            WindowChrome.paintContainers(.systemGroupedBackground)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            WindowChrome.paintContainers(.systemGroupedBackground)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            WindowChrome.paintContainers(.systemBackground)
        }
    }
}

struct SearchGroupRow: View {
    let group: GroupItem
    @EnvironmentObject private var app: AppState
    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: group.avatar, size: 42, isGroup: true)
            VStack(alignment: .leading, spacing: 2) {
                Text(app.groupTitle(group)).font(.system(size: 15.5, weight: .medium)).lineLimit(1)
                Text(verbatim: "群号 \(group.groupId) · \(group.memberCount ?? 0) 人")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
    }
}

struct MessageSearchRow: View {
    let message: ChatMessage
    @EnvironmentObject var app: AppState

    var body: some View {
        let target = app.target(for: message)
        HStack(alignment: .top, spacing: 10) {
            AvatarView(urlString: target.avatar, size: 38, isGroup: target.isGroup)
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 6) {
                    Text(target.title)
                        .font(.system(size: 14.5, weight: .semibold))
                        .lineLimit(1)
                    if target.isGroup, let sender = message.sender?.displayName, !sender.isEmpty {
                        Text(sender)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    Text(TimeFmt.relative(message.time))
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                Text(message.displayText)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
        }
        .padding(.vertical, 2)
    }
}
