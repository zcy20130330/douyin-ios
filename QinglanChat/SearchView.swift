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

enum SearchHeaderStyle {
    /// 分组标题与“更多”统一使用的深一点的次要文字色，提升可读性
    static let color = Color(.label).opacity(0.68)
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

// MARK: - 搜索页

/// 搜索页进入聊天页时携带可选的消息定位 id（聊天记录命中消息）
struct ChatOpenRoute: Hashable {
    let target: ChatTarget
    let initialMessageId: Int?
}

struct SearchView: View {
    @EnvironmentObject var app: AppState
    @State private var query = UserDefaults.standard.string(forKey: "QLPreviewQuery") ?? ""
    @State private var moreCategory: SearchCategory?
    @State private var threadTarget: ChatTarget?
    @State private var keyboardHeight: CGFloat = 0

    init(initialMoreCategory: SearchCategory? = nil, initialThreadTarget: ChatTarget? = nil) {
        _moreCategory = State(initialValue: initialMoreCategory)
        _threadTarget = State(initialValue: initialThreadTarget)
    }

    private var isSubpage: Bool {
        moreCategory != nil || threadTarget != nil
    }

    private func goBack() {
        if threadTarget != nil {
            threadTarget = nil
        } else {
            moreCategory = nil
        }
    }

