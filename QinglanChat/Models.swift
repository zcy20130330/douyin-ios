import Foundation

// MARK: - 通用响应包装

struct APIErrorBody: Decodable {
    let code: String?
    let message: String?
}

struct APIEnvelope<T: Decodable>: Decodable {
    let ok: Bool
    let data: T?
    let error: APIErrorBody?
}

// MARK: - 弹性数值解码

func flexInt64<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Int64? {
    if let v = try? c.decode(Int64.self, forKey: k) { return v }
    if let d = try? c.decode(Double.self, forKey: k) { return Int64(d) }
    if let s = try? c.decode(String.self, forKey: k) {
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if let i = Int64(t) { return i }
        if let d = Double(t) { return Int64(d) }
    }
    return nil
}

func flexInt<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Int? {
    return flexInt64(c, k).map { Int($0) }
}

func flexBool<K: CodingKey>(_ c: KeyedDecodingContainer<K>, _ k: K) -> Bool? {
    if let v = try? c.decode(Bool.self, forKey: k) { return v }
    if let i = try? c.decode(Int.self, forKey: k) { return i != 0 }
    if let s = try? c.decode(String.self, forKey: k) { return s == "true" || s == "1" }
    return nil
}

// MARK: - 自己 / 群 / 好友

struct MeData: Decodable {
    let userId: Int64?
    let nickname: String?
    let avatar: String?
    let online: Bool?
    let latestSeq: Int?
    let serverTime: Int?
}

struct GroupsData: Decodable {
    let groups: [GroupItem]
    let count: Int?
    let latestSeq: Int?
}

struct GroupItem: Decodable, Identifiable, Hashable {
    let groupId: Int64
    var groupName: String?
    var remark: String?
    let avatar: String?
    let memberCount: Int?
    let maxMemberCount: Int?
    var lastMessageAt: Int?
    var lastSeq: Int?
    var lastText: String?
    var lastSenderName: String?
    var lastFromSelf: Bool?

    var id: Int64 { groupId }
    var displayName: String {
        if let r = remark, !r.trimmingCharacters(in: .whitespaces).isEmpty { return r }
        if let n = groupName, !n.isEmpty { return n }
        return "群 \(groupId)"
    }
}

struct FriendsData: Decodable {
    let friends: [FriendItem]
    let count: Int?
}

struct FriendItem: Decodable, Identifiable, Hashable {
    let userId: Int64
    let nickname: String?
    let remark: String?
    let avatar: String?
    var lastMessageAt: Int?
    var lastSeq: Int?
    var lastText: String?
    var lastSenderName: String?
    var lastFromSelf: Bool?

    enum CodingKeys: String, CodingKey {
        case userId, uin, qq, nickname, remark, avatar
        case lastMessageAt, lastSeq, lastText, lastSenderName, lastFromSelf
    }

    init(userId: Int64, nickname: String?, remark: String?, avatar: String?,
         lastMessageAt: Int? = nil, lastSeq: Int? = nil, lastText: String? = nil,
         lastSenderName: String? = nil, lastFromSelf: Bool? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.remark = remark
        self.avatar = avatar
        self.lastMessageAt = lastMessageAt
        self.lastSeq = lastSeq
        self.lastText = lastText
        self.lastSenderName = lastSenderName
        self.lastFromSelf = lastFromSelf
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let uid = flexInt64(c, .userId) ?? flexInt64(c, .uin) ?? flexInt64(c, .qq) else {
            throw DecodingError.dataCorruptedError(forKey: .userId, in: c,
                                                   debugDescription: "好友缺少 QQ 号字段")
        }
        self.userId = uid
        self.nickname = try? c.decodeIfPresent(String.self, forKey: .nickname)
        self.remark = try? c.decodeIfPresent(String.self, forKey: .remark)
        self.avatar = try? c.decodeIfPresent(String.self, forKey: .avatar)
        self.lastMessageAt = flexInt(c, .lastMessageAt)
        self.lastSeq = flexInt(c, .lastSeq)
        self.lastText = try? c.decodeIfPresent(String.self, forKey: .lastText)
        self.lastSenderName = try? c.decodeIfPresent(String.self, forKey: .lastSenderName)
        self.lastFromSelf = flexBool(c, .lastFromSelf)
    }

