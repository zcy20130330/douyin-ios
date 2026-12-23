import Foundation
import SwiftUI

// MARK: - 本地查询缓存（先显示上次结果，后台核对有变化再刷新）

struct BootstrapCachePayload: Codable {
    let me: MeData?
    let groups: [GroupItem]
    let friends: [FriendItem]
}

struct ConversationCachePayload: Codable {
    let messages: [ChatMessage]
    let hasMore: Bool
}

enum ClientCacheStore {
    static var directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("QinglanDataCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    static func read<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
        let url = directory.appendingPathComponent(name)
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }

    static func write<T: Encodable>(_ value: T, _ name: String) {
        let url = directory.appendingPathComponent(name)
        guard let data = try? JSONEncoder().encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    static func remove(_ name: String) {
        let url = directory.appendingPathComponent(name)
        try? FileManager.default.removeItem(at: url)
    }

    /// 把任意 id 变成安全的缓存文件名片段（保持稳定，不跨进程随机）
    static func safeKey(_ raw: String) -> String {
        var hash: UInt64 = 1469598103934665603
        for b in raw.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 1099511628211
        }
        let cleaned = raw.unicodeScalars.map { scalar -> String in
            if CharacterSet.alphanumerics.contains(scalar) { return String(scalar) }
            return "_"
        }.joined().prefix(48)
        return "\(cleaned)-\(String(format: "%016llx", hash))"
    }

    static func conversationKey(fromCacheFile name: String) -> ConversationKey? {
        guard name.hasPrefix("conv-"), name.hasSuffix(".json") else { return nil }
        let core = String(name.dropFirst(5).dropLast(5))
        guard let first = core.first, let id = Int64(core.dropFirst()) else { return nil }
        if first == "g" { return .group(id) }
        if first == "f" { return .friend(id) }
        return nil
    }

    static func readConversations() -> [(ConversationKey, ConversationCachePayload)] {
        let files = (try? FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)) ?? []
        var out: [(ConversationKey, ConversationCachePayload)] = []
        for file in files {
            let name = file.lastPathComponent
            guard let key = conversationKey(fromCacheFile: name),
                  let payload = read(ConversationCachePayload.self, name) else { continue }
            out.append((key, payload))
        }
        return out
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var me: MeData?
    @Published var groups: [GroupItem] = []
    @Published var friends: [FriendItem] = []
    @Published var messagesByConversation: [ConversationKey: [ChatMessage]] = [:]
    /// 已本地插入、尚未收到服务器回执的消息 id（期间不显示勾）
    @Published private(set) var pendingLocalMessageIds: Set<Int> = []
    private var nextLocalMessageId = -2_000_000_000
    /// 实时收到的群事件/好友事件，与普通消息分开存放，避免影响历史消息分页
    @Published var eventMessagesByConversation: [ConversationKey: [ChatMessage]] = [:]
    @Published var hasMoreOlder: [ConversationKey: Bool] = [:]
    @Published var latestSeq: Int = 0
    @Published var loading = false
    @Published var bannerError: String?
    @Published var searchMessages: [ChatMessage] = []
    @Published var isLoadingSearch = false
    @Published var socketConnected = false
    @Published var socketError: String?
    /// 多客户端同时在线：当前在线客户端总数与设备名列表
    @Published var onlineClients: Int = 0
    @Published var onlineClientDevices: [String] = []
    /// 收到新的好友申请事件时自增，供好友申请页实时刷新
    @Published var friendRequestsRevision = 0
    @Published var starredMessageIds: Set<Int> = []
    @Published var hiddenMessageIds: Set<Int> = []
    @Published var messageReactions: [Int: String] = [:]
    @Published var pinnedConversationKeys: Set<String> = []
    @Published var mutedConversationKeys: Set<String> = []
    @Published var groupRemarks: [String: String] = [:]
    @Published var groupRoles: [Int64: String] = [:]
    /// 每个群已加载的成员角色：groupId -> userId -> owner/admin/member
    @Published var groupMemberRoles: [Int64: [Int64: String]] = [:]
    /// 每个群已加载的成员昵称/群名片，用于群事件文案显示成员名字
    @Published var groupMemberNames: [Int64: [Int64: String]] = [:]
    /// 好友公开资料缓存（按 QQ 号字符串索引，持久化到磁盘）
    @Published var friendProfiles: [String: FriendProfile] = [:]
    /// 群成员列表缓存（先展示旧成员，后台核对有变化再刷新）
    @Published var groupMembersByGroup: [String: [MemberItem]] = [:]
    @Published var demoNotices: [GroupNoticeItem] = []
    @Published var demoEssenceMessageIds: Set<Int64> = []
    /// 当前正在显示的聊天页数量：>0 时根视图隐藏底部标签栏，改由聊天页输入栏接管底部
    @Published var chatVisibleCount = 0

    let settings = SettingsStore.shared
    let api = APIClient.shared
    let socket = ChatSocket()

