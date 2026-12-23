import Foundation
import Security
import UIKit

enum APIError: LocalizedError {
    case badURL
    case badResponse
    case http(Int, String)
    case server(String)
    case decode(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .badURL: return "服务器地址格式不正确"
        case .badResponse: return "服务器返回了无法识别的响应"
        case .http(let code, let msg): return msg.isEmpty ? "请求失败（HTTP \(code)）" : "\(msg)（HTTP \(code)）"
        case .server(let msg): return msg
        case .decode(let msg): return "数据解析失败：\(msg)"
        case .network(let msg): return "网络错误：\(msg)"
        }
    }
}

extension Error {
    /// 是否属于「断网 / 连不上服务器」类错误：只有这类失败才提示用户，其余失败一律静默自动重试
    var isOfflineError: Bool {
        if let e = self as? APIError {
            if case .network = e { return true }
            return false
        }
        if let e = self as? AstrabotError {
            if case .network = e { return true }
            return false
        }
        if let e = self as? URLError {
            switch e.code {
            case .notConnectedToInternet, .networkConnectionLost, .timedOut, .cannotConnectToHost,
                 .cannotFindHost, .dnsLookupFailed, .dataNotAllowed, .internationalRoamingOff:
                return true
            default:
                return false
            }
        }
        let ns = self as NSError
        guard ns.domain == NSURLErrorDomain else { return false }
        switch ns.code {
        case NSURLErrorNotConnectedToInternet, NSURLErrorNetworkConnectionLost,
             NSURLErrorTimedOut, NSURLErrorCannotConnectToHost, NSURLErrorCannotFindHost,
             NSURLErrorDNSLookupFailed, NSURLErrorDataNotAllowed, NSURLErrorInternationalRoamingOff:
            return true
        default:
            return false
        }
    }

    /// 是否值得静默重试（鉴权失败、地址错误重试没有意义）
    var isRetryableFailure: Bool {
        if let e = self as? APIError {
            switch e {
            case .http(let code, _):
                return code == 408 || code == 429 || (500...599).contains(code)
            case .network, .server, .decode, .badResponse:
                return true
            case .badURL:
                return false
            }
        }
        if let e = self as? AstrabotError {
            switch e {
            case .network, .server, .decode: return true
            case .http(let code, _):
                return code == 408 || code == 429 || (500...599).contains(code)
            case .badURL, .notConfigured: return false
            }
        }
        return true
    }
}

/// 静默自动重试：非断网类失败自动重试若干次，最终仍失败才把错误抛给调用方
@discardableResult
func qlRetryTransient<T>(attempts: Int = 3, initialDelay: UInt64 = 500_000_000,
                         _ operation: () async throws -> T) async throws -> T {
    var lastError: Error?
    let total = max(1, attempts)
    for attempt in 0..<total {
        do {
            return try await operation()
        } catch {
            lastError = error
            if !error.isRetryableFailure || attempt >= total - 1 { break }
            let delay = initialDelay * UInt64(attempt + 1)
            try? await Task.sleep(nanoseconds: delay)
        }
    }
    throw lastError ?? APIError.server("操作失败")
}

final class SelfSignedTrustDelegate: NSObject, URLSessionDelegate {
    func urlSession(_ session: URLSession, didReceive challenge: URLAuthenticationChallenge, completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void) {
        if challenge.protectionSpace.authenticationMethod == NSURLAuthenticationMethodServerTrust,
           let trust = challenge.protectionSpace.serverTrust {
            completionHandler(.useCredential, URLCredential(trust: trust))
        } else {
            completionHandler(.performDefaultHandling, nil)
        }
    }
}

struct SendRequest: Encodable {
    let groupId: Int64?
    let userId: Int64?
    let message: [MessageSegment]

    enum CodingKeys: String, CodingKey {
        case groupId = "group_id"
        case userId = "user_id"
        case message
    }
}

@MainActor
final class APIClient {
    static let shared = APIClient()

