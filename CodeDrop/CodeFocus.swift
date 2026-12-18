import SwiftUI

// MARK: - iOS 26 / 27 Native Liquid Glass Code Deck (120Hz ProMotion)

struct ExpandableCodeDeck: View {
    let entries: [CapturedCode]
    let copiedID: String?
    let isExpanded: Bool
    let toggleExpand: () -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @State private var selectionFeedback = 0

    private var latestEntry: CapturedCode? { entries.first }
    private var recentEntries: [CapturedCode] { Array(entries.dropFirst()) }
    private var canExpand: Bool { !recentEntries.isEmpty }
    private var expanded: Bool { canExpand && isExpanded }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if let latest = latestEntry {
                HeroCodeCard(
                    entry: latest,
                    isCopied: copiedID == latest.id,
                    copy: copy,
                    delete: delete
                )
                .padding(.horizontal, DesignTokens.Layout.inset)
            }

            // Clean iOS grouped card list for remaining recent codes (supports iOS 27 swipe actions)
            if canExpand {
                let visibleRecent = expanded ? recentEntries : Array(recentEntries.prefix(3))
                RecentCodesSection(
                    allRecentCount: recentEntries.count,
                    visibleEntries: visibleRecent,
                    copiedID: copiedID,
                    isExpanded: expanded,
                    canToggleExpand: recentEntries.count > 3,
                    toggleExpand: {
                        selectionFeedback += 1
                        toggleExpand()
                    },
                    copy: copy,
                    delete: delete
                )
                .padding(.horizontal, DesignTokens.Layout.inset)
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedback)
    }
}

// MARK: - Clean Apple Surface Hero Code Card with Native Liquid Glass Actions

private struct HeroCodeCard: View {
    let entry: CapturedCode
    let isCopied: Bool
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var cardRadius: CGFloat { 26 }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 14) {
            // Top bar: service glyph, origin name, timestamp & subtle index pill
            HStack(spacing: 10) {
                if !typeSize.isAccessibilitySize {
                    ServiceGlyph(entry: entry, size: 36)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(entry.displayOrigin)
                        .font(.headline)
                        .foregroundStyle(DesignTokens.Colors.ink)
                        .lineLimit(1)
                        .privacySensitive()

                    SyncedTimeText(date: entry.receivedAt, includeDate: true)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .fixedSize()
                }

                Spacer(minLength: 6)
            }

            // Primary focal element: unobstructed high-contrast OTP digits
            Text(verbatim: entry.groupedDisplayValue)
                .font(.system(size: typeSize.isAccessibilitySize ? 40 : 54, weight: .bold, design: .rounded))
                .monospacedDigit()
                .tracking(typeSize.isAccessibilitySize ? 0 : 1.0)
                .lineLimit(1)
                .minimumScaleFactor(0.42)
                .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                .environment(\.layoutDirection, .leftToRight)
                .privacySensitive()
                .speechSpellsOutCharacters()
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 4)
                .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)

            // Action row: native iOS 26/27 Liquid Glass buttons inside GlassEffectContainer
            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    Button {
                        copy(entry)
                    } label: {
                        Label {
                            Text(isCopied ? "已复制" : "复制验证码")
                                .font(.subheadline.weight(.semibold))
                        } icon: {
                            Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                                .contentTransition(.symbolEffect(.replace))
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(isCopied ? DesignTokens.Colors.success : DesignTokens.Colors.action)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .accessibilityLabel(isCopied ? "已复制验证码" : "复制验证码")

                    Button(role: .destructive) {
                        delete(entry)
                    } label: {
                        Image(systemName: "trash")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .controlSize(.large)
                    .accessibilityLabel("删除这条验证码")
                }
            }
            .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape
                .fill(DesignTokens.Colors.elevatedSurface.opacity(colorScheme == .dark ? 0.90 : 0.94))
                .shadow(
                    color: .black.opacity(colorScheme == .dark ? 0 : 0.05),
                    radius: 10,
                    y: 4
                )
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [.white.opacity(0.16), .white.opacity(0.05)]
                        : [.white.opacity(0.95), .black.opacity(0.05)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
        .contentShape(shape)
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc") { copy(entry) }
            Button("删除记录", systemImage: "trash", role: .destructive) { delete(entry) }
        }
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Grouped Recent Codes Card (Clean Native Surface + iOS 27 Swipe Actions)

private struct RecentCodesSection: View {
    let allRecentCount: Int
    let visibleEntries: [CapturedCode]
    let copiedID: String?
    let isExpanded: Bool
    let canToggleExpand: Bool
    let toggleExpand: () -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("近期验证码")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                Spacer(minLength: 8)
                if canToggleExpand {
                    Button(action: toggleExpand) {
                        HStack(spacing: 4) {
                            Text(isExpanded ? "收起" : "查看全部 \(allRecentCount) 条")
                            Image(systemName: "chevron.down")
                                .font(.caption2.weight(.semibold))
                                .rotationEffect(.degrees(isExpanded ? 180 : 0))
                        }
                        .font(.footnote.weight(.medium))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .frame(minHeight: 32)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }
            .padding(.horizontal, 4)

            VStack(spacing: 0) {
                ForEach(Array(visibleEntries.enumerated()), id: \.element.id) { idx, entry in
                    RecentCodeRow(
                        entry: entry,
                        isCopied: copiedID == entry.id,
                        copy: { copy(entry) },
                        delete: { delete(entry) }
                    )
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button("删除", systemImage: "trash", role: .destructive) {
                            delete(entry)
                        }
                    }
                    .swipeActions(edge: .leading, allowsFullSwipe: true) {
                        Button("复制", systemImage: "doc.on.doc") {
                            copy(entry)
                        }
                        .tint(DesignTokens.Colors.action)
                    }

                    if idx < visibleEntries.count - 1 {
                        Divider()
                            .padding(.leading, 62)
                    }
                }
            }
            .background(DesignTokens.Colors.elevatedSurface, in: shape)
            .clipShape(shape)
            .overlay {
                if colorScheme == .dark {
                    shape.strokeBorder(Color.white.opacity(0.07), lineWidth: 0.5)
                }
            }
            .animation(reduceMotion ? nil : .snappy(duration: 0.30), value: isExpanded)
        }
    }
}

