import SwiftUI

enum ShortcutGuideTopic: String, CaseIterable, Identifiable {
    case autoReceive
    case zeroJumpCopy

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .autoReceive: "自动收码"
        case .zeroJumpCopy: "免跳转复制"
        }
    }
}

struct ShortcutVisualGuideSheet: View {
    var initialTopic: ShortcutGuideTopic = .autoReceive
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ShortcutVisualGuideView(initialTopic: initialTopic)
                .toolbar {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("完成") { dismiss() }
                    }
                }
        }
        .presentationCornerRadius(32)
    }
}

/// Reusable inline 1-2-3 illustrated steps combining text instructions with
/// miniature iPhone UI mockups — used directly inside Onboarding and Settings guide.
struct InlineShortcutVisualSteps: View {
    let shortcutName: String
    let shortcutDetail: String
    var step3Subtitle: LocalizedStringKey? = nil

    @Environment(\.colorScheme) private var scheme

    private var isDark: Bool { scheme == .dark }
    private var skeletonFill: Color { isDark ? Color.white.opacity(0.09) : Color.black.opacity(0.06) }

    var body: some View {
        VStack(spacing: 14) {
            stepCard(1, title: "点击添加", subtitle: "点下方按钮，在分享菜单选「快捷指令」") {
                mockShareSheet(highlightedApp: "快捷指令")
            }

            stepCard(2, title: "选择快捷指令，保存", subtitle: "轻点「添加快捷指令」保存模板") {
                mockShortcutImportSheet(name: shortcutName, detail: shortcutDetail)
            }

            stepCard(3, title: "自动化开启", subtitle: "在「自动化」中勾选「立即运行」") {
                mockRunImmediatelyScreen(subtitle: step3Subtitle)
            }
        }
    }

    // MARK: - Miniature Phone Card Frame

    private func stepCard<Screen: View>(
        _ step: Int,
        title: LocalizedStringKey,
        subtitle: LocalizedStringKey,
        @ViewBuilder screen: () -> Screen
    ) -> some View {
        let phoneShape = UnevenRoundedRectangle(topLeadingRadius: 28, topTrailingRadius: 28)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 11) {
                Text(verbatim: "\(step)")
                    .font(.caption.weight(.bold))
                    .monospacedDigit()
                    .foregroundStyle(.white)
                    .frame(width: 24, height: 24)
                    .background(DesignTokens.Colors.action, in: Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Text(subtitle)
                        .font(.caption)
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                }
                .fixedSize(horizontal: false, vertical: true)
            }

            VStack(spacing: 10) {
                Capsule()
                    .fill(isDark ? Color.white.opacity(0.20) : Color.black.opacity(0.16))
                    .frame(width: 40, height: 8)
                    .padding(.top, 9)

                screen()
                    .padding(.horizontal, 12)
                    .padding(.bottom, 14)
            }
            .frame(width: 224)
            .background(isDark ? Color.white.opacity(0.06) : Color.black.opacity(0.04))
            .clipShape(phoneShape)
            .overlay {
                phoneShape.strokeBorder(
                    isDark ? Color.white.opacity(0.16) : Color.black.opacity(0.12),
                    lineWidth: 2.5
                )
            }
            .mask {
                LinearGradient(
                    stops: [
                        .init(color: .black, location: 0),
                        .init(color: .black, location: 0.80),
                        .init(color: .clear, location: 1),
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            }
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            if isDark {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
            }
        }
    }

    // MARK: - Miniature Screen Mockups

