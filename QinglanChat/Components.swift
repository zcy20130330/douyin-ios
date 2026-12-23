import SwiftUI
import UIKit
import CryptoKit
import PhotosUI

/// 统一的左上角返回按钮：只显示返回箭头，不显示上一页标题文字
struct ChevronBackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
                .foregroundStyle(Color.primary)
        }
        .tint(Color.primary)
        .accessibilityLabel("返回")
    }
}

private struct SheetDismissActionKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// 由当前最外层 sheet 注入：从任意二级页面调用时直接关闭整个 sheet，而不是返回上一层
    var sheetDismissAction: (() -> Void)? {
        get { self[SheetDismissActionKey.self] }
        set { self[SheetDismissActionKey.self] = newValue }
    }
}

/// 每个 sheet 的根内容包一层，捕获该 sheet 自己的 dismiss 并向下注入，
/// 这样嵌套 sheet / 二级页面里的关闭键只会关闭它所属的整个 sheet。
struct SheetDismissScope<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    @ViewBuilder var content: () -> Content

    var body: some View {
        content()
            .environment(\.sheetDismissAction, { dismiss() })
    }
}

extension View {
    func sheetDismissScope() -> some View {
        SheetDismissScope { self }
    }
}

/// 全应用统一的首次查询加载动画：居中的系统进度指示器，下方显示「正在载入」
struct LoadingIndicator: View {
    var body: some View {
        VStack(spacing: 10) {
            ProgressView()
            Text("正在载入")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
    }
}

/// 模态 sheet 右上角关闭按钮（替代返回键）
struct SheetCloseButton: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.sheetDismissAction) private var sheetDismissAction

    var body: some View {
        Button {
            if let sheetDismissAction {
                sheetDismissAction()
            } else {
                dismiss()
            }
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(Color.primary)
                .frame(width: 32, height: 32)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .tint(Color.primary)
        .accessibilityLabel("关闭")
    }
}

extension View {
    /// 模态 sheet 使用右上角关闭键，不显示左上角返回键
    func sheetCloseButton() -> some View {
        self
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    SheetCloseButton()
                }
            }
    }
}

private struct ChevronBackModifier: ViewModifier {
    @Environment(\.sheetDismissAction) private var sheetDismissAction

    func body(content: Content) -> some View {
        content
            .navigationBarBackButtonHidden(true)
            .background(
                InteractivePopGestureHost()
                    .frame(width: 0, height: 0)
                    .allowsHitTesting(false)
            )
            .toolbar {
                ToolbarItem(placement: .navigationBarLeading) {
                    ChevronBackButton()
                }
                ToolbarItem(placement: .navigationBarTrailing) {
                    if sheetDismissAction != nil {
                        SheetCloseButton()
                    }
                }
            }
    }
}

extension View {
    /// 隐藏系统返回文字，统一替换为左上角纯箭头返回按钮；
    /// 在模态 sheet 内的二级页面同时保留右上角关闭键（直接关闭整个 sheet）
    func chevronBackButton() -> some View {
        modifier(ChevronBackModifier())
    }
}

/// 隐藏系统返回按钮后重新启用系统左滑返回手势
struct InteractivePopGestureHost: UIViewControllerRepresentable {
    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIViewController(context: Context) -> HostController {
        let vc = HostController()
        vc.coordinator = context.coordinator
        return vc
    }

    func updateUIViewController(_ uiViewController: HostController, context: Context) {
        uiViewController.coordinator = context.coordinator
        uiViewController.attachGesture()
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var navigationController: UINavigationController?

        func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
            guard let nav = navigationController else { return false }
            return nav.viewControllers.count > 1 && nav.transitionCoordinator == nil
        }

        func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                               shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
            false
        }
    }

    final class HostController: UIViewController {
        weak var coordinator: Coordinator?

        override func loadView() {
            let v = UIView()
            v.backgroundColor = .clear
            v.isUserInteractionEnabled = false
            view = v
        }

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            attachGesture()
        }

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            attachGesture()
        }

        override func viewWillLayoutSubviews() {
            super.viewWillLayoutSubviews()
            attachGesture()
        }

        override func didMove(toParent parent: UIViewController?) {
            super.didMove(toParent: parent)
            DispatchQueue.main.async { [weak self] in self?.attachGesture() }
        }

        private var resolvedNavigationController: UINavigationController? {
            if let nav = navigationController { return nav }
            var p = parent
            while let cur = p {
                if let nav = cur.navigationController { return nav }
                if let nav = cur as? UINavigationController { return nav }
                p = cur.parent
            }
            return nil
        }

        func attachGesture() {
            guard let nav = resolvedNavigationController,
                  let gesture = nav.interactivePopGestureRecognizer else { return }
            coordinator?.navigationController = nav
            gesture.isEnabled = true
            gesture.delegate = coordinator
        }
    }
}

