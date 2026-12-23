import Foundation

@MainActor
final class ChatSocket: ObservableObject {
    @Published var connected = false {
        didSet { if oldValue != connected { onStateChange?(connected) } }
    }
    @Published var lastError: String? {
        didSet { if oldValue != lastError { onErrorChange?(lastError) } }
    }

    var onStateChange: ((Bool) -> Void)?
    var onErrorChange: ((String?) -> Void)?
    var onHello: ((Int?) -> Void)?
    /// 多客户端在线：同时在线总数 + 设备列表（原始字典）
    var onPresence: ((Int, [[String: Any]]) -> Void)?
    var onMessage: ((ChatMessage, Bool) -> Void)?
    var onEvent: ((OneBotEvent) -> Void)?
    var onSyncRequired: ((Int, Int) -> Void)?
    var sinceProvider: (() -> Int?)?

    private var session: URLSession?
    private var task: URLSessionWebSocketTask?
    private var pingTask: Task<Void, Never>?
    private var reconnectTask: Task<Void, Never>?
    private var shouldRun = false
    private var retryDelay: Double = 1.5

    func connect(sinceSeq: Int?) {
        shouldRun = true
        open(sinceSeq: sinceSeq)
    }

    func disconnect() {
        shouldRun = false
        reconnectTask?.cancel()
        reconnectTask = nil
        pingTask?.cancel()
        pingTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        connected = false
    }

    private func open(sinceSeq: Int?) {
        guard shouldRun else { return }
        reconnectTask?.cancel()
        reconnectTask = nil
        pingTask?.cancel()
        pingTask = nil
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil

        guard let url = APIClient.shared.websocketURL(sinceSeq: sinceSeq) else {
            lastError = "WebSocket 地址无效"
            return
        }
        let cfg = URLSessionConfiguration.default
        let delegate = SelfSignedTrustDelegate()
        let sess = URLSession(configuration: cfg, delegate: delegate, delegateQueue: nil)
        session = sess
        let t = sess.webSocketTask(with: url)
        t.maximumMessageSize = 16 * 1024 * 1024
        task = t
        t.resume()
        receiveLoop(t)
        pingTask = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 25 * 1_000_000_000)
                if Task.isCancelled { break }
                await MainActor.run {
                    self?.sendPing()
                }
            }
        }
    }

    private func sendPing() {
        guard let t = task else { return }
        guard let data = try? JSONSerialization.data(withJSONObject: ["type": "ping"]),
              let text = String(data: data, encoding: .utf8) else { return }
        t.send(.string(text)) { _ in }
    }

    private func receiveLoop(_ t: URLSessionWebSocketTask) {
        t.receive { [weak self] result in
            Task { @MainActor in
                guard let self = self else { return }
                guard self.task === t else { return }
                switch result {
                case .success(let msg):
                    switch msg {
                    case .string(let text):
                        self.handleText(text)
                    case .data(let data):
                        if let text = String(data: data, encoding: .utf8) {
                            self.handleText(text)
                        }
                    @unknown default:
                        break
                    }
                    self.receiveLoop(t)
                case .failure(let error):
                    self.lastError = error.localizedDescription
                    self.connected = false
                    self.scheduleReconnect()
                }
            }
        }
    }

    private func scheduleReconnect() {
        guard shouldRun else { return }
        reconnectTask?.cancel()
        let delay = retryDelay
        retryDelay = min(retryDelay * 1.6, 10)
        reconnectTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(delay * 1_000_000_000))
            if Task.isCancelled { return }
            await MainActor.run {
                guard let self = self, self.shouldRun else { return }
                self.open(sinceSeq: self.sinceProvider?())
            }
        }
    }

    private func handleText(_ text: String) {
        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return }
        let type = (obj["type"] as? String) ?? ""
        switch type {
        case "hello":
            connected = true
            retryDelay = 1.5
            let d = obj["data"] as? [String: Any]
            onHello?(asInt(d?["latest_seq"]))
            if let d = d, let count = asInt(d["online_clients"]) {
                let clients = d["clients"] as? [[String: Any]] ?? []
                onPresence?(max(1, count), clients)
            }
        case "presence":
            let d = obj["data"] as? [String: Any]
            let count = asInt(d?["online_clients"]) ?? 1
            let clients = d?["clients"] as? [[String: Any]] ?? []
            onPresence?(max(1, count), clients)
        case "message", "message_sent":
            guard let d = obj["data"], JSONSerialization.isValidJSONObject(d),
                  let dd = try? JSONSerialization.data(withJSONObject: d) else { return }
            let forcedSelf = (type == "message_sent")
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            if let decoded = try? decoder.decode(ChatMessage.self, from: dd) {
                let m = forcedSelf ? decoded.copy(isSelf: true) : decoded
                onMessage?(m, (obj["replay"] as? Bool) ?? false)
            } else if let dict = d as? [String: Any],
                      let m = ChatMessage.fromOneBotEvent(dict, forceSelf: forcedSelf) {
                onMessage?(m, (obj["replay"] as? Bool) ?? false)
            }
        case "event":
            // 212 网关会把 OneBot 的 notice / request / message_sent 事件原样广播过来
            guard let d = obj["data"], JSONSerialization.isValidJSONObject(d),
                  let dd = try? JSONSerialization.data(withJSONObject: d) else { return }
            if let dict = d as? [String: Any] {
                let postType = (dict["post_type"] as? String) ?? ""
                let msgType = (dict["message_type"] as? String) ?? ""
                if postType == "message_sent"
                    || (postType == "message" && (msgType == "group" || msgType == "private"))
                    || dict["message_id"] != nil && (dict["message"] != nil || dict["raw_message"] != nil) {
                    if let m = ChatMessage.fromOneBotEvent(dict, forceSelf: postType == "message_sent") {
                        onMessage?(m, false)
                        return
                    }
                }
            }
            let decoder = JSONDecoder()
            decoder.keyDecodingStrategy = .convertFromSnakeCase
            if let ev = try? decoder.decode(OneBotEvent.self, from: dd) {
                onEvent?(ev)
            }
        case "sync_required":
            let d = obj["data"] as? [String: Any]
            let from = asInt(d?["from_seq"]) ?? 0
            let latest = asInt(d?["latest_seq"]) ?? 0
            onSyncRequired?(from, latest)
        case "pong":
            break
        default:
            break
        }
    }

    private func asInt(_ v: Any?) -> Int? {
        if let i = v as? Int { return i }
        if let n = v as? NSNumber { return n.intValue }
        if let s = v as? String { return Int(s) }
        return nil
    }

    func sendAction(_ action: String, params: [String: Any] = [:], echo: String? = nil) {
        guard let t = task else { return }
        var obj: [String: Any] = ["action": action, "params": params]
        if let echo = echo { obj["echo"] = echo }
        guard let data = try? JSONSerialization.data(withJSONObject: obj),
              let text = String(data: data, encoding: .utf8) else { return }
        t.send(.string(text)) { _ in }
    }
}
