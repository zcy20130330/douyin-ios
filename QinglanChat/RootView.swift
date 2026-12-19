import SwiftUI

enum AppTab: Hashable {
    case messages
    case contacts
    case search
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @State private var selectedTab: AppTab

    init(initialTab: AppTab = .messages) {
        _selectedTab = State(initialValue: initialTab)
    }

    var body: some View {
        TabView(selection: $selectedTab) {
            MessagesView()
                .tabItem { Label("消息", systemImage: "bubble.left.and.bubble.right.fill") }
                .tag(AppTab.messages)
            ContactsView()
                .tabItem { Label("联系人", systemImage: "person.2.fill") }
                .tag(AppTab.contacts)
            SearchView()
                .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                .tag(AppTab.search)
        }
        .tint(Theme.brand)
        .task { await app.bootstrap() }
    }
}


/// 仅用于 CI/模拟器截图：通过启动参数 `-QLPreview <page>` 直接进入指定页面。
struct PreviewRootView: View {
    @EnvironmentObject var app: AppState
    let page: String
    @State private var chatTarget: ChatTarget?

    var body: some View {
        Group {
            switch page {
            case "contacts":
                RootView(initialTab: .contacts)
            case "search":
                RootView(initialTab: .search)
            case "settings":
                SettingsSheet()
            case "addfriend":
                AddFriendSheet()
            case "creategroup":
                CreateGroupSheet()
            case "chat-group", "chat-friend":
                TabView {
                    NavigationStack {
                        chatContent
                    }
                    .tabItem { Label("消息", systemImage: "bubble.left.and.bubble.right.fill") }
                    Color.clear
                        .tabItem { Label("联系人", systemImage: "person.2.fill") }
                    Color.clear
                        .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                }
                .tint(Theme.brand)
            default:
                RootView()
            }
        }
        .task {
            if page != "chat-group" && page != "chat-friend" && page != "settings" && page != "addfriend" && page != "creategroup" {
                return
            }
            await app.bootstrap()
            guard page == "chat-group" || page == "chat-friend" else { return }
            if page == "chat-group" {
                if chatTarget == nil {
                    let picked = app.groups.first(where: { $0.groupId == 839177932 })
                        ?? app.groups.first(where: { !($0.lastText ?? "").isEmpty })
                        ?? app.groups.first
                    if let g = picked {
                        chatTarget = app.target(for: .group(g.groupId))
                    }
                }
            } else {
                if chatTarget == nil {
                    let picked = app.friends.first(where: { $0.lastMessageAt != nil || $0.lastSeq != nil })
                        ?? app.friends.first
                    if let f = picked {
                        chatTarget = app.target(for: .friend(f.userId))
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var chatContent: some View {
        if let target = chatTarget {
            ChatView(target: target)
        } else {
            VStack(spacing: 10) {
                ProgressView()
                Text("加载会话…").font(.footnote).foregroundStyle(.secondary)
            }
            .navigationTitle(page == "chat-group" ? "群聊" : "私聊")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
