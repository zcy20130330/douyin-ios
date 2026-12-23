import SwiftUI
import UIKit

/// 主屏 3D Touch 快捷操作（UIApplicationShortcutItem）对应的动作
enum QLQuickAction: String {
    case scan = "com.qinglan.chat.quickaction.scan"
    case transferFile = "com.qinglan.chat.quickaction.transfer"
    case search = "com.qinglan.chat.quickaction.search"
    case contacts = "com.qinglan.chat.quickaction.contacts"
}

final class QLQuickActionCenter: ObservableObject {
    static let shared = QLQuickActionCenter()

    @Published var pendingAction: QLQuickAction?
    @Published var showScanner = false
    @Published var showFileTransfer = false

    private init() {}

    @discardableResult
    func receive(_ item: UIApplicationShortcutItem) -> Bool {
        guard let action = QLQuickAction(rawValue: item.type) else { return false }
        pendingAction = action
        return true
    }

    func takePendingAction() -> QLQuickAction? {
        defer { pendingAction = nil }
        return pendingAction
    }
}

/// 按 Apple 官方「Add Home Screen quick actions」文档接入 3D Touch 快捷操作：
/// 冷启动从 scene connectionOptions.shortcutItem 取，热启动走 windowScene(_:performActionFor:completionHandler:)。
final class QLSceneDelegate: NSObject, UIWindowSceneDelegate {
    func scene(_ scene: UIScene,
               willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        if let item = connectionOptions.shortcutItem {
            DispatchQueue.main.async {
                QLQuickActionCenter.shared.receive(item)
            }
        }
    }

    func windowScene(_ windowScene: UIWindowScene,
                     performActionFor shortcutItem: UIApplicationShortcutItem,
                     completionHandler: @escaping (Bool) -> Void) {
        DispatchQueue.main.async {
            let handled = QLQuickActionCenter.shared.receive(shortcutItem)
            completionHandler(handled)
        }
    }
}

final class QLAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let configuration = UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
        if connectingSceneSession.role == .windowApplication {
            configuration.delegateClass = QLSceneDelegate.self
        }
        return configuration
    }
}

@main
struct QinglanChatApp: App {
    @UIApplicationDelegateAdaptor(QLAppDelegate.self) private var appDelegate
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
