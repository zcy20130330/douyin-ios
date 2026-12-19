import SwiftUI

struct AvatarView: View {
    let urlString: String?
    var size: CGFloat = 46
    var isGroup: Bool = false

    var body: some View {
        Group {
            if let s = urlString, !s.isEmpty, let url = URL(string: s) {
                AsyncImage(url: url) { phase in
                    switch phase {
                    case .success(let image):
                        image.resizable().scaledToFill()
                    case .failure:
                        placeholder
                    case .empty:
                        placeholder
                    @unknown default:
                        placeholder
                    }
                }
            } else {
                placeholder
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.black.opacity(0.05), lineWidth: 0.5))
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

struct ConversationRow: View {
    let conv: Conversation

    var body: some View {
        HStack(spacing: 12) {
            AvatarView(urlString: conv.avatar, size: 50, isGroup: conv.isGroup)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(conv.title)
                        .font(.system(size: 16, weight: .semibold))
                        .lineLimit(1)
                    if conv.isGroup {
                        Text("群")
                            .font(.system(size: 10, weight: .medium))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    }
                    Spacer(minLength: 4)
                    Text(TimeFmt.relative(conv.time))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Text(conv.preview)
                    .font(.system(size: 14))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(.vertical, 4)
    }
}
