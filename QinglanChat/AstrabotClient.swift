import Foundation

struct AstrabotPlugin: Identifiable, Hashable, Codable {
    let id: String
    var name: String
    var version: String
    var author: String
    var desc: String
    var enabled: Bool
    var failed: Bool
    var error: String?
}

struct AstrabotOption: Identifiable, Hashable, Codable {
    let id: String
    let name: String
    let detail: String
}

enum AstrabotError: LocalizedError {
    case notConfigured
    case badURL
    case http(Int, String)
    case server(String)
    case decode(String)
    case network(String)

    var errorDescription: String? {
        switch self {
        case .notConfigured: return "请先填写 Astrabot 服务地址和 API Key"
        case .badURL: return "Astrabot 服务地址格式不正确"
        case .http(let code, let msg): return msg.isEmpty ? "请求失败（HTTP \(code)）" : "\(msg)（HTTP \(code)）"
        case .server(let msg): return msg
        case .decode(let msg): return "数据解析失败：\(msg)"
        case .network(let msg): return "网络错误：\(msg)"
        }
    }
}

@MainActor
final class AstrabotClient {
    static let shared = AstrabotClient()

    private let trustDelegate: SelfSignedTrustDelegate
    private let session: URLSession

    private init() {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 20
        cfg.timeoutIntervalForResource = 45
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        let d = SelfSignedTrustDelegate()
        self.trustDelegate = d
        self.session = URLSession(configuration: cfg, delegate: d, delegateQueue: nil)
    }

    // MARK: - Demo data (仅 `-QLPreviewDemo YES` 截图使用)

    static let demoPlugins: [AstrabotPlugin] = [
        AstrabotPlugin(id: "astrbot_plugin_video_contact", name: "视频理解", version: "v1.4.2", author: "zcy",
                       desc: "解析分享的视频链接，提取字幕、评论和关键画面后交给模型理解。",
                       enabled: true, failed: false, error: nil),
        AstrabotPlugin(id: "astrbot_plugin_mc_status", name: "MC 服务器状态", version: "v2.1.0", author: "止戈垣",
                       desc: "查询 212 / 温州 / liam 节点在线人数、TPS 与版本信息。",
                       enabled: true, failed: false, error: nil),
        AstrabotPlugin(id: "astrbot_plugin_weather", name: "天气查询", version: "v1.0.8", author: "community",
                       desc: "按城市查询实时天气与未来几天预报。",
                       enabled: true, failed: false, error: nil),
        AstrabotPlugin(id: "astrbot_plugin_group_guard", name: "群管助手", version: "v0.9.5", author: "鼬子树",
                       desc: "自动欢迎新成员、关键词撤回与刷屏检测。",
                       enabled: false, failed: false, error: nil),
        AstrabotPlugin(id: "astrbot_plugin_music", name: "点歌台", version: "v1.2.3", author: "community",
                       desc: "通过语音卡片搜索并点播音乐。",
                       enabled: false, failed: false, error: nil),
    ]

    static let demoConfigProfiles: [AstrabotOption] = [
        AstrabotOption(id: "default", name: "默认配置文件", detail: "全部已启用插件 · MiniMax-M2.7"),
        AstrabotOption(id: "guarded", name: "群聊防刷屏", detail: "仅群管与视频理解插件"),
    ]

    static let demoPersonas: [AstrabotOption] = [
        AstrabotOption(id: "astra", name: "Astra", detail: "默认人格"),
        AstrabotOption(id: "nakoko", name: "可乐味の雷碧", detail: "群聊活跃人格"),
    ]

    // MARK: - Request

    private func endpoint(_ path: String, query: [URLQueryItem] = []) throws -> URL {
        let base = SettingsStore.shared.normalizedAstrabotBase
        guard !base.isEmpty, var comps = URLComponents(string: base) else { throw AstrabotError.notConfigured }
        var basePath = comps.path
        while basePath.hasSuffix("/") { basePath.removeLast() }
        comps.path = basePath + "/api/v1" + path
        if !query.isEmpty { comps.queryItems = query }
        guard let url = comps.url else { throw AstrabotError.badURL }
        return url
    }

    private func rawRequest(_ path: String, method: String = "GET", query: [URLQueryItem] = [], body: [String: Any]? = nil) async throws -> Any {
        let key = SettingsStore.shared.astrabotAPIKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard SettingsStore.shared.astrabotConfigured else { throw AstrabotError.notConfigured }
        let url = try endpoint(path, query: query)
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.timeoutInterval = 20
        req.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        req.setValue(key, forHTTPHeaderField: "X-API-Key")
        req.setValue("application/json", forHTTPHeaderField: "Accept")
        if let body = body {
            req.httpBody = try JSONSerialization.data(withJSONObject: body)
            req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: req)
        } catch {
            throw AstrabotError.network(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw AstrabotError.http(0, "") }
        let obj = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
        let message = (obj?["message"] as? String) ?? (obj?["error"] as? String) ?? (obj?["detail"] as? String) ?? ""
        if http.statusCode == 401 { throw AstrabotError.http(401, "API Key 无效或未通过认证") }
        if http.statusCode == 403 { throw AstrabotError.http(403, message.isEmpty ? "API Key 权限不足" : message) }
        guard (200...299).contains(http.statusCode) else {
            throw AstrabotError.http(http.statusCode, message)
        }
        guard let parsed = obj else { throw AstrabotError.decode("服务器返回了非 JSON 响应") }
        if let status = parsed["status"] as? String, status.lowercased() != "ok" {
            throw AstrabotError.server((parsed["message"] as? String) ?? (parsed["error"] as? String) ?? "操作失败")
        }
        return parsed["data"] ?? parsed
    }

