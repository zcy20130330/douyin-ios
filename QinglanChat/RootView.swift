import SwiftUI

enum AppTab: Hashable {
    case messages
    case contacts
    case search
}

struct RootView: View {
    @EnvironmentObject var app: AppState
    @State private var selectedTab: AppTab
    private let initialMoreCategory: SearchCategory?
    private let initialThreadTarget: ChatTarget?

    init(initialTab: AppTab = .messages,
         initialMoreCategory: SearchCategory? = nil,
         initialThreadTarget: ChatTarget? = nil) {
        _selectedTab = State(initialValue: initialTab)
        self.initialMoreCategory = initialMoreCategory
        self.initialThreadTarget = initialThreadTarget
    }

    var body: some View {
        Group {
            if #available(iOS 26.0, *) {
                TabView(selection: $selectedTab) {
                    Tab("消息", systemImage: "bubble.left.and.bubble.right.fill", value: AppTab.messages) {
                        MessagesView()
                    }
                    Tab("联系人", systemImage: "person.2.fill", value: AppTab.contacts) {
                        ContactsView()
                    }
                    Tab(value: AppTab.search, role: .search) {
                        SearchView(initialMoreCategory: initialMoreCategory, initialThreadTarget: initialThreadTarget)
                    }
                }
                .tint(Color.primary)
                .tabViewSearchActivation(.searchTabSelection)
            } else {
                TabView(selection: $selectedTab) {
                    MessagesView()
                        .tabItem { Label("消息", systemImage: "bubble.left.and.bubble.right.fill") }
                        .tag(AppTab.messages)
                    ContactsView()
                        .tabItem { Label("联系人", systemImage: "person.2.fill") }
                        .tag(AppTab.contacts)
                    SearchView(initialMoreCategory: initialMoreCategory, initialThreadTarget: initialThreadTarget)
                        .tabItem { Label("搜索", systemImage: "magnifyingglass") }
                        .tag(AppTab.search)
                }
                .tint(Color.primary)
            }
        }
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if app.chatVisibleCount == 0 {
                QLBottomBar(selectedTab: $selectedTab)
            }
        }
        .task { await app.bootstrap() }
    }
}

/// 固定底部标签栏：不随页面推入/返回滑动；进入聊天后隐藏，由聊天输入栏接管底部
struct QLBottomBar: View {
    @Binding var selectedTab: AppTab

    var body: some View {
        HStack(spacing: 2) {
            tabButton(.messages, title: "消息", icon: "bubble.left.and.bubble.right.fill")
            tabButton(.contacts, title: "联系人", icon: "person.2.fill")
            tabButton(.search, title: "搜索", icon: "magnifyingglass")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 6)
        .frame(maxWidth: 300)
        .contentShape(Capsule())
        .qlGlass(in: Capsule())
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 4)
        .ignoresSafeArea(.keyboard, edges: .bottom)
    }

    private func tabButton(_ tab: AppTab, title: String, icon: String) -> some View {
        let selected = selectedTab == tab
        return Button {
            selectedTab = tab
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.system(size: 19, weight: selected ? .semibold : .regular))
                    .frame(height: 23)
                Text(title)
                    .font(.system(size: 10.5, weight: selected ? .semibold : .regular))
            }
            .foregroundStyle(selected ? Color.primary : Color.secondary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 5)
            .background(
                Capsule().fill(selected ? Color.primary.opacity(0.10) : Color.clear)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .qlTapOnly()
        .accessibilityLabel(title)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}


/// 仅用于 CI/模拟器截图：通过启动参数 `-QLPreview <page>` 直接进入指定页面。
struct PreviewRootView: View {
    @EnvironmentObject var app: AppState
    let page: String
    @State private var chatTarget: ChatTarget?
    @State private var previewInitialMessageId: Int?
    @State private var previewMembers: [MemberItem] = ConversationInfoSheet.demoMembers
    @State private var previewNotices: [GroupNoticeItem] = []
    @State private var previewSearchThread: SearchMessageThread?

