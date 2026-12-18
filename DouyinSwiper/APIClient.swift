import Foundation

enum APIError: LocalizedError {
    case badURL
    case server(status: Int, message: String)
    case decoding(String)
    case transport(String)

    var errorDescription: String? {
        switch self {
        case .badURL:
            return "服务器地址无效，请到设置里检查"
        case .server(let status, let message):
            return "HTTP \(status): \(message)"
        case .decoding(let msg):
            return "数据解析失败: \(msg)"
        case .transport(let msg):
            return msg
        }
    }
}

struct APIClient {
    var baseURL: String
    var apiKey: String

    private func makeURL(_ path: String, query: [(String, String)] = []) throws -> URL {
        var base = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while base.hasSuffix("/") { base.removeLast() }
        guard var comps = URLComponents(string: base + path) else { throw APIError.badURL }
        if !query.isEmpty {
            comps.queryItems = (comps.queryItems ?? []) + query.map { URLQueryItem(name: $0.0, value: $0.1) }
        }
        guard let url = comps.url else { throw APIError.badURL }
        return url
    }

    private func request<T: Decodable>(
        _ method: String,
        _ path: String,
        query: [(String, String)] = [],
        body: [String: Any]? = nil
    ) async throws -> T {
        let url = try makeURL(path, query: query)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 120
        req.setValue(apiKey, forHTTPHeaderField: "X-API-Key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: req)
        } catch {
            throw APIError.transport("网络请求失败: \(error.localizedDescription)")
        }
        guard let http = response as? HTTPURLResponse else {
            throw APIError.transport("没有收到 HTTP 响应")
        }
        guard (200..<300).contains(http.statusCode) else {
            var msg = String(data: data, encoding: .utf8) ?? "请求失败"
            if let env = try? JSONDecoder().decode(ErrorEnvelope.self, from: data), let e = env.error, !e.isEmpty {
                msg = e
            }
            throw APIError.server(status: http.statusCode, message: String(msg.prefix(400)))
        }
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch {
            throw APIError.decoding("\(error)")
        }
    }

    func feed(count: Int = 10, keywords: String? = nil) async throws -> FeedResponse {
        var q: [(String, String)] = [("count", String(count))]
        if let k = keywords, !k.isEmpty { q.append(("keywords", k)) }
        return try await request("GET", "/api/feed", query: q)
    }

    func search(q: String, count: Int = 20) async throws -> FeedResponse {
        try await request("GET", "/api/search", query: [("q", q), ("count", String(count)), ("type", "video")])
    }

    func comments(id: String, count: Int = 50) async throws -> CommentsResponse {
        try await request("GET", "/api/video/\(id)/comments", query: [("count", String(count))])
    }

    func like(id: String, unlike: Bool = false) async throws -> ActionResponse {
        try await request("POST", "/api/video/\(id)/like", body: ["action": unlike ? "unlike" : "like"])
    }

    func favorite(id: String, unfavorite: Bool = false) async throws -> ActionResponse {
        try await request("POST", "/api/video/\(id)/favorite", body: ["action": unfavorite ? "unfavorite" : "favorite"])
    }

    func comment(id: String, content: String) async throws -> ActionResponse {
        try await request("POST", "/api/video/\(id)/comment", body: ["content": content])
    }

    struct HealthResponse: Decodable {
        var status: String?
        var version: String?
        var logged_in_cookie: Bool?
    }

    func health() async throws -> HealthResponse {
        try await request("GET", "/health")
    }

    // MARK: - 私信（服务端用无头浏览器操作抖音网页私信，单次约 8~15 秒）

    func chatConversations(limit: Int = 30) async throws -> ChatConversationsResponse {
        try await request("GET", "/api/chat/conversations", query: [("limit", String(limit))])
    }

    func chatMessages(conv: String, limit: Int = 40) async throws -> ChatMessagesResponse {
        try await request("GET", "/api/chat/messages", query: [("conv", conv), ("limit", String(limit))])
    }

    func chatSend(conv: String, text: String) async throws -> ChatSendResponse {
        try await request("POST", "/api/chat/send", body: ["conv": conv, "text": text])
    }
}