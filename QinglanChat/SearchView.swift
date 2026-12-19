import SwiftUI
import UIKit

private enum WindowChrome {
    private static func isWhite(_ c: UIColor?, traits: UITraitCollection) -> Bool {
        guard let c else { return false }
        let r = c.resolvedColor(with: traits)
        var rr: CGFloat = 0, gg: CGFloat = 0, bb: CGFloat = 0, aa: CGFloat = 0
        if r.getRed(&rr, green: &gg, blue: &bb, alpha: &aa) {
            return aa > 0.5 && rr > 0.88 && gg > 0.88 && bb > 0.88
        }
        var w: CGFloat = 0
        if r.getWhite(&w, alpha: &aa) { return aa > 0.5 && w > 0.88 }
        return false
    }

    private static func isWhiteLayer(_ v: UIView, traits: UITraitCollection) -> Bool {
        guard let cg = v.layer.backgroundColor else { return false }
        return isWhite(UIColor(cgColor: cg), traits: traits)
    }

    static func paint(_ color: UIColor) {
        DispatchQueue.main.async {
            let screen = UIScreen.main.bounds
            for scene in UIApplication.shared.connectedScenes {
                guard let ws = scene as? UIWindowScene else { continue }
                for window in ws.windows {
                    let traits = window.traitCollection
                    if window.windowLevel == .normal {
                        window.backgroundColor = color
                        guard let root = window.rootViewController?.view else { continue }
                        root.backgroundColor = color
                        func walkApp(_ view: UIView, depth: Int) {
                            guard depth <= 10, !view.isHidden, view.alpha > 0.01 else { return }
                            let large = view.bounds.width >= screen.width * 0.85 && view.bounds.height >= screen.height * 0.3
                            if large && (isWhite(view.backgroundColor, traits: traits) || isWhiteLayer(view, traits: traits)) {
                                view.backgroundColor = color
                            }
                            for sub in view.subviews { walkApp(sub, depth: depth + 1) }
                        }
                        for sub in root.subviews { walkApp(sub, depth: 1) }
                    } else {
                        guard let root = window.rootViewController?.view else { continue }
                        func walkKeyboard(_ view: UIView, depth: Int) {
                            guard depth <= 14, !view.isHidden, view.alpha > 0.01 else { return }
                            let f = view.convert(view.bounds, to: nil)
                            let inBottom = f.minY >= screen.height * 0.45 && f.maxY <= screen.height + 2
                            let large = f.width >= screen.width * 0.8 && f.height >= 80
                            if inBottom && large && (isWhite(view.backgroundColor, traits: traits) || isWhiteLayer(view, traits: traits)) {
                                view.backgroundColor = color
                            }
                            for sub in view.subviews { walkKeyboard(sub, depth: depth + 1) }
                        }
                        walkKeyboard(root, depth: 0)
                    }
                }
            }
        }
    }