    // MARK: - Plugins

    func fetchPlugins() async throws -> [AstrabotPlugin] {
        let data = try await rawRequest("/plugins", query: [URLQueryItem(name: "include_reserved", value: "false")])
        let rows = (data as? [[String: Any]]) ?? ((data as? [String: Any])?["plugins"] as? [[String: Any]]) ?? []
        return rows.compactMap(Self.parsePlugin)
    }

    func setPluginEnabled(pluginId: String, enabled: Bool) async throws {
        _ = try await rawRequest("/plugins/enabled", method: "PATCH", body: [
            "plugin_id": pluginId,
            "enabled": enabled
        ])
    }

    func reloadPlugin(pluginId: String) async throws {
        _ = try await rawRequest("/plugins/reload", method: "POST", body: ["plugin_id": pluginId])
    }

    // MARK: - Configs / Personas

    func fetchConfigProfiles() async throws -> [AstrabotOption] {
        let data = try await rawRequest("/config-profiles")
        return Self.parseOptions(data, preferredKeys: ["profiles", "configs", "items"])
    }

    func fetchPersonas() async throws -> [AstrabotOption] {
        let data = try await rawRequest("/personas")
        return Self.parseOptions(data, preferredKeys: ["personas", "items"])
    }

    func testConnection() async throws -> String {
        do {
            let profiles = try await fetchConfigProfiles()
            return "连接成功 · 读取到 \(profiles.count) 个配置文件"
        } catch let err as AstrabotError {
            if case .http(403, _) = err {
                let plugins = try await fetchPlugins()
                return "连接成功 · 读取到 \(plugins.count) 个插件"
            }
            throw err
        }
    }

    // MARK: - Parsing helpers

    private static func str(_ dict: [String: Any], _ keys: [String]) -> String {
        for key in keys {
            if let s = dict[key] as? String, !s.isEmpty { return s }
            if let n = dict[key] as? NSNumber { return n.stringValue }
        }
        return ""
    }

    private static func parsePlugin(_ dict: [String: Any]) -> AstrabotPlugin? {
        let id = str(dict, ["root_dir_name", "plugin_id", "id", "name"])
        guard !id.isEmpty else { return nil }
        let name = str(dict, ["display_name", "name", "plugin_name", "root_dir_name"])
        let enabled = (dict["activated"] as? Bool) ?? (dict["enabled"] as? Bool) ?? (dict["active"] as? Bool) ?? false
        let failed = (dict["failed"] as? Bool) ?? false
        let error = str(dict, ["error"])
        return AstrabotPlugin(
            id: id,
            name: name.isEmpty ? id : name,
            version: str(dict, ["version", "ver"]),
            author: str(dict, ["author", "author_name"]),
            desc: str(dict, ["desc", "description", "short_desc", "summary"]),
            enabled: enabled,
            failed: failed,
            error: error.isEmpty ? nil : error
        )
    }

    private static func parseOptions(_ data: Any, preferredKeys: [String]) -> [AstrabotOption] {
        var rows: [[String: Any]] = []
        if let arr = data as? [[String: Any]] {
            rows = arr
        } else if let dict = data as? [String: Any] {
            for key in preferredKeys {
                if let arr = dict[key] as? [[String: Any]] {
                    rows = arr
                    break
                }
            }
            if rows.isEmpty {
                // 有些版本返回 { "id": { ... } } 这种字典映射
                for (k, v) in dict {
                    if var item = v as? [String: Any] {
                        if item["id"] == nil && item["config_id"] == nil && item["persona_id"] == nil {
                            item["id"] = k
                        }
                        rows.append(item)
                    }
                }
            }
        }
        var seen = Set<String>()
        var out: [AstrabotOption] = []
        for row in rows {
            let id = str(row, ["id", "config_id", "profile_id", "persona_id", "name", "config_name"])
            guard !id.isEmpty, seen.insert(id).inserted else { continue }
            let name = str(row, ["name", "config_name", "display_name", "persona", "title", "id"])
            let detail = str(row, ["description", "desc", "detail", "model", "provider", "provider_id"])
            out.append(AstrabotOption(id: id, name: name.isEmpty ? id : name, detail: detail))
        }
        return out
    }
}