extension View {
    /// 让点击展开的控件只响应点按：长按被消费但不触发任何操作
    func qlTapOnly() -> some View {
        self.highPriorityGesture(
            LongPressGesture(minimumDuration: 0.32)
                .onEnded { _ in }
        )
    }
}

extension View {
    /// iOS 26 原生液态玻璃；旧系统回退到半透明材质
    /// - Parameter interactive: 可点击控件传 true（带按压反馈）；纯展示表面传 false
    @ViewBuilder
    func qlGlass<S: Shape>(in shape: S, interactive: Bool = true) -> some View {
#if compiler(>=6.2)
        if #available(iOS 26.0, *) {
            if interactive {
                self.glassEffect(.regular.interactive(), in: shape)
            } else {
                self.glassEffect(.regular, in: shape)
            }
        } else {
            legacyGlass(shape)
        }
#else
        legacyGlass(shape)
#endif
    }

    @ViewBuilder
    private func legacyGlass<S: Shape>(_ shape: S) -> some View {
        self
            .background(.ultraThinMaterial, in: shape)
            .overlay(shape.stroke(Color.white.opacity(0.55), lineWidth: 0.8))
            .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
    }
}

/// 仅设备自身底部安全区高度（Home Indicator，不含标签栏）
enum QLSafeArea {
    @MainActor
    static var homeIndicatorBottom: CGFloat {
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let windows = scenes.flatMap { $0.windows }
        let window = windows.first(where: { $0.isKeyWindow }) ?? windows.first
        return window?.safeAreaInsets.bottom ?? 0
    }
}

/// 聊天页专用的底部标签栏渐隐/渐显控制：
/// - 推入聊天页时，标签栏随转场一起渐隐（alpha 1 → 0）；
/// - 返回（含左滑返回手势）时，标签栏随转场进度渐显，完全返回后完全显现；
/// - 不使用系统 `.toolbar(.hidden, for: .tabBar)`，这样标签栏始终留在层级里才能做透明度过渡。
struct TabBarFadeHost: UIViewControllerRepresentable {
    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ uiViewController: Controller, context: Context) {}

    final class Controller: UIViewController {
        override func loadView() {
            let v = UIView()
            v.backgroundColor = .clear
            v.isUserInteractionEnabled = false
            view = v
        }

        // MARK: 查找所属的 UITabBarController

        private var hostController: UIViewController? { parent }

        private var resolvedTabBarController: UITabBarController? {
            if let tbc = findInParentChain() { return tbc }
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            let windows = scenes.flatMap { $0.windows }
            let keyWindow = windows.first(where: { $0.isKeyWindow }) ?? windows.first
            if let root = keyWindow?.rootViewController, let tbc = findInSubtree(root) { return tbc }
            return nil
        }

        private func findInParentChain() -> UITabBarController? {
            var cur: UIViewController? = self
            while let c = cur {
                if let tbc = c as? UITabBarController { return tbc }
                if let tbc = c.tabBarController { return tbc }
                cur = c.parent
            }
            return nil
        }

        private func findInSubtree(_ vc: UIViewController) -> UITabBarController? {
            if let tbc = vc as? UITabBarController { return tbc }
            if let presented = vc.presentedViewController, let tbc = findInSubtree(presented) { return tbc }
            for child in vc.children {
                if let tbc = findInSubtree(child) { return tbc }
            }
            return nil
        }

        /// 当前页面是否正被导航栈移除（返回 / 弹出），用于排除相机全屏页等普通模态覆盖的情况
        private var isLeavingNavigationStack: Bool {
            if let host = hostController {
                if host.isMovingFromParent { return true }
                if let nav = host.navigationController ?? navigationController {
                    return !nav.viewControllers.contains(where: { $0 === host })
                }
            }
            return isMovingFromParent
        }

        // MARK: 转场联动

        override func viewWillAppear(_ animated: Bool) {
            super.viewWillAppear(animated)
            guard let tabBar = resolvedTabBarController?.tabBar else { return }
            tabBar.isUserInteractionEnabled = false
            if let coordinator = transitionCoordinator {
                _ = coordinator.animate(alongsideTransition: { _ in
                    tabBar.alpha = 0
                }, completion: { _ in
                    tabBar.alpha = 0
                    tabBar.isUserInteractionEnabled = false
                })
            } else {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
                    tabBar.alpha = 0
                }
            }
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            guard isLeavingNavigationStack, let tabBar = resolvedTabBarController?.tabBar else { return }
            if let coordinator = transitionCoordinator {
                _ = coordinator.animate(alongsideTransition: { _ in
                    tabBar.alpha = 1
                }, completion: { context in
                    if context.isCancelled {
                        // 左滑返回取消：退回聊天页，标签栏重新隐去
                        tabBar.alpha = 0
                        tabBar.isUserInteractionEnabled = false
                    } else {
                        tabBar.alpha = 1
                        tabBar.isUserInteractionEnabled = true
                    }
                })
            } else {
                UIView.animate(withDuration: 0.25, delay: 0, options: [.beginFromCurrentState, .curveEaseInOut]) {
                    tabBar.alpha = 1
                } completion: { _ in
                    tabBar.isUserInteractionEnabled = true
                }
            }
        }
    }
}

