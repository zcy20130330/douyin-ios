import SwiftUI
import UIKit

/// 将当前页面背后的全部宿主容器底色同步成指定颜色，避免 iOS 26 键盘圆角外露出白色窗口底
struct WindowBackdropView: UIViewRepresentable {
    let color: UIColor

    func makeUIView(context: Context) -> UIView {
        let v = UIView()
        v.isUserInteractionEnabled = false
        DispatchQueue.main.async { Self.apply(from: v, color: color) }
        return v
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        let target = color
        DispatchQueue.main.async { Self.apply(from: uiView, color: target) }
    }

    private static func apply(from view: UIView, color: UIColor) {
        var current: UIView? = view
        while let v = current {
            v.backgroundColor = color
            if v is UIWindow { break }
            current = v.superview
        }
    }
}

/// 统一的左上角返回按钮：只显示返回箭头，不显示上一页标题文字
struct ChevronBackButton: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button {
            dismiss()
        } label: {
            Image(systemName: "chevron.left")
                .font(.system(size: 17, weight: .semibold))
        }
        .accessibilityLabel("返回")
    }
}

extension View {
    /// 隐藏系统返回文字，统一替换为左上角纯箭头返回按钮
    func chevronBackButton() -> some View {
        self
            .navigationBarBackButtonHidden(true)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    ChevronBackButton()
                }
            }
    }
}

extension View {
    /// iOS 26 原生液态玻璃；旧系统回退到半透明材质
    @ViewBuilder
    func qlGlass<S: Shape>(in shape: S) -> some View {
        if #available(iOS 26.0, *) {
            self.glassEffect(.regular.interactive(), in: shape)
        } else {
            self
                .background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(Color.white.opacity(0.55), lineWidth: 0.8))
                .shadow(color: Color.black.opacity(0.08), radius: 10, x: 0, y: 4)
        }
    }
}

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