    private func mockShareSheet(highlightedApp: String) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                CodeActivityMark(size: 22)
                VStack(alignment: .leading, spacing: 2) {
                    Capsule().fill(skeletonFill).frame(width: 82, height: 7)
                    Capsule().fill(skeletonFill.opacity(0.7)).frame(width: 52, height: 5)
                }
                Spacer()
            }
            .padding(8)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 12, style: .continuous))

            HStack(spacing: 10) {
                VStack(spacing: 4) {
                    ShortcutsGlyphBadge(size: 32)
                        .padding(3)
                        .overlay {
                            RoundedRectangle(cornerRadius: 11, style: .continuous)
                                .strokeBorder(DesignTokens.Colors.brandAccent, lineWidth: 2)
                        }
                    Text(highlightedApp)
                        .font(.system(size: 8.5, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                }

                ForEach(0..<3, id: \.self) { _ in
                    VStack(spacing: 4) {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(skeletonFill)
                            .frame(width: 32, height: 32)
                        Capsule().fill(skeletonFill).frame(width: 24, height: 5)
                    }
                }
            }
            .padding(.top, 2)
        }
    }

    private func mockShortcutImportSheet(name: String, detail: String) -> some View {
        VStack(spacing: 10) {
            VStack(spacing: 6) {
                CodeActivityMark(size: 28)
                Text(name)
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Text(detail)
                    .font(.system(size: 8.5))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.top, 2)

            Text("添加快捷指令")
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .background(DesignTokens.Colors.action, in: Capsule())
                .padding(2)
                .overlay {
                    Capsule().strokeBorder(DesignTokens.Colors.brandAccent, lineWidth: 1.6)
                }
        }
    }

    private func mockRunImmediatelyScreen(subtitle: LocalizedStringKey? = nil) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 6) {
                Image(systemName: "checkmark.circle.fill")
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                Text("立即运行")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(DesignTokens.Colors.brandAccent, lineWidth: 1.6)
            }

            HStack {
                Text("运行时通知")
                    .font(.system(size: 9.5, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                Spacer()
                Capsule()
                    .fill(skeletonFill)
                    .frame(width: 24, height: 14)
                    .overlay(alignment: .leading) {
                        Circle().fill(.white).frame(width: 11, height: 11).padding(.leading, 1.5)
                    }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 7)
            .background(DesignTokens.Colors.elevatedSurface.opacity(0.75), in: .rect(cornerRadius: 10, style: .continuous))

            if let subtitle {
                Text(subtitle)
                    .font(.system(size: 8))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 2)
            }
        }
    }
}

/// Visual step-by-step tutorial in Settings.
struct ShortcutVisualGuideView: View {
    @State private var topic: ShortcutGuideTopic
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    init(initialTopic: ShortcutGuideTopic = .autoReceive) {
        _topic = State(initialValue: initialTopic)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                Picker("教程类型", selection: Binding(
                    get: { topic },
                    set: { next in
                        withAnimation(reduceMotion ? nil : DesignTokens.Motion.feedback) {
                            topic = next
                        }
                    }
                )) {
                    ForEach(ShortcutGuideTopic.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: topic)

                Group {
                    switch topic {
                    case .autoReceive:
                        InlineShortcutVisualSteps(
                            shortcutName: ShortcutCatalog.receiveName,
                            shortcutDetail: "收到通知或短信 → 识别验证码"
                        )
                    case .zeroJumpCopy:
                        InlineShortcutVisualSteps(
                            shortcutName: ShortcutCatalog.copyName,
                            shortcutDetail: "收到剪贴板请求 → 后台写入剪贴板",
                            step3Subtitle: "之后点按灵动岛或小组件「复制」将全程免跳转"
                        )
                    }
                }

                Link(destination: URL(string: "shortcuts://")!) {
                    HStack(spacing: 8) {
                        ShortcutsGlyphBadge(size: 22)
                        Text("打开「快捷指令」App")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Image(systemName: "arrow.up.right")
                            .font(.caption.bold())
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .padding(.top, 4)
            }
            .frame(maxWidth: DesignTokens.Layout.column)
            .padding(.horizontal, DesignTokens.Layout.inset)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(DesignTokens.Colors.ink)
        .background { FlowBackground() }
        .navigationTitle("图文设置教程")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// Colorful Apple-Shortcuts-inspired glyph badge for guide & settings rows.
struct ShortcutsGlyphBadge: View {
    var size: CGFloat = 28

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                .fill(LinearGradient(
                    colors: [Color(red: 0.22, green: 0.24, blue: 0.56), Color(red: 0.12, green: 0.14, blue: 0.34)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
            Image(systemName: "square.2.layers.3d.top.filled")
                .font(.system(size: size * 0.52, weight: .semibold))
                .foregroundStyle(LinearGradient(
                    colors: [Color(red: 1.0, green: 0.44, blue: 0.52), Color(red: 0.35, green: 0.72, blue: 1.0)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}
