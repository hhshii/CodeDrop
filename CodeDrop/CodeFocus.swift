import SwiftUI

struct ExpandableCodeDeck: View {
    let entries: [CapturedCode]
    let copiedID: String?
    @Binding var isExpanded: Bool
    let isSceneActive: Bool
    let revealSelection: () -> Void
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var selectedID: String?
    @GestureState(resetTransaction: Transaction(animation: .spring(duration: 0.32, bounce: 0.06)))
    private var drag: CGSize = .zero
    @State private var departure: Departure?

    private struct Departure {
        let id = UUID()
        let destination: String
        let offset: CGSize
    }

    private var movement: CGSize {
        guard !expanded, !reduceMotion, canExpand else { return .zero }
        return departure?.offset ?? drag
    }

    private func dominant(_ offset: CGSize) -> CGFloat {
        abs(offset.width) > abs(offset.height) ? offset.width : offset.height
    }

    private var progress: CGFloat {
        departure == nil ? min(abs(dominant(movement)) / 150, 0.92) : 1
    }

    private var position: Int {
        entries.firstIndex { $0.id == selectedID } ?? 0
    }

    private var orderedEntries: [CapturedCode] {
        guard !expanded else { return entries }
        guard !entries.isEmpty else { return [] }
        let current = position
        return [0, 1, -1].prefix(entries.count).map { entries[(current + $0 + entries.count) % entries.count] }
    }

    private func finishDeparture(_ pending: Departure) {
        guard departure?.id == pending.id else { return }
        var transaction = Transaction()
        transaction.disablesAnimations = true
        withTransaction(transaction) {
            selectedID = pending.destination
            departure = nil
        }
    }

    private var switchCard: some Gesture {
        DragGesture(minimumDistance: 8, coordinateSpace: .global)
            .updating($drag) { value, offset, _ in
                offset = value.translation
            }
            .onChanged { _ in
                if let departure { finishDeparture(departure) }
            }
            .onEnded { value in
                guard canExpand, departure == nil else { return }
                let movement = value.translation
                let horizontal = abs(movement.width) > abs(movement.height)
                let distance = dominant(movement)
                let speed = horizontal ? value.velocity.width : value.velocity.height
                guard abs(distance) >= 44 || (abs(distance) >= 18 && abs(speed) > 400) else { return }
                let next = (position + (distance < 0 ? 1 : -1) + entries.count) % entries.count
                let destination = entries[next].id
                guard !reduceMotion else {
                    selectedID = destination
                    return
                }
                let direction: CGFloat = distance < 0 ? -1 : 1
                let travel = direction * max(abs(distance) + 50, horizontal ? 280 : 165)
                let exit = horizontal
                    ? CGSize(width: travel, height: movement.height)
                    : CGSize(width: movement.width, height: travel)
                let remaining = abs(travel - distance)
                let duration = min(0.21, max(0.12, remaining / max(abs(speed), 850)))
                let slope = min(2.8, max(0.4, direction * speed * duration / remaining))
                let pending = Departure(destination: destination, offset: exit)
                withAnimation(.timingCurve(0.28, 0.28 * slope, 0.32, 1, duration: duration)) {
                    departure = pending
                } completion: {
                    finishDeparture(pending)
                }
            }
    }

    private var canExpand: Bool { entries.count > 1 }
    private var expanded: Bool { canExpand && isExpanded }

    private let collapsedCardHeight: CGFloat = 218
    private let expandedCardHeight: CGFloat = 118
    private let expandedSpacing: CGFloat = 12