    static func paintWithDelays(_ color: UIColor) {
        paint(color)
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { paint(color) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { paint(color) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { paint(color) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.1) { paint(color) }
    }
}

// MARK: - 搜索结果

enum SearchCategory: String, Hashable {
    case contacts = "联系人"
    case groups = "群聊"
    case messages = "聊天记录"

    var title: String { rawValue }
}

struct SearchMoreRoute: Hashable {
    let category: SearchCategory
    let query: String
}

struct SearchGroupHit: Identifiable {
    let group: GroupItem
    let memberNames: [String]
    var id: Int64 { group.groupId }
}

struct SearchMessageThread: Identifiable {
    let target: ChatTarget
    let messages: [ChatMessage]
    let latestTime: Int

    var id: String {
        switch target.key {
        case .group(let id): return "g-\(id)"
        case .friend(let id): return "f-\(id)"
        }
    }
}

@MainActor
struct SearchResults {
    let query: String
    let friends: [FriendItem]
    let groups: [SearchGroupHit]
    let threads: [SearchMessageThread]

    init(app: AppState, query rawQuery: String) {
        let trimmed = rawQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let q = trimmed.lowercased()
        self.query = trimmed
        guard !q.isEmpty else {
            self.friends = []
            self.groups = []
            self.threads = []
            return
        }

        self.friends = app.friends.filter { f in
            let fields = [f.displayName, f.nickname ?? "", f.remark ?? "", String(f.userId)]
            return fields.contains { Self.matches($0, q) }
        }

        let filteredMessages = app.searchMessages.filter { msg in
            Self.matches(msg.text ?? "", q) || Self.matches(msg.sender?.displayName ?? "", q)
        }
        let sortedMessages = filteredMessages.sorted { ($0.time ?? 0) > ($1.time ?? 0) }

        // 群聊除了群名/备注/群号，也支持按群成员昵称命中（如搜索 Liam 找到 Liam 所在的群）
        var memberNamesByGroup: [Int64: [String]] = [:]
        for msg in sortedMessages {
            guard let gid = msg.groupId, let sender = msg.sender?.displayName, Self.matches(sender, q) else { continue }
            if !(memberNamesByGroup[gid] ?? []).contains(sender) {
                memberNamesByGroup[gid, default: []].append(sender)
            }
        }

        self.groups = app.groups.compactMap { g in
            let fields = [app.groupTitle(g), g.groupName ?? "", g.remark ?? "", app.groupRemarkValue(groupId: g.groupId), String(g.groupId)]
            let matchedMembers = memberNamesByGroup[g.groupId] ?? []
            guard fields.contains(where: { Self.matches($0, q) }) || !matchedMembers.isEmpty else { return nil }
            return SearchGroupHit(group: g, memberNames: matchedMembers)
        }

        // 聊天记录按会话聚合，展示“N 条相关聊天记录”
        var grouped: [ConversationKey: [ChatMessage]] = [:]
        for msg in sortedMessages {
            grouped[app.target(for: msg).key, default: []].append(msg)
        }
        self.threads = grouped.compactMap { (key, msgs) -> SearchMessageThread? in
            guard let first = msgs.first else { return nil }
            return SearchMessageThread(target: app.target(for: first), messages: msgs, latestTime: first.time ?? 0)
        }.sorted { $0.latestTime > $1.latestTime }
    }

    static func matches(_ text: String, _ lowerQuery: String) -> Bool {
        !lowerQuery.isEmpty && text.lowercased().contains(lowerQuery)
    }
}

/// 把命中的关键词标成系统蓝，其余保持主色/次要色
func searchHighlightedText(_ text: String, query: String, base: Color = .primary, highlight: Color = Theme.brand) -> Text {
    let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
    guard !q.isEmpty else { return Text(text).foregroundColor(base) }
    var result = Text("")
    var cursor = text.startIndex
    while cursor < text.endIndex,
          let range = text.range(of: q, options: [.caseInsensitive, .diacriticInsensitive], range: cursor..<text.endIndex) {
        if cursor < range.lowerBound {
            result = result + Text(String(text[cursor..<range.lowerBound])).foregroundColor(base)
        }
        result = result + Text(String(text[range.lowerBound..<range.upperBound])).foregroundColor(highlight)
        cursor = range.upperBound
    }
    if cursor < text.endIndex {
        result = result + Text(String(text[cursor...])).foregroundColor(base)
    }
    return result
}

private extension View {
    func searchResultRow() -> some View {
        self
            .listRowInsets(EdgeInsets(top: 7, leading: 16, bottom: 7, trailing: 16))
            .listRowSeparator(.hidden)
            .listRowBackground(Color(.systemBackground))
    }
}

// MARK: - 搜索页

struct SearchView: View {
    @EnvironmentObject var app: AppState
    @State private var query = UserDefaults.standard.string(forKey: "QLPreviewQuery") ?? ""

    var body: some View {
        let results = SearchResults(app: app, query: query)
        NavigationStack {
            Group {
                if results.query.isEmpty {
                    ContentUnavailableView("搜索", systemImage: "magnifyingglass", description: Text("搜索聊天记录、联系人和群聊"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.bg)
                } else if results.friends.isEmpty && results.groups.isEmpty && results.threads.isEmpty {
                    ContentUnavailableView("没有找到结果", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Theme.bg)
                } else {
                    List {
                        if !results.friends.isEmpty {
                            Section {
                                ForEach(results.friends) { f in
                                    NavigationLink(value: app.target(for: .friend(f.userId))) {
                                        SearchContactRow(friend: f, query: results.query)
                                    }
                                    .searchResultRow()
                                }
                            } header: {
                                SearchSectionHeader(category: .contacts, query: results.query)
                            }
                            .textCase(nil)
                        }

                        if !results.groups.isEmpty {
                            Section {
                                ForEach(results.groups) { hit in
                                    NavigationLink(value: app.target(for: .group(hit.group.groupId))) {
                                        SearchGroupHitRow(hit: hit, query: results.query)
                                    }
                                    .searchResultRow()
                                }
                            } header: {
                                SearchSectionHeader(category: .groups, query: results.query)
                            }
                            .textCase(nil)
                        }

                        if !results.threads.isEmpty {
                            Section {
                                ForEach(results.threads) { thread in
                                    NavigationLink(value: thread.target) {
                                        SearchThreadRow(thread: thread, query: results.query)
                                    }
                                    .searchResultRow()
                                }
                            } header: {
                                SearchSectionHeader(category: .messages, query: results.query)
                            }
                            .textCase(nil)
                        }
                    }
                    .listStyle(.plain)
                    .environment(\.defaultMinListRowHeight, 0)
                    .scrollContentBackground(.hidden)
                    .background(Theme.bg)
                    .refreshable { await app.refreshSearchIndex(showError: true) }
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .navigationTitle("搜索")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索聊天记录、用户和群")
            .navigationDestination(for: SearchMoreRoute.self) { route in
                SearchMoreView(route: route)
            }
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
        .onAppear { WindowChrome.paintWithDelays(.systemGroupedBackground) }
        .onDisappear { WindowChrome.paintWithDelays(.systemBackground) }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillShowNotification)) { _ in
            WindowChrome.paintWithDelays(.systemGroupedBackground)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardDidShowNotification)) { _ in
            WindowChrome.paintWithDelays(.systemGroupedBackground)
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillHideNotification)) { _ in
            WindowChrome.paintWithDelays(.systemBackground)
        }
    }
}

// MARK: - 分组标题与结果行

struct SearchSectionHeader: View {
    let category: SearchCategory
    let query: String

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(verbatim: category.title)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer(minLength: 8)
            NavigationLink(value: SearchMoreRoute(category: category, query: query)) {
                HStack(spacing: 2) {
                    Text("更多")
                    Image(systemName: "chevron.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .font(.system(size: 14))
                .foregroundStyle(.secondary)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .fixedSize()
            .accessibilityLabel("更多\(category.title)")
        }
        .textCase(nil)
        .padding(.top, 8)
        .padding(.bottom, 2)
    }
}

struct SearchContactRow: View {
    let friend: FriendItem
    let query: String

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: friend.avatar, size: 48)
            VStack(alignment: .leading, spacing: 3) {
                searchHighlightedText(friend.displayName, query: query)
                    .font(.system(size: 17, weight: .regular))
                    .lineLimit(1)
                Text("来自分组：我的好友")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
        .contentShape(Rectangle())
    }
}

struct SearchGroupHitRow: View {
    let hit: SearchGroupHit
    let query: String
    @EnvironmentObject private var app: AppState

    private var titleText: Text {
        let base = searchHighlightedText(app.groupTitle(hit.group), query: query)
        if let n = hit.group.memberCount {
            return base + Text(verbatim: " (\(n)人)").foregroundColor(.secondary)
        }
        return base
    }

    private var subtitleText: Text {
        if hit.memberNames.isEmpty {
            return Text(verbatim: "群号 \(hit.group.groupId)").foregroundColor(.secondary)
        }
        return Text(verbatim: "包含：").foregroundColor(.secondary)
            + searchHighlightedText(hit.memberNames.joined(separator: "、"), query: query, base: .secondary)
    }

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: hit.group.avatar, size: 48, isGroup: true)
            VStack(alignment: .leading, spacing: 3) {
                titleText
                    .font(.system(size: 17, weight: .regular))
                    .lineLimit(1)
                subtitleText
                    .font(.system(size: 14))
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
        .contentShape(Rectangle())
    }
}

struct SearchThreadRow: View {
    let thread: SearchMessageThread
    let query: String

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: thread.target.avatar, size: 48, isGroup: thread.target.isGroup)
            VStack(alignment: .leading, spacing: 3) {
                searchHighlightedText(thread.target.title, query: query)
                    .font(.system(size: 17, weight: .regular))
                    .lineLimit(1)
                Text(verbatim: "\(thread.messages.count)条相关聊天记录")
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 1)
        .contentShape(Rectangle())
    }
}

