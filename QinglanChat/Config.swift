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
    @Published var astrabotBaseURL: String {
        didSet { UserDefaults.standard.set(astrabotBaseURL, forKey: "ql_astrabotBaseURL") }
    }
    @Published var astrabotAPIKey: String {
        didSet { UserDefaults.standard.set(astrabotAPIKey, forKey: "ql_astrabotAPIKey") }
    }
    @Published var astrabotUsername: String {
        didSet { UserDefaults.standard.set(astrabotUsername, forKey: "ql_astrabotUsername") }
    }
    @Published var astrabotConfigID: String {
        didSet { UserDefaults.standard.set(astrabotConfigID, forKey: "ql_astrabotConfigID") }
    }
    @Published var astrabotPersonaID: String {
        didSet { UserDefaults.standard.set(astrabotPersonaID, forKey: "ql_astrabotPersonaID") }
    }

    private init() {
        let d = UserDefaults.standard
        self.baseURL = d.string(forKey: "ql_baseURL") ?? "https://36.213.18.212:38443"
        self.edgeKey = d.string(forKey: "ql_edgeKey") ?? ""
        if d.object(forKey: "allowSelfSigned") == nil {
            d.set(true, forKey: "allowSelfSigned")
        }
        self.allowSelfSigned = d.object(forKey: "allowSelfSigned") as? Bool ?? true
        self.astrabotBaseURL = d.string(forKey: "ql_astrabotBaseURL") ?? ""
        self.astrabotAPIKey = d.string(forKey: "ql_astrabotAPIKey") ?? ""
        self.astrabotUsername = d.string(forKey: "ql_astrabotUsername") ?? "qinglan"
        self.astrabotConfigID = d.string(forKey: "ql_astrabotConfigID") ?? ""
        self.astrabotPersonaID = d.string(forKey: "ql_astrabotPersonaID") ?? ""
    }

    var normalizedBase: String {
        var s = baseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    var normalizedAstrabotBase: String {
        var s = astrabotBaseURL.trimmingCharacters(in: .whitespacesAndNewlines)
        while s.hasSuffix("/") { s.removeLast() }
        return s
    }

    var astrabotConfigured: Bool {
        !normalizedAstrabotBase.isEmpty && !astrabotAPIKey.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
}