    var id: Int64 { userId }
    var displayName: String {
        let r = (remark ?? "").trimmingCharacters(in: .whitespaces)
        if !r.isEmpty { return r }
        if let n = nickname, !n.isEmpty { return n }
        return "QQ \(userId)"
    }
}

// MARK: - 消息段

struct DynamicCodingKey: CodingKey {
    var stringValue: String
    var intValue: Int?
    init?(stringValue: String) { self.stringValue = stringValue; self.intValue = nil }
    init?(intValue: Int) { self.stringValue = String(intValue); self.intValue = intValue }
}

struct SegmentData: Codable, Hashable {
    var values: [String: String]

    init(values: [String: String] = [:]) { self.values = values }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: DynamicCodingKey.self)
        var out: [String: String] = [:]
        for key in c.allKeys {
            if let s = try? c.decode(String.self, forKey: key) {
                out[key.stringValue] = s
            } else if let i = try? c.decode(Int64.self, forKey: key) {
                out[key.stringValue] = String(i)
            } else if let b = try? c.decode(Bool.self, forKey: key) {
                out[key.stringValue] = b ? "true" : "false"
            } else if let d = try? c.decode(Double.self, forKey: key) {
                out[key.stringValue] = String(d)
            }
        }
        self.values = out
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: DynamicCodingKey.self)
        for (k, v) in values {
            guard let key = DynamicCodingKey(stringValue: k) else { continue }
            try c.encode(v, forKey: key)
        }
    }
}

struct MessageSegment: Codable, Hashable {
    var type: String
    var data: SegmentData

    enum CodingKeys: String, CodingKey { case type, data }

    init(type: String, data: SegmentData) {
        self.type = type
        self.data = data
    }

    init(type: String, file: String) {
        self.type = type
        self.data = SegmentData(values: ["file": file])
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.type = (try? c.decode(String.self, forKey: .type)) ?? ""
        self.data = (try? c.decode(SegmentData.self, forKey: .data)) ?? SegmentData()
    }
}

// MARK: - 消息

struct MessageSender: Decodable, Hashable {
    let userId: Int64?
    let nickname: String?
    let card: String?
    let role: String?
    let avatar: String?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, card, role, avatar
    }

    init(userId: Int64?, nickname: String?, card: String? = nil, role: String? = nil, avatar: String? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.card = card
        self.role = role
        self.avatar = avatar
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = flexInt64(c, .userId)
        self.nickname = try? c.decode(String.self, forKey: .nickname)
        self.card = try? c.decode(String.self, forKey: .card)
        self.role = try? c.decode(String.self, forKey: .role)
        self.avatar = try? c.decode(String.self, forKey: .avatar)
    }

    var displayName: String {
        if let card = card, !card.isEmpty { return card }
        if let nickname = nickname, !nickname.isEmpty { return nickname }
        if let uid = userId { return "QQ \(uid)" }
        return "未知"
    }
}

struct ChatMessage: Decodable, Hashable, Identifiable {
    let seq: Int?
    let messageId: Int64?
    let messageSeq: Int?
    let messageType: String?
    let groupId: Int64?
    let groupName: String?
    let userId: Int64?
    let selfId: Int64?
    let sender: MessageSender?
    let time: Int?
    let text: String?
    let rawMessage: String?
    let segments: [MessageSegment]?
    let replyTo: Int64?
    let isSelf: Bool?
    let peerId: Int64?
    /// 群事件（入群/退群/禁言/撤回通知等）使用的系统图标；普通消息为 nil
    let systemEventIcon: String?
    /// 本地乐观消息的稳定 id：发送前创建，服务器回执后仍保留，避免气泡重插和勾选动画跳变
    let localId: Int?

    enum CodingKeys: String, CodingKey {
        case seq, messageId, messageSeq, messageType, groupId, groupName
        case userId, selfId, sender, time, text, rawMessage, segments
        case replyTo, isSelf, peerId, systemEventIcon
    }