struct AvatarView: View {
    let urlString: String?
    var size: CGFloat = 46
    var isGroup: Bool = false
    @State private var image: UIImage? = nil

    init(urlString: String?, size: CGFloat = 46, isGroup: Bool = false) {
        self.urlString = urlString
        self.size = size
        self.isGroup = isGroup
        if let s = urlString, !s.isEmpty, let url = URL(string: s), let cached = ImageDiskCache.cached(url) {
            _image = State(initialValue: cached)
        } else {
            _image = State(initialValue: nil)
        }
    }

    var body: some View {
        Group {
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.primary.opacity(0.08), lineWidth: 0.5))
        .task(id: urlString) {
            guard let s = urlString, !s.isEmpty, let url = URL(string: s) else { return }
            // 先顶着本地缓存，再在后台核对是否有更新；没变化不刷新界面
            if let cached = ImageDiskCache.cached(url) {
                if image == nil { image = cached }
            }
            if let refreshed = await ImageDiskCache.refreshIfStale(url) {
                image = refreshed
            } else if image == nil, let cached = ImageDiskCache.cached(url) {
                image = cached
            }
        }
    }

    private var placeholder: some View {
        ZStack {
            LinearGradient(colors: [Theme.brandLight, Theme.brand], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: isGroup ? "person.3.fill" : "person.fill")
                .font(.system(size: size * 0.40))
                .foregroundStyle(.white.opacity(0.92))
        }
    }
}

/// 图片内存 + 磁盘缓存：先显示旧图，后台校验，内容没变则保持不动
enum ImageDiskCache {
    private static let memory = NSCache<NSString, UIImage>()
    private static let trustDelegate = SelfSignedTrustDelegate()
    private static let refreshInterval: TimeInterval = 300

    private static let directory: URL = {
        let base = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
        let dir = base.appendingPathComponent("QinglanImageCache", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    private static let session: URLSession = {
        let cfg = URLSessionConfiguration.default
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData
        cfg.httpMaximumConnectionsPerHost = 10
        return URLSession(configuration: cfg, delegate: trustDelegate, delegateQueue: nil)
    }()

    private static func key(_ url: URL) -> String {
        let digest = SHA256.hash(data: Data(url.absoluteString.utf8))
        return digest.map { String(format: "%02x", $0) }.joined()
    }

    private static func fileURL(_ url: URL) -> URL {
        directory.appendingPathComponent(key(url)).appendingPathExtension("img")
    }

    static func cached(_ url: URL) -> UIImage? {
        let k = key(url) as NSString
        if let hit = memory.object(forKey: k) { return hit }
        guard let data = try? Data(contentsOf: fileURL(url)),
              let img = UIImage(data: data) else { return nil }
        memory.setObject(img, forKey: k)
        return img
    }

    private static func isFresh(_ url: URL) -> Bool {
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: fileURL(url).path),
              let date = attrs[.modificationDate] as? Date else { return false }
        return Date().timeIntervalSince(date) < refreshInterval
    }

    private static func touch(_ url: URL) {
        try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: fileURL(url).path)
    }

