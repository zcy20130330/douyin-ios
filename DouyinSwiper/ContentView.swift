import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var store: FeedStore
    @State private var showSettings = false
    @State private var showSearch = false
    @State private var showChat = false

    var body: some View {
        ZStack(alignment: .top) {
            Color.black.ignoresSafeArea()

            if store.items.isEmpty {
                emptyState
            } else {
                feedList
            }

            topBar

            if let toast = store.toast {
                Text(toast)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(Color.black.opacity(0.75))
                    .clipShape(Capsule())
                    .padding(.top, 64)
                    .transition(.opacity)
            }
        }
        .preferredColorScheme(.dark)
        .task {
            if !store.hasKey {
                showSettings = true
            } else if store.items.isEmpty {
                await store.load()
            }
        }
        .onChange(of: showSettings) { _, shown in
            if !shown && store.items.isEmpty && store.hasKey {
                Task { await store.load() }
            }
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet().environmentObject(store)
        }
        .sheet(isPresented: $showSearch) {
            SearchSheet().environmentObject(store)
        }
        .fullScreenCover(isPresented: $showChat) {
            ChatListView().environmentObject(store)
        }
    }

    // MARK: - 视频流

    private var feedList: some View {
        GeometryReader { geo in
            ScrollView(.vertical, showsIndicators: false) {
                LazyVStack(spacing: 0) {
                    ForEach(store.items) { item in
                        VideoCardView(item: item, isActive: store.currentID == item.aweme_id)
                            .frame(width: geo.size.width, height: geo.size.height)
                            .id(item.aweme_id)
                    }
                    if store.loading {
                        ProgressView()
                            .tint(.white)
                            .frame(width: geo.size.width, height: 100)
                    }
                }
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.paging)
            .scrollPosition(id: $store.currentID)
            .ignoresSafeArea()
            .onChange(of: store.currentID) { _, newValue in
                guard let id = newValue,
                      let item = store.items.first(where: { $0.aweme_id == id }) else { return }
                Task { await store.loadMoreIfNeeded(after: item) }
            }
        }
    }

    // MARK: - 空状态

    private var emptyState: some View {
        VStack(spacing: 16) {
            Image(systemName: "play.rectangle.on.rectangle")
                .font(.system(size: 56))
                .foregroundStyle(.white.opacity(0.55))
            if store.loading {
                ProgressView().tint(.white)
                Text("正在加载推荐视频...")
                    .font(.footnote)
                    .foregroundStyle(.white.opacity(0.75))
            } else {
                Text(store.errorMessage ?? "暂无内容")
                    .font(.system(size: 15))
                    .foregroundStyle(.white.opacity(0.85))
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 32)
                Button("重新加载") {
                    Task { await store.load() }
                }
                .buttonStyle(.borderedProminent)
                Button("设置服务器 / API Key") {
                    showSettings = true
                }
                .buttonStyle(.bordered)
                .tint(.white)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - 顶栏

    private var topBar: some View {
        HStack(spacing: 12) {
            if case .search(let q) = store.mode {
                Button {
                    Task { await store.backToRecommend() }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "chevron.left")
                        Text("推荐")
                    }
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Color.black.opacity(0.35))
                    .clipShape(Capsule())
                }
                Text("搜索：\(q)")
                    .font(.system(size: 14))
                    .foregroundStyle(.white)
                    .lineLimit(1)
                    .shadow(color: .black.opacity(0.6), radius: 4)
            } else {
                Text("推荐")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.5), radius: 4)
            }
            Spacer()
            Button {
                showSearch = true
            } label: {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.32))
                    .clipShape(Circle())
            }
            Button {
                showChat = true
            } label: {
                Image(systemName: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.32))
                    .clipShape(Circle())
            }
            Button {
                showSettings = true
            } label: {
                Image(systemName: "gearshape.fill")
                    .font(.system(size: 19, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 38, height: 38)
                    .background(Color.black.opacity(0.32))
                    .clipShape(Circle())
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 6)
    }
}