    init(seq: Int? = nil, messageId: Int64? = nil, messageSeq: Int? = nil, messageType: String? = "group", groupId: Int64? = nil, groupName: String? = nil, userId: Int64? = nil, selfId: Int64? = nil, sender: MessageSender? = nil, time: Int? = nil, text: String? = nil, rawMessage: String? = nil, segments: [MessageSegment]? = nil, replyTo: Int64? = nil, isSelf: Bool? = nil, peerId: Int64? = nil, systemEventIcon: String? = nil, localId: Int? = nil) {
        self.seq = seq
        self.messageId = messageId
        self.messageSeq = messageSeq
        self.messageType = messageType
        self.groupId = groupId
        self.groupName = groupName
        self.userId = userId
        self.selfId = selfId
        self.sender = sender
        self.time = time
        self.text = text
        self.rawMessage = rawMessage
        self.segments = segments
        self.replyTo = replyTo
        self.isSelf = isSelf
        self.peerId = peerId
        self.systemEventIcon = systemEventIcon
        self.localId = localId
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.seq = flexInt(c, .seq)
        self.messageId = flexInt64(c, .messageId)
        self.messageSeq = flexInt(c, .messageSeq)
        self.messageType = try? c.decode(String.self, forKey: .messageType)
        self.groupId = flexInt64(c, .groupId)
        self.groupName = try? c.decode(String.self, forKey: .groupName)
        self.userId = flexInt64(c, .userId)
        self.selfId = flexInt64(c, .selfId)
        self.sender = try? c.decode(MessageSender.self, forKey: .sender)
        self.time = flexInt(c, .time)
        self.text = try? c.decode(String.self, forKey: .text)
        self.rawMessage = try? c.decode(String.self, forKey: .rawMessage)
        self.segments = try? c.decode([MessageSegment].self, forKey: .segments)
        self.replyTo = flexInt64(c, .replyTo)
        self.isSelf = flexBool(c, .isSelf)
        self.peerId = flexInt64(c, .peerId)
        self.systemEventIcon = try? c.decode(String.self, forKey: .systemEventIcon)
        self.localId = nil
    }

    /// 保留本地稳定 id 生成新副本（用于回执替换、实时回声更新）
    func withLocalId(_ localId: Int?) -> ChatMessage {
        ChatMessage(seq: seq, messageId: messageId, messageSeq: messageSeq, messageType: messageType,
                    groupId: groupId, groupName: groupName, userId: userId, selfId: selfId,
                    sender: sender, time: time, text: text, rawMessage: rawMessage,
                    segments: segments, replyTo: replyTo, isSelf: isSelf, peerId: peerId,
                    systemEventIcon: systemEventIcon, localId: localId)
    }

    var id: Int { localId ?? seq ?? Int(messageId ?? 0) }
    var isSystemEvent: Bool { systemEventIcon != nil }
    var isMine: Bool {
        if let isSelf = isSelf { return isSelf }
        if let selfId = selfId, let userId = userId { return selfId == userId }
        return false
    }
    var displayText: String {
        let t = (text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "[消息]" : t
    }
    var imageSegment: MessageSegment? {
        segments?.first(where: { $0.type == "image" })
    }
    var fileSegment: MessageSegment? {
        segments?.first(where: { $0.type == "file" })
    }
}

// MARK: - OneBot 群事件（WebSocket type=event）

struct OneBotEventFile: Decodable, Hashable {
    let id: String?
    let name: String?
    let size: Int64?
    let busid: Int?
}

/// 兼容 OneBot v11 的 notice / request 事件；解码器使用 convertFromSnakeCase
struct OneBotEvent: Decodable, Hashable {
    let postType: String?
    let messageType: String?
    let subType: String?
    let noticeType: String?
    let requestType: String?
    let groupId: Int64?
    let userId: Int64?
    let operatorId: Int64?
    let targetId: Int64?
    let selfId: Int64?
    let messageId: Int64?
    let time: Int?
    let duration: Int?
    let card: String?
    let comment: String?
    let title: String?
    let file: OneBotEventFile?