    private var deckHeight: CGFloat {
        guard !entries.isEmpty else { return 0 }
        if expanded {
            return CGFloat(entries.count) * expandedCardHeight
                + CGFloat(max(0, entries.count - 1)) * expandedSpacing
        }
        return collapsedCardHeight
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if expanded && !typeSize.isAccessibilitySize { header }

            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) {
                    ForEach(entries) { entry in
                        deckCard(entry: entry, fixedHeight: nil)
                    }
                }
            } else {
                ZStack(alignment: .top) {
                    let incoming = entries.count > 2 && dominant(movement) > 0 ? 2 : 1
                    ForEach(Array(orderedEntries.enumerated()), id: \.element.id) { index, entry in
                        let isTopOrOpen = expanded || index == 0
                        let visible = isTopOrOpen || index == incoming
                        deckCard(
                            entry: entry,
                            fixedHeight: expanded ? expandedCardHeight : collapsedCardHeight
                        )
                        .overlay {
                            if index == 0 && !expanded && !reduceMotion {
                                CardReflection(offset: movement).allowsHitTesting(false)
                            }
                        }
                        .scaleEffect(isTopOrOpen ? 1 - 0.045 * progress : 0.94 + 0.06 * progress)
                        .rotation3DEffect(
                            .degrees(index == 0 ? -12 * tanh(Double(movement.height) / 170) : 0),
                            axis: (x: 1, y: 0, z: 0), perspective: 0.55
                        )
                        .rotation3DEffect(
                            .degrees(index == 0 ? 12 * tanh(Double(movement.width) / 190) : 0),
                            axis: (x: 0, y: 1, z: 0), perspective: 0.55
                        )
                        .offset(y: expanded ? CGFloat(index) * (expandedCardHeight + expandedSpacing) : 0)
                        .offset(index == 0 ? movement : .zero)
                        .opacity(visible && !(index == 0 && departure != nil) ? (isTopOrOpen ? 1 : min(1, progress * 5)) : 0)
                        .zIndex(isTopOrOpen ? Double(entries.count - index) : 0)
                        .accessibilityHidden(!isTopOrOpen)
                        .allowsHitTesting(isTopOrOpen && departure == nil)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: deckHeight, alignment: .top)
                .contentShape(Rectangle())
                .highPriorityGesture(switchCard, isEnabled: canExpand && !expanded)
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: expanded)
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: entries.map(\.id))

                if !expanded && canExpand {
                    header.padding(.top, 10)
                    let currentID = entries[position].id
                    WalletStack(entries: entries.filter { $0.id != currentID }, active: isSceneActive) { entry in
                        departure = nil
                        withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
                            selectedID = entry.id
                            revealSelection()
                        }
                    }
                }
            }
        }
        .padding(.horizontal, DesignTokens.Layout.inset)
        .onChange(of: entries.first?.id) { selectedID = nil }
        .onChange(of: entries.map(\.id)) { departure = nil }
        .onChange(of: expanded) { departure = nil }
        .onChange(of: entries.count) { _, count in
            if count <= 1 && isExpanded { isExpanded = false }
        }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(expanded ? "最近 \(entries.count) 条" : "其他验证码")
                .font(.title3.bold())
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
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel(expanded ? "收起叠放" : "展开全部 \(entries.count) 条验证码")
            }
        }
        .padding(.horizontal, 4)
    }

    private func deckCard(entry: CapturedCode, fixedHeight: CGFloat?) -> some View {
        CodeCard(entry: entry, copiedID: copiedID, isSceneActive: isSceneActive,
                 expanded: expanded, fixedHeight: fixedHeight, number: (entries.firstIndex(of: entry) ?? 0) + 1,
                 count: entries.count, copy: copy, delete: delete)
    }
}

private struct CardReflection: View {
    let offset: CGSize

    var body: some View {
        let shift = 0.45 * tanh((offset.width + offset.height * 0.6) / 135)
        RoundedRectangle(cornerRadius: 19, style: .continuous)
            .fill(LinearGradient(
                colors: [.clear, .white.opacity(0.09), .clear],
                startPoint: UnitPoint(x: 0.32 + shift, y: 0),
                endPoint: UnitPoint(x: 0.95 + shift, y: 0.44)
            ))
            .opacity(min(1, (abs(offset.width) + abs(offset.height)) / 70))
    }
}

private struct WalletStack: View {
    let entries: [CapturedCode]
    let active: Bool
    let select: (CapturedCode) -> Void

    var body: some View {
        VStack(spacing: 0) {
            ForEach(entries) { entry in
                Button {
                    select(entry)
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: entry.source == .manual ? "pencil.line" : "message.fill")
                            .font(.subheadline.weight(.semibold))
                            .frame(width: 26, height: 26)
                            .background(.white.opacity(0.15), in: .circle)
                            .accessibilityHidden(true)
                        Text(active ? entry.displayOrigin : "••••")
                            .font(.headline)
                            .lineLimit(1)
                            .privacySensitive()
                        Spacer(minLength: 6)
                        Text(entry.receivedAt, format: .dateTime.month().day().hour().minute())
                            .font(.footnote.monospacedDigit())
                            .fixedSize()
                            .opacity(0.9)
                    }
                    .foregroundStyle(.white)
                    .padding(.horizontal, 18)
                    .frame(minHeight: 56)
                    .background {
                        WalletSurface(seed: entry.service ?? entry.id)
                            .padding(.bottom, entry.id == entries.last?.id ? 0 : -20)
                    }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityHint("在顶部查看这张验证码卡片")
            }
        }
    }
}

struct WalletPreview: View {
    var body: some View {
        ZStack {
            WalletSurface(seed: "GitHub").rotationEffect(.degrees(-12)).offset(x: -24, y: -8)
            WalletSurface(seed: "Google").rotationEffect(.degrees(10)).offset(x: 26, y: -6)
            WalletSurface(seed: "Apple")
                .overlay {
                    VStack(alignment: .leading, spacing: 14) {
                        Image(systemName: "message.fill").font(.title2)
                        Text(verbatim: "•••  •••").font(.system(size: 36, weight: .bold, design: .rounded))
                    }
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(20)
                }
                .offset(y: 10)
        }
        .aspectRatio(1.65, contentMode: .fit)
        .frame(maxWidth: 214)
        .accessibilityHidden(true)
    }
}

private struct WalletSurface: View {
    let seed: String