    private let trustDelegate: SelfSignedTrustDelegate
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 180
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let d = SelfSignedTrustDelegate()
        self.trustDelegate = d
        self.session = URLSession(configuration: cfg, delegate: d, delegateQueue: nil)
    }

    private var baseURLString: String {
        SettingsStore.shared.normalizedBase
    }

    private func endpointURL(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        guard var comps = URLComponents(string: baseURLString) else { throw APIError.badURL }
        var basePath = comps.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        comps.path = basePath + "/edge/v1/client" + path
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw APIError.badURL }
        return url
    }

    private func request<T: Decodable>(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil, contentType: String? = nil, timeout: TimeInterval = 30) async throws -> T {
        try await qlRetryTransient(attempts: 3) {
            try await self.requestOnce(path, method: method, query: query, body: body, contentType: contentType, timeout: timeout)
        }
    }

    private func requestOnce<T: Decodable>(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: Data? = nil, contentType: String? = nil, timeout: TimeInterval = 30) async throws -> T {
        let url = try endpointURL(path, query: query)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = timeout
        req.setValue(SettingsStore.shared.edgeKey, forHTTPHeaderField: "X-Access-Key")
        if let body = body { req.httpBody = body }
        if let contentType = contentType { req.setValue(contentType, forHTTPHeaderField: "Content-Type") }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        if let env = try? decoder.decode(APIEnvelope<T>.self, from: data) {
            if env.ok, let d = env.data {
                return d
            }
            if let msg = env.error?.message, !msg.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                throw APIError.server(msg)
            }
        }
        if http.statusCode == 404 {
            throw APIError.http(404, "接口不可用或鉴权失败，请检查 Key 与服务器地址")
        }
        if http.statusCode == 401 {
            throw APIError.http(401, "鉴权失败，请检查 Access Key")
        }
        do {
            let env = try decoder.decode(APIEnvelope<T>.self, from: data)
            if env.ok, let d = env.data {
                return d
            }
            throw APIError.server(env.error?.message ?? "请求失败（HTTP \(http.statusCode)）")
        } catch let e as APIError {
            throw e
        } catch {
            if let raw = String(data: data, encoding: .utf8), !raw.hasPrefix("{") {
                throw APIError.http(http.statusCode, "服务器返回非 JSON 响应")
            }
            throw APIError.decode(error.localizedDescription)
        }
    }

    // MARK: - REST API

    func me() async throws -> MeData {
        try await request("/me")
    }

    func groups() async throws -> GroupsData {
        try await request("/groups")
    }

    func friends() async throws -> FriendsData {
        try await request("/friends")
    }

    func friendProfile(userId: Int64) async throws -> FriendProfile {
        try await request("/friends/\(userId)/profile", timeout: 25)
    }

    func setFriendRemark(userId: Int64, remark: String) async throws -> FriendRemarkResult {
        struct Body: Encodable { let remark: String }
        struct Wrapper: Decodable { let userId: Int64?; let remark: String? }
        let data = try await request("/friends/\(userId)/remark", method: "POST",
                                     body: try JSONEncoder().encode(Body(remark: remark)),
                                     contentType: "application/json", timeout: 25) as Wrapper
        return FriendRemarkResult(userId: data.userId ?? userId, remark: data.remark ?? remark)
    }

    func messages(groupId: Int64? = nil, userId: Int64? = nil, sinceSeq: Int? = nil, beforeSeq: Int? = nil, limit: Int = 100) async throws -> MessagesData {
        var items: [URLQueryItem] = [URLQueryItem(name: "limit", value: String(max(1, min(limit, 500))))]
        if let groupId = groupId { items.append(URLQueryItem(name: "group_id", value: String(groupId))) }
        if let userId = userId { items.append(URLQueryItem(name: "user_id", value: String(userId))) }
        if let sinceSeq = sinceSeq { items.append(URLQueryItem(name: "since_seq", value: String(sinceSeq))) }
        if let beforeSeq = beforeSeq { items.append(URLQueryItem(name: "before_seq", value: String(beforeSeq))) }
        return try await request("/messages", query: items)
    }

    func groupMembers(groupId: Int64) async throws -> GroupMembersData {
        try await request("/groups/\(groupId)/members")
    }

    func groupHistory(groupId: Int64, count: Int = 30, messageSeq: Int? = nil) async throws -> HistoryData {
        var items: [URLQueryItem] = [URLQueryItem(name: "count", value: String(max(1, min(count, 100))))]
        if let messageSeq = messageSeq { items.append(URLQueryItem(name: "message_seq", value: String(messageSeq))) }
        return try await request("/groups/\(groupId)/history", query: items)
    }

    func privateHistory(userId: Int64, count: Int = 30, messageSeq: Int? = nil) async throws -> HistoryData {
        var items: [URLQueryItem] = [URLQueryItem(name: "count", value: String(max(1, min(count, 100))))]
        if let messageSeq = messageSeq { items.append(URLQueryItem(name: "message_seq", value: String(messageSeq))) }
        return try await request("/private/\(userId)/history", query: items)
    }

    func send(groupId: Int64?, userId: Int64?, segments: [MessageSegment]) async throws -> SendResultData {
        let payload = SendRequest(groupId: groupId, userId: userId, message: segments)
        let body = try JSONEncoder().encode(payload)
        return try await request("/messages/send", method: "POST", body: body, contentType: "application/json", timeout: 45)
    }

    func deleteMessage(messageId: Int64) async throws -> DeleteResultData {
        try await qlRetryTransient(attempts: 3) {
            try await self.deleteMessageOnce(messageId: messageId)
        }
    }

    private func deleteMessageOnce(messageId: Int64) async throws -> DeleteResultData {
        struct Body: Encodable {
            let message_id: Int64
        }
        let body = try JSONEncoder().encode(Body(message_id: messageId))
        struct Wrapper: Decodable { let messageId: Int64? }
        let url = try endpointURL("/messages/delete")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(SettingsStore.shared.edgeKey, forHTTPHeaderField: "X-Access-Key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = body
        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw APIError.http((response as? HTTPURLResponse)?.statusCode ?? 0, "撤回失败")
        }
        let decoder = JSONDecoder()
        decoder.keyDecodingStrategy = .convertFromSnakeCase
        let env = try decoder.decode(APIEnvelope<Wrapper>.self, from: data)
        if env.ok { return DeleteResultData(messageId: env.data?.messageId ?? messageId) }
        throw APIError.server(env.error?.message ?? "撤回失败")
    }

    func uploadMedia(data: Data, filename: String, mime: String) async throws -> MediaUploadData {
        let boundary = "Boundary-\(UUID().uuidString)"
        var body = Data()
        let safeName = filename.replacingOccurrences(of: "\"", with: "").replacingOccurrences(of: "\r", with: "").replacingOccurrences(of: "\n", with: "")
        if let s = "--\(boundary)\r\n".data(using: .utf8) { body.append(s) }
        if let s = "Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n".data(using: .utf8) { body.append(s) }
        if let s = "Content-Type: \(mime)\r\n\r\n".data(using: .utf8) { body.append(s) }
        body.append(data)
        if let s = "\r\n--\(boundary)--\r\n".data(using: .utf8) { body.append(s) }
        return try await request("/media", method: "POST", body: body, contentType: "multipart/form-data; boundary=\(boundary)", timeout: 120)
    }

    /// 调用 212 网关的 OneBot HTTP relay，返回 OneBot 响应里的 `data` 字段
    func relayRequest(_ action: String, params: [String: Any] = [:]) async throws -> Any {
        try await qlRetryTransient(attempts: 3) {
            try await self.relayRequestOnce(action, params: params)
        }
    }

    private func relayRequestOnce(_ action: String, params: [String: Any]) async throws -> Any {
        let url = try endpointURL("/relay/\(action)")
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = 30
        req.setValue(SettingsStore.shared.edgeKey, forHTTPHeaderField: "X-Access-Key")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.httpBody = try JSONSerialization.data(withJSONObject: params)
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw APIError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw APIError.badResponse }
        if http.statusCode == 404 { throw APIError.http(404, "接口不可用或鉴权失败，请检查 Key 与服务器地址") }
        if http.statusCode == 401 { throw APIError.http(401, "鉴权失败，请检查 Access Key") }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw APIError.decode("服务器返回了无法识别的响应")
        }
        let status = obj["status"] as? String
        let retcode = (obj["retcode"] as? NSNumber)?.intValue ?? (obj["retcode"] as? Int)
        if status == "ok" && retcode == 0 { return obj["data"] ?? [:] }
        let msg = (obj["wording"] as? String) ?? (obj["message"] as? String) ?? (obj["error"] as? String) ?? "操作失败"
        throw APIError.server(msg)
    }

    /// 调用 212 网关的 OneBot HTTP relay 并忽略返回数据（写操作）
    func relayAction(_ action: String, params: [String: Any]) async throws {
        _ = try await relayRequest(action, params: params)
    }

    func mediaURL(for id: String) -> URL? {
        guard var comps = URLComponents(string: baseURLString) else { return nil }
        var basePath = comps.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        comps.path = basePath + "/edge/v1/client/media/\(id)"
        comps.queryItems = [URLQueryItem(name: "key", value: SettingsStore.shared.edgeKey)]
        return comps.url
    }

    // MARK: - 合并转发 / 语音解析

    /// 拉取合并转发聊天记录节点（QQ `get_forward_msg`）
    func forwardMessages(id: String) async throws -> [QQForwardNode] {
        let data = try await relayRequest("get_forward_msg", params: ["id": id])
        return QQForwardNode.parseList(from: data)
    }

    /// 语音消息通过 relay 的 `get_record` 转成 WAV 数据（多数情况返回 base64）
    func recordAudio(file: String?, url: String?) async throws -> Data? {
        let source = (file?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
            ?? (url?.trimmingCharacters(in: .whitespacesAndNewlines)).flatMap { $0.isEmpty ? nil : $0 }
        guard let source else { throw APIError.decode("语音地址为空") }
        let data = try await relayRequest("get_record", params: ["file": source, "out_format": "wav"])
        if let dict = data as? [String: Any] {
            if let b64 = dict["base64"] as? String, !b64.isEmpty {
                if let decoded = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) {
                    return decoded
                }
            }
            if let fallback = (dict["url"] as? String) ?? (dict["file"] as? String),
               let url = Self.downloadURL(from: fallback) {
                return try await downloadRaw(url)
            }
        }
        if let b64 = data as? String, let decoded = Data(base64Encoded: b64, options: .ignoreUnknownCharacters) {
            return decoded
        }
        return nil
    }

    func privateFileURL(userId: Int64, fileId: String) async throws -> String? {
        let data = try await relayRequest("get_private_file_url", params: ["user_id": userId, "file_id": fileId])
        return (data as? [String: Any])?["url"] as? String
    }

    func groupFileURL(groupId: Int64, fileId: String) async throws -> String? {
        let data = try await relayRequest("get_group_file_url", params: ["group_id": groupId, "file_id": fileId])
        return (data as? [String: Any])?["url"] as? String
    }

    /// 下载直链字节（供文件打开 / 另存为共用，自动处理 http:80 → https:443 回退）
    func downloadBytes(urlString: String) async throws -> Data {
        guard let url = Self.downloadURL(from: urlString) else { throw APIError.decode("文件地址不可用") }
        return try await downloadRaw(url)
    }

    private static func downloadURL(from raw: String) -> URL? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasPrefix("//") { s = "https:" + s }
        if s.lowercased().hasPrefix("http://") { s = "https://" + String(s.dropFirst(7)) }
        return URL(string: s)
    }

    /// 下载直链；原 http:80 连接被重置时回退到同域 https:443
    private func downloadRaw(_ url: URL) async throws -> Data {
        do {
            let (data, _) = try await session.data(from: url)
            return data
        } catch {
            guard var comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
                  comps.scheme?.lowercased() == "http", comps.port == 80 else { throw error }
            comps.scheme = "https"
            comps.port = 443
            guard let fallback = comps.url else { throw error }
            let (data, _) = try await session.data(from: fallback)
            return data
        }
    }

    // MARK: - 控制台

    func consoleOverview() async throws -> ConsoleOverview {
        try await request("/console/overview", timeout: 40)
    }

    func setConsoleProviderKey(target: String, key: String) async throws -> ConsoleProviderKeyResult {
        struct Body: Encodable {
            let target: String
            let key: String
        }
        let body = try JSONEncoder().encode(Body(target: target, key: key))
        return try await request("/console/provider_key", method: "POST", body: body,
                                 contentType: "application/json", timeout: 110)
    }

    // MARK: - 入群申请

    func groupJoinRequests(groupId: Int64) async throws -> GroupJoinRequestsData {
        try await request("/groups/\(groupId)/join-requests", timeout: 40)
    }

    func decideGroupJoinRequest(groupId: Int64, flag: String, approve: Bool) async throws -> GroupJoinDecisionResult {
        struct Body: Encodable {
            let flag: String
            let approve: Bool
        }
        let body = try JSONEncoder().encode(Body(flag: flag, approve: approve))
        return try await request("/groups/\(groupId)/join-requests/decision", method: "POST",
                                 body: body, contentType: "application/json", timeout: 40)
    }

    // MARK: - 好友申请

    func friendRequests() async throws -> FriendRequestsData {
        try await request("/friend-requests", timeout: 40)
    }

    func decideFriendRequest(flag: String, approve: Bool) async throws -> FriendDecisionResult {
        struct Body: Encodable {
            let flag: String
            let approve: Bool
        }
        let body = try JSONEncoder().encode(Body(flag: flag, approve: approve))
        return try await request("/friend-requests/decision", method: "POST",
                                 body: body, contentType: "application/json", timeout: 40)
    }

    func websocketURL(sinceSeq: Int?) -> URL? {
        guard var comps = URLComponents(string: baseURLString) else { return nil }
        comps.scheme = (comps.scheme == "https") ? "wss" : "ws"
        var basePath = comps.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        comps.path = basePath + "/edge/v1/client/ws"
        var items = [URLQueryItem(name: "key", value: SettingsStore.shared.edgeKey)]
        if let sinceSeq = sinceSeq {
            items.append(URLQueryItem(name: "since_seq", value: String(sinceSeq)))
        }
        // 多客户端同时在线：每个安装实例一个稳定 client_id，并上报平台/设备/版本
        let ud = UserDefaults.standard
        var cid = ud.string(forKey: "ql_client_id") ?? ""
        if cid.isEmpty {
            cid = UUID().uuidString
            ud.set(cid, forKey: "ql_client_id")
        }
        let ver = (Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String) ?? "1.0"
        items.append(URLQueryItem(name: "client_id", value: cid))
        items.append(URLQueryItem(name: "platform", value: "ios"))
        items.append(URLQueryItem(name: "device", value: UIDevice.current.name))
        items.append(URLQueryItem(name: "version", value: ver))
        comps.queryItems = items
        return comps.url
    }
}
