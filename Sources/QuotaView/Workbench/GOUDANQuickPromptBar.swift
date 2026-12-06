import SwiftUI

/// Compact embedded quick-prompt copy strip inside the V5 Calendar Workbench.
/// Uses native Liquid Glass capsules floating inside the continuous `.clear`
/// calendar glass slab. Clicking any prompt copies immediately with inline
/// confirmation without pinning the hover-opened calendar panel.
struct GOUDANQuickPromptBar: View {
    @ObservedObject var store: GOUDANWorkbenchStore
    let onPromptCopied: () -> Void
    let onManagePrompts: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: "text.bubble.fill")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(Color.accentColor)
                Text("快捷提示词")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
            }
            .fixedSize()

            if store.quickMenuPrompts.isEmpty {
                Text("尚未添加提示词 · 点击右侧管理添加，悬停日历即可一键复制")
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer(minLength: 0)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(store.quickMenuPrompts) { prompt in
                            QuickPromptCapsuleButton(
                                prompt: prompt,
                                isJustCopied: store.lastCopiedPromptID == prompt.id,
                                colorScheme: colorScheme
                            ) {
                                store.copyPrompt(prompt)
                                onPromptCopied()
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button(action: onManagePrompts) {
                HStack(spacing: 4) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.system(size: 11, weight: .medium))
                    Text("管理")
                        .font(.system(size: 11.5, weight: .medium))
                }
                .foregroundStyle(.primary.opacity(0.84))
                .padding(.horizontal, 11)
                .frame(height: 28)
                .modifier(QuickPromptGlassChrome(isHighlighted: false, isJustCopied: false, colorScheme: colorScheme))
            }
            .buttonStyle(.plain)
            .help("在 GOUDANview 设置中管理快捷提示词")
        }
        .padding(.horizontal, 20)
        .frame(height: 52)
    }
}

private struct QuickPromptCapsuleButton: View {
    let prompt: PromptItem
    let isJustCopied: Bool
    let colorScheme: ColorScheme
    let action: () -> Void

    @State private var hovered = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: isJustCopied ? "checkmark.circle.fill" : "doc.on.doc")
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(isJustCopied ? Color.white : Color.accentColor)
                Text(isJustCopied ? "已复制 · \(prompt.title)" : prompt.title)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(isJustCopied ? Color.white : Color.primary)
                    .lineLimit(1)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .modifier(QuickPromptGlassChrome(isHighlighted: hovered, isJustCopied: isJustCopied, colorScheme: colorScheme))
            .animation(.easeOut(duration: 0.16), value: isJustCopied)
            .animation(.easeOut(duration: 0.12), value: hovered)
        }
        .buttonStyle(.plain)
        .onHover { hovered = $0 }
        .help(prompt.content)
    }
}

private struct QuickPromptGlassChrome: ViewModifier {
    let isHighlighted: Bool
    let isJustCopied: Bool
    let colorScheme: ColorScheme

    func body(content: Content) -> some View {
        if isJustCopied {
            content
                .background(Capsule(style: .continuous).fill(Color(red: 0.18, green: 0.72, blue: 0.42)))
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color(red: 0.30, green: 0.90, blue: 0.56).opacity(0.65), lineWidth: 0.75)
                )
        } else if #available(macOS 26.0, *) {
            content
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isHighlighted
                                ? Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.16)
                                : Color.primary.opacity(colorScheme == .dark ? 0.06 : 0.04)
                        )
                )
                .glassEffect(.regular, in: Capsule())
        } else {
            content
                .background(
                    Capsule(style: .continuous)
                        .fill(
                            isHighlighted
                                ? Color.accentColor.opacity(colorScheme == .dark ? 0.24 : 0.16)
                                : Color.primary.opacity(colorScheme == .dark ? 0.10 : 0.065)
                        )
                )
                .overlay(
                    Capsule(style: .continuous)
                        .strokeBorder(Color.primary.opacity(colorScheme == .dark ? 0.14 : 0.10), lineWidth: 0.75)
                )
        }
    }
}
