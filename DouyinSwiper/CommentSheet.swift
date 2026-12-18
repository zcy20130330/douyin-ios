import SwiftUI

struct CommentSheet: View {
    let item: VideoItem

    @EnvironmentObject private var store: FeedStore
    @Environment(\.dismiss) private var dismiss
    @State private var comments: [CommentItem] = []
    @State private var loading = true
    @State private var errorText: String?
    @State private var input = ""
    @State private var posting = false
    @FocusState private var inputFocused: Bool

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                Group {
                    if loading {
                        VStack(spacing: 10) {
                            ProgressView()
                            Text("加载评论中...").font(.footnote).foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if let errorText = errorText, comments.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "exclamationmark.bubble")
                                .font(.system(size: 36))
                                .foregroundStyle(.secondary)
                            Text(errorText)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal, 30)
                            Button("重试") { Task { await load() } }
                                .buttonStyle(.bordered)
                        }
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else if comments.isEmpty {
                        Text("还没有评论，来抢沙发")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                    } else {
                        ScrollView {
                            LazyVStack(alignment: .leading, spacing: 18) {
                                ForEach(comments) { c in
                                    commentRow(c)
                                }
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 14)
                        }
                    }
                }

                Divider()

                HStack(spacing: 10) {
                    TextField("善语结善缘，写点评论...", text: $input)
                        .textFieldStyle(.roundedBorder)
                        .focused($inputFocused)
                        .submitLabel(.send)
                        .onSubmit { Task { await post() } }
                    Button {
                        Task { await post() }
                    } label: {
                        if posting {
                            ProgressView()
                        } else {
                            Text("发送").bold()
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(posting || input.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 10)
            }
            .navigationTitle("评论 \(item.stats?.comment_count.map { "\($0)" } ?? "")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
        .task { await load() }
    }

    private func commentRow(_ c: CommentItem) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Circle()
                .fill(LinearGradient(colors: [.purple.opacity(0.65), .blue.opacity(0.65)], startPoint: .topLeading, endPoint: .bottomTrailing))
                .frame(width: 34, height: 34)
                .overlay(
                    Text(String((c.user?.nickname ?? "匿").prefix(1)))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundStyle(.white)
                )
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(c.user?.nickname ?? "抖音用户")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.secondary)
                    if c.is_author == true {
                        Text("作者")
                            .font(.system(size: 10, weight: .semibold))
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color.pink.opacity(0.16))
                            .foregroundStyle(.pink)
                            .clipShape(RoundedRectangle(cornerRadius: 4))
                    }
                }
                Text(c.text ?? "")
                    .font(.system(size: 15))
                    .foregroundStyle(.primary)
                HStack(spacing: 10) {
                    if let t = c.create_time, t > 0 {
                        Text(timeText(t)).font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                    if let ip = c.ip_label, !ip.isEmpty {
                        Text(ip).font(.system(size: 11)).foregroundStyle(.tertiary)
                    }
                    Spacer()
                    if let d = c.digg_count, d > 0 {
                        Label("\(d)", systemImage: "heart")
                            .font(.system(size: 11))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func timeText(_ ts: Int) -> String {
        let date = Date(timeIntervalSince1970: TimeInterval(ts))
        let f = DateFormatter()
        f.locale = Locale(identifier: "zh_CN")
        f.dateFormat = "MM-dd HH:mm"
        return f.string(from: date)
    }

    private func load() async {
        loading = comments.isEmpty
        errorText = nil
        defer { loading = false }
        do {
            let resp = try await store.client.comments(id: item.aweme_id, count: 50)
            comments = resp.items
        } catch {
            errorText = error.localizedDescription
        }
    }

    private func post() async {
        let text = input.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !posting else { return }
        posting = true
        defer { posting = false }
        do {
            _ = try await store.client.comment(id: item.aweme_id, content: text)
            input = ""
            inputFocused = false
            store.showToast("评论已发送")
            try? await Task.sleep(nanoseconds: 1_500_000_000)
            await load()
        } catch {
            store.showToast("评论失败: \(error.localizedDescription)")
        }
    }
}