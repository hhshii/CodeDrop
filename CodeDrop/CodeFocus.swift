import SwiftUI

// MARK: - Kinetic Split-Flap Code Deck (120Hz ProMotion)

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
                HeroSplitFlapCard(
                    entry: latest,
                    isCopied: copiedID == latest.id,
                    copy: copy,
                    delete: delete
                )
                .padding(.horizontal, DesignTokens.Layout.inset)
            }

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

// MARK: - Hero Kinetic Split-Flap Card

private struct HeroSplitFlapCard: View {
    let entry: CapturedCode
    let isCopied: Bool
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var flipTrigger = 0
    @State private var waveTrigger = 0

    private var cardRadius: CGFloat { 26 }

    private var sourceTag: String {
        switch entry.source {
        case .shortcut: String(localized: "自动识别")
        case .manual: String(localized: "手动识别")
        case .legacy: String(localized: "验证码")
        }
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: cardRadius, style: .continuous)

        VStack(alignment: .leading, spacing: 18) {
            // Top bar: service emblem, origin, timestamp + subtle source badge
            HStack(alignment: .center, spacing: 11) {
                if !typeSize.isAccessibilitySize {
                    ServiceGlyph(entry: entry, size: 38)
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

                if !typeSize.isAccessibilitySize {
                    Text(sourceTag)
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 5)
                        .background(
                            DesignTokens.Colors.tileSurface,
                            in: RoundedRectangle(cornerRadius: 8, style: .continuous)
                        )
                        .fixedSize()
                }
            }

            // Primary focal element: 3D Kinetic Split-Flap digit tiles
            SplitFlapCodeBoard(
                value: entry.value,
                groupedDisplayValue: entry.groupedDisplayValue,
                flipTrigger: flipTrigger,
                waveTrigger: waveTrigger,
                isCopied: isCopied
            )
            .contentShape(Rectangle())
            .onTapGesture {
                copy(entry)
            }

            // Full-width left-to-right clip sweep copy button
            KineticCopyButton(isCopied: isCopied) {
                copy(entry)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            shape
                .fill(DesignTokens.Colors.elevatedSurface.opacity(colorScheme == .dark ? 0.94 : 0.98))
                .shadow(
                    color: .black.opacity(colorScheme == .dark ? 0.28 : 0.06),
                    radius: 14,
                    y: 6
                )
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: colorScheme == .dark
                        ? [.white.opacity(0.16), .white.opacity(0.05)]
                        : [.white.opacity(0.95), .black.opacity(0.06)],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.85
            )
        }
        .contentShape(shape)
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc") { copy(entry) }
            Button("删除记录", systemImage: "trash", role: .destructive) { delete(entry) }
        }
        .accessibilityElement(children: .contain)
        .onChange(of: entry.id) { _, _ in
            flipTrigger += 1
        }
        .onChange(of: isCopied) { wasCopied, nowCopied in
            if !wasCopied && nowCopied {
                waveTrigger += 1
            }
        }
        .sensoryFeedback(.impact(flexibility: .rigid, intensity: 0.45), trigger: flipTrigger)
    }
}

// MARK: - Split-Flap Digit Board

private struct SplitFlapCodeBoard: View {
    let value: String
    let groupedDisplayValue: String
    let flipTrigger: Int
    let waveTrigger: Int
    let isCopied: Bool

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var characters: [Character] {
        Array(value)
    }

    private var splitIndex: Int? {
        switch characters.count {
        case 6: 3
        case 8: 4
        default: nil
        }
    }

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize || characters.count > 8 || characters.isEmpty {
                Text(verbatim: groupedDisplayValue)
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.45)
                    .foregroundStyle(isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.vertical, 6)
            } else if let split = splitIndex {
                HStack(spacing: 8) {
                    tileGroup(range: 0..<split)
                    Circle()
                        .fill(isCopied ? DesignTokens.Colors.successText.opacity(0.75) : DesignTokens.Colors.secondaryText.opacity(0.35))
                        .frame(width: 4, height: 4)
                        .accessibilityHidden(true)
                    tileGroup(range: split..<characters.count)
                }
            } else {
                tileGroup(range: 0..<characters.count)
            }
        }
        .environment(\.layoutDirection, .leftToRight)
        .privacySensitive()
        .speechSpellsOutCharacters()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: groupedDisplayValue))
        .accessibilityHint("轻点复制验证码")
    }

    private func tileGroup(range: Range<Int>) -> some View {
        HStack(spacing: characters.count >= 8 ? 4 : 5) {
            ForEach(range, id: \.self) { index in
                SplitFlapTile(
                    character: String(characters[index]),
                    index: index,
                    totalCount: characters.count,
                    flipTrigger: flipTrigger,
                    waveTrigger: waveTrigger,
                    isCopied: isCopied,
                    reduceMotion: reduceMotion
                )
            }
        }
        .frame(maxWidth: .infinity)
    }
}