    enum CodingKeys: String, CodingKey {
        case postType, messageType, subType, noticeType, requestType
        case groupId, userId, operatorId, targetId, selfId, messageId
        case time, duration, card, comment, title, file
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.postType = try? c.decode(String.self, forKey: .postType)
        self.messageType = try? c.decode(String.self, forKey: .messageType)
        self.subType = try? c.decode(String.self, forKey: .subType)
        self.noticeType = try? c.decode(String.self, forKey: .noticeType)
        self.requestType = try? c.decode(String.self, forKey: .requestType)
        self.groupId = flexInt64(c, .groupId)
        self.userId = flexInt64(c, .userId)
        self.operatorId = flexInt64(c, .operatorId)
        self.targetId = flexInt64(c, .targetId)
        self.selfId = flexInt64(c, .selfId)
        self.messageId = flexInt64(c, .messageId)
        self.time = flexInt(c, .time)
        self.duration = flexInt(c, .duration)
        self.card = try? c.decode(String.self, forKey: .card)
        self.comment = try? c.decode(String.self, forKey: .comment)
        self.title = try? c.decode(String.self, forKey: .title)
        self.file = try? c.decode(OneBotEventFile.self, forKey: .file)
    }
}

struct MessagesData: Decodable {
    let messages: [ChatMessage]
    let hasMore: Bool?
    let nextSeq: Int?
    let latestSeq: Int?
    let groupId: Int64?
    let userId: Int64?
}

struct HistoryData: Decodable {
    let messages: [ChatMessage]
    let count: Int?
}

struct SendResultData: Decodable {
    let messageId: Int64?
    let seq: Int?
    let message: ChatMessage?
}

struct MediaUploadData: Decodable {
    let id: String
    let filename: String?
    let contentType: String?
    let size: Int?
    let kind: String?
    let url: String?
    let onebotPath: String?
    let segment: MessageSegment
}

struct DeleteResultData: Decodable {
    let messageId: Int64?
}

// MARK: - 群成员

struct MemberItem: Decodable, Identifiable, Hashable {
    let userId: Int64
    let nickname: String?
    let card: String?
    let avatar: String?
    let role: String?
    let title: String?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, card, avatar, role, title
    }

    init(userId: Int64, nickname: String? = nil, card: String? = nil, avatar: String? = nil, role: String? = nil, title: String? = nil) {
        self.userId = userId
        self.nickname = nickname
        self.card = card
        self.avatar = avatar
        self.role = role
        self.title = title
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.userId = flexInt64(c, .userId) ?? 0
        self.nickname = try? c.decode(String.self, forKey: .nickname)
        self.card = try? c.decode(String.self, forKey: .card)
        self.avatar = try? c.decode(String.self, forKey: .avatar)
        self.role = try? c.decode(String.self, forKey: .role)
        self.title = try? c.decode(String.self, forKey: .title)
    }

    var id: Int64 { userId }

    var displayName: String {
        if let card = card, !card.trimmingCharacters(in: .whitespaces).isEmpty { return card }
        if let nickname = nickname, !nickname.isEmpty { return nickname }
        return "QQ \(userId)"
    }

    var subtitle: String? {
        if let nickname = nickname, !nickname.isEmpty, nickname != displayName { return nickname }
        if let title = title, !title.isEmpty { return "头衔：\(title)" }
        return nil
    }

    var roleBadge: String? {
        switch role {
        case "owner": return "群主"
        case "admin": return "管理员"
        default: return nil
        }
    }
}

struct GroupMembersData: Decodable {
    let groupId: Int64?
    let members: [MemberItem]
    let count: Int?
}

// MARK: - 群详情 / 群公告 / 精华消息

struct GroupExtraInfo {
    let groupName: String?
    let groupRemark: String?
    let memberCount: Int
    let maxMemberCount: Int
    let description: String?
    let allShut: Bool
}

struct GroupNoticeItem: Identifiable, Hashable {
    let id: String
    let senderId: Int64?
    let publishTime: Int
    let text: String
    let imageURLs: [String]
}

struct EssenceMessageItem: Identifiable, Hashable {
    let id: Int64
    let senderId: Int64?
    let senderNick: String
    let time: Int
    let text: String
    let imageURL: String?
}

// MARK: - 会话与路由模型

enum ConversationKey: Hashable {
    case group(Int64)
    case friend(Int64)

    var isGroup: Bool {
        if case .group = self { return true }
        return false
    }
    var peerId: Int64 {
        switch self {
        case .group(let id): return id
        case .friend(let id): return id
        }
    }
}

struct ChatTarget: Hashable {
    let key: ConversationKey
    let title: String
    let avatar: String?
    let isGroup: Bool
}

struct Conversation: Identifiable, Hashable {
    let key: ConversationKey
    let title: String
    let avatar: String?
    let preview: String
    let time: Int?
    let isGroup: Bool

    var id: String {
        switch key {
        case .group(let id): return "g-\(id)"
        case .friend(let id): return "f-\(id)"
        }
    }
}