// MARK: - “更多”分类页

struct SearchMoreView: View {
    @EnvironmentObject var app: AppState
    let route: SearchMoreRoute

    var body: some View {
        let results = SearchResults(app: app, query: route.query)
        List {
            switch route.category {
            case .contacts:
                ForEach(results.friends) { f in
                    NavigationLink(value: app.target(for: .friend(f.userId))) {
                        SearchContactRow(friend: f, query: results.query)
                    }
                    .searchResultRow()
                }
            case .groups:
                ForEach(results.groups) { hit in
                    NavigationLink(value: app.target(for: .group(hit.group.groupId))) {
                        SearchGroupHitRow(hit: hit, query: results.query)
                    }
                    .searchResultRow()
                }
            case .messages:
                ForEach(results.threads) { thread in
                    NavigationLink(value: thread.target) {
                        SearchThreadRow(thread: thread, query: results.query)
                    }
                    .searchResultRow()
                }
            }
        }
        .listStyle(.plain)
        .environment(\.defaultMinListRowHeight, 0)
        .scrollContentBackground(.hidden)
        .background(Theme.bg)
        .overlay {
            if isEmpty(results) {
                ContentUnavailableView("没有找到结果", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
            }
        }
        .navigationTitle(route.category.title)
        .navigationBarTitleDisplayMode(.inline)
        .chevronBackButton()
        .refreshable { await app.refreshSearchIndex(showError: true) }
    }

    private func isEmpty(_ results: SearchResults) -> Bool {
        switch route.category {
        case .contacts: return results.friends.isEmpty
        case .groups: return results.groups.isEmpty
        case .messages: return results.threads.isEmpty
        }
    }
}