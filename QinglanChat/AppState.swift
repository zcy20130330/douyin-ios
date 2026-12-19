import Foundation
import SwiftUI

@MainActor
final class AppState: ObservableObject {
    @Published var me: MeData?
    @Published var groups: [GroupItem] = []
    @Published var friends: [FriendItem] = []
    @Published var messagesByConversation: [ConversationKey: [ChatMessage]] = [:]
    @Published var hasMoreOlder: [ConversationKey: Bool] = [:]
    @Published var latestSeq: Int = 0
    @Published var loading = false
    @Published var bannerError: String?
    @Published var searchMessages: [ChatMessage] = []
    @Published var isLoadingSearch = false
    @Published var socketConnected = false
    @Published var socketError: String?
    @Published var starredMessageIds: Set<Int> = []
    @Published var hiddenMessageIds: Set<Int> = []
    @Published var messageReactions: [Int: String] = [:]
    @Published var pinnedConversationKeys: Set<String> = []
    @Published var mutedConversationKeys: Set<String> = []
    @Published var groupRemarks: [String: String] = [:]
    @Published var groupRoles: [Int64: String] = [:]
    /// 每个群已加载的成员角色：groupId -> userId -> owner/admin/member
    @Published var groupMemberRoles: [Int64: [Int64: String]] = [:]
    @Published var demoNotices: [GroupNoticeItem] = []
    @Published var demoEssenceMessageIds: Set<Int64> = []

    let settings = SettingsStore.shared
    let api = APIClient.shared
    let socket = ChatSocket()

    private var hasBootstrapped = false

    init() {
        let ud = UserDefaults.standard
        if let arr = ud.array(forKey: "ql_starred_msg_ids") as? [Int] { starredMessageIds = Set(arr) }
        if let arr = ud.array(forKey: "ql_hidden_msg_ids") as? [Int] { hiddenMessageIds = Set(arr) }
        if let dict = ud.dictionary(forKey: "ql_message_reactions") as? [String: String] {
            var out: [Int: String] = [:]
            for (k, v) in dict { if let id = Int(k) { out[id] = v } }
            messageReactions = out
        }
        if let arr = ud.array(forKey: "ql_pinned_convs") as? [String] { pinnedConversationKeys = Set(arr) }
        if let arr = ud.array(forKey: "ql_muted_convs") as? [String] { mutedConversationKeys = Set(arr) }
        if let dict = ud.dictionary(forKey: "ql_group_remarks") as? [String: String] { groupRemarks = dict }
        setupSocket()
    }

    // MARK: - 群备注（本地保存，类似 QQ 的群备注）

    func groupRemarkValue(groupId: Int64) -> String {
        if let local = groupRemarks[String(groupId)]?.trimmingCharacters(in: .whitespacesAndNewlines), !local.isEmpty {
            return local
        }
        if let g = groups.first(where: { $0.groupId == groupId }),
           let r = g.remark?.trimmingCharacters(in: .whitespacesAndNewlines), !r.isEmpty {
            return r
        }
        return ""
    }

    func groupTitle(_ g: GroupItem) -> String {
        if let local = groupRemarks[String(g.groupId)]?.trimmingCharacters(in: .whitespacesAndNewlines), !local.isEmpty {
            return local
        }
        return g.displayName
    }

    func setGroupRemark(groupId: Int64, remark: String) {
        let t = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty {
            groupRemarks.removeValue(forKey: String(groupId))
        } else {
            groupRemarks[String(groupId)] = t
        }
        UserDefaults.standard.set(groupRemarks, forKey: "ql_group_remarks")
    }

