import Foundation
import Combine

@MainActor
final class FeedStore: ObservableObject {
    enum Mode: Equatable {
        case recommend
        case search(String)
    }

    @Published var items: [VideoItem] = []
    @Published var currentID: String?
    @Published var loading = false
    @Published var errorMessage: String?
    @Published var toast: String?
    @Published var mode: Mode = .recommend
    @Published var likedIDs: Set<String> = []
    @Published var favoritedIDs: Set<String> = []

    var baseURL: String {
        UserDefaults.standard.string(forKey: "baseURL") ?? "http://192.168.1.54:8788"
    }

    var apiKey: String {
        UserDefaults.standard.string(forKey: "apiKey") ?? ""
    }

    var hasKey: Bool { !apiKey.isEmpty }

    var client: APIClient {
        APIClient(baseURL: baseURL, apiKey: apiKey)
    }

    // MARK: - 加载

    func load(append: Bool = false) async {
        guard !loading else { return }
        loading = true
        errorMessage = nil
        defer { loading = false }
        do {
            let resp: FeedResponse
            switch mode {
            case .recommend:
                resp = try await client.feed(count: 10)
            case .search(let q):
                resp = try await client.search(q: q, count: 20)
            }
            if append {
                let existing = Set(items.map { $0.aweme_id })
                let fresh = resp.items.filter { !existing.contains($0.aweme_id) }
                items.append(contentsOf: fresh)
            } else {
                items = resp.items
                currentID = resp.items.first?.aweme_id
            }
            if items.isEmpty {
                errorMessage = "没有拿到视频：可能服务端还没登录抖音，或稍后再试"
            }
        } catch {
            if items.isEmpty {
                errorMessage = error.localizedDescription
            } else {
                showToast("加载更多失败: \(error.localizedDescription)")
            }
        }
    }

    func loadMoreIfNeeded(after item: VideoItem) async {
        guard let idx = items.firstIndex(where: { $0.aweme_id == item.aweme_id }) else { return }
        if idx >= items.count - 3 {
            await load(append: true)
        }
    }

    func startSearch(_ q: String) async {
        let text = q.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        mode = .search(text)
        items = []
        currentID = nil
        await load()
    }

    func applySearchResults(_ q: String, items newItems: [VideoItem]) {
        mode = .search(q)
        items = newItems
        currentID = newItems.first?.aweme_id
        errorMessage = nil
    }

    func backToRecommend() async {
        mode = .recommend
        items = []
        currentID = nil
        await load()
    }

    // MARK: - 互动

    private func setLike(_ id: String, liked: Bool, delta: Int) {
        if liked { likedIDs.insert(id) } else { likedIDs.remove(id) }
        if let idx = items.firstIndex(where: { $0.aweme_id == id }) {
            let cur = items[idx].stats?.digg_count ?? 0
            if items[idx].stats == nil { items[idx].stats = VideoStats() }
            items[idx].stats?.digg_count = max(0, cur + delta)
        }
    }

    func toggleLike(_ item: VideoItem) async {
        let wasLiked = likedIDs.contains(item.aweme_id)
        setLike(item.aweme_id, liked: !wasLiked, delta: wasLiked ? -1 : 1)
        do {
            _ = try await client.like(id: item.aweme_id, unlike: wasLiked)
        } catch {
            setLike(item.aweme_id, liked: wasLiked, delta: wasLiked ? 1 : -1)
            showToast((wasLiked ? "取消点赞失败: " : "点赞失败: ") + error.localizedDescription)
        }
    }

    private func setFavorite(_ id: String, favorited: Bool, delta: Int) {
        if favorited { favoritedIDs.insert(id) } else { favoritedIDs.remove(id) }
        if let idx = items.firstIndex(where: { $0.aweme_id == id }) {
            let cur = items[idx].stats?.collect_count ?? 0
            if items[idx].stats == nil { items[idx].stats = VideoStats() }
            items[idx].stats?.collect_count = max(0, cur + delta)
        }
    }

    func toggleFavorite(_ item: VideoItem) async {
        let wasFav = favoritedIDs.contains(item.aweme_id)
        setFavorite(item.aweme_id, favorited: !wasFav, delta: wasFav ? -1 : 1)
        do {
            _ = try await client.favorite(id: item.aweme_id, unfavorite: wasFav)
            showToast(wasFav ? "已取消收藏" : "已收藏")
        } catch {
            setFavorite(item.aweme_id, favorited: wasFav, delta: wasFav ? 1 : -1)
            showToast((wasFav ? "取消收藏失败: " : "收藏失败: ") + error.localizedDescription)
        }
    }

    func showToast(_ text: String) {
        toast = text
        let t = text
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_400_000_000)
            if self?.toast == t { self?.toast = nil }
        }
    }
}