private struct RecentCodeRow: View {
    let entry: CapturedCode
    let isCopied: Bool
    let copy: () -> Void
    let delete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Button(action: copy) {
                HStack(spacing: 12) {
                    ServiceGlyph(entry: entry, size: 36)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(entry.displayOrigin)
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                            .lineLimit(1)
                            .privacySensitive()

                        SyncedTimeText(date: entry.receivedAt, includeDate: true)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                            .fixedSize()
                    }

                    Spacer(minLength: 6)

                    Text(verbatim: entry.groupedDisplayValue)
                        .font(.system(.title3, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                        .environment(\.layoutDirection, .leftToRight)
                        .privacySensitive()
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("轻点复制验证码")

            Button(action: copy) {
                Image(systemName: isCopied ? "checkmark" : "doc.on.doc")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.brandAccent)
                    .contentTransition(.symbolEffect(.replace))
                    .frame(width: 36, height: 36)
                    .background(
                        isCopied ? DesignTokens.Colors.successText.opacity(0.14) : DesignTokens.Colors.accentSoft,
                        in: .circle
                    )
                    .frame(width: 44, height: 44)
                    .contentShape(Circle())
            }
            .buttonStyle(PressFeedbackStyle())
            .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
            .accessibilityLabel(isCopied ? "已复制验证码" : "复制 \(entry.displayOrigin) 验证码")
        }
        .padding(.leading, 14)
        .padding(.trailing, 8)
        .padding(.vertical, 8)
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc", action: copy)
            Button("删除记录", systemImage: "trash", role: .destructive, action: delete)
        }
    }
}

// MARK: - Native Liquid Glass Welcome Card Preview (Empty Hero)

struct WalletPreview: View {
    var body: some View {
        ZStack {
            // Subtle ambient brand tint behind Liquid Glass so refraction shines naturally
            Circle()
                .fill(DesignTokens.Colors.sky.opacity(0.24))
                .frame(width: 150, height: 150)
                .blur(radius: 36)
                .offset(x: -44, y: -12)

            Circle()
                .fill(DesignTokens.Colors.brandAccent.opacity(0.20))
                .frame(width: 140, height: 140)
                .blur(radius: 36)
                .offset(x: 48, y: 18)

            GlassEffectContainer(spacing: 18) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(.clear)
                        .frame(width: 196, height: 122)
                        .glassEffect(.regular.tint(DesignTokens.Colors.sky.opacity(0.14)), in: .rect(cornerRadius: 22))
                        .rotationEffect(.degrees(-8))
                        .offset(x: -18, y: -12)

                    VStack(alignment: .leading, spacing: 14) {
                        HStack(spacing: 8) {
                            CodeActivityMark(size: 24)
                            Text("CodeDrop")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.ink.opacity(0.82))
                            Spacer(minLength: 0)
                            Image(systemName: "doc.on.doc")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.brandAccent)
                        }

                        Text(verbatim: "482 916")
                            .font(.system(size: 32, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.Colors.ink)
                    }
                    .padding(18)
                    .frame(width: 214, height: 128, alignment: .leading)
                    .glassEffect(.regular, in: .rect(cornerRadius: 24))
                    .offset(x: 6, y: 8)
                }
            }
        }
        .frame(maxWidth: 256, maxHeight: 176)
        .accessibilityHidden(true)
    }
}