    /// 强制拉取并比对：与磁盘旧图一致时返回 nil（不触发 UI 刷新）
    private static func fetchAndCompare(_ url: URL) async throws -> UIImage? {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 30)
        req.setValue("Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148", forHTTPHeaderField: "User-Agent")
        if let host = url.host?.lowercased(),
           host.contains("qlogo") || host.contains("qpic") || host.hasSuffix("qq.com")
            || host.hasSuffix("qq.com.cn") || host.contains("gtimg.cn") {
            req.setValue("https://qzone.qq.com/", forHTTPHeaderField: "Referer")
        }
        // 网关媒体地址同时带 ?key=：补上同值请求头，避免某些情况下只认 Header 导致图片偶发 401
        if url.path.contains("/edge/v1/client/media/"),
           let comps = URLComponents(url: url, resolvingAgainstBaseURL: false),
           let key = comps.queryItems?.first(where: { $0.name == "key" })?.value, !key.isEmpty {
            req.setValue(key, forHTTPHeaderField: "X-Access-Key")
        }
        req.setValue("image/avif,image/webp,image/apng,image/*,*/*;q=0.8", forHTTPHeaderField: "Accept")
        req.setValue("zh-CN,zh;q=0.9", forHTTPHeaderField: "Accept-Language")
        req.setValue("no-cache", forHTTPHeaderField: "Cache-Control")
        let (data, response) = try await session.data(for: req)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode),
              let img = UIImage(data: data) else {
            throw URLError(.badServerResponse)
        }
        let k = key(url) as NSString
        memory.setObject(img, forKey: k)
        let file = fileURL(url)
        if let old = try? Data(contentsOf: file), old == data {
            touch(url)
            return nil
        }
        // 磁盘写入失败也不影响本次展示（内存缓存已命中）
        try? data.write(to: file, options: .atomic)
        return img
    }

    /// 头像等：有缓存先显示；超过刷新间隔才回源检查，未变化返回 nil
    static func refreshIfStale(_ url: URL) async -> UIImage? {
        if cached(url) != nil && isFresh(url) { return nil }
        do {
            return try await qlRetryTransient(attempts: 3, initialDelay: 400_000_000) {
                try await fetchAndCompare(url)
            }
        } catch {
            return nil
        }
    }

    /// 聊天图片等：命中缓存直接返回，不重复下载；失败自动重试
    static func fetch(_ url: URL) async throws -> UIImage {
        if let hit = cached(url) { return hit }
        return try await qlRetryTransient(attempts: 3, initialDelay: 450_000_000) {
            if let changed = try await fetchAndCompare(url) { return changed }
            if let hit = cached(url) { return hit }
            throw URLError(.cannotLoadFromNetwork)
        }
    }
}

/// 自动重试的远程图片：失败不显示任何错误图标，后台持续重试
struct AutoRetryImage: View {
    let url: URL
    var contentMode: ContentMode = .fill
    @StateObject private var loader = RetryableImageLoader()

    var body: some View {
        Group {
            if let image = loader.image {
                Image(uiImage: image)
                    .resizable()
                    .aspectRatio(contentMode: contentMode)
            } else {
                ZStack {
                    Color.clear
                    ProgressView().controlSize(.small)
                }
            }
        }
        .task(id: url) {
            await loader.load(url)
        }
    }
}

struct ConversationRow: View {
    let conv: Conversation

    var body: some View {
        HStack(spacing: 13) {
            AvatarView(urlString: conv.avatar, size: 50, isGroup: conv.isGroup)
            VStack(alignment: .leading, spacing: 3) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(conv.title)
                        .font(.system(size: 17, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer(minLength: 6)
                    Text(TimeFmt.relative(conv.time))
                        .font(.system(size: 12.5))
                        .foregroundStyle(.secondary)
                }
                Text(conv.preview)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 0)
        .contentShape(Rectangle())
    }
}

// MARK: - iOS 15 兼容组件

/// iOS 16+ 使用 NavigationStack；iOS 15 回退到栈式 NavigationView。
struct QLNavigationStack<Content: View>: View {
    private let content: () -> Content

    init(@ViewBuilder content: @escaping () -> Content) {
        self.content = content
    }

    var body: some View {
        if #available(iOS 16.0, *) {
            NavigationStack { content() }
        } else {
            NavigationView { content() }
                .navigationViewStyle(.stack)
        }
    }
}