    func ensureGroupRole(groupId: Int64) async {
        if groupRoles[groupId] != nil && groupMemberRoles[groupId] != nil { return }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            groupRoles[groupId] = "admin"
            groupMemberRoles[groupId] = [
                193415929: "owner",
                2681167798: "admin",
                921400473: "admin",
                473204883: "member",
                1848307616: "member",
                3136560962: "member",
                3319085316: "member",
                2655084355: "member",
                2487991427: "member"
            ]
            return
        }
        do {
            let data = try await api.groupMembers(groupId: groupId)
            var map: [Int64: String] = [:]
            for m in data.members { map[m.userId] = m.role ?? "member" }
            groupMemberRoles[groupId] = map
            if let uid = selfUserId ?? me?.userId {
                if let role = map[uid] {
                    groupRoles[groupId] = role
                } else if let m = data.members.first(where: { $0.userId == uid }) {
                    groupRoles[groupId] = m.role ?? "member"
                }
            }
        } catch {
            // 忽略：菜单里的管理操作会在拿到角色前保持隐藏
        }
    }

    func isGroupAdmin(groupId: Int64) -> Bool {
        let role = groupRoles[groupId] ?? "member"
        return role == "owner" || role == "admin"
    }

    func groupMemberRole(groupId: Int64, userId: Int64?) -> String? {
        guard let userId else { return nil }
        return groupMemberRoles[groupId]?[userId]
    }

    private func persistStars() {
        UserDefaults.standard.set(Array(starredMessageIds), forKey: "ql_starred_msg_ids")
    }

    private func persistHidden() {
        UserDefaults.standard.set(Array(hiddenMessageIds), forKey: "ql_hidden_msg_ids")
    }

    private func persistReactions() {
        var out: [String: String] = [:]
        for (k, v) in messageReactions { out[String(k)] = v }
        UserDefaults.standard.set(out, forKey: "ql_message_reactions")
    }

    func toggleStar(_ msg: ChatMessage) {
        if starredMessageIds.contains(msg.id) {
            starredMessageIds.remove(msg.id)
        } else {
            starredMessageIds.insert(msg.id)
        }
        persistStars()
    }

    func toggleReaction(_ msg: ChatMessage, emoji: String) {
        if messageReactions[msg.id] == emoji {
            messageReactions.removeValue(forKey: msg.id)
        } else {
            messageReactions[msg.id] = emoji
        }
        persistReactions()
    }

    func deleteMessage(_ msg: ChatMessage, in key: ConversationKey) {
        if msg.isMine, msg.messageId != nil {
            recall(msg, in: key)
            return
        }
        hiddenMessageIds.insert(msg.id)
        persistHidden()
        if var list = messagesByConversation[key] {
            list.removeAll { $0.id == msg.id }
            messagesByConversation[key] = list
        }
        searchMessages.removeAll { $0.id == msg.id }
    }

    nonisolated static func keyString(_ key: ConversationKey) -> String {
        switch key {
        case .group(let id): return "g-\(id)"
        case .friend(let id): return "f-\(id)"
        }
    }

    func isPinned(_ key: ConversationKey) -> Bool { pinnedConversationKeys.contains(Self.keyString(key)) }
    func isMuted(_ key: ConversationKey) -> Bool { mutedConversationKeys.contains(Self.keyString(key)) }

    func togglePin(_ key: ConversationKey) {
        let k = Self.keyString(key)
        if pinnedConversationKeys.contains(k) { pinnedConversationKeys.remove(k) } else { pinnedConversationKeys.insert(k) }
        UserDefaults.standard.set(Array(pinnedConversationKeys), forKey: "ql_pinned_convs")
    }

    func toggleMute(_ key: ConversationKey) {
        let k = Self.keyString(key)
        if mutedConversationKeys.contains(k) { mutedConversationKeys.remove(k) } else { mutedConversationKeys.insert(k) }
        UserDefaults.standard.set(Array(mutedConversationKeys), forKey: "ql_muted_convs")
    }

    // MARK: - 群管理动作（经 212 relay 调用 OneBot）

    func kickGroupMember(groupId: Int64, userId: Int64) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_kick", params: [
            "group_id": groupId,
            "user_id": userId,
            "reject_add_request": false
        ])
    }

    func leaveGroup(groupId: Int64) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            groups.removeAll { $0.groupId == groupId }
            return
        }
        try await api.relayAction("set_group_leave", params: ["group_id": groupId])
        groups.removeAll { $0.groupId == groupId }
    }

    func setGroupCard(groupId: Int64, userId: Int64, card: String) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_card", params: [
            "group_id": groupId,
            "user_id": userId,
            "card": card
        ])
    }

    func renameGroup(groupId: Int64, newName: String) async throws {
        let t = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw APIError.server("群名称不能为空") }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
        } else {
            try await api.relayAction("set_group_name", params: ["group_id": groupId, "group_name": t])
        }
        if let idx = groups.firstIndex(where: { $0.groupId == groupId }) {
            groups[idx].groupName = t
        }
    }

    func setGroupWholeBan(groupId: Int64, enable: Bool) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_whole_ban", params: ["group_id": groupId, "enable": enable])
    }

    func setGroupBan(groupId: Int64, userId: Int64, duration: Int) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_ban", params: [
            "group_id": groupId,
            "user_id": userId,
            "duration": duration
        ])
    }

    func setGroupAdmin(groupId: Int64, userId: Int64, enable: Bool) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_admin", params: [
            "group_id": groupId,
            "user_id": userId,
            "enable": enable
        ])
    }

    func setGroupSpecialTitle(groupId: Int64, userId: Int64, title: String) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            return
        }
        try await api.relayAction("set_group_special_title", params: [
            "group_id": groupId,
            "user_id": userId,
            "special_title": title,
            "duration": -1
        ])
    }

    func publishGroupNotice(groupId: Int64, content: String) async throws {
        let t = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { throw APIError.server("公告内容不能为空") }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 260_000_000)
            let item = GroupNoticeItem(id: UUID().uuidString, senderId: selfUserId,
                                       publishTime: Int(Date().timeIntervalSince1970),
                                       text: t, imageURLs: [])
            demoNotices.insert(item, at: 0)
            return
        }
        try await api.relayAction("_send_group_notice", params: ["group_id": groupId, "content": t])
    }

    // MARK: - 群详情 / 群公告 / 精华消息读取

    private func jsonInt64(_ v: Any?) -> Int64? {
        if let n = v as? NSNumber { return n.int64Value }
        if let s = v as? String { return Int64(s.trimmingCharacters(in: .whitespacesAndNewlines)) }
        return nil
    }

    private func jsonBool(_ v: Any?) -> Bool {
        if let n = v as? NSNumber { return n.boolValue }
        if let b = v as? Bool { return b }
        if let s = v as? String { return s == "true" || s == "1" }
        return false
    }

    private func decodeHTMLText(_ s: String) -> String {
        s.replacingOccurrences(of: "&#10;", with: "\n")
            .replacingOccurrences(of: "&#13;", with: "")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&apos;", with: "'")
    }

    func fetchGroupDetail(groupId: Int64) async throws -> GroupExtraInfo {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            let g = groups.first(where: { $0.groupId == groupId })
            return GroupExtraInfo(groupName: g?.groupName, groupRemark: g?.remark,
                                  memberCount: g?.memberCount ?? 0,
                                  maxMemberCount: g?.maxMemberCount ?? 500,
                                  description: nil, allShut: false)
        }
        let raw = try await api.relayRequest("get_group_info", params: ["group_id": groupId])
        guard let d = raw as? [String: Any] else { throw APIError.decode("群信息格式异常") }
        return GroupExtraInfo(
            groupName: d["group_name"] as? String,
            groupRemark: d["group_remark"] as? String,
            memberCount: Int(jsonInt64(d["member_count"]) ?? 0),
            maxMemberCount: Int(jsonInt64(d["max_member_count"]) ?? 0),
            description: d["group_description"] as? String,
            allShut: jsonBool(d["group_all_shut"])
        )
    }

    func fetchGroupNotices(groupId: Int64) async throws -> [GroupNoticeItem] {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            return demoNotices
        }
        let raw = try await api.relayRequest("_get_group_notice", params: ["group_id": groupId])
        let arr = raw as? [[String: Any]] ?? []
        let items: [GroupNoticeItem] = arr.compactMap { d in
            let msg = d["message"] as? [String: Any] ?? [:]
            let text = self.decodeHTMLText(msg["text"] as? String ?? "")
            var urls: [String] = []
            if let imgs = msg["image"] as? [[String: Any]] {
                urls = imgs.compactMap { $0["url"] as? String }
            }
            let id = (d["notice_id"] as? String) ?? UUID().uuidString
            return GroupNoticeItem(id: id, senderId: self.jsonInt64(d["sender_id"]),
                                   publishTime: Int(self.jsonInt64(d["publish_time"]) ?? 0),
                                   text: text, imageURLs: urls)
        }
        return items.sorted { $0.publishTime > $1.publishTime }
    }

    func fetchEssenceMessages(groupId: Int64) async throws -> [EssenceMessageItem] {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            let list = messagesByConversation[.group(groupId)] ?? []
            return list.filter { msg in
                let mid = msg.messageId ?? Int64(msg.id)
                return demoEssenceMessageIds.contains(mid)
            }.map { msg in
                EssenceMessageItem(id: msg.messageId ?? Int64(msg.id),
                                   senderId: msg.sender?.userId ?? msg.userId,
                                   senderNick: msg.sender?.displayName ?? "成员",
                                   time: msg.time ?? 0,
                                   text: msg.displayText,
                                   imageURL: nil)
            }
        }
        let raw = try await api.relayRequest("get_essence_msg_list", params: ["group_id": groupId])
        let arr = raw as? [[String: Any]] ?? []
        let items: [EssenceMessageItem] = arr.compactMap { d in
            guard let mid = self.jsonInt64(d["message_id"]) else { return nil }
            var parts: [String] = []
            var imageURL: String?
            if let content = d["content"] as? [[String: Any]] {
                for seg in content {
                    let type = seg["type"] as? String ?? ""
                    let sd = seg["data"] as? [String: Any] ?? [:]
                    switch type {
                    case "text":
                        if let t = sd["text"] as? String { parts.append(t) }
                    case "image":
                        if imageURL == nil { imageURL = sd["url"] as? String }
                        parts.append("[图片]")
                    case "file":
                        parts.append("[文件] \(sd["name"] as? String ?? "文件")")
                    case "face":
                        parts.append("[表情]")
                    default:
                        break
                    }
                }
            }
            let text = parts.joined(separator: " ").trimmingCharacters(in: .whitespacesAndNewlines)
            return EssenceMessageItem(id: mid,
                                      senderId: self.jsonInt64(d["sender_id"]),
                                      senderNick: (d["sender_nick"] as? String) ?? "成员",
                                      time: Int(self.jsonInt64(d["sender_time"]) ?? 0),
                                      text: text.isEmpty ? "[消息]" : text,
                                      imageURL: imageURL)
        }
        return items
    }

    func addEssenceMessage(messageId: Int64) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            demoEssenceMessageIds.insert(messageId)
            return
        }
        try await api.relayAction("set_essence_msg", params: ["message_id": messageId])
    }

    func removeEssenceMessage(messageId: Int64) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 220_000_000)
            demoEssenceMessageIds.remove(messageId)
            return
        }
        try await api.relayAction("delete_essence_msg", params: ["message_id": messageId])
    }

    private func setupSocket() {
        socket.sinceProvider = { [weak self] in self?.latestSeq }
        socket.onHello = { [weak self] latest in
            guard let self = self else { return }
            if let latest = latest { self.latestSeq = max(self.latestSeq, latest) }
            self.socketConnected = true
            self.socketError = nil
        }
        socket.onMessage = { [weak self] msg, replay in
            self?.ingest(msg, isReplay: replay)
        }
        socket.onSyncRequired = { [weak self] from, _ in
            guard let self = self else { return }
            Task { await self.syncMessagesFrom(from: from) }
        }
        socket.onStateChange = { [weak self] value in
            self?.socketConnected = value
        }
        socket.onErrorChange = { [weak self] value in
            self?.socketError = value
        }
    }

    var selfUserId: Int64? {
        me?.userId
    }

    // MARK: - 会话列表

    var conversations: [Conversation] {
        var out: [Conversation] = []
        for g in groups {
            let text = (g.lastText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let preview: String
            if text.isEmpty {
                preview = "暂无消息"
            } else {
                let sender = g.lastSenderName ?? ""
                preview = (g.lastFromSelf == true || sender.isEmpty) ? text : "\(sender): \(text)"
            }
            out.append(Conversation(key: .group(g.groupId), title: groupTitle(g), avatar: g.avatar,
                                    preview: preview, time: g.lastMessageAt, isGroup: true))
        }
        for f in friends where f.lastMessageAt != nil || f.lastSeq != nil {
            let text = (f.lastText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let sender = f.lastSenderName ?? ""
            let preview: String
            if text.isEmpty {
                preview = "[新会话]"
            } else {
                preview = (f.lastFromSelf == true || sender.isEmpty) ? text : "\(sender): \(text)"
            }
            out.append(Conversation(key: .friend(f.userId), title: f.displayName, avatar: f.avatar,
                                    preview: preview, time: f.lastMessageAt, isGroup: false))
        }
        out.sort { a, b in
            let pa = pinnedConversationKeys.contains(Self.keyString(a.key))
            let pb = pinnedConversationKeys.contains(Self.keyString(b.key))
            if pa != pb { return pa }
            let ta = a.time ?? 0
            let tb = b.time ?? 0
            if ta == tb { return a.isGroup && !b.isGroup }
            return ta > tb
        }
        return out
    }

    func target(for key: ConversationKey) -> ChatTarget {
        switch key {
        case .group(let gid):
            if let g = groups.first(where: { $0.groupId == gid }) {
                return ChatTarget(key: key, title: groupTitle(g), avatar: g.avatar, isGroup: true)
            }
            return ChatTarget(key: key, title: "群 \(gid)", avatar: nil, isGroup: true)
        case .friend(let uid):
            if let f = friends.first(where: { $0.userId == uid }) {
                return ChatTarget(key: key, title: f.displayName, avatar: f.avatar, isGroup: false)
            }
            return ChatTarget(key: key, title: "QQ \(uid)", avatar: nil, isGroup: false)
        }
    }

    func target(for message: ChatMessage) -> ChatTarget {
        if let gid = message.groupId {
            return target(for: .group(gid))
        }
        if let peer = message.peerId {
            return target(for: .friend(peer))
        }
        if let uid = message.userId {
            if let sid = selfUserId, uid == sid {
                return ChatTarget(key: .friend(uid), title: "QQ \(uid)", avatar: nil, isGroup: false)
            }
            return target(for: .friend(uid))
        }
        return ChatTarget(key: .friend(0), title: "未知会话", avatar: nil, isGroup: false)
    }

    private func conversationKey(for msg: ChatMessage) -> ConversationKey? {
        if let gid = msg.groupId { return .group(gid) }
        if let peer = msg.peerId { return .friend(peer) }
        if let uid = msg.userId, let sid = selfUserId, uid != sid { return .friend(uid) }
        return nil
    }

    // MARK: - 首次加载 / 刷新

    func bootstrap() async {
        if hasBootstrapped { return }
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            applyDemoData()
            hasBootstrapped = true
            return
        }
        loading = true
        defer { loading = false }
        do {
            async let meTask = api.me()
            async let groupsTask = api.groups()
            async let friendsTask = api.friends()
            let (m, g, f) = try await (meTask, groupsTask, friendsTask)
            self.me = m
            self.groups = g.groups
            self.friends = f.friends
            if let ls = m.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
            if let ls = g.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
            self.bannerError = nil
            self.hasBootstrapped = true
            if !socket.connected { socket.connect(sinceSeq: latestSeq) }
            await refreshSearchIndex(showError: false)
        } catch {
            self.bannerError = error.localizedDescription
        }
    }

    func refreshAll() async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        do {
            async let meTask = api.me()
            async let groupsTask = api.groups()
            async let friendsTask = api.friends()
            let (m, g, f) = try await (meTask, groupsTask, friendsTask)
            self.me = m
            self.groups = g.groups
            self.friends = f.friends
            if let ls = m.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
            if let ls = g.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
            self.bannerError = nil
            if !socket.connected { socket.connect(sinceSeq: latestSeq) }
        } catch {
            self.bannerError = error.localizedDescription
        }
    }

    func reloadAfterSettingsChange() async {
        socket.disconnect()
        hasBootstrapped = false
        messagesByConversation = [:]
        hasMoreOlder = [:]
        searchMessages = []
        latestSeq = 0
        bannerError = nil
        await bootstrap()
    }

    // MARK: - 消息读取

    func messages(for key: ConversationKey) -> [ChatMessage] {
        (messagesByConversation[key] ?? []).filter { !hiddenMessageIds.contains($0.id) }
    }

    func canLoadOlder(_ key: ConversationKey) -> Bool {
        hasMoreOlder[key] == true && !(messagesByConversation[key]?.isEmpty ?? true)
    }

    func loadConversationIfNeeded(_ key: ConversationKey) async {
        if messagesByConversation[key] != nil { return }
        await reloadConversation(key)
    }

    func reloadConversation(_ key: ConversationKey) async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        do {
            let data: MessagesData
            switch key {
            case .group(let gid):
                data = try await api.messages(groupId: gid, limit: 100)
            case .friend(let uid):
                data = try await api.messages(userId: uid, limit: 100)
            }
            messagesByConversation[key] = dedupeSort(data.messages)
            hasMoreOlder[key] = data.hasMore ?? false
            if let ls = data.latestSeq { latestSeq = max(latestSeq, ls) }
        } catch {
            bannerError = error.localizedDescription
        }
    }

    func loadOlder(_ key: ConversationKey) async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        guard let list = messagesByConversation[key], let firstSeq = list.first?.seq,
              hasMoreOlder[key] == true else { return }
        do {
            let data: MessagesData
            switch key {
            case .group(let gid):
                data = try await api.messages(groupId: gid, beforeSeq: firstSeq, limit: 100)
            case .friend(let uid):
                data = try await api.messages(userId: uid, beforeSeq: firstSeq, limit: 100)
            }
            messagesByConversation[key] = dedupeSort(data.messages + list)
            hasMoreOlder[key] = data.hasMore ?? false
            if let ls = data.latestSeq { latestSeq = max(latestSeq, ls) }
        } catch {
            bannerError = error.localizedDescription
        }
    }

    // MARK: - 发送

    func sendText(_ text: String, replyTo: ChatMessage? = nil, to key: ConversationKey) async throws {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        var segs: [MessageSegment] = []
        if let r = replyTo, let mid = r.messageId {
            segs.append(MessageSegment(type: "reply", data: SegmentData(values: ["id": String(mid)])))
        }
        segs.append(MessageSegment(type: "text", data: SegmentData(values: ["text": trimmed])))
        try await sendSegments(segs, to: key)
    }

    func sendImage(data: Data, filename: String, mime: String, to key: ConversationKey) async throws {
        let up = try await api.uploadMedia(data: data, filename: filename, mime: mime)
        let segType = up.segment.type.isEmpty ? (up.kind ?? "image") : up.segment.type
        let seg = MessageSegment(type: segType, data: SegmentData(values: ["file": "cpmedia:\(up.id)"]))
        try await sendSegments([seg], to: key)
    }

    func sendFile(data: Data, filename: String, mime: String, to key: ConversationKey) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            try await Task.sleep(nanoseconds: 350_000_000)
            return
        }
        let up = try await api.uploadMedia(data: data, filename: filename, mime: mime)
        let seg = MessageSegment(type: "file", data: SegmentData(values: [
            "file": "cpmedia:\(up.id)",
            "name": filename
        ]))
        try await sendSegments([seg], to: key)
    }

    private func sendSegments(_ segments: [MessageSegment], to key: ConversationKey) async throws {
        let res: SendResultData
        switch key {
        case .group(let gid):
            res = try await api.send(groupId: gid, userId: nil, segments: segments)
        case .friend(let uid):
            res = try await api.send(groupId: nil, userId: uid, segments: segments)
        }
        if let msg = res.message {
            if var list = messagesByConversation[key] {
                if !list.contains(where: { $0.id == msg.id }) {
                    list.append(msg)
                }
                messagesByConversation[key] = dedupeSort(list)
            }
            updatePreview(msg)
            appendSearchIndex(msg)
            if let seq = msg.seq { latestSeq = max(latestSeq, seq) }
        } else {
            await reloadConversation(key)
        }
    }


    /// 撤回消息：自己的消息或群主/管理员按权限撤回他人消息
    func recallMessage(_ msg: ChatMessage, in key: ConversationKey) async throws {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            removeRecalledMessage(msg, in: key)
            return
        }
        guard let mid = msg.messageId else {
            throw APIError.server("该消息暂不支持撤回")
        }
        _ = try await api.deleteMessage(messageId: mid)
        removeRecalledMessage(msg, in: key)
    }

    private func removeRecalledMessage(_ msg: ChatMessage, in key: ConversationKey) {
        if var list = messagesByConversation[key] {
            list.removeAll { $0.id == msg.id }
            messagesByConversation[key] = list
        }
        searchMessages.removeAll { $0.id == msg.id }
        if let gid = msg.groupId, let idx = groups.firstIndex(where: { $0.groupId == gid }), groups[idx].lastSeq == msg.seq {
            groups[idx].lastText = "[已撤回]"
        }
        if case .friend(let uid) = key, let idx = friends.firstIndex(where: { $0.userId == uid }), friends[idx].lastSeq == msg.seq {
            friends[idx].lastText = "[已撤回]"
        }
    }

    func recall(_ msg: ChatMessage, in key: ConversationKey) {
        Task { @MainActor in
            do {
                try await recallMessage(msg, in: key)
            } catch {
                bannerError = error.localizedDescription
            }
        }
    }

    // MARK: - 实时消息处理

    private func ingest(_ msg: ChatMessage, isReplay: Bool) {
        if let seq = msg.seq { latestSeq = max(latestSeq, seq) }
        updatePreview(msg)
        appendSearchIndex(msg)
        guard let key = conversationKey(for: msg) else { return }
        if var list = messagesByConversation[key] {
            if let idx = list.firstIndex(where: { $0.id == msg.id || (msg.seq != nil && $0.seq == msg.seq) }) {
                list[idx] = msg
            } else {
                list.append(msg)
            }
            messagesByConversation[key] = dedupeSort(list)
        }
    }

    private func updatePreview(_ msg: ChatMessage) {
        let senderName = msg.sender?.displayName ?? ""
        let t = msg.time ?? Int(Date().timeIntervalSince1970)
        if let gid = msg.groupId, let idx = groups.firstIndex(where: { $0.groupId == gid }) {
            if t >= (groups[idx].lastMessageAt ?? 0) {
                groups[idx].lastMessageAt = t
                groups[idx].lastSeq = msg.seq
                groups[idx].lastText = msg.text
                groups[idx].lastSenderName = senderName
                groups[idx].lastFromSelf = msg.isMine
            }
            return
        }
        var peer: Int64? = msg.peerId
        if peer == nil {
            if msg.isMine == true {
                peer = nil
            } else if let uid = msg.userId, uid != selfUserId {
                peer = uid
            }
        }
        guard let peerId = peer, let idx = friends.firstIndex(where: { $0.userId == peerId }) else { return }
        if t >= (friends[idx].lastMessageAt ?? 0) {
            friends[idx].lastMessageAt = t
            friends[idx].lastSeq = msg.seq
            friends[idx].lastText = msg.text
            friends[idx].lastSenderName = senderName
            friends[idx].lastFromSelf = msg.isMine
        }
    }

    private func appendSearchIndex(_ msg: ChatMessage) {
        if searchMessages.contains(where: { $0.id == msg.id }) { return }
        searchMessages.append(msg)
        if searchMessages.count > 1500 {
            searchMessages.removeFirst(searchMessages.count - 1500)
        }
    }

    private func dedupeSort(_ list: [ChatMessage]) -> [ChatMessage] {
        var seen = Set<String>()
        var out: [ChatMessage] = []
        for m in list {
            let key = m.seq != nil ? "s\(m.seq!)" : "m\(m.messageId ?? Int64(m.id))"
            if seen.contains(key) { continue }
            seen.insert(key)
            out.append(m)
        }
        out.sort { a, b in
            let sa = a.seq ?? Int.max
            let sb = b.seq ?? Int.max
            if sa != sb { return sa < sb }
            return (a.time ?? 0) < (b.time ?? 0)
        }
        return out
    }

    private func syncMessagesFrom(from: Int) async {
        var cursor = from
        var guardCount = 0
        while guardCount < 20 {
            guardCount += 1
            do {
                let data = try await api.messages(sinceSeq: cursor, limit: 500)
                for m in data.messages { ingest(m, isReplay: true) }
                if let ns = data.nextSeq, ns > cursor { cursor = ns }
                if data.hasMore != true || data.messages.isEmpty { break }
            } catch {
                break
            }
        }
    }

    // MARK: - 搜索索引

    func refreshSearchIndex(showError: Bool = false) async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        isLoadingSearch = true
        defer { isLoadingSearch = false }
        do {
            let data = try await api.messages(limit: 500)
            let merged = dedupeSort(searchMessages + data.messages)
            searchMessages = Array(merged.suffix(1500))
            if let ls = data.latestSeq { latestSeq = max(latestSeq, ls) }
        } catch {
            if showError { bannerError = error.localizedDescription }
        }
    }
    // MARK: - 截图/演示数据（仅 -QLPreviewDemo YES 时启用，不访问网络）

    private func applyDemoData() {
        let now = Int(Date().timeIntervalSince1970)
        me = MeData(userId: 2681167798, nickname: "可乐味の雷碧",
                    avatar: "https://q1.qlogo.cn/g?b=qq&nk=2681167798&s=100",
                    online: true, latestSeq: 1076, serverTime: now)
        latestSeq = 1076
        socketConnected = true
        socketError = nil
        bannerError = nil
        loading = false

        func groupAvatar(_ gid: Int64) -> String {
            return "https://p.qlogo.cn/gh/\(gid)/\(gid)/100"
        }
        func friendAvatar(_ uid: Int64) -> String {
            return "https://q1.qlogo.cn/g?b=qq&nk=\(uid)&s=100"
        }

        groups = [
            GroupItem(groupId: 612812383, groupName: "鼬子树", remark: nil, avatar: groupAvatar(612812383),
                      memberCount: 7, maxMemberCount: 500,
                      lastMessageAt: now - 90, lastSeq: 1070, lastText: "今晚八点集合～",
                      lastSenderName: "晚风", lastFromSelf: false),
            GroupItem(groupId: 1132032298, groupName: "止戈垣我的世界大群", remark: nil, avatar: groupAvatar(1132032298),
                      memberCount: 386, maxMemberCount: 500,
                      lastMessageAt: now - 480, lastSeq: 1067, lastText: "[图片]",
                      lastSenderName: "可乐味の雷碧", lastFromSelf: true),
            GroupItem(groupId: 771313730, groupName: "Lucky star同好闲聊群(˶╹ꇴ╹˶)", remark: nil, avatar: groupAvatar(771313730),
                      memberCount: 96, maxMemberCount: 200,
                      lastMessageAt: now - 1800, lastSeq: 1066, lastText: "有点恐怖了，在这路上走半天，一个人都没有",
                      lastSenderName: "星野", lastFromSelf: false),
            GroupItem(groupId: 2150777720, groupName: "HRS ｜ MFL 工具箱① ·=-· 禁广", remark: nil, avatar: groupAvatar(2150777720),
                      memberCount: 218, maxMemberCount: 500,
                      lastMessageAt: now - 3600, lastSeq: 1065, lastText: "gpt会不会有点太强了。",
                      lastSenderName: "橘子", lastFromSelf: false),
            GroupItem(groupId: 1071397201, groupName: "MC与日常交流群", remark: nil, avatar: groupAvatar(1071397201),
                      memberCount: 154, maxMemberCount: 500,
                      lastMessageAt: now - 7200, lastSeq: 1064, lastText: "[视频]",
                      lastSenderName: "阿哲", lastFromSelf: false)
        ]

        friends = [
            FriendItem(userId: 193415929, nickname: "晚风", remark: nil, avatar: friendAvatar(193415929),
                       lastMessageAt: now - 90, lastSeq: 1075, lastText: "好呀，等我上线",
                       lastSenderName: "晚风", lastFromSelf: false),
            FriendItem(userId: 473204883, nickname: "阿哲", remark: nil, avatar: friendAvatar(473204883),
                       lastMessageAt: now - 3600, lastSeq: 1061, lastText: "明天几点开黑？",
                       lastSenderName: "阿哲", lastFromSelf: false),
            FriendItem(userId: 921400473, nickname: "星野", remark: nil, avatar: friendAvatar(921400473),
                       lastMessageAt: now - 5000, lastSeq: 1058, lastText: "收到",
                       lastSenderName: "可乐味の雷碧", lastFromSelf: true),
            FriendItem(userId: 1848307616, nickname: "橘子", remark: "工具箱群管", avatar: friendAvatar(1848307616),
                       lastMessageAt: nil, lastSeq: nil, lastText: nil, lastSenderName: nil, lastFromSelf: nil),
            FriendItem(userId: 2487991427, nickname: "可乐", remark: nil, avatar: friendAvatar(2487991427),
                       lastMessageAt: nil, lastSeq: nil, lastText: nil, lastSenderName: nil, lastFromSelf: nil),
            FriendItem(userId: 2655084355, nickname: "Liam", remark: nil, avatar: friendAvatar(2655084355),
                       lastMessageAt: nil, lastSeq: nil, lastText: nil, lastSenderName: nil, lastFromSelf: nil),
            FriendItem(userId: 3136560962, nickname: "小北", remark: nil, avatar: friendAvatar(3136560962),
                       lastMessageAt: nil, lastSeq: nil, lastText: nil, lastSenderName: nil, lastFromSelf: nil),
            FriendItem(userId: 3319085316, nickname: "松饼", remark: nil, avatar: friendAvatar(3319085316),
                       lastMessageAt: nil, lastSeq: nil, lastText: nil, lastSenderName: nil, lastFromSelf: nil)
        ]

        let meId: Int64 = 2681167798
        let gid: Int64 = 612812383
        let gname = "鼬子树"
        let avatarByUser: [Int64: String] = [
            3136560962: friendAvatar(3136560962),
            473204883: friendAvatar(473204883),
            921400473: friendAvatar(921400473),
            2655084355: friendAvatar(2655084355),
            193415929: friendAvatar(193415929),
            2487991427: friendAvatar(2487991427),
            3319085316: friendAvatar(3319085316)
        ]
        func gm(_ seq: Int, _ uid: Int64, _ name: String, _ text: String, _ ago: Int, mine: Bool = false) -> ChatMessage {
            let sender = MessageSender(userId: uid, nickname: name, avatar: mine ? self.me?.avatar : avatarByUser[uid])
            return ChatMessage(seq: seq, messageId: Int64(900000 + seq), messageSeq: seq, messageType: "group",
                               groupId: gid, groupName: gname, userId: uid, selfId: meId, sender: sender,
                               time: now - ago, text: text, isSelf: mine)
        }
        let groupMsgs: [ChatMessage] = [
            gm(1059, 3136560962, "小北", "大家晚上好～", 3900),
            gm(1060, 473204883, "阿哲", "今晚有人一起玩 MC 吗？", 3200),
            gm(1061, 921400473, "星野", "我可以，等我吃完饭", 2800),
            gm(1062, meId, "可乐味の雷碧", "这个群晚上有人一起玩吗？我可以开服", 2400, mine: true),
            gm(1063, 2655084355, "Liam", "Liam 说今晚开黑玩 apex 吗？", 1900),
            gm(1064, 193415929, "晚风", "十点以后可以，先占个位", 1500),
            gm(1065, 2487991427, "可乐", "[图片]", 1100),
            gm(1066, 3319085316, "松饼", "欢迎进群的新朋友～", 700),
            gm(1067, 921400473, "星野", "群文件里有整合包，记得看一下", 400),
            gm(1068, 921400473, "星野", "缺模组的话群里也上传了", 340),
            gm(1069, 193415929, "晚风", "晚上好呀，今天有人一起玩吗？", 120),
            gm(1070, 193415929, "晚风", "今晚八点集合～", 90)
        ]
        messagesByConversation[.group(gid)] = groupMsgs
        hasMoreOlder[.group(gid)] = true

        let fid: Int64 = 193415929
        func fm(_ seq: Int, _ uid: Int64, _ name: String, _ text: String, _ ago: Int, mine: Bool = false) -> ChatMessage {
            let sender = MessageSender(userId: uid, nickname: name, avatar: mine ? self.me?.avatar : avatarByUser[fid])
            return ChatMessage(seq: seq, messageId: Int64(910000 + seq), messageSeq: seq, messageType: "private",
                               groupId: nil, groupName: nil, userId: uid, selfId: meId, sender: sender,
                               time: now - ago, text: text, isSelf: mine, peerId: fid)
        }
        let friendMsgs: [ChatMessage] = [
            fm(1071, fid, "晚风", "在吗？", 600),
            fm(1072, meId, "可乐味の雷碧", "在的，怎么了", 520, mine: true),
            fm(1073, fid, "晚风", "晚上一起玩吗，我新做了个建筑", 430),
            fm(1074, meId, "可乐味の雷碧", "好啊，我上线看看", 300, mine: true),
            fm(1075, fid, "晚风", "好呀，等我上线", 90)
        ]
        messagesByConversation[.friend(fid)] = friendMsgs
        hasMoreOlder[.friend(fid)] = false

        groupRoles[gid] = "admin"
        demoNotices = [
            GroupNoticeItem(id: "demo-notice-1", senderId: 193415929, publishTime: now - 7200,
                            text: "欢迎来到鼬子树！请文明聊天、友善交流～\n群文件里有整合包和模组，祝大家玩得开心。",
                            imageURLs: [])
        ]
        demoEssenceMessageIds = [Int64(900000 + 1067)]

        searchMessages = groupMsgs + friendMsgs
    }
}
