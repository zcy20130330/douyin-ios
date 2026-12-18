import Foundation

struct Author: Codable, Hashable {
    var nickname: String? = nil
    var sec_uid: String? = nil
    var unique_id: String? = nil
    var avatar: String? = nil
}

struct VideoStats: Codable, Hashable {
    var digg_count: Int? = nil
    var comment_count: Int? = nil
    var collect_count: Int? = nil
    var share_count: Int? = nil
    var play_count: Int? = nil
}

struct VideoItem: Codable, Identifiable, Hashable {
    var aweme_id: String
    var desc: String? = nil
    var create_time: Int? = nil
    var duration: Int? = nil
    var author: Author? = nil
    var stats: VideoStats? = nil
    var cover_url: String? = nil
    var video_url: String? = nil
    var music_url: String? = nil
    var images: [String]? = nil
    var share_url: String? = nil

    var id: String { aweme_id }
}

struct FeedResponse: Codable {
    var count: Int? = nil
    var source: String? = nil
    var type: String? = nil
    var items: [VideoItem]
}

struct CommentUser: Codable, Hashable {
    var nickname: String? = nil
    var sec_uid: String? = nil
    var unique_id: String? = nil
}

struct CommentItem: Codable, Identifiable, Hashable {
    var cid: String? = nil
    var text: String? = nil
    var digg_count: Int? = nil
    var create_time: Int? = nil
    var ip_label: String? = nil
    var reply_count: Int? = nil
    var is_author: Bool? = nil
    var user: CommentUser? = nil

    var id: String { cid ?? "\(user?.nickname ?? "")-\(text ?? "")" }
}

struct CommentsResponse: Codable {
    var count: Int? = nil
    var source: String? = nil
    var items: [CommentItem]
}

struct ActionResponse: Codable {
    var action: String? = nil
    var aweme_id: String? = nil
    var content: String? = nil
    var success: Bool? = nil
}

struct ErrorEnvelope: Codable {
    var ok: Bool? = nil
    var error: String? = nil
}

// MARK: - 私信

struct ChatConversation: Codable, Identifiable, Hashable {
    var index: Int? = nil
    var name: String
    var last_message: String? = nil
    var time: String? = nil
    var avatar: String? = nil
    var unread: String? = nil
    var tag: String? = nil

    var id: String { "\(index ?? -1)-\(name)" }
}

struct ChatConversationsResponse: Codable {
    var count: Int? = nil
    var total_loaded: Int? = nil
    var items: [ChatConversation]
}

struct ChatMessage: Codable, Identifiable, Hashable {
    var id: String
    var from_me: Bool? = nil
    var type: String? = nil
    var text: String? = nil
    var author: String? = nil
    var cover: String? = nil
}

struct ChatMessagesResponse: Codable {
    var conversation: String? = nil
    var index: Int? = nil
    var count: Int? = nil
    var messages: [ChatMessage]
}

struct ChatSendResponse: Codable {
    var success: Bool? = nil
    var conversation: String? = nil
    var index: Int? = nil
    var message_id: String? = nil
    var from_me: Bool? = nil
    var type: String? = nil
    var text: String? = nil
}