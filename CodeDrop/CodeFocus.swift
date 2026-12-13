import SwiftUI

/// Expandable Wallet-style card stack for up to the 3 most recent codes.
/// Uses crisp solid Apple surfaces inside ScrollView (avoiding scroll-glass artifacts)
/// with generous typography and 120Hz critically-damped spring choreography.
struct ExpandableCodeDeck: View {
    let entries: [CapturedCode]
    let copiedID: String?
    @Binding var isExpanded: Bool
    let isSceneActive: Bool
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.colorScheme) private var colorScheme

    private var canExpand: Bool { entries.count > 1 }
    private var expanded: Bool { canExpand && isExpanded }

    private let collapsedCardHeight: CGFloat = 194
    private let expandedCardHeight: CGFloat = 118
    private let expandedSpacing: CGFloat = 12

    private var deckHeight: CGFloat {
        guard !entries.isEmpty else { return 0 }
        if expanded {
            return CGFloat(entries.count) * expandedCardHeight
                + CGFloat(max(0, entries.count - 1)) * expandedSpacing
        }
        let peekOffset: CGFloat = entries.count >= 3 ? 22 : (entries.count == 2 ? 12 : 0)
        return collapsedCardHeight + peekOffset
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            header

            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    ForEach(entries) { entry in
                        deckCard(entry: entry, index: 0, fixedHeight: nil)
                    }
                }
            } else {
                ZStack(alignment: .top) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        let isTopOrOpen = expanded || index == 0
                        deckCard(
                            entry: entry,
                            index: index,
                            fixedHeight: expanded ? expandedCardHeight : collapsedCardHeight
                        )
                        .scaleEffect(cardScale(for: index), anchor: .bottom)
                        .offset(y: cardOffsetY(for: index))
                        .opacity(cardOpacity(for: index))
                        .zIndex(Double(entries.count - index))
                        .accessibilityHidden(!isTopOrOpen)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: deckHeight, alignment: .top)
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: expanded)
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: entries.map(\.id))
            }
        }
        .padding(.horizontal, DesignTokens.Layout.inset)
        .onChange(of: entries.count) { _, count in
            if count <= 1 && isExpanded { isExpanded = false }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(entries.count > 1 ? "最近 \(entries.count) 条" : "最新验证码")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.secondaryText)
            Spacer(minLength: 8)
            if canExpand && !typeSize.isAccessibilitySize {
                Button {
                    withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
                        isExpanded.toggle()
                    }
                } label: {
                    HStack(spacing: 4) {
                        Text(expanded ? "收起" : "展开全部")
                        Image(systemName: "chevron.down")
                            .font(.caption2.weight(.semibold))
                            .rotationEffect(.degrees(expanded ? 180 : 0))
                    }
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                    .padding(.vertical, 4)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel(expanded ? "收起叠放" : "展开全部 \(entries.count) 条验证码")
            }
        }
        .padding(.horizontal, 4)
    }

    private func cardOffsetY(for index: Int) -> CGFloat {
        if expanded {
            return CGFloat(index) * (expandedCardHeight + expandedSpacing)
        }
        switch index {
        case 0: return 0
        case 1: return 12
        default: return 22
        }
    }

    private func cardScale(for index: Int) -> CGFloat {
        if expanded { return 1.0 }
        switch index {
        case 0: return 1.0
        case 1: return 0.955
        default: return 0.91
        }
    }

    private func cardOpacity(for index: Int) -> Double {
        if expanded { return 1.0 }
        switch index {
        case 0: return 1.0
        case 1: return colorScheme == .dark ? 0.72 : 0.88
        default: return colorScheme == .dark ? 0.48 : 0.68
        }
    }

    private func cardSurfaceColor(for index: Int, isCopied: Bool) -> Color {
        if isCopied {
            return DesignTokens.Colors.elevatedSurface
        }
        if !expanded && index > 0 && colorScheme == .dark {
            return Color(red: 36 / 255, green: 36 / 255, blue: 38 / 255)
        }
        return DesignTokens.Colors.elevatedSurface
    }

    private func deckCard(entry: CapturedCode, index: Int, fixedHeight: CGFloat?) -> some View {
        let isCopied = isSceneActive && copiedID == entry.id
        let isInteractiveCopy = expanded || index == 0 || typeSize.isAccessibilitySize
        let isHeroCollapsed = !expanded && index == 0 && !typeSize.isAccessibilitySize

        return Button {
            if isInteractiveCopy {
                copy(entry)
            } else {
                withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
                    isExpanded = true
                }
            }
        } label: {
            VStack(alignment: .leading, spacing: isHeroCollapsed ? 14 : 10) {
                // Header: Service glyph + origin + timestamp
                HStack(spacing: 10) {
                    if !typeSize.isAccessibilitySize {
                        ServiceGlyph(entry: entry, size: isHeroCollapsed ? 32 : 26)
                    }
                    Text(isSceneActive ? entry.displayOrigin : "••••")
                        .font(isHeroCollapsed ? .headline : .subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                        .lineLimit(1)
                        .privacySensitive()

                    Spacer(minLength: 6)

                    Text(entry.receivedAt, style: .time)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .fixedSize()
                }

                if isHeroCollapsed {
                    Spacer(minLength: 0)

                    // Generous unobstructed 52pt hero digits
                    Text(verbatim: isSceneActive ? entry.groupedDisplayValue : "••• •••")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .tracking(-1.0)
                        .lineLimit(1)
                        .minimumScaleFactor(0.42)
                        .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                        .environment(\.layoutDirection, .leftToRight)
                        .privacySensitive()
                        .speechSpellsOutCharacters()
                        .frame(maxWidth: .infinity, alignment: .leading)

                    Spacer(minLength: 0)

                    // Quiet live status footer
                    HStack(spacing: 6) {
                        if isCopied {
                            Image(systemName: "checkmark")
                                .font(.caption.weight(.bold))
                                .foregroundStyle(DesignTokens.Colors.successText)
                                .accessibilityHidden(true)
                            Text("已复制到剪贴板")
                                .font(.footnote.weight(.medium))
                                .foregroundStyle(DesignTokens.Colors.successText)
                        } else {
                            Text("轻点卡片即可复制")
                                .font(.footnote)
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                        }
                        Spacer(minLength: 6)
                        if canExpand {
                            Text("1 / \(entries.count)")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                        }
                    }
                    .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
                } else {
                    Spacer(minLength: 0)

                    // Expanded / compact fanned card: clear digits + crisp trailing receipt
                    HStack(alignment: .center, spacing: 12) {
                        Text(verbatim: isSceneActive ? entry.groupedDisplayValue : "••• •••")
                            .font(.system(size: 34, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .tracking(-0.6)
                            .lineLimit(1)
                            .minimumScaleFactor(0.45)
                            .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                            .environment(\.layoutDirection, .leftToRight)
                            .privacySensitive()
                            .speechSpellsOutCharacters()
                            .frame(maxWidth: .infinity, alignment: .leading)

                        HStack(spacing: 4) {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .contentTransition(reduceMotion ? .identity : .symbolEffect(.replace))
                            Text(isCopied ? "已复制" : "复制")
                                .font(.footnote.weight(.semibold))
                                .contentTransition(reduceMotion ? .identity : .opacity)
                        }
                        .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.brandAccent)
                        .padding(.horizontal, 12)
                        .frame(height: 32)
                        .background(
                            (isCopied ? DesignTokens.Colors.successText.opacity(0.14) : DesignTokens.Colors.accentSoft),
                            in: Capsule()
                        )
                        .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, isHeroCollapsed ? 18 : 14)
            .frame(maxWidth: .infinity)
            .frame(height: fixedHeight)
            .background {
                RoundedRectangle(cornerRadius: 26, style: .continuous)
                    .fill(cardSurfaceColor(for: index, isCopied: isCopied))
            }
            .overlay {
                if isCopied {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.successText.opacity(0.45), lineWidth: 1.5)
                } else if colorScheme == .dark {
                    RoundedRectangle(cornerRadius: 26, style: .continuous)
                        .strokeBorder(Color.white.opacity(index == 0 || expanded ? 0.08 : 0.05), lineWidth: 0.5)
                }
            }
            .shadow(
                color: colorScheme == .dark
                    ? Color.black.opacity(index == 0 || expanded ? 0.42 : 0.24)
                    : Color.black.opacity(index == 0 || expanded ? 0.065 : 0.035),
                radius: index == 0 || expanded ? 18 : 8,
                y: index == 0 || expanded ? 8 : 3
            )
            .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
            .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
        }
        .buttonStyle(PressFeedbackStyle())
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc") { copy(entry) }
            Button("删除记录", systemImage: "trash", role: .destructive) { delete(entry) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityHint(isInteractiveCopy ? "轻点复制验证码" : "轻点展开全部最近验证码")
    }
}
