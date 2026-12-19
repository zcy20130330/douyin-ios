import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    @Published var baseURL: String {
        didSet { UserDefaults.standard.set(baseURL, forKey: "ql_baseURL") }
    }
    @Published var edgeKey: String {
        didSet { UserDefaults.standard.set(edgeKey, forKey: "ql_edgeKey") }
    }
    @Published var allowSelfSigned: Bool {
        didSet { UserDefaults.standard.set(allowSelfSigned, forKey: "allowSelfSigned") }
    }

    private init() {
        let d = UserDefaults.standard
        self.baseURL = d.string(forKey: "ql_baseURL") ?? "https://36.213.18.212:38443"
        self.edgeKey = d.string(forKey: "ql_edgeKey") ?? ""
        if d.object(forKey: "allowSelfSigned") == nil {
            d.set(true, forKey: "allowSelfSigned")
        }
        self.allowSelfSigned = d.object(forKey: "allowSelfSigned") as? Bool ?? true
    }

    var normalizedBase: String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }
}