    var body: some View {
        Group {
            switch page {
            case "contacts":
                RootView(initialTab: .contacts)
            case "search":
                RootView(initialTab: .search)
            case "search-more-contacts":
                RootView(initialTab: .search, initialMoreCategory: .contacts)
            case "search-more-groups":
                RootView(initialTab: .search, initialMoreCategory: .groups)
            case "search-more-messages":
                RootView(initialTab: .search, initialMoreCategory: .messages)
            case "search-thread-detail":
                if let thread = previewSearchThread {
                    RootView(initialTab: .search, initialThreadTarget: thread.target)
                } else {
                    ProgressView("加载聊天记录…")
                }
            case "settings", "profile":
                ProfileView()
            case "astrabot-config":
                NavigationStack { AstrabotConfigPage() }
            case "astrabot-plugins":
                NavigationStack { AstrabotPluginsPage() }
            case "transfer-file":
                FileTransferSheet()
            case "group-manage", "friend-manage":
                if let target = chatTarget {
                    ConversationInfoSheet(target: target)
                } else {
                    ProgressView("加载会话…")
                }
            case "group-notice":
                if let g = app.groups.first {
                    NavigationStack {
                        GroupNoticePage(groupId: g.groupId, groupName: app.groupTitle(g),
                                        canPublish: true, notices: $previewNotices)
                    }
                } else {
                    ProgressView("加载群公告…")
                }
            case "group-essence":
                if let g = app.groups.first {
                    GroupEssenceSheet(groupId: g.groupId, groupName: app.groupTitle(g),
                                      canManage: true, myId: app.me?.userId)
                } else {
                    ProgressView("加载精华消息…")
                }
            case "group-admin":
                if let g = app.groups.first {
                    NavigationStack {
                        GroupAdminPage(groupId: g.groupId, groupName: app.groupTitle(g),
                                       members: $previewMembers, isOwner: true)
                    }
                } else {
                    ProgressView("加载群管理…")
                }
            case "group-join-requests":
                NavigationStack {
                    GroupJoinRequestsPage(groupId: 612812383, groupName: "鼬子树")
                }
            case "friend-requests":
                NavigationStack {
                    FriendRequestsPage()
                }
            case "chat-group", "chat-friend", "chat-menu", "chat-menu-group", "chat-menu-member", "chat-menu-admin", "chat-locate":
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
                .tint(Color.primary)
            default:
                RootView()
            }
        }
        .task {
            let needBootstrap = ["chat-group", "chat-friend", "chat-locate", "chat-menu", "chat-menu-group", "chat-menu-member", "chat-menu-admin", "group-manage", "friend-manage", "group-notice", "group-essence", "group-admin", "group-join-requests", "friend-requests", "settings", "profile", "transfer-file", "astrabot-config", "astrabot-plugins", "search-more-contacts", "search-more-groups", "search-more-messages", "search-thread-detail"].contains(page)
            if !needBootstrap { return }
            await app.bootstrap()
            if page == "search-thread-detail", previewSearchThread == nil {
                let results = SearchResults(app: app, query: "晚")
                previewSearchThread = results.threads.first
            }
            let needTarget = ["chat-group", "chat-friend", "chat-locate", "chat-menu", "chat-menu-group", "chat-menu-member", "chat-menu-admin", "group-manage", "friend-manage"].contains(page)
            guard needTarget else { return }
            if chatTarget == nil {
                if page == "chat-locate" {
                    let gid: Int64 = 612812383
                    // 定位到「晚风」较早的一条命中消息，验证进入后滚动到该消息并高亮
                    if let hit = app.messages(for: .group(gid)).first(where: { ($0.text ?? "").contains("群文件里有整合包") }) {
                        previewInitialMessageId = hit.id
                    }
                    if let g = app.groups.first(where: { $0.groupId == gid }) ?? app.groups.first {
                        chatTarget = app.target(for: .group(g.groupId))
                    }
                } else if page == "chat-group" || page == "group-manage" || page == "chat-menu-group" || page == "chat-menu-member" || page == "chat-menu-admin" {
                    let picked = app.groups.first(where: { !($0.lastText ?? "").isEmpty }) ?? app.groups.first
                    if let g = picked {
                        chatTarget = app.target(for: .group(g.groupId))
                    }
                } else {
                    let picked = app.friends.first(where: { $0.lastMessageAt != nil || $0.lastSeq != nil }) ?? app.friends.first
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
            ChatView(target: target, initialMessageId: previewInitialMessageId)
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
