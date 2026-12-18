import SwiftUI

struct SearchSheet: View {
    @EnvironmentObject private var store: FeedStore
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""
    @State private var results: [VideoItem] = []
    @State private var searching = false
    @State private var errorText: String?
    @State private var searched = false
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                HStack(spacing: 8) {
                    Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                    TextField("搜索视频关键词", text: $query)
                        .focused($focused)
                        .submitLabel(.search)
                        .onSubmit { Task { await runSearch() } }
                    if !query.isEmpty {
                        Button {
                            query = ""
                        } label: {
                            Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                        }
                    }
                    Button("搜索") { Task { await runSearch() } }
                        .disabled(searching || query.trimmingCharacters(in: .whitespaces).isEmpty)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.08))

                Divider()

                content
            }
            .navigationTitle("搜索")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .onAppear { focused = true }
    }

    @ViewBuilder
    private var content: some View {
        if searching {
            VStack(spacing: 10) {
                ProgressView()
                Text("搜索中...").font(.footnote).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if let errorText = errorText {
            VStack(spacing: 10) {
                Image(systemName: "exclamationmark.triangle")
                    .font(.system(size: 30))
                    .foregroundStyle(.secondary)
                Text(errorText)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 30)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if results.isEmpty {
            Text(searched ? "没有搜到视频" : "输入关键词开始搜索")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            List(results) { item in
                Button {
                    store.applySearchResults(query.trimmingCharacters(in: .whitespacesAndNewlines), items: results)
                    dismiss()
                } label: {
                    row(item)
                }
                .buttonStyle(.plain)
            }
            .listStyle(.plain)
        }
    }

    private func row(_ item: VideoItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Group {
                if let cover = item.cover_url, let url = URL(string: cover) {
                    AsyncImage(url: url) { image in
                        image.resizable().scaledToFill()
                    } placeholder: {
                        Color.gray.opacity(0.25)
                    }
                } else {
                    Color.gray.opacity(0.25)
                }
            }
            .frame(width: 64, height: 86)
            .clipShape(RoundedRectangle(cornerRadius: 8))

            VStack(alignment: .leading, spacing: 6) {
                Text(item.desc ?? "（无文案）")
                    .font(.system(size: 14))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text("@\(item.author?.nickname ?? "抖音用户")")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                HStack(spacing: 12) {
                    Label("\(item.stats?.digg_count ?? 0)", systemImage: "heart")
                    Label("\(item.stats?.comment_count ?? 0)", systemImage: "bubble.right")
                    Label("\(item.stats?.collect_count ?? 0)", systemImage: "star")
                }
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }

    private func runSearch() async {
        let text = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return }
        focused = false
        searching = true
        errorText = nil
        searched = true
        defer { searching = false }
        do {
            let resp = try await store.client.search(q: text, count: 20)
            results = resp.items
        } catch {
            errorText = error.localizedDescription
            results = []
        }
    }
}