    var body: some View {
        let results = SearchResults(app: app, query: query)
        NavigationStack {
            Group {
                if isSubpage {
                    VStack(spacing: 0) {
                        HStack {
                            Button(action: goBack) {
                                Image(systemName: "chevron.left")
                                    .font(.system(size: 17, weight: .semibold))
                                    .foregroundStyle(Color.primary)
                                    .frame(width: 42, height: 42)
                                    .contentShape(Circle())
                                    .qlGlass(in: Circle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("返回")
                            Spacer()
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 2)
                        .padding(.bottom, 4)

                        if let target = threadTarget {
                            SearchThreadDetailList(target: target, query: query, keyboardHeight: keyboardHeight)
                        } else if let category = moreCategory {
                            SearchCategoryResultsList(category: category, query: query, keyboardHeight: keyboardHeight)
                        }
                    }
                } else {
                    mainResults(results)
                }
            }
            .ignoresSafeArea(.keyboard, edges: .bottom)
            .toolbar(.hidden, for: .tabBar)
            .navigationTitle("搜索")
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "搜索聊天记录、用户和群")
            .navigationDestination(for: ChatTarget.self) { target in
                ChatView(target: target)
            }
            .navigationDestination(for: ChatOpenRoute.self) { route in
                ChatView(target: route.target, initialMessageId: route.initialMessageId)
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
            withAnimation(.easeOut(duration: 0.22)) { keyboardHeight = 0 }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
            guard let frame = (note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? NSValue)?.cgRectValue else { return }
            let screenH = UIScreen.main.bounds.height
            let height = max(0, screenH - frame.minY)
            let value: CGFloat = height > 60 ? height : 0
            if abs(value - keyboardHeight) > 0.5 {
                withAnimation(.easeOut(duration: 0.22)) { keyboardHeight = value }
            }
        }
    }

    @ViewBuilder
    private func mainResults(_ results: SearchResults) -> some View {
        if results.query.isEmpty {
            ContentUnavailableView("搜索", systemImage: "magnifyingglass", description: Text("搜索聊天记录、联系人和群聊"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
                .offset(y: keyboardHeight > 0 ? -56 : 0)
                .animation(.easeOut(duration: 0.22), value: keyboardHeight > 0)
        } else if results.friends.isEmpty && results.groups.isEmpty && results.threads.isEmpty {
            ContentUnavailableView("没有找到结果", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Theme.bg)
                .offset(y: keyboardHeight > 0 ? -56 : 0)
                .animation(.easeOut(duration: 0.22), value: keyboardHeight > 0)
        } else {
            List {
                if !results.friends.isEmpty {
                    Section {
                        ForEach(results.friends) { f in
                            NavigationLink(value: app.target(for: .friend(f.userId))) {
                                SearchContactRow(friend: f, query: results.query)
                            }
                        }
                    } header: {
                        SearchSectionHeader(category: .contacts) { moreCategory = .contacts }
                    }
                }

                if !results.groups.isEmpty {
                    Section {
                        ForEach(results.groups) { hit in
                            NavigationLink(value: app.target(for: .group(hit.group.groupId))) {
                                SearchGroupHitRow(hit: hit, query: results.query)
                            }
                        }
                    } header: {
                        SearchSectionHeader(category: .groups) { moreCategory = .groups }
                    }
                }

                if !results.threads.isEmpty {
                    Section {
                        ForEach(results.threads) { thread in
                            NavigationLink(value: ChatOpenRoute(target: thread.target,
                                                               initialMessageId: thread.messages.first?.id)) {
                                SearchThreadRow(thread: thread, query: results.query)
                            }
                        }
                    } header: {
                        SearchSectionHeader(category: .messages) { moreCategory = .messages }
                    }
                }

                if keyboardHeight > 0 {
                    Section {
                        Color.clear
                            .frame(height: max(0, keyboardHeight - 16))
                            .listRowBackground(Color.clear)
                            .listRowSeparator(.hidden)
                            .listRowInsets(EdgeInsets())
                    }
                }
            }
            .listStyle(.insetGrouped)
            .refreshable { await app.refreshSearchIndex(showError: true) }
        }
    }
}

// MARK: - 分组标题与结果行

struct SearchSectionHeader: View {
    let category: SearchCategory
    let onMore: () -> Void

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: category.title)
                .font(.footnote)
                .foregroundStyle(SearchHeaderStyle.color)
            Spacer(minLength: 8)
            Button(action: onMore) {
                Text("更多")
                    .font(.footnote)
                    .foregroundStyle(SearchHeaderStyle.color)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("更多\(category.title)")
        }
        .textCase(nil)
    }
}

struct SearchContactRow: View {
    let friend: FriendItem
    let query: String

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: friend.avatar, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                searchHighlightedText(friend.displayName, query: query)
                    .font(.body)
                    .lineLimit(1)
                Text("来自分组：我的好友")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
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
            AvatarView(urlString: hit.group.avatar, size: 44, isGroup: true)
            VStack(alignment: .leading, spacing: 2) {
                titleText
                    .font(.body)
                    .lineLimit(1)
                subtitleText
                    .font(.subheadline)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

struct SearchThreadRow: View {
    let thread: SearchMessageThread
    let query: String

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: thread.target.avatar, size: 44, isGroup: thread.target.isGroup)
            VStack(alignment: .leading, spacing: 2) {
                searchHighlightedText(thread.target.title, query: query)
                    .font(.body)
                    .lineLimit(1)
                Text(verbatim: "\(thread.messages.count)条相关聊天记录")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - “更多”分类页（与主搜索共用同一个搜索框）

struct SearchCategoryResultsList: View {
    @EnvironmentObject var app: AppState
    let category: SearchCategory
    let query: String
    var keyboardHeight: CGFloat = 0

    var body: some View {
        let results = SearchResults(app: app, query: query)
        List {
            Section {
                switch category {
                case .contacts:
                    ForEach(results.friends) { f in
                        NavigationLink(value: app.target(for: .friend(f.userId))) {
                            SearchContactRow(friend: f, query: results.query)
                        }
                    }
                case .groups:
                    ForEach(results.groups) { hit in
                        NavigationLink(value: app.target(for: .group(hit.group.groupId))) {
                            SearchGroupHitRow(hit: hit, query: results.query)
                        }
                    }
                case .messages:
                    ForEach(results.threads) { thread in
                        NavigationLink(value: ChatOpenRoute(target: thread.target,
                                                           initialMessageId: thread.messages.first?.id)) {
                            SearchThreadRow(thread: thread, query: results.query)
                        }
                    }
                }
            } header: {
                Text(verbatim: category.title)
                    .font(.footnote)
                    .foregroundStyle(SearchHeaderStyle.color)
                    .textCase(nil)
            }
            if keyboardHeight > 0 {
                Section {
                    Color.clear
                        .frame(height: max(0, keyboardHeight - 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if results.query.isEmpty {
                ContentUnavailableView("搜索", systemImage: "magnifyingglass", description: Text("输入关键词开始搜索"))
                    .offset(y: keyboardHeight > 0 ? -56 : 0)
                    .animation(.easeOut(duration: 0.22), value: keyboardHeight > 0)
            } else if isEmpty(results) {
                ContentUnavailableView("没有找到结果", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                    .offset(y: keyboardHeight > 0 ? -56 : 0)
                    .animation(.easeOut(duration: 0.22), value: keyboardHeight > 0)
            }
        }
        .refreshable { await app.refreshSearchIndex(showError: true) }
    }

    private func isEmpty(_ results: SearchResults) -> Bool {
        switch category {
        case .contacts: return results.friends.isEmpty
        case .groups: return results.groups.isEmpty
        case .messages: return results.threads.isEmpty
        }
    }
}

// MARK: - 相关聊天记录页（与主搜索共用同一个搜索框）

struct SearchThreadDetailList: View {
    @EnvironmentObject var app: AppState
    let target: ChatTarget
    let query: String
    var keyboardHeight: CGFloat = 0

    var body: some View {
        let results = SearchResults(app: app, query: query)
        let thread = results.threads.first(where: { $0.target.key == target.key })
        List {
            Section {
                NavigationLink(value: ChatOpenRoute(target: target, initialMessageId: nil)) {
                    SearchThreadDetailHeader(target: target, query: query)
                }
            }

            Section {
                ForEach(thread?.messages ?? []) { msg in
                    NavigationLink(value: ChatOpenRoute(target: target, initialMessageId: msg.id)) {
                        SearchMessageHitRow(message: msg, fallbackAvatar: target.avatar, query: results.query)
                    }
                }
            } header: {
                Text("相关聊天记录")
                    .font(.footnote)
                    .foregroundStyle(SearchHeaderStyle.color)
            }
            if keyboardHeight > 0 {
                Section {
                    Color.clear
                        .frame(height: max(0, keyboardHeight - 16))
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets())
                }
            }
        }
        .listStyle(.insetGrouped)
        .overlay {
            if (thread?.messages.isEmpty ?? true) {
                ContentUnavailableView("没有找到相关聊天记录", systemImage: "magnifyingglass", description: Text("换个关键词试试"))
                    .offset(y: keyboardHeight > 0 ? -56 : 0)
                    .animation(.easeOut(duration: 0.22), value: keyboardHeight > 0)
            }
        }
        .refreshable { await app.refreshSearchIndex(showError: true) }
    }
}

struct SearchThreadDetailHeader: View {
    let target: ChatTarget
    let query: String
    @EnvironmentObject private var app: AppState

    private var memberCount: Int? {
        guard case .group(let gid) = target.key else { return nil }
        return app.groups.first(where: { $0.groupId == gid })?.memberCount
    }

    private var titleText: Text {
        let base = searchHighlightedText(target.title, query: query)
        if let n = memberCount {
            return base + Text(verbatim: "(\(n)人)").foregroundColor(.secondary)
        }
        return base
    }

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: target.avatar, size: 44, isGroup: target.isGroup)
            titleText
                .font(.body)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
    }
}

struct SearchMessageHitRow: View {
    let message: ChatMessage
    let fallbackAvatar: String?
    let query: String
    @EnvironmentObject private var app: AppState

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            AvatarView(urlString: message.sender?.avatar ?? fallbackAvatar, size: 40)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(verbatim: message.sender?.displayName ?? "未知")
                        .font(.body)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(TimeFmt.chat(message.time))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                searchHighlightedText(app.displayText(for: message), query: query, base: .secondary)
                    .font(.subheadline)
                    .lineLimit(2)
            }
        }
    }
}