private struct FlapKeyframeValues: Sendable {
    var angle: Double = 0
    var scale: Double = 1
    var opacity: Double = 1
}

private struct WaveKeyframeValues: Sendable {
    var yOffset: Double = 0
    var scale: Double = 1
}

private struct SplitFlapTile: View {
    let character: String
    let index: Int
    let totalCount: Int
    let flipTrigger: Int
    let waveTrigger: Int
    let isCopied: Bool
    let reduceMotion: Bool

    @Environment(\.colorScheme) private var colorScheme

    private var tileHeight: CGFloat {
        totalCount >= 8 ? 58 : 68
    }

    private var fontSize: CGFloat {
        switch totalCount {
        case ...4: 40
        case 5...6: 36
        case 7: 30
        default: 27
        }
    }

    private var tileBackground: Color {
        if isCopied {
            return DesignTokens.Colors.success.opacity(colorScheme == .dark ? 0.18 : 0.10)
        }
        return DesignTokens.Colors.tileSurface
    }

    private var tileStroke: Color {
        if isCopied {
            return DesignTokens.Colors.successText.opacity(colorScheme == .dark ? 0.50 : 0.42)
        }
        return DesignTokens.Colors.tileBorder
    }

    private var digitColor: Color {
        isCopied ? DesignTokens.Colors.successText : DesignTokens.Colors.ink
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        // Always strictly positive (> 0) so KeyframeTimeline never divides by 0 for index 0.
        let flipDelay = max(0.012, Double(index) * 0.036)
        let waveDelay = max(0.012, Double(index) * 0.026)
        let reduced = reduceMotion

        ZStack {
            // Split-flap dual-plane mechanical surface
            VStack(spacing: 0) {
                DesignTokens.Colors.tileUpperTint
                    .opacity(isCopied ? 0.18 : (colorScheme == .dark ? 0.65 : 0.72))
                tileBackground
            }
            .clipShape(shape)

            // Crisp digit
            Text(verbatim: character)
                .font(.system(size: fontSize, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(digitColor)
                .minimumScaleFactor(0.55)
                .lineLimit(1)
                .animation(reduced ? nil : DesignTokens.Motion.feedback, value: isCopied)

            // Mechanical split hairline + side hinge notches
            HStack(spacing: 0) {
                Capsule()
                    .fill(DesignTokens.Colors.ink.opacity(colorScheme == .dark ? 0.28 : 0.14))
                    .frame(width: 2.5, height: 6)
                Rectangle()
                    .fill(colorScheme == .dark ? Color.black.opacity(0.36) : Color.black.opacity(0.07))
                    .frame(height: 0.75)
                Capsule()
                    .fill(DesignTokens.Colors.ink.opacity(colorScheme == .dark ? 0.28 : 0.14))
                    .frame(width: 2.5, height: 6)
            }
            .allowsHitTesting(false)
        }
        .frame(maxWidth: .infinity)
        .frame(height: tileHeight)
        .background(tileBackground, in: shape)
        .overlay {
            shape.strokeBorder(tileStroke, lineWidth: isCopied ? 1.15 : 0.85)
        }
        .shadow(
            color: .black.opacity(colorScheme == .dark ? 0.24 : 0.035),
            radius: 2,
            y: 1
        )
        .keyframeAnimator(
            initialValue: FlapKeyframeValues(),
            trigger: flipTrigger
        ) { content, val in
            let safeAngle = (!reduced && val.angle.isFinite) ? val.angle : 0
            let safeScale = (!reduced && val.scale.isFinite && val.scale > 0.1) ? val.scale : 1
            let safeOpacity = (!reduced && val.opacity.isFinite) ? min(1, max(0, val.opacity)) : 1
            content
                .rotation3DEffect(
                    .degrees(safeAngle),
                    axis: (x: 1, y: 0, z: 0),
                    perspective: 0.45
                )
                .scaleEffect(safeScale)
                .opacity(safeOpacity)
        } keyframes: { _ in
            KeyframeTrack(\.angle) {
                MoveKeyframe(74)
                LinearKeyframe(74, duration: flipDelay)
                SpringKeyframe(0, duration: 0.34, spring: .init(duration: 0.32, bounce: 0.16))
            }
            KeyframeTrack(\.scale) {
                MoveKeyframe(0.94)
                LinearKeyframe(0.94, duration: flipDelay)
                SpringKeyframe(1.0, duration: 0.30, spring: .init(duration: 0.28, bounce: 0.12))
            }
            KeyframeTrack(\.opacity) {
                MoveKeyframe(0.42)
                LinearKeyframe(0.42, duration: flipDelay)
                CubicKeyframe(1.0, duration: 0.18)
            }
        }
        .keyframeAnimator(
            initialValue: WaveKeyframeValues(),
            trigger: waveTrigger
        ) { content, val in
            let safeY = (!reduced && val.yOffset.isFinite) ? val.yOffset : 0
            let safeScale = (!reduced && val.scale.isFinite && val.scale > 0.1) ? val.scale : 1
            content
                .offset(y: safeY)
                .scaleEffect(safeScale)
        } keyframes: { _ in
            KeyframeTrack(\.yOffset) {
                LinearKeyframe(0, duration: waveDelay)
                CubicKeyframe(-4.5, duration: 0.10)
                SpringKeyframe(0, duration: 0.24, spring: .init(duration: 0.22, bounce: 0.22))
            }
            KeyframeTrack(\.scale) {
                LinearKeyframe(1.0, duration: waveDelay)
                CubicKeyframe(1.055, duration: 0.10)
                SpringKeyframe(1.0, duration: 0.24, spring: .init(duration: 0.22, bounce: 0.18))
            }
        }
    }
}

// MARK: - Left-to-Right Clip-Sweep Kinetic Copy Button

private struct HorizontalRevealClip: Shape {
    var progress: CGFloat

    var animatableData: CGFloat {
        get { progress }
        set { progress = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let clamped = max(0, min(1, progress.isFinite ? progress : 0))
        let width = max(0, rect.width * clamped)
        return Path(CGRect(x: rect.minX, y: rect.minY, width: width, height: rect.height))
    }
}

private struct KineticCopyButton: View {
    let isCopied: Bool
    let action: () -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let shape = Capsule()

        Button(action: action) {
            ZStack {
                // Base Action Layer (Apple Blue)
                HStack(spacing: 7) {
                    Image(systemName: "doc.on.doc")
                        .font(.subheadline.weight(.semibold))
                    Text("复制验证码")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: DesignTokens.Layout.primaryHeight)
                .background(DesignTokens.Colors.action, in: shape)

                // Confirmed Sweep Layer (System Green clipped left-to-right via Animatable Shape)
                HStack(spacing: 7) {
                    Image(systemName: "checkmark")
                        .font(.subheadline.weight(.bold))
                    Text("已写入剪贴板")
                        .font(.headline)
                }
                .foregroundStyle(.white)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, minHeight: DesignTokens.Layout.primaryHeight)
                .background(DesignTokens.Colors.success, in: shape)
                .clipShape(HorizontalRevealClip(progress: isCopied ? 1 : 0))
            }
            .clipShape(shape)
            .shadow(
                color: (isCopied ? DesignTokens.Colors.success : DesignTokens.Colors.action).opacity(0.24),
                radius: 10,
                y: 4
            )
        }
        .buttonStyle(KineticPressStyle())
        .animation(reduceMotion ? nil : DesignTokens.Motion.confirmSweep, value: isCopied)
        .accessibilityLabel(isCopied ? "已写入剪贴板" : "复制验证码")
    }
}

private struct KineticPressStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.972 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }
}

// MARK: - Grouped Recent Codes Card (Mechanical Mono Chips + iOS 27 Swipe Actions)

private struct RecentCodesSection: View {
    let allRecentCount: Int
    let visibleEntries: [CapturedCode]
    let copiedID: String?
    let isExpanded: Bool
    let canToggleExpand: Bool
    let toggleExpand: () -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text("近期验证码")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)

                Text(verbatim: "\(allRecentCount)")
                    .font(.caption2.weight(.semibold).monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(DesignTokens.Colors.tileSurface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))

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
                        .minimumTouchTarget()
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }
            .padding(.horizontal, 4)
            // Absorb the extra touch height so the header keeps its visual rhythm.
            .padding(.vertical, canToggleExpand ? -8 : 0)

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
                            .overlay(DesignTokens.Colors.hairline)
                            .padding(.leading, typeSize.isAccessibilitySize ? 14 : 60)
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DesignTokens.Layout.cardRadius, style: .continuous))
            .cardSurface()
            .animation(reduceMotion ? nil : .snappy(duration: 0.28), value: isExpanded)
        }
    }
}

private struct RecentCodeRow: View {
    let entry: CapturedCode
    let isCopied: Bool
    let copy: () -> Void
    let delete: () -> Void

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let stacked = typeSize.isAccessibilitySize
        let layout = stacked
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 10))
            : AnyLayout(HStackLayout(spacing: 12))

        Button(action: copy) {
            layout {
                if !stacked {
                    ServiceGlyph(entry: entry, size: 34)
                }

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

                if !stacked { Spacer(minLength: 8) }

                // Mechanical mini code plate
                HStack(spacing: 6) {
                    if isCopied {
                        Image(systemName: "checkmark")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(DesignTokens.Colors.successText)
                    }

                    if isCopied {
                        Text("已复制")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.successText)
                            .lineLimit(1)
                    } else {
                        Text(verbatim: entry.groupedDisplayValue)
                            .font(.system(.callout, design: .rounded, weight: .bold))
                            .monospacedDigit()
                            .foregroundStyle(DesignTokens.Colors.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)
                            .environment(\.layoutDirection, .leftToRight)
                            .privacySensitive()
                    }
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(
                            isCopied
                                ? DesignTokens.Colors.success.opacity(colorScheme == .dark ? 0.22 : 0.12)
                                : DesignTokens.Colors.tileSurface
                        )
                }
                .overlay {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .strokeBorder(
                            isCopied ? DesignTokens.Colors.successText.opacity(0.45) : DesignTokens.Colors.tileBorder,
                            lineWidth: 0.75
                        )
                }
                .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 14)
            .padding(.vertical, 11)
            .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackStyle())
        .accessibilityHint("轻点复制验证码")
        .accessibilityLabel(isCopied ? "已复制 \(entry.displayOrigin) 验证码" : "\(entry.displayOrigin) 验证码 \(entry.groupedDisplayValue)")
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc", action: copy)
            Button("删除记录", systemImage: "trash", role: .destructive, action: delete)
        }
    }
}

