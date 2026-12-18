import SwiftUI
import AVFoundation
import UIKit

struct VideoCardView: View {
    let item: VideoItem
    let isActive: Bool

    @EnvironmentObject private var store: FeedStore
    @State private var queuePlayer = AVQueuePlayer()
    @State private var looper: AVPlayerLooper?
    @State private var configured = false
    @State private var isPlaying = false
    @State private var showHeart = false
    @State private var showComments = false

    var body: some View {
        GeometryReader { geo in
            ZStack {
                Color.black

                mediaView
                    .frame(width: geo.size.width, height: geo.size.height)
                    .clipped()

                LinearGradient(
                    colors: [.clear, .black.opacity(0.55)],
                    startPoint: .center,
                    endPoint: .bottom
                )
                .allowsHitTesting(false)

                if showHeart {
                    Image(systemName: "heart.fill")
                        .font(.system(size: 96))
                        .foregroundStyle(.white.opacity(0.92))
                        .shadow(radius: 12)
                        .transition(.scale.combined(with: .opacity))
                }

                if !isPlaying && item.video_url != nil {
                    Image(systemName: "play.fill")
                        .font(.system(size: 64))
                        .foregroundStyle(.white.opacity(0.72))
                        .shadow(radius: 8)
                        .allowsHitTesting(false)
                }

                VStack {
                    Spacer()
                    HStack(alignment: .bottom, spacing: 12) {
                        VStack(alignment: .leading, spacing: 6) {
                            Text("@\(item.author?.nickname ?? "抖音用户")")
                                .font(.system(size: 17, weight: .semibold))
                                .foregroundStyle(.white)
                            if let desc = item.desc, !desc.isEmpty {
                                Text(desc)
                                    .font(.system(size: 14))
                                    .foregroundStyle(.white.opacity(0.92))
                                    .lineLimit(3)
                            }
                        }
                        Spacer(minLength: 8)
                        actionColumn
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 32)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
            .background(Color.black)
            .contentShape(Rectangle())
            .onTapGesture(count: 2) { handleDoubleTap() }
            .onTapGesture { handleSingleTap() }
        }
        .sheet(isPresented: $showComments) {
            CommentSheet(item: item).environmentObject(store)
        }
        .task(id: isActive) {
            guard item.video_url != nil else { return }
            if isActive {
                if !configured {
                    configurePlayer()
                    configured = true
                }
                queuePlayer.play()
                isPlaying = true
            } else {
                queuePlayer.pause()
                isPlaying = false
                queuePlayer.seek(to: .zero)
            }
        }
        .onDisappear {
            queuePlayer.pause()
            isPlaying = false
        }
    }

    // MARK: - 媒体

    @ViewBuilder
    private var mediaView: some View {
        if item.video_url != nil {
            PlayerView(player: queuePlayer)
        } else if let first = item.images?.first, let url = URL(string: first) {
            AsyncImage(url: url) { phase in
                switch phase {
                case .success(let image):
                    image.resizable().scaledToFill()
                default:
                    fallbackCover
                }
            }
        } else {
            fallbackCover
        }
    }

    private var fallbackCover: some View {
        ZStack {
            Color.black
            if let cover = item.cover_url, let url = URL(string: cover) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Color.black
                }
            }
        }
    }

    private func configurePlayer() {
        guard let urlString = item.video_url, let url = URL(string: urlString) else { return }
        let headers: [String: String] = [
            "Referer": "https://www.douyin.com/",
            "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
        ]
        let asset = AVURLAsset(url: url, options: ["AVURLAssetHTTPHeaderFieldsKey": headers])
        let template = AVPlayerItem(asset: asset)
        looper = AVPlayerLooper(player: queuePlayer, templateItem: template)
    }

    // MARK: - 手势

    private func handleSingleTap() {
        guard item.video_url != nil else { return }
        if queuePlayer.timeControlStatus == .playing {
            queuePlayer.pause()
            isPlaying = false
        } else {
            queuePlayer.play()
            isPlaying = true
        }
    }

    private func handleDoubleTap() {
        Task { await store.toggleLike(item) }
        withAnimation(.spring(response: 0.3, dampingFraction: 0.55)) { showHeart = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.7) {
            withAnimation(.easeOut(duration: 0.2)) { showHeart = false }
        }
    }

    // MARK: - 右侧操作栏

    private var isLiked: Bool { store.likedIDs.contains(item.aweme_id) }
    private var isFavorited: Bool { store.favoritedIDs.contains(item.aweme_id) }

    private var actionColumn: some View {
        VStack(spacing: 18) {
            actionButton(
                icon: isLiked ? "heart.fill" : "heart",
                color: isLiked ? .red : .white,
                label: formatCount(item.stats?.digg_count)
            ) {
                Task { await store.toggleLike(item) }
            }
            actionButton(
                icon: "bubble.right.fill",
                color: .white,
                label: formatCount(item.stats?.comment_count)
            ) {
                showComments = true
            }
            actionButton(
                icon: isFavorited ? "star.fill" : "star",
                color: isFavorited ? .yellow : .white,
                label: formatCount(item.stats?.collect_count)
            ) {
                Task { await store.toggleFavorite(item) }
            }
            actionButton(icon: "square.and.arrow.up", color: .white, label: "分享") {
                share()
            }
        }
    }

    private func actionButton(icon: String, color: Color, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 30, weight: .medium))
                    .foregroundStyle(color)
                    .shadow(color: .black.opacity(0.45), radius: 4, y: 1)
                Text(label)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.6), radius: 3, y: 1)
            }
            .frame(width: 58)
        }
        .buttonStyle(.plain)
    }

    private func share() {
        let link = item.share_url ?? (item.aweme_id.isEmpty ? "" : "https://www.douyin.com/video/\(item.aweme_id)")
        UIPasteboard.general.string = link
        store.showToast("链接已复制到剪贴板")
    }

    private func formatCount(_ n: Int?) -> String {
        guard let n = n else { return "0" }
        if n >= 100_000_000 { return String(format: "%.1f亿", Double(n) / 100_000_000) }
        if n >= 10_000 { return String(format: "%.1f万", Double(n) / 10_000) }
        return "\(n)"
    }
}