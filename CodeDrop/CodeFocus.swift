import SwiftUI

// MARK: - iOS 26 / 27 Native Liquid Glass Code Deck (120Hz ProMotion)

struct ExpandableCodeDeck: View {
    let entries: [CapturedCode]
    let copiedID: String?
    let isExpanded: Bool
    @Binding var selectedID: String?
    let revealSelection: (String?, Bool) -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectionFeedback = 0

    private var canExpand: Bool { entries.count > 1 }
    private var expanded: Bool { canExpand && isExpanded }

    private var activeID: String? {
        if let selectedID, entries.contains(where: { $0.id == selectedID }) {
            return selectedID
        }
        return entries.first?.id
    }

    private var otherEntries: [CapturedCode] {
        guard let activeID else { return [] }
        return entries.filter { $0.id != activeID }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    ForEach(entries) { entry in
                        HeroCodeCard(
                            entry: entry,
                            isCopied: copiedID == entry.id,
                            index: (entries.firstIndex(of: entry) ?? 0) + 1,
                            totalCount: entries.count,
                            isCompact: false,
                            copy: copy,
                            delete: delete
                        )
                    }
                }
                .padding(.horizontal, DesignTokens.Layout.inset)
            } else {
                // 120Hz native hardware-accelerated paging carousel (zero @State drag loops)
                HeroCodeCarousel(
                    entries: entries,
                    copiedID: copiedID,
                    selectedID: $selectedID,
                    reduceMotion: reduceMotion,
                    onPageChanged: { selectionFeedback += 1 },
                    copy: copy,
                    delete: delete
                )

                // Clean iOS grouped card list for remaining recent codes (supports iOS 27 swipe actions)
                if canExpand {
                    let visibleOthers = expanded ? otherEntries : Array(otherEntries.prefix(3))
                    RecentCodesSection(
                        allOtherCount: otherEntries.count,
                        visibleEntries: visibleOthers,
                        copiedID: copiedID,
                        isExpanded: expanded,
                        canToggleExpand: otherEntries.count > 3,
                        toggleExpand: {
                            selectionFeedback += 1
                            revealSelection(activeID, !expanded)
                        },
                        select: { entry in
                            selectionFeedback += 1
                            revealSelection(entry.id, false)
                        },
                        copy: copy,
                        delete: delete
                    )
                    .padding(.horizontal, DesignTokens.Layout.inset)
                }
            }
        }
        .sensoryFeedback(.selection, trigger: selectionFeedback)
    }
}

// MARK: - 120Hz Native Horizontal Paging Carousel with GPU ScrollTransition

private struct HeroCodeCarousel: View {
    let entries: [CapturedCode]
    let copiedID: String?
    @Binding var selectedID: String?
    let reduceMotion: Bool
    let onPageChanged: () -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @State private var scrollID: String?

    var body: some View {
        let count = entries.count
        let allowMotion = !reduceMotion

        VStack(spacing: 10) {
            ScrollView(.horizontal) {
                LazyHStack(spacing: 12) {
                    ForEach(Array(entries.enumerated()), id: \.element.id) { index, entry in
                        HeroCodeCard(
                            entry: entry,
                            isCopied: copiedID == entry.id,
                            index: index + 1,
                            totalCount: count,
                            isCompact: false,
                            copy: copy,
                            delete: delete
                        )
                        .containerRelativeFrame(.horizontal)
                        .id(entry.id)
                        .scrollTransition(.interactive, axis: .horizontal) { content, phase in
                            content
                                .scaleEffect(allowMotion ? (phase.isIdentity ? 1.0 : 0.945) : 1.0)
                                .opacity(phase.isIdentity ? 1.0 : 0.74)
                                .rotation3DEffect(
                                    .degrees(allowMotion ? phase.value * -7.5 : 0),
                                    axis: (x: 0, y: 1, z: 0),
                                    perspective: 0.65
                                )
                        }
                    }
                }
                .scrollTargetLayout()
            }
            .contentMargins(.horizontal, DesignTokens.Layout.inset, for: .scrollContent)
            .scrollTargetBehavior(.viewAligned)
            .scrollIndicators(.hidden)
            .scrollPosition(id: $scrollID)
            .scrollClipDisabled()
            .onAppear {
                scrollID = selectedID ?? entries.first?.id
            }
            .onChange(of: selectedID) { _, newValue in
                let target = newValue ?? entries.first?.id
                if scrollID != target {
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.34, extraBounce: 0)) {
                        scrollID = target
                    }
                }
            }
            .onChange(of: scrollID) { _, newValue in
                guard let newValue, newValue != selectedID else { return }
                selectedID = newValue
                onPageChanged()
            }

            if count > 1 {
                CarouselPageIndicator(
                    entries: entries,
                    activeID: scrollID ?? selectedID ?? entries.first?.id
                ) { targetID in
                    withAnimation(reduceMotion ? nil : .snappy(duration: 0.34, extraBounce: 0)) {
                        scrollID = targetID
                        selectedID = targetID
                    }
                    onPageChanged()
                }
            }
        }
    }
}

private struct CarouselPageIndicator: View {
    let entries: [CapturedCode]
    let activeID: String?
    let select: (String) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 6) {
            ForEach(entries) { entry in
                let active = entry.id == activeID
                Capsule()
                    .fill(active ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.ink.opacity(0.18))
                    .frame(width: active ? 18 : 6, height: 6)
                    .animation(reduceMotion ? nil : .snappy(duration: 0.24), value: active)
                    .onTapGesture { select(entry.id) }
            }
        }
        .padding(.vertical, 2)
        .accessibilityHidden(true)
    }
}

// MARK: - Clean Apple Surface Hero Code Card with Native Liquid Glass Actions

private struct HeroCodeCard: View {
    let entry: CapturedCode
    let isCopied: Bool
    let index: Int
    let totalCount: Int
    let isCompact: Bool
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

                if totalCount > 1 {
                    Text("\(index) / \(totalCount)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(DesignTokens.Colors.ink.opacity(0.06), in: Capsule())
                }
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
    let allOtherCount: Int
    let visibleEntries: [CapturedCode]
    let copiedID: String?
    let isExpanded: Bool
    let canToggleExpand: Bool
    let toggleExpand: () -> Void
    let select: (CapturedCode) -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)

        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("其他验证码")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                Spacer(minLength: 8)
                if canToggleExpand {
                    Button(action: toggleExpand) {
                        HStack(spacing: 4) {
                            Text(isExpanded ? "收起" : "查看全部 \(allOtherCount) 条")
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
                        select: { select(entry) },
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
    let select: () -> Void
    let copy: () -> Void
    let delete: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 12) {
            Button(action: select) {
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
            .accessibilityHint("切换到顶部聚焦查看")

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