// MARK: - Kinetic Split-Flap Welcome Preview (Empty Hero)

struct WalletPreview: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private let sampleCodes = ["482916", "317652", "904183"]
    @State private var sampleIndex = 0
    @State private var flipTrigger = 0

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        let currentCode = sampleCodes[sampleIndex]

        ZStack {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(DesignTokens.Colors.sky.opacity(colorScheme == .dark ? 0.14 : 0.16))
                .frame(width: 248, height: 112)
                .blur(radius: 30)
                .offset(y: 14)

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    CodeActivityMark(size: 22)
                    Text("CodeDrop")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Spacer(minLength: 4)
                    Text("自动识别")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(DesignTokens.Colors.accentSoft, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                }

                HStack(spacing: 7) {
                    previewGroup(String(currentCode.prefix(3)), startIndex: 0)
                    Circle()
                        .fill(DesignTokens.Colors.secondaryText.opacity(0.35))
                        .frame(width: 3.5, height: 3.5)
                    previewGroup(String(currentCode.suffix(3)), startIndex: 3)
                }
            }
            .padding(16)
            .frame(width: 286)
            .background(DesignTokens.Colors.elevatedSurface, in: shape)
            .overlay {
                shape.strokeBorder(
                    colorScheme == .dark ? Color.white.opacity(0.14) : Color.black.opacity(0.06),
                    lineWidth: 0.85
                )
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.08), radius: 18, y: 8)
        }
        .frame(maxWidth: 310, maxHeight: 168)
        .task {
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(3.6)) } catch { break }
                sampleIndex = (sampleIndex + 1) % sampleCodes.count
                flipTrigger += 1
            }
        }
        .accessibilityHidden(true)
    }

    private func previewGroup(_ digits: String, startIndex: Int) -> some View {
        let chars = Array(digits)
        let reduced = reduceMotion
        return HStack(spacing: 4) {
            ForEach(0..<chars.count, id: \.self) { offset in
                let idx = startIndex + offset
                let delay = max(0.012, Double(idx) * 0.036)
                ZStack {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(DesignTokens.Colors.tileSurface)
                    Text(verbatim: String(chars[offset]))
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(DesignTokens.Colors.ink)
                    Rectangle()
                        .fill(colorScheme == .dark ? Color.black.opacity(0.32) : Color.black.opacity(0.06))
                        .frame(height: 0.75)
                }
                .frame(maxWidth: .infinity)
                .frame(height: 44)
                .overlay {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.tileBorder, lineWidth: 0.75)
                }
                .keyframeAnimator(initialValue: FlapKeyframeValues(), trigger: flipTrigger) { content, val in
                    let safeAngle = (!reduced && val.angle.isFinite) ? val.angle : 0
                    let safeOpacity = (!reduced && val.opacity.isFinite) ? min(1, max(0, val.opacity)) : 1
                    content
                        .rotation3DEffect(.degrees(safeAngle), axis: (x: 1, y: 0, z: 0), perspective: 0.5)
                        .opacity(safeOpacity)
                } keyframes: { _ in
                    KeyframeTrack(\.angle) {
                        MoveKeyframe(70)
                        LinearKeyframe(70, duration: delay)
                        SpringKeyframe(0, duration: 0.32, spring: .init(duration: 0.30, bounce: 0.14))
                    }
                    KeyframeTrack(\.opacity) {
                        MoveKeyframe(0.5)
                        LinearKeyframe(0.5, duration: delay)
                        CubicKeyframe(1.0, duration: 0.16)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }
}
