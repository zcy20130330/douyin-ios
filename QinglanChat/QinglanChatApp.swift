import SwiftUI

@main
struct QinglanChatApp: App {
    @StateObject private var app = AppState()

    var body: some Scene {
        WindowGroup {
            Group {
                if let preview = UserDefaults.standard.string(forKey: "QLPreview"), !preview.isEmpty {
                    PreviewRootView(page: preview)
                } else {
                    RootView()
                }
            }
            .environmentObject(app)
            .tint(Theme.brand)
        }
    }
}