/// LabeledContent 的 iOS 15 兼容实现。
struct QLabeledContent<Content: View>: View {
    let title: String
    let content: Content

    init(_ title: String, @ViewBuilder content: () -> Content) {
        self.title = title
        self.content = content()
    }

    init(_ title: String, value: String) where Content == Text {
        self.title = title
        self.content = Text(value)
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(title)
            Spacer(minLength: 8)
            content
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.trailing)
        }
    }
}

/// 通过 isActive 驱动二级页面的导航链接，兼容 iOS 15/16+。
struct QLItemNavigationLink<Item, Destination: View>: View {
    @Binding var item: Item?
    private let destination: (Item) -> Destination

    init(item: Binding<Item?>, @ViewBuilder destination: @escaping (Item) -> Destination) {
        self._item = item
        self.destination = destination
    }

    var body: some View {
        NavigationLink(
            isActive: Binding(
                get: { item != nil },
                set: { active in if !active { item = nil } }
            )
        ) {
            if let item = item {
                destination(item)
            } else {
                EmptyView()
            }
        } label: {
            EmptyView()
        }
        .hidden()
    }
}

/// 兼容 iOS 15 的相册选择器（PHPicker，iOS 14+）。
struct QLPhotoPicker: UIViewControllerRepresentable {
    let onPicked: (UIImage) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIViewController(context: Context) -> PHPickerViewController {
        var config = PHPickerConfiguration(photoLibrary: .shared())
        config.filter = .images
        config.selectionLimit = 1
        let picker = PHPickerViewController(configuration: config)
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: PHPickerViewController, context: Context) {}

    final class Coordinator: NSObject, PHPickerViewControllerDelegate {
        let parent: QLPhotoPicker

        init(_ parent: QLPhotoPicker) {
            self.parent = parent
        }

        func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
            picker.dismiss(animated: true)
            guard let result = results.first,
                  result.itemProvider.canLoadObject(ofClass: UIImage.self) else { return }
            result.itemProvider.loadObject(ofClass: UIImage.self) { object, _ in
                guard let image = object as? UIImage else { return }
                DispatchQueue.main.async {
                    self.parent.onPicked(image)
                }
            }
        }
    }
}

/// 输入框兼容实现：iOS 16+ 支持纵向多行，iOS 15 退化为单行输入框。
struct QLComposerTextField: View {
    let placeholder: String
    @Binding var text: String
    let focus: FocusState<Bool>.Binding

    var body: some View {
        if #available(iOS 16.0, *) {
            TextField(placeholder, text: $text, axis: .vertical)
                .lineLimit(1...4)
                .focused(focus)
        } else {
            TextField(placeholder, text: $text)
                .focused(focus)
        }
    }
}

extension View {
    /// iOS 16+ 隐藏 List/ScrollView 系统背景；iOS 15 无此接口。
    @ViewBuilder
    func qlScrollContentBackgroundHidden() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollContentBackground(.hidden)
        } else {
            self
        }
    }

    /// iOS 16+ 滑动收起键盘；iOS 15 保持系统默认行为。
    @ViewBuilder
    func qlScrollDismissesKeyboardInteractively() -> some View {
        if #available(iOS 16.0, *) {
            self.scrollDismissesKeyboard(.interactively)
        } else {
            self
        }
    }

    /// iOS 17+ 首屏底部锚定；旧系统由聊天页手动滚动到底部兜底。
    @ViewBuilder
    func qlDefaultScrollAnchorBottomIfNeeded(_ enabled: Bool) -> some View {
        if #available(iOS 17.0, *) {
            self.defaultScrollAnchor(enabled ? UnitPoint.bottom : nil)
        } else {
            self
        }
    }

    /// iOS 16+ 显式显示导航栏；iOS 15 默认即可见。
    @ViewBuilder
    func qlNavigationBarVisible() -> some View {
        if #available(iOS 16.0, *) {
            self.toolbar(.visible, for: .navigationBar)
        } else {
            self
        }
    }

    /// iOS 16+ 底部弹层固定高度并显示拖动条；iOS 15 使用系统默认 sheet。
    @ViewBuilder
    func qlSheetHeight(_ height: CGFloat) -> some View {
        if #available(iOS 16.0, *) {
            self
                .presentationDetents([.height(height)])
                .presentationDragIndicator(.visible)
        } else {
            self
        }
    }
}