    private var hasBootstrapped = false
    private var nameFetchInFlight: Set<Int64> = []
    private var nameFetchAttempted: Set<Int64> = []
    /// 会话消息加载失败后的静默重试计数
    private var conversationRetryCount: [ConversationKey: Int] = [:]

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
        if !ud.bool(forKey: "QLPreviewDemo") {
            if let snap = ClientCacheStore.read(BootstrapCachePayload.self, "bootstrap.json") {
                me = snap.me
                groups = snap.groups
                friends = snap.friends
            }
            if let profiles = ClientCacheStore.read([String: FriendProfile].self, "friend_profiles.json") {
                friendProfiles = profiles
            }
            if let members = ClientCacheStore.read([String: [MemberItem]].self, "group_members.json") {
                groupMembersByGroup = members
                for (key, list) in members {
                    guard let gid = Int64(key) else { continue }
                    var names: [Int64: String] = [:]
                    for m in list {
                        let card = (m.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        let nick = (m.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                        names[m.userId] = !card.isEmpty ? card : (!nick.isEmpty ? nick : "QQ \(m.userId)")
                    }
                    groupMemberNames[gid] = names
                }
            }
            for (key, payload) in ClientCacheStore.readConversations() {
                messagesByConversation[key] = payload.messages
                hasMoreOlder[key] = payload.hasMore
            }
            if let cachedSearch = ClientCacheStore.read([ChatMessage].self, "search_messages.json") {
                searchMessages = cachedSearch
            }
        }
        setupSocket()
    }

    private func saveBootstrapCache() {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        ClientCacheStore.write(BootstrapCachePayload(me: me, groups: groups, friends: friends), "bootstrap.json")
    }

    private func saveFriendProfilesCache() {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        ClientCacheStore.write(friendProfiles, "friend_profiles.json")
    }

    private func saveGroupMembersCache() {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        ClientCacheStore.write(groupMembersByGroup, "group_members.json")
    }

    private func saveConversationCache(_ key: ConversationKey) {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        let name: String
        switch key {
        case .group(let id): name = "conv-g\(id).json"
        case .friend(let id): name = "conv-f\(id).json"
        }
        let payload = ConversationCachePayload(messages: messagesByConversation[key] ?? [],
                                               hasMore: hasMoreOlder[key] ?? false)
        ClientCacheStore.write(payload, name)
    }

    private func saveSearchCache() {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        ClientCacheStore.write(searchMessages, "search_messages.json")
    }

    /// 先将新结果与旧结果对比，只有发生变动才更新界面并落盘
    private func applyBootstrap(me m: MeData, groups g: GroupsData, friends f: FriendsData) {
        var changed = false
        if self.me != m { self.me = m; changed = true }
        if self.groups != g.groups { self.groups = g.groups; changed = true }
        if self.friends != f.friends { self.friends = f.friends; changed = true }
        if let ls = m.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
        if let ls = g.latestSeq { self.latestSeq = max(self.latestSeq, ls) }
        if changed { saveBootstrapCache() }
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
        if groupRoles[groupId] != nil && groupMemberRoles[groupId] != nil
            && !(groupMembersByGroup[String(groupId)] ?? []).isEmpty { return }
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
            groupMemberNames[groupId] = [
                193415929: "晚风",
                2681167798: "可乐味の雷碧",
                921400473: "星野",
                473204883: "阿哲",
                1848307616: "橘子",
                3136560962: "小北",
                3319085316: "松饼",
                2655084355: "Liam",
                2487991427: "可乐"
            ]
            return
        }
        do {
            let data = try await api.groupMembers(groupId: groupId)
            storeGroupMembers(groupId, data.members)
            var map: [Int64: String] = [:]
            for m in data.members {
                map[m.userId] = m.role ?? "member"
            }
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

    func chatDidAppear() {
        chatVisibleCount += 1
    }

    func chatDidDisappear() {
        chatVisibleCount = max(0, chatVisibleCount - 1)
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

    private func parseGroupFiles(_ raw: Any) -> (files: [GroupFileItem], folders: [GroupFolderItem]) {
        let dict = raw as? [String: Any] ?? [:]
        var files: [GroupFileItem] = []
        for f in (dict["files"] as? [[String: Any]] ?? []) {
            let fid = (f["file_id"] as? String) ?? ""
            let name = (f["file_name"] as? String) ?? "未命名文件"
            let busid = Int(jsonInt64(f["busid"]) ?? 0)
            let size = jsonInt64(f["file_size"]) ?? 0
            let ut = Int(jsonInt64(f["upload_time"]) ?? 0)
            let uploader = (f["uploader_name"] as? String) ?? ""
            files.append(GroupFileItem(id: fid.isEmpty ? "\(name)-\(ut)" : fid, fileId: fid, busid: busid,
                                       name: name, size: size, uploadTime: ut, uploaderName: uploader))
        }
        var folders: [GroupFolderItem] = []
        for f in (dict["folders"] as? [[String: Any]] ?? []) {
            let fid = (f["folder_id"] as? String) ?? ""
            let name = (f["folder_name"] as? String) ?? "未命名文件夹"
            let count = Int(jsonInt64(f["total_file_count"]) ?? 0)
            let ct = Int(jsonInt64(f["create_time"]) ?? 0)
            let creator = (f["create_name"] as? String) ?? ""
            folders.append(GroupFolderItem(id: fid.isEmpty ? name : fid, folderId: fid, name: name,
                                           totalFileCount: count, createTime: ct, creatorName: creator))
        }
        return (files, folders)
    }

    func fetchGroupRootFiles(groupId: Int64) async throws -> (files: [GroupFileItem], folders: [GroupFolderItem]) {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            return ([
                GroupFileItem(id: "demo-1", fileId: "/demo-pack.zip", busid: 102, name: "青岚整合包 v1.2.zip",
                              size: 128_450_560, uploadTime: 1797000000, uploaderName: "晚风"),
                GroupFileItem(id: "demo-2", fileId: "/demo-rules.pdf", busid: 102, name: "群规与常见问题.pdf",
                              size: 2_340_112, uploadTime: 1796400000, uploaderName: "星野")
            ], [
                GroupFolderItem(id: "demo-folder-1", folderId: "/demo-folder", name: "客户端与启动器",
                                totalFileCount: 3, createTime: 1796000000, creatorName: "晚风")
            ])
        }
        let raw = try await api.relayRequest("get_group_root_files", params: ["group_id": groupId])
        return parseGroupFiles(raw)
    }

    func fetchGroupFolderFiles(groupId: Int64, folderId: String) async throws -> (files: [GroupFileItem], folders: [GroupFolderItem]) {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            return ([
                GroupFileItem(id: "demo-3", fileId: "/demo-launcher.exe", busid: 102, name: "HMCL-3.5.8.exe",
                              size: 18_220_032, uploadTime: 1796200000, uploaderName: "晚风")
            ], [])
        }
        let raw = try await api.relayRequest("get_group_files_by_folder", params: [
            "group_id": groupId,
            "folder_id": folderId
        ])
        return parseGroupFiles(raw)
    }

    func groupFileDownloadURL(groupId: Int64, fileId: String, busid: Int) async throws -> URL {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            throw APIError.server("演示模式不支持下载群文件")
        }
        let raw = try await api.relayRequest("get_group_file_url", params: [
            "group_id": groupId,
            "file_id": fileId,
            "busid": busid
        ])
        let dict = raw as? [String: Any] ?? [:]
        guard let s = dict["url"] as? String, let url = URL(string: s) else {
            throw APIError.server("获取下载链接失败")
        }
        return url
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
        socket.onPresence = { [weak self] count, clients in
            guard let self = self else { return }
            self.onlineClients = max(1, count)
            self.onlineClientDevices = clients.map { c in
                let dev = ((c["device"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !dev.isEmpty { return dev }
                switch ((c["platform"] as? String) ?? "").lowercased() {
                case "ios": return "iPhone / iPad"
                case "android": return "Android 设备"
                case "web": return "网页端"
                default: return "客户端"
                }
            }
        }
        socket.onMessage = { [weak self] msg, replay in
            self?.ingest(msg, isReplay: replay)
        }
        socket.onEvent = { [weak self] ev in
            self?.ingestEvent(ev)
        }
        socket.onSyncRequired = { [weak self] from, _ in
            guard let self = self else { return }
            Task { await self.syncMessagesFrom(from: from) }
        }
        socket.onStateChange = { [weak self] value in
            guard let self = self else { return }
            self.socketConnected = value
            if !value {
                self.onlineClients = 0
                self.onlineClientDevices = []
            }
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
            let rawText = (g.lastText ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let text = rawText.isEmpty ? "" : resolvedGroupText(rawText, groupId: g.groupId)
            let preview: String
            if text.isEmpty {
                preview = ""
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
                preview = ""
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
        let hasCached = me != nil || !groups.isEmpty || !friends.isEmpty
        if !hasCached { loading = true }
        defer { if !hasCached { loading = false } }
        do {
            async let meTask = api.me()
            async let groupsTask = api.groups()
            async let friendsTask = api.friends()
            let (m, g, f) = try await (meTask, groupsTask, friendsTask)
            applyBootstrap(me: m, groups: g, friends: f)
            self.bannerError = nil
            self.hasBootstrapped = true
            if !socket.connected { socket.connect(sinceSeq: latestSeq) }
            await refreshSearchIndex(showError: false)
        } catch {
            // 有本地缓存时继续顶着旧数据，不用错误页盖住；非断网失败不提示，稍后自动重试
            if hasCached {
                hasBootstrapped = true
            } else if error.isOfflineError {
                self.bannerError = error.localizedDescription
            } else {
                self.bannerError = nil
                scheduleBootstrapRetry()
            }
        }
    }

    private func scheduleBootstrapRetry(attempt: Int = 1) {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        let step = min(attempt, 6)
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(step) * 1_800_000_000)
            guard let self, !self.hasBootstrapped else { return }
            do {
                async let meTask = self.api.me()
                async let groupsTask = self.api.groups()
                async let friendsTask = self.api.friends()
                let (m, g, f) = try await (meTask, groupsTask, friendsTask)
                self.applyBootstrap(me: m, groups: g, friends: f)
                self.bannerError = nil
                self.hasBootstrapped = true
                if !self.socket.connected { self.socket.connect(sinceSeq: self.latestSeq) }
            } catch {
                if error.isOfflineError {
                    self.bannerError = error.localizedDescription
                } else {
                    // 非断网失败隐藏提示并持续静默重试（间隔封顶约 11 秒）
                    self.bannerError = nil
                    self.scheduleBootstrapRetry(attempt: attempt + 1)
                }
            }
        }
    }

    func refreshAll() async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        do {
            async let meTask = api.me()
            async let groupsTask = api.groups()
            async let friendsTask = api.friends()
            let (m, g, f) = try await (meTask, groupsTask, friendsTask)
            applyBootstrap(me: m, groups: g, friends: f)
            self.bannerError = nil
            if !socket.connected { socket.connect(sinceSeq: latestSeq) }
        } catch {
            // 保留已显示的缓存结果；只在断网时提示
            if me == nil && groups.isEmpty && friends.isEmpty && error.isOfflineError {
                self.bannerError = error.localizedDescription
            }
        }
    }

    // MARK: - 消息读取

    func messages(for key: ConversationKey) -> [ChatMessage] {
        let normal = (messagesByConversation[key] ?? []).filter { !hiddenMessageIds.contains($0.id) }
        let events = (eventMessagesByConversation[key] ?? []).filter { !hiddenMessageIds.contains($0.id) }
        let combined: [ChatMessage]
        if events.isEmpty {
            combined = normal
        } else {
            combined = (normal + events).sorted { a, b in
                let ta = a.time ?? Int.max
                let tb = b.time ?? Int.max
                if ta != tb { return ta < tb }
                let sa = a.seq ?? Int.max
                let sb = b.seq ?? Int.max
                if sa != sb { return sa < sb }
                return a.id < b.id
            }
        }
        return AstrbotMessageParser.mergeMessages(combined) { a, b in
            if a.isMine != b.isMine { return false }
            if a.isMine { return true }
            let ua = a.sender?.userId ?? a.userId
            let ub = b.sender?.userId ?? b.userId
            return ua != nil && ua == ub
        }
    }

    func canLoadOlder(_ key: ConversationKey) -> Bool {
        hasMoreOlder[key] == true && !(messagesByConversation[key]?.isEmpty ?? true)
    }

    func loadConversationIfNeeded(_ key: ConversationKey) async {
        // 已缓存/已加载的消息先直接展示；静默向服务器核对，内容不变时不动界面
        await reloadConversation(key)
    }

    func reloadConversation(_ key: ConversationKey) async {
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") { return }
        let hadConversation = messagesByConversation[key] != nil
        do {
            let data: MessagesData
            switch key {
            case .group(let gid):
                data = try await api.messages(groupId: gid, limit: 100)
            case .friend(let uid):
                data = try await api.messages(userId: uid, limit: 100)
            }
            let fresh = dedupeSort(data.messages)
            let freshHasMore = data.hasMore ?? false
            var changed = false
            if messagesByConversation[key] != fresh {
                messagesByConversation[key] = fresh
                changed = true
            }
            if hasMoreOlder[key] != freshHasMore {
                hasMoreOlder[key] = freshHasMore
                changed = true
            }
            if let ls = data.latestSeq { latestSeq = max(latestSeq, ls) }
            if case .group(let gid) = key {
                prefetchGroupNames(in: messages(for: key), groupId: gid)
            }
            if changed || !hadConversation { saveConversationCache(key) }
            conversationRetryCount[key] = 0
        } catch {
            // 断网才提示；其余失败隐藏提示并静默自动重试
            if error.isOfflineError {
                if !hadConversation { bannerError = error.localizedDescription }
            } else {
                bannerError = nil
                if !hadConversation { messagesByConversation[key] = [] }
                scheduleConversationRetry(key)
            }
        }
    }

    private func scheduleConversationRetry(_ key: ConversationKey) {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        let attempt = min((conversationRetryCount[key] ?? 0) + 1, 8)
        conversationRetryCount[key] = attempt
        Task { @MainActor [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(attempt) * 1_500_000_000)
            guard let self else { return }
            let list = self.messagesByConversation[key] ?? []
            if list.isEmpty {
                await self.reloadConversation(key)
            }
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
            if case .group(let gid) = key {
                prefetchGroupNames(in: messages(for: key), groupId: gid)
            }
            saveConversationCache(key)
        } catch {
            if error.isOfflineError { bannerError = error.localizedDescription }
        }
    }

    // MARK: - 好友资料与备注（缓存优先）

    func cachedFriendProfile(_ uid: Int64) -> FriendProfile? {
        friendProfiles[String(uid)]
    }

    @discardableResult
    func refreshFriendProfile(_ uid: Int64) async -> FriendProfile? {
        let key = String(uid)
        if UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            return friendProfiles[key]
        }
        do {
            let fresh = try await api.friendProfile(userId: uid)
            if friendProfiles[key] != fresh {
                friendProfiles[key] = fresh
                saveFriendProfilesCache()
            }
        } catch {
            // 失败时继续使用缓存资料
        }
        return friendProfiles[key]
    }

    /// 修改好友备注（空字符串表示清除备注），成功后同步本地好友/资料缓存
    func setFriendRemark(userId: Int64, remark: String) async throws {
        let trimmed = remark.trimmingCharacters(in: .whitespacesAndNewlines)
        if !UserDefaults.standard.bool(forKey: "QLPreviewDemo") {
            _ = try await api.setFriendRemark(userId: userId, remark: trimmed)
        }
        applyFriendRemarkLocally(userId: userId, remark: trimmed)
    }

    func applyFriendRemarkLocally(userId: Int64, remark: String) {
        var changed = false
        if let idx = friends.firstIndex(where: { $0.userId == userId }) {
            if friends[idx].remark != remark {
                friends[idx].remark = remark
                changed = true
            }
        }
        if changed { saveBootstrapCache() }
        let key = String(userId)
        if var p = friendProfiles[key], p.remark != remark {
            p.remark = remark
            friendProfiles[key] = p
            saveFriendProfilesCache()
        }
    }

    // MARK: - 群成员缓存

    func cachedGroupMembers(_ groupId: Int64) -> [MemberItem]? {
        groupMembersByGroup[String(groupId)]
    }

    func storeGroupMembers(_ groupId: Int64, _ members: [MemberItem]) {
        let key = String(groupId)
        var names: [Int64: String] = [:]
        for m in members {
            let card = (m.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let nick = (m.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            names[m.userId] = !card.isEmpty ? card : (!nick.isEmpty ? nick : "QQ \(m.userId)")
        }
        if groupMemberNames[groupId] != names {
            groupMemberNames[groupId] = names
        }
        if groupMembersByGroup[key] != members {
            groupMembersByGroup[key] = members
            saveGroupMembersCache()
        }
    }

    // MARK: - 昵称解析（群昵称优先，其次 QQ 昵称；解析 @ 与群事件里的 QQ 号）

    /// 群昵称/群名片优先；没有群名片时使用 QQ 昵称（好友备注不参与此处的群内展示）
    func groupDisplayName(_ uid: Int64, groupId: Int64?) -> String? {
        if let gid = groupId {
            if let member = groupMembersByGroup[String(gid)]?.first(where: { $0.userId == uid }) {
                let card = (member.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !card.isEmpty { return card }
                let nick = (member.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !nick.isEmpty { return nick }
            }
            if let n = groupMemberNames[gid]?[uid]?.trimmingCharacters(in: .whitespacesAndNewlines),
               !n.isEmpty, n != "QQ \(uid)" {
                return n
            }
        }
        if let f = friends.first(where: { $0.userId == uid }) {
            let nick = (f.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !nick.isEmpty { return nick }
        }
        if let p = friendProfiles[String(uid)] {
            let nick = (p.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !nick.isEmpty { return nick }
        }
        if let sid = selfUserId, uid == sid {
            let nick = (me?.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if !nick.isEmpty { return nick }
        }
        return nil
    }

    /// 推荐名片解析显示名：优先名片自带名称，其次好友备注/昵称、群昵称、QQ 昵称
    func contactName(for card: QQContactCard, contextGroupId: Int64? = nil) -> String {
        if let n = card.name?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            return n
        }
        if card.kind == .group {
            if let g = groups.first(where: { $0.groupId == card.id }) { return g.displayName }
            return "群聊"
        }
        if let f = friends.first(where: { $0.userId == card.id }), f.displayName != "QQ \(card.id)" {
            return f.displayName
        }
        if let n = groupDisplayName(card.id, groupId: contextGroupId) { return n }
        if let sid = selfUserId, card.id == sid,
           let n = me?.nickname?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
            return n
        }
        return "QQ 用户"
    }

    /// 推荐名片头像：优先名片自带头像，其次本地好友/群/自己头像，最后 QQ 头像兜底
    func contactAvatar(for card: QQContactCard) -> String? {
        if let a = card.avatar?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty { return a }
        if card.kind == .group {
            if let g = groups.first(where: { $0.groupId == card.id }),
               let a = g.avatar?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty {
                return a
            }
            return "https://p.qlogo.cn/gh/\(card.id)/\(card.id)/100"
        }
        if let f = friends.first(where: { $0.userId == card.id }),
           let a = f.avatar?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty {
            return a
        }
        if let p = friendProfiles[String(card.id)],
           let a = p.avatar?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty {
            return a
        }
        if let sid = selfUserId, card.id == sid,
           let a = me?.avatar?.trimmingCharacters(in: .whitespacesAndNewlines), !a.isEmpty {
            return a
        }
        return "https://q1.qlogo.cn/g?b=qq&nk=\(card.id)&s=100"
    }

    /// 群聊文本展示：把 @QQ号 以及群事件中的 “QQ 123456” 替换为群昵称/QQ 昵称
    func displayText(for message: ChatMessage) -> String {
        let raw = AstrbotMessageParser.displayText(message.displayText) ?? message.displayText
        guard let gid = message.groupId else { return raw }
        var out = raw
        if out.contains("@") {
            out = QQTextResolver.resolveMentions(in: out) { [weak self] uid in
                self?.groupDisplayName(uid, groupId: gid)
            }
        }
        if message.isSystemEvent, out.range(of: "QQ", options: [.caseInsensitive]) != nil {
            out = QQTextResolver.resolveQQPlaceholders(in: out) { [weak self] uid in
                self?.groupDisplayName(uid, groupId: gid)
            }
        }
        return out
    }

    func resolvedGroupText(_ raw: String, groupId: Int64) -> String {
        var out = raw
        if out.contains("@") {
            out = QQTextResolver.resolveMentions(in: out) { [weak self] uid in
                self?.groupDisplayName(uid, groupId: groupId)
            }
        }
        if out.range(of: "QQ", options: [.caseInsensitive]) != nil {
            out = QQTextResolver.resolveQQPlaceholders(in: out) { [weak self] uid in
                self?.groupDisplayName(uid, groupId: groupId)
            }
        }
        return out
    }

    /// 扫描群聊天记录/事件里出现的 QQ 号，按需补拉 QQ 昵称并写入缓存
    func prefetchGroupNames(in list: [ChatMessage], groupId: Int64) {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        var ids = Set<Int64>()
        for m in list {
            let raw = m.text ?? m.displayText
            for uid in QQTextResolver.qqIDs(in: raw) { ids.insert(uid) }
            if m.isSystemEvent {
                if let uid = m.sender?.userId { ids.insert(uid) }
                if let uid = m.userId { ids.insert(uid) }
            }
        }
        ensureQQNicknames(Array(ids), groupId: groupId)
    }

    private func hasQQNickname(_ uid: Int64) -> Bool {
        if let f = friends.first(where: { $0.userId == uid }),
           !(f.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if let p = friendProfiles[String(uid)],
           !(p.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        if uid == selfUserId,
           !(me?.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return true }
        for list in groupMembersByGroup.values {
            if let m = list.first(where: { $0.userId == uid }),
               !(m.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                || !(m.nickname ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                return true
            }
        }
        if groupMemberNames.values.contains(where: { ($0[uid] ?? "") != "QQ \(uid)" && !($0[uid] ?? "").isEmpty }) {
            return true
        }
        return false
    }

    func ensureQQNicknames(_ rawIds: [Int64], groupId: Int64? = nil) {
        guard !UserDefaults.standard.bool(forKey: "QLPreviewDemo") else { return }
        var pending: [Int64] = []
        for uid in Set(rawIds).sorted() where uid > 0 {
            if let gid = groupId, groupDisplayName(uid, groupId: gid) != nil { continue }
            if hasQQNickname(uid) { continue }
            if nameFetchAttempted.contains(uid) || nameFetchInFlight.contains(uid) { continue }
            pending.append(uid)
        }
        for uid in pending.prefix(12) {
            nameFetchInFlight.insert(uid)
            nameFetchAttempted.insert(uid)
            Task { @MainActor [weak self] in
                _ = await self?.refreshFriendProfile(uid)
                self?.nameFetchInFlight.remove(uid)
            }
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

    /// 发送个人名片 / 群名片（OneBot contact 消息段，由 OneBot 侧转换成 QQ 推荐联系人卡片）
    func sendContactCard(_ card: QQContactCard, to key: ConversationKey) async throws {
        try await sendSegments([card.segment], to: key)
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

    /// 转发消息到其他会话：名片按名片重发、图片重新上传发送、其余按展示文本发送
    func forwardMessage(_ msg: ChatMessage, to key: ConversationKey) async throws {
        if let contact = msg.contactCard {
            try await sendContactCard(contact, to: key)
            return
        }
        if let seg = msg.imageSegment, let url = forwardImageURL(seg),
           let img = try? await ImageDiskCache.fetch(url),
           let data = img.pngData() ?? img.jpegData(compressionQuality: 0.9) {
            try await sendImage(data: data, filename: "forward-\(Int(Date().timeIntervalSince1970)).png",
                                mime: "image/png", to: key)
            return
        }
        let text = displayText(for: msg).trimmingCharacters(in: .whitespacesAndNewlines)
        try await sendText(text.isEmpty ? msg.displayText : text, to: key)
    }

    private func forwardImageURL(_ seg: MessageSegment) -> URL? {
        func normalize(_ raw: String) -> URL? {
            let s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !s.isEmpty else { return nil }
            if s.hasPrefix("cpmedia:") {
                return api.mediaURL(for: String(s.dropFirst("cpmedia:".count)))
            }
            if s.hasPrefix("//") { return URL(string: "https:" + s) }
            if s.hasPrefix("/edge/v1/client/media/") {
                let id = String(s.dropFirst("/edge/v1/client/media/".count)).components(separatedBy: "?").first ?? ""
                return id.isEmpty ? nil : api.mediaURL(for: id)
            }
            if let u = URL(string: s), u.scheme != nil { return u }
            return nil
        }
        if let s = seg.data.values["url"], let u = normalize(s) { return u }
        if let f = seg.data.values["file"], let u = normalize(f) { return u }
        return nil
    }

    /// 判断消息是否仍在等待服务器回执（本地乐观消息尚未确认）
    func isMessagePending(_ msg: ChatMessage) -> Bool {
        guard msg.localId != nil else { return false }
        return pendingLocalMessageIds.contains(msg.id)
    }

    private func allocateLocalMessageId() -> Int {
        nextLocalMessageId -= 1
        return nextLocalMessageId
    }

    private func makePendingMessage(segments: [MessageSegment], key: ConversationKey, localId: Int) -> ChatMessage {
        let myId = selfUserId ?? me?.userId
        var gid: Int64?
        var gname: String?
        var peer: Int64?
        var mtype = "private"
        switch key {
        case .group(let id):
            gid = id
            gname = groups.first(where: { $0.groupId == id })?.groupName
            mtype = "group"
        case .friend(let id):
            peer = id
        }
        let textParts: [String] = segments.compactMap { seg in
            switch seg.type {
            case "text": return seg.data.values["text"]
            case "image": return "[图片]"
            case "file": return seg.data.values["name"].map { "[文件] \($0)" } ?? "[文件]"
            case "contact":
                return seg.data.values["type"]?.lowercased() == "group" ? "[群名片]" : "[个人名片]"
            default: return nil
            }
        }
        let joined = textParts.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        let replyId = segments.first(where: { $0.type == "reply" })?.data.values["id"].flatMap { Int64($0) }
        let sender = MessageSender(userId: myId, nickname: me?.nickname, avatar: me?.avatar)
        return ChatMessage(seq: nil, messageId: nil, messageSeq: nil, messageType: mtype,
                           groupId: gid, groupName: gname, userId: myId, selfId: myId,
                           sender: sender, time: Int(Date().timeIntervalSince1970),
                           text: joined.isEmpty ? nil : joined, rawMessage: nil,
                           segments: segments, replyTo: replyId, isSelf: true, peerId: peer,
                           systemEventIcon: nil, localId: localId)
    }

    /// 回执或实时回声到达后，原地升级本地消息并触发勾选动画
    private func acknowledgePendingMessage(localId: Int, with serverMsg: ChatMessage, in key: ConversationKey) {
        if var list = messagesByConversation[key] {
            if let seq = serverMsg.seq {
                list.removeAll { $0.localId != localId && $0.seq == seq }
            }
            let upgraded = serverMsg.withLocalId(localId)
            if let idx = list.firstIndex(where: { $0.localId == localId }) {
                list[idx] = upgraded
            } else if let seq = serverMsg.seq, let idx = list.firstIndex(where: { $0.seq == seq }) {
                list[idx] = upgraded
            } else if !list.contains(where: { $0.seq != nil && $0.seq == serverMsg.seq }) {
                list.append(upgraded)
            }
            messagesByConversation[key] = dedupeSort(list)
        }
        pendingLocalMessageIds.remove(localId)
    }

    private func sendSegments(_ segments: [MessageSegment], to key: ConversationKey) async throws {
        // 先本地插入一条待发送消息（不显示勾），收到服务器响应后再确认
        let localId = allocateLocalMessageId()
        let pending = makePendingMessage(segments: segments, key: key, localId: localId)
        pendingLocalMessageIds.insert(localId)
        messagesByConversation[key] = dedupeSort((messagesByConversation[key] ?? []) + [pending])

        let res: SendResultData
        do {
            switch key {
            case .group(let gid):
                res = try await api.send(groupId: gid, userId: nil, segments: segments)
            case .friend(let uid):
                res = try await api.send(groupId: nil, userId: uid, segments: segments)
            }
        } catch {
            if var list = messagesByConversation[key] {
                list.removeAll { $0.localId == localId }
                messagesByConversation[key] = list
            }
            pendingLocalMessageIds.remove(localId)
            throw error
        }
        if let msg = res.message {
            acknowledgePendingMessage(localId: localId, with: msg, in: key)
            updatePreview(msg)
            appendSearchIndex(msg)
            if let seq = msg.seq { latestSeq = max(latestSeq, seq) }
        } else {
            if var list = messagesByConversation[key] {
                list.removeAll { $0.localId == localId }
                messagesByConversation[key] = list
            }
            pendingLocalMessageIds.remove(localId)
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
            let before = list
            list.removeAll { $0.id == msg.id }
            if list != before {
                messagesByConversation[key] = list
                saveConversationCache(key)
            }
        }
        let oldSearch = searchMessages
        searchMessages.removeAll { $0.id == msg.id }
        if searchMessages != oldSearch { saveSearchCache() }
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
                if error.isOfflineError { bannerError = error.localizedDescription }
            }
        }
    }

    // MARK: - 实时消息处理

    private func matchesPendingLocal(_ pending: ChatMessage, _ server: ChatMessage) -> Bool {
        guard pending.isMine, server.isMine else { return false }
        let pt = pending.segments?.map(\.type) ?? []
        let st = server.segments?.map(\.type) ?? []
        if !pt.isEmpty && pt == st { return true }
        let ptext = (pending.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let stext = (server.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !ptext.isEmpty && ptext == stext
    }

    private func ingest(_ incoming: ChatMessage, isReplay: Bool) {
        let msg = incoming.markingSelf(meId: selfUserId ?? me?.userId)
        if let seq = msg.seq { latestSeq = max(latestSeq, seq) }
        updatePreview(msg)
        appendSearchIndex(msg)
        guard let key = conversationKey(for: msg) else { return }
        if var list = messagesByConversation[key] {
            if let idx = list.firstIndex(where: { $0.id == msg.id || (msg.seq != nil && $0.seq == msg.seq) }) {
                // 保留本地稳定 id，避免回声把待确认气泡替换成新 id 造成闪动
                let lid = list[idx].localId
                list[idx] = msg.withLocalId(lid)
                if let lid { pendingLocalMessageIds.remove(lid) }
            } else if msg.isMine,
                      let pIdx = list.firstIndex(where: {
                          guard $0.localId != nil, pendingLocalMessageIds.contains($0.id) else { return false }
                          return matchesPendingLocal($0, msg)
                      }) {
                // 实时回声先于 HTTP 回执到达：原地升级，保留本地 id 触发勾选动画
                let lid = list[pIdx].localId
                if let seq = msg.seq {
                    list.removeAll { $0.localId != lid && $0.seq == seq }
                }
                if let newIdx = list.firstIndex(where: { $0.localId == lid }) {
                    list[newIdx] = msg.withLocalId(lid)
                } else {
                    list.append(msg.withLocalId(lid))
                }
                if let lid { pendingLocalMessageIds.remove(lid) }
            } else if !list.contains(where: { $0.id == msg.id }) {
                list.append(msg)
            }
            messagesByConversation[key] = dedupeSort(list)
        }
    }

    // MARK: - 群事件解码与入库

    private func eventName(_ uid: Int64?, groupId: Int64?, selfId: Int64?) -> String {
        guard let uid else { return "有人" }
        if let selfId, uid == selfId { return "你" }
        if let name = groupDisplayName(uid, groupId: groupId) { return name }
        return "QQ \(uid)"
    }

    private func eventPhrase(_ who: String, _ action: String) -> String {
        who == "你" ? "你\(action)" : "\(who) \(action)"
    }

    private func formatEventDuration(_ seconds: Int) -> String {
        if seconds >= 86400 && seconds % 86400 == 0 { return "\(seconds / 86400) 天" }
        if seconds >= 3600 && seconds % 3600 == 0 { return "\(seconds / 3600) 小时" }
        if seconds >= 60 && seconds % 60 == 0 { return "\(seconds / 60) 分钟" }
        return "\(max(1, seconds)) 秒"
    }

    /// 把 OneBot notice/request 事件翻译成用户可读的系统事件；无法识别/无需展示时返回 nil
    private func formatEvent(_ ev: OneBotEvent, selfId: Int64?) -> (text: String, icon: String)? {
        let post = (ev.postType ?? "").lowercased()
        let notice = (ev.noticeType ?? "").lowercased()
        let request = (ev.requestType ?? "").lowercased()
        let sub = (ev.subType ?? "").lowercased()
        let gid = ev.groupId
        let user = eventName(ev.userId, groupId: gid, selfId: selfId)
        let op = eventName(ev.operatorId, groupId: gid, selfId: selfId)
        let target = eventName(ev.targetId, groupId: gid, selfId: selfId)
        let raw = (ev.userId != nil && ev.operatorId != nil && ev.operatorId != ev.userId)

        if post == "message_sent" { return nil }

        if post == "request" || request == "group" {
            if request == "group" || request.isEmpty {
                var text = eventPhrase(user, "申请加入群聊")
                let remark = (ev.comment ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if !remark.isEmpty { text += "：\(remark)" }
                return (text, "person.crop.circle.badge.questionmark")
            }
            return nil
        }

        switch notice {
        case "group_increase":
            if sub == "invite", raw, let operatorId = ev.operatorId, operatorId != 0 {
                return (eventPhrase(op, "邀请 \(user) 加入了群聊"), "person.badge.plus")
            }
            if sub == "approve", raw, let operatorId = ev.operatorId, operatorId != 0 {
                return (eventPhrase(user, "加入了群聊"), "person.badge.plus")
            }
            return (eventPhrase(user, "加入了群聊"), "person.badge.plus")
        case "group_decrease":
            switch sub {
            case "kick_me":
                return (ev.userId == selfId || ev.userId == nil ? "你已被移出群聊" : eventPhrase(op, "将 \(user) 移出了群聊"), "person.badge.minus")
            case "kick":
                if raw, let operatorId = ev.operatorId, operatorId != 0 {
                    return (eventPhrase(op, "将 \(user) 移出了群聊"), "person.badge.minus")
                }
                return (eventPhrase(user, "被移出了群聊"), "person.badge.minus")
            default:
                return (eventPhrase(user, "退出了群聊"), "person.badge.minus")
            }
        case "group_admin":
            return (eventPhrase(user, sub == "set" ? "被设为管理员" : "被取消管理员"), "shield.fill")
        case "group_ban":
            if sub == "lift_ban" {
                return (eventPhrase(user, "已被解除禁言"), "speaker.wave.2.fill")
            }
            if let d = ev.duration, d > 0 {
                return (eventPhrase(user, "被禁言 \(formatEventDuration(d))"), "speaker.slash.fill")
            }
            return (eventPhrase(user, "被禁言"), "speaker.slash.fill")
        case "group_recall":
            if raw, let operatorId = ev.operatorId, operatorId != 0 {
                return (eventPhrase(op, "撤回了 \(user) 的一条消息"), "arrow.uturn.backward.circle.fill")
            }
            return (eventPhrase(user, "撤回了一条消息"), "arrow.uturn.backward.circle.fill")
        case "group_card":
            let card = (ev.card ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if card.isEmpty { return (eventPhrase(user, "移除了群名片"), "person.text.rectangle") }
            return (eventPhrase(user, "修改群名片为「\(card)」"), "person.text.rectangle")
        case "group_upload":
            let name = ev.file?.name ?? "文件"
            return (eventPhrase(user, "上传了文件「\(name)」"), "doc.fill")
        case "group_title":
            let title = (ev.title ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if title.isEmpty { return (eventPhrase(user, "移除了群头衔"), "rosette") }
            return (eventPhrase(user, "的群头衔更新为「\(title)」"), "rosette")
        case "notify":
            if sub == "poke" {
                return (eventPhrase(user, "戳了戳 \(ev.targetId == selfId ? "你" : target)"), "hand.point.up.left.fill")
            }
            return nil
        case "group_msg_emoji_like":
            return nil
        case "friend_add":
            return ("你们已成为好友，开始聊天吧", "person.badge.plus")
        case "friend_recall":
            return (ev.userId == selfId ? "你撤回了一条消息" : "对方撤回了一条消息", "arrow.uturn.backward.circle.fill")
        default:
            return nil
        }
    }

    private func stableEventId(_ ev: OneBotEvent) -> Int64 {
        var parts: [String] = []
        parts.append(ev.postType ?? "")
        parts.append(ev.noticeType ?? ev.requestType ?? "")
        parts.append(ev.subType ?? "")
        parts.append(String(ev.groupId ?? 0))
        parts.append(String(ev.userId ?? 0))
        parts.append(String(ev.operatorId ?? 0))
        parts.append(String(ev.targetId ?? 0))
        parts.append(String(ev.messageId ?? 0))
        parts.append(String(ev.time ?? 0))
        parts.append(ev.comment ?? "")
        parts.append(ev.card ?? "")
        parts.append(ev.file?.name ?? "")
        let raw = parts.joined(separator: "|")
        var hash: UInt64 = 1469598103934665603
        for b in raw.utf8 {
            hash ^= UInt64(b)
            hash = hash &* 1099511628211
        }
        let positive = Int64(hash & 0x7FFF_FFFF)
        return -positive - 1
    }

    /// 他人撤回消息时把原消息从本地会话/搜索索引/缓存中移除，避免原内容继续留在列表里
    private func removeMessageForRecall(messageId: Int64?, keyHint: ConversationKey? = nil) {
        guard let messageId else { return }
        let midSeq = Int64(messageId)
        func matches(_ m: ChatMessage) -> Bool {
            if let id = m.messageId, id == messageId { return true }
            if let ms = m.messageSeq, Int64(ms) == midSeq { return true }
            return false
        }
        var keys = Set(messagesByConversation.keys)
        if let keyHint { keys.insert(keyHint) }
        for key in keys {
            guard var list = messagesByConversation[key] else { continue }
            let before = list
            list.removeAll(where: matches)
            if list != before {
                messagesByConversation[key] = list
                saveConversationCache(key)
            }
        }
        let oldSearch = searchMessages
        searchMessages.removeAll(where: matches)
        if searchMessages != oldSearch { saveSearchCache() }
    }

    private func ingestEvent(_ ev: OneBotEvent) {
        let post = (ev.postType ?? "").lowercased()
        guard post != "message_sent" else { return }
        if post == "notice" {
            let nt = (ev.noticeType ?? "").lowercased()
            if nt == "group_recall" || nt == "friend_recall" || nt == "group_msg_recall" {
                var hint: ConversationKey?
                if let gid = ev.groupId { hint = .group(gid) }
                else if let uid = ev.userId, uid != (selfUserId ?? ev.selfId) { hint = .friend(uid) }
                removeMessageForRecall(messageId: ev.messageId, keyHint: hint)
            }
        }
        if post == "request", (ev.requestType ?? "").lowercased() == "friend" {
            friendRequestsRevision += 1
        }
        let myId = selfUserId ?? ev.selfId
        if ev.groupId != nil {
            ensureQQNicknames([ev.userId, ev.operatorId, ev.targetId].compactMap { $0 })
        }
        guard let formatted = formatEvent(ev, selfId: myId) else { return }

        let key: ConversationKey?
        if let gid = ev.groupId {
            // 只展示已知群的事件；若是自己刚加入的新群也放行，等列表刷新后可见
            if groups.contains(where: { $0.groupId == gid }) || ev.userId == myId {
                key = .group(gid)
            } else {
                key = nil
            }
        } else if let uid = ev.userId, uid != myId, friends.contains(where: { $0.userId == uid }) {
            key = .friend(uid)
        } else {
            key = nil
        }
        guard let convKey = key else { return }

        let eventId = stableEventId(ev)
        let when = ev.time ?? Int(Date().timeIntervalSince1970)
        let actorId: Int64? = ev.userId
        let sender: MessageSender? = actorId.map { uid in
            MessageSender(userId: uid,
                          nickname: eventName(uid, groupId: ev.groupId, selfId: myId),
                          card: nil, role: nil,
                          avatar: groupMemberAvatar(groupId: ev.groupId, userId: uid, isGroup: ev.groupId != nil))
        }
        let message = ChatMessage(seq: nil, messageId: eventId, messageSeq: nil,
                                  messageType: ev.groupId == nil ? "private" : "group",
                                  groupId: ev.groupId, groupName: nil,
                                  userId: actorId, selfId: myId, sender: sender,
                                  time: when, text: formatted.text, rawMessage: nil,
                                  segments: nil, replyTo: nil, isSelf: actorId == myId,
                                  peerId: ev.groupId == nil ? (ev.userId ?? ev.targetId) : nil,
                                  systemEventIcon: formatted.icon)
        if var list = eventMessagesByConversation[convKey] {
            if let idx = list.firstIndex(where: { $0.id == eventId }) {
                list[idx] = message
            } else {
                list.append(message)
            }
            if list.count > 200 { list.removeFirst(list.count - 200) }
            eventMessagesByConversation[convKey] = list
        } else {
            eventMessagesByConversation[convKey] = [message]
        }
        // 更新会话列表的最新消息预览
        if let gid = ev.groupId, let idx = groups.firstIndex(where: { $0.groupId == gid }) {
            if when >= (groups[idx].lastMessageAt ?? 0) {
                groups[idx].lastMessageAt = when
                groups[idx].lastText = formatted.text
                groups[idx].lastSenderName = ""
                groups[idx].lastFromSelf = false
            }
        } else if case .friend(let fid) = convKey, let idx = friends.firstIndex(where: { $0.userId == fid }) {
            if when >= (friends[idx].lastMessageAt ?? 0) {
                friends[idx].lastMessageAt = when
                friends[idx].lastText = formatted.text
                friends[idx].lastSenderName = ""
                friends[idx].lastFromSelf = false
            }
        }
    }

    private func groupMemberAvatar(groupId: Int64?, userId: Int64?, isGroup: Bool = true) -> String? {
        guard let userId else { return nil }
        if isGroup, let groupId {
            _ = groupId
            return "https://q1.qlogo.cn/g?b=qq&nk=\(userId)&s=100"
        }
        return "https://q1.qlogo.cn/g?b=qq&nk=\(userId)&s=100"
    }

    private func updatePreview(_ msg: ChatMessage) {
        let senderName = msg.sender?.displayName ?? ""
        let previewText = AstrbotMessageParser.displayText(msg.displayText) ?? msg.displayText
        let t = msg.time ?? Int(Date().timeIntervalSince1970)
        if let gid = msg.groupId, let idx = groups.firstIndex(where: { $0.groupId == gid }) {
            if t >= (groups[idx].lastMessageAt ?? 0) {
                groups[idx].lastMessageAt = t
                groups[idx].lastSeq = msg.seq
                groups[idx].lastText = previewText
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
            friends[idx].lastText = previewText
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
                if error.isOfflineError { break }
                try? await Task.sleep(nanoseconds: 1_200_000_000)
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
            let next = Array(merged.suffix(1500))
            if next != searchMessages {
                searchMessages = next
                saveSearchCache()
            }
            if let ls = data.latestSeq { latestSeq = max(latestSeq, ls) }
        } catch {
            if showError, error.isOfflineError { bannerError = error.localizedDescription }
        }
    }
    // MARK: - 截图/演示数据（仅 -QLPreviewDemo YES 时启用，不访问网络）

    private func applyDemoData() {
        pendingLocalMessageIds = []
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
        func gm(_ seq: Int, _ uid: Int64, _ name: String, _ text: String, _ ago: Int, mine: Bool = false,
                segments: [MessageSegment]? = nil, replyTo: Int64? = nil) -> ChatMessage {
            let sender = MessageSender(userId: uid, nickname: name, avatar: mine ? self.me?.avatar : avatarByUser[uid])
            return ChatMessage(seq: seq, messageId: Int64(900000 + seq), messageSeq: seq, messageType: "group",
                               groupId: gid, groupName: gname, userId: uid, selfId: meId, sender: sender,
                               time: now - ago, text: text, segments: segments, replyTo: replyTo, isSelf: mine)
        }
        let demoImageURL = "https://raw.githubusercontent.com/zcy20130330/douyin-ios/qinglan-chat-ios/QinglanChat/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png"
        var groupMsgs: [ChatMessage] = [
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
            gm(1070, 193415929, "晚风", "今晚八点集合～", 90),
            gm(1071, 921400473, "星野", "[图片]", 30, segments: [
                MessageSegment(type: "image", data: SegmentData(values: ["url": demoImageURL, "file": "demo.png"]))
            ]),
            gm(1072, meId, "可乐味の雷碧", "@晚风 好，十点见", 25, mine: true, replyTo: Int64(900000 + 1064)),
            gm(1073, 921400473, "星野", "额", 20, replyTo: Int64(900000 + 1072)),
            gm(1074, 473204883, "阿哲", "[卡片消息]", 15, segments: [
                MessageSegment(type: "json", data: SegmentData(values: [
                    "data": "{\"app\":\"com.tencent.tuwen.lua\",\"meta\":{\"news\":{\"title\":\"我能用脚打游戏！\",\"desc\":\"UP主：阿叶睡不醒QAQ-房间号：1893011217\",\"tag\":\"哔哩哔哩\",\"preview\":\"\(demoImageURL)\",\"jumpUrl\":\"https://b23.tv/pxgFjRE\"}},\"prompt\":\"[分享]我能用脚打游戏！\",\"view\":\"news\"}"
                ]))
            ]),
            gm(1075, 473204883, "阿哲", "[个人名片]", 10, segments: [
                MessageSegment(type: "contact", data: SegmentData(values: ["type": "qq", "id": "193415929"]))
            ]),
            gm(1079, 473204883, "阿哲", "[表情]", 8, segments: [
                MessageSegment(type: "face", data: SegmentData(values: ["id": "14"]))
            ]),
            gm(1080, 473204883, "阿哲", "😊 [微笑] 系统😊 QQ[微笑] [赞]", 7)
        ]
        if UserDefaults.standard.string(forKey: "QLPreview") == "chat-cards" {
            let feedJSON = "{\"app\": \"com.tencent.feed.lua\", \"view\": \"feed\", \"prompt\": \"群相册《游园会》\", \"meta\": {\"feed\": {\"cover\": \"\(demoImageURL)\", \"title\": \"群相册《游园会》\", \"tagName\": \"群相册\", \"forwardMessage\": \"上传 6 张图片\", \"jumpUrl\": \"mqzone://arouse/groupalbum\", \"legacyUrl\": \"https://h5.qzone.qq.com/groupphoto\", \"picNum\": 6}}}"
            let annJSON = "{\"app\": \"com.tencent.mannounce\", \"view\": \"main\", \"prompt\": \"[群公告]本周六晚八点群内建筑大赛，欢迎报名参加～\", \"meta\": {\"mannounce\": {\"cr\": 1, \"encode\": 1, \"title\": \"576k5YWs5ZGK\", \"text\": \"5pys5ZGo5YWt5pma5YWr54K5576k5YaF5bu6562R5aSn6LWb77yM5qyi6L+O5oql5ZCN5Y+C5Yqg772e\", \"uin\": \"473204883\"}}}"
            let mdContent = "[](%7B%22version%22%3A2%7D)\n### 🍹功能主菜单\n[@可乐味の雷碧](mqqapi://markdown/mention) 欢迎回来～\n> 来自: 幻梦\n今日运势: **大吉**"
            let kbRows = "[{\"buttons\": [{\"label\": \"菜单\", \"data\": \"menu\"}, {\"label\": \"签到\", \"data\": \"sign\"}]}, {\"buttons\": [{\"label\": \"抽签\", \"data\": \"draw\"}, {\"label\": \"帮助\", \"data\": \"help\"}, {\"label\": \"道具\", \"data\": \"item\"}]}]"
            groupMsgs.append(gm(1076, 473204883, "阿哲", "[卡片消息]", 8, segments: [
                MessageSegment(type: "json", data: SegmentData(values: ["data": feedJSON]))
            ]))
            groupMsgs.append(gm(1077, 921400473, "星野", "[卡片消息]", 7, segments: [
                MessageSegment(type: "json", data: SegmentData(values: ["data": annJSON]))
            ]))
            groupMsgs.append(gm(1078, 3136560962, "小北", "[机器人卡片]", 6, segments: [
                MessageSegment(type: "markdown", data: SegmentData(values: ["content": mdContent])),
                MessageSegment(type: "inline_keyboard", data: SegmentData(values: ["rows": kbRows]))
            ]))
        }
        // 仅用于「连续消息吸顶头像」预览：在星野的连续发言中插入多条消息，便于截图确认吸顶位置
        if UserDefaults.standard.string(forKey: "QLPreview") == "chat-sticky" {
            let extras = (1...6).map { idx in
                gm(2001 + idx, 921400473, "星野", "连续消息 \(idx)", 320 - idx * 10)
            }
            groupMsgs.insert(contentsOf: extras, at: 10)
        }
        messagesByConversation[.group(gid)] = groupMsgs
        hasMoreOlder[.group(gid)] = true

        func demoEvent(_ tag: Int, _ icon: String, _ text: String, _ ago: Int) -> ChatMessage {
            ChatMessage(seq: nil, messageId: Int64(-800000 - tag), messageSeq: nil, messageType: "group",
                        groupId: gid, groupName: gname, userId: nil, selfId: meId, sender: nil,
                        time: now - ago, text: text, isSelf: false, systemEventIcon: icon)
        }
        eventMessagesByConversation[.group(gid)] = [
            demoEvent(1, "shield.fill", "星野 被设为管理员", 75),
            demoEvent(2, "person.badge.plus", "松饼 加入了群聊", 60)
        ]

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

        friendProfiles = [
            "193415929": FriendProfile(userId: 193415929, nickname: "晚风", remark: nil,
                                       sex: "male", age: 18, birthdayYear: 2008,
                                       birthdayMonth: 8, birthdayDay: 18,
                                       avatar: friendAvatar(193415929))
        ]
        groupMembersByGroup["612812383"] = ConversationInfoSheet.demoMembers
    }
}


/// 解析群聊文本里的 @QQ号 与群事件占位符 “QQ 123456”
private enum QQTextResolver {
    private static let atRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9_.])@([0-9]{5,12})(?![0-9])")
    private static let qqRegex = try! NSRegularExpression(pattern: "(?<![A-Za-z0-9])QQ[ \\t]*([0-9]{5,12})(?![0-9])", options: [.caseInsensitive])

    static func qqIDs(in text: String) -> [Int64] {
        guard text.contains("@") || text.range(of: "QQ", options: [.caseInsensitive]) != nil else { return [] }
        let ns = text as NSString
        let full = NSRange(location: 0, length: ns.length)
        var ids: [Int64] = []
        for m in atRegex.matches(in: text, range: full) where m.numberOfRanges > 1 {
            if let uid = Int64(ns.substring(with: m.range(at: 1))) { ids.append(uid) }
        }
        for m in qqRegex.matches(in: text, range: full) where m.numberOfRanges > 1 {
            if let uid = Int64(ns.substring(with: m.range(at: 1))) { ids.append(uid) }
        }
        return ids
    }

    static func resolveMentions(in text: String, nameFor: (Int64) -> String?) -> String {
        replace(atRegex, in: text) { uid in
            if let n = nameFor(uid)?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                return "@\(n)"
            }
            return "@\(uid)"
        }
    }

    static func resolveQQPlaceholders(in text: String, nameFor: (Int64) -> String?) -> String {
        replace(qqRegex, in: text) { uid in
            if let n = nameFor(uid)?.trimmingCharacters(in: .whitespacesAndNewlines), !n.isEmpty {
                return n
            }
            return "QQ \(uid)"
        }
    }

    private static func replace(_ regex: NSRegularExpression, in text: String,
                                transform: (Int64) -> String) -> String {
        let ns = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: ns.length))
        guard !matches.isEmpty else { return text }
        var out = ""
        var cursor = 0
        for m in matches {
            if m.range.location > cursor {
                out += ns.substring(with: NSRange(location: cursor, length: m.range.location - cursor))
            }
            if m.numberOfRanges > 1, let uid = Int64(ns.substring(with: m.range(at: 1))) {
                out += transform(uid)
            } else {
                out += ns.substring(with: m.range)
            }
            cursor = m.range.location + m.range.length
        }
        if cursor < ns.length { out += ns.substring(from: cursor) }
        return out
    }
}