    private var tint: Color {
        let hash = seed.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        let hues = [0.54, 0.43, 0.76, 0.92, 0.51, 0.63, 0.04, 0.09, 0.59, 0.68, 0.96, 0.48, 0.83]
        return Color(hue: hues[Int(hash.magnitude % UInt(hues.count))], saturation: 0.68, brightness: 0.46)
    }

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 19, style: .continuous)
        shape.fill(tint)
            .shadow(color: .black.opacity(0.24), radius: 2, y: 2)
            .shadow(color: .black.opacity(0.16), radius: 10, y: 7)
            .overlay {
                shape.fill(LinearGradient(
                    colors: [.white.opacity(0.12), .clear, .black.opacity(0.36), .black.opacity(0.12)],
                    startPoint: .topLeading, endPoint: .bottomTrailing
                ))
            }
            .overlay {
                Canvas { context, size in
                    var lines = Path()
                    for index in 0..<30 {
                        let phase = CGFloat(index) / 29
                        lines.move(to: CGPoint(x: size.width * (0.42 + phase * 0.5), y: -1))
                        lines.addCurve(
                            to: CGPoint(x: size.width * (0.54 + phase * 0.55), y: size.height + 1),
                            control1: CGPoint(x: size.width * (1.28 - phase * 0.32), y: size.height * 0.22),
                            control2: CGPoint(x: size.width * (0.5 + phase * 0.12), y: size.height * 0.66)
                        )
                    }
                    context.stroke(lines, with: .color(.white.opacity(0.115)), lineWidth: 0.5)
                }
                .clipShape(shape)
            }
            .overlay {
                shape.strokeBorder(
                    LinearGradient(colors: [.white.opacity(0.5), .white.opacity(0.08), .white.opacity(0.23)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.8
                )
            }
            .accessibilityHidden(true)
    }
}

private struct CodeCard: View {
    let entry: CapturedCode
    let copiedID: String?
    let isSceneActive: Bool
    let expanded: Bool
    let fixedHeight: CGFloat?
    let number: Int
    let count: Int
    let copy: (CapturedCode) -> Void
    let delete: (CapturedCode) -> Void
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let isCopied = isSceneActive && copiedID == entry.id
        let isHeroCollapsed = !expanded && !typeSize.isAccessibilitySize

        return Group {
            VStack(alignment: .leading, spacing: 8) {
                // Header: Service glyph + origin + timestamp
                HStack(spacing: 10) {
                    if !typeSize.isAccessibilitySize {
                        Image(systemName: entry.source == .manual ? "pencil.line" : "message.fill")
                            .font(.system(size: isHeroCollapsed ? 16 : 13, weight: .semibold))
                            .foregroundStyle(.white)
                            .frame(width: isHeroCollapsed ? 32 : 26, height: isHeroCollapsed ? 32 : 26)
                            .background(.white.opacity(0.14), in: .circle)
                            .accessibilityHidden(true)
                    }
                    Text(isSceneActive ? entry.displayOrigin : "••••")
                        .font(isHeroCollapsed ? .headline : .subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .lineLimit(1)
                        .privacySensitive()

                    Spacer(minLength: 6)

                    Text(entry.receivedAt, style: .time)
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.91))
                        .fixedSize()
                }

                Spacer(minLength: 0)
                let layout = isHeroCollapsed || typeSize.isAccessibilitySize
                    ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8))
                    : AnyLayout(HStackLayout(spacing: 12))
                layout {
                    Text(verbatim: isSceneActive ? entry.groupedDisplayValue : "••• •••")
                        .font(.system(size: isHeroCollapsed ? 54 : 34, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .tracking(isHeroCollapsed ? 1.2 : 0)
                        .lineLimit(1)
                        .minimumScaleFactor(0.42)
                        .foregroundStyle(.white)
                        .shadow(color: .black.opacity(0.26), radius: 1, y: 1)
                        .environment(\.layoutDirection, .leftToRight)
                        .privacySensitive()
                        .speechSpellsOutCharacters()
                        .frame(maxWidth: .infinity, alignment: .leading)

                    HStack(spacing: 6) {
                        if isHeroCollapsed && count > 1 {
                            Text("\(number) / \(count) · 滑动切换")
                                .font(.caption.weight(.medium).monospacedDigit())
                                .foregroundStyle(.white.opacity(0.91))
                        }
                        if isHeroCollapsed || typeSize.isAccessibilitySize {
                            Spacer(minLength: 0)
                        }
                        Button {
                            copy(entry)
                        } label: {
                            Label(isCopied ? "已复制" : "复制", systemImage: isCopied ? "checkmark" : "doc.on.doc")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(isCopied ? DesignTokens.Colors.success : Color.black.opacity(0.85))
                                .padding(.horizontal, 15)
                                .frame(minHeight: 40)
                                .background(.white.opacity(0.96), in: Capsule())
                                .frame(minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(PressFeedbackStyle())
                        .fixedSize()
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.vertical, isHeroCollapsed ? 20 : 10)
            .frame(maxWidth: .infinity)
            .frame(height: fixedHeight)
            .background { WalletSurface(seed: entry.service ?? entry.id) }
            .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .animation(reduceMotion ? nil : DesignTokens.Motion.feedback, value: isCopied)
        }
        .contextMenu {
            Button("复制验证码", systemImage: "doc.on.doc") { copy(entry) }
            Button("删除记录", systemImage: "trash", role: .destructive) { delete(entry) }
        }
        .accessibilityElement(children: .contain)
    }
}
