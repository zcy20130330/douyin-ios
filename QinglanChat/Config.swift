import Foundation

@MainActor
final class SettingsStore: ObservableObject {
    static let shared = SettingsStore()

    // MARK: 固定服务器配置（不可在 App 内修改）
    let normalizedBase = "https://36.213.18.212:38443"
    let edgeKey = "3902c8f91c6e2233ffb11ee30d6b6d729a606f18"
    let allowSelfSigned = true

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
        self.astrabotBaseURL = d.string(forKey: "ql_astrabotBaseURL") ?? ""
        self.astrabotAPIKey = d.string(forKey: "ql_astrabotAPIKey") ?? ""
        self.astrabotUsername = d.string(forKey: "ql_astrabotUsername") ?? "qinglan"
        self.astrabotConfigID = d.string(forKey: "ql_astrabotConfigID") ?? ""
        self.astrabotPersonaID = d.string(forKey: "ql_astrabotPersonaID") ?? ""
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
