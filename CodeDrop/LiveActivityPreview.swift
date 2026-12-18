import SwiftUI

enum ActivityPreviewSurface: String, CaseIterable, Identifiable {
    case compact
    case expanded
    case lockScreen

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .compact: "灵动岛收起"
        case .expanded: "灵动岛展开"
        case .lockScreen: "锁屏卡片"
        }
    }

    var next: Self {
        switch self {
        case .compact: .expanded
        case .expanded: .lockScreen
        case .lockScreen: .compact
        }
    }
}

/// One-take continuous morphing preview of the Dynamic Island (compact & expanded)
/// and Lock Screen Live Activity surfaces. Auto-cycles smoothly by default.
struct LiveActivityPreviewStage: View {
    let layout: CodeIslandLayout
    var duration: ActivityDuration = .defaultValue
    var sampleService: String = "Apple"
    var sampleCode: String = "482916"
    var allowInteractiveCopy: Bool = true
    var isAutoCycling: Bool = true

    @State private var surface: ActivityPreviewSurface = .expanded
    @State private var simulatedCopied = false
    @State private var copyCount = 0
    @State private var manualSelectionFeedback = 0
    @State private var manualPauseGeneration = 0
    @State private var resetTask: Task<Void, Never>?
    @Namespace private var morph

    @Environment(\.colorScheme) private var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.scenePhase) private var scenePhase

    private var morphAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.22)
            : .spring(duration: 0.54, bounce: 0.14)
    }

    private var detailAnimation: Animation {
        reduceMotion
            ? .easeOut(duration: 0.18)
            : .spring(duration: 0.40, bounce: 0.08)
    }

    private var surfaceBinding: Binding<ActivityPreviewSurface> {
        Binding(
            get: { surface },
            set: { next in
                guard next != surface else { return }
                manualSelectionFeedback += 1
                manualPauseGeneration += 1
                switchSurface(to: next)
            }
        )
    }

    private var isDarkCard: Bool {
        surface != .lockScreen
    }

    private var cardCornerRadius: CGFloat {
        switch surface {
        case .compact: 22
        case .expanded: 34
        case .lockScreen: 22
        }
    }

    private var cardFill: Color {
        if isDarkCard {
            return .black
        }
        return DesignTokens.Colors.elevatedSurface.opacity(scheme == .dark ? 0.92 : 0.96)
    }

    private var cardBorderColor: Color {
        if isDarkCard {
            return CodeActivityStyle.islandAccent.opacity(surface == .compact ? 0.32 : 0.28)
        }
        return DesignTokens.Colors.ink.opacity(scheme == .dark ? 0.12 : 0.06)
    }

    var body: some View {
        VStack(spacing: 12) {
            stage

            Picker("预览位置", selection: surfaceBinding) {
                ForEach(ActivityPreviewSurface.allCases) { item in
                    Text(item.title).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .sensoryFeedback(.selection, trigger: manualSelectionFeedback)
        }
        .sensoryFeedback(.success, trigger: copyCount)
        .task(id: "\(manualPauseGeneration)-\(scenePhase == .active)-\(reduceMotion)-\(isAutoCycling)") {
            guard isAutoCycling, scenePhase == .active, !reduceMotion else { return }
            if manualPauseGeneration > 0 {
                do { try await Task.sleep(for: .seconds(5.5)) } catch { return }
            }
            while !Task.isCancelled {
                do { try await Task.sleep(for: .seconds(2.6)) } catch { return }
                guard !simulatedCopied else { continue }
                switchSurface(to: surface.next)
            }
        }
        .onDisappear { resetTask?.cancel() }
    }

    // MARK: - Continuous Stage

    private var stage: some View {
        ZStack {
            stageBackdrop

            morphingSurface
                .padding(.horizontal, surface == .compact ? 0 : 16)
                .animation(detailAnimation, value: layout)
                .animation(detailAnimation, value: simulatedCopied)
        }
        .frame(height: typeSize.isAccessibilitySize ? 216 : 168)
        .clipShape(.rect(cornerRadius: 26, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .strokeBorder(
                    Color.white.opacity(scheme == .dark ? 0.09 : 0.55),
                    lineWidth: 0.75
                )
        }
    }

    private var stageBackdrop: some View {
        let dark = scheme == .dark
        let skyCenter: UnitPoint = switch surface {
        case .compact: .init(x: 0.50, y: 0.20)
        case .expanded: .init(x: 0.24, y: 0.22)
        case .lockScreen: .init(x: 0.30, y: 0.72)
        }
        let iceCenter: UnitPoint = switch surface {
        case .compact: .init(x: 0.80, y: 0.78)
        case .expanded: .init(x: 0.84, y: 0.80)
        case .lockScreen: .init(x: 0.76, y: 0.24)
        }

        return ZStack {
            LinearGradient(
                colors: dark
                    ? [Color(red: 22 / 255, green: 26 / 255, blue: 34 / 255),
                       Color(red: 12 / 255, green: 14 / 255, blue: 18 / 255)]
                    : [Color(red: 228 / 255, green: 237 / 255, blue: 248 / 255),
                       Color(red: 242 / 255, green: 245 / 255, blue: 250 / 255)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            RadialGradient(
                colors: [DesignTokens.Colors.sky.opacity(dark ? 0.18 : 0.22), .clear],
                center: skyCenter,
                startRadius: 8,
                endRadius: 220
            )
            RadialGradient(
                colors: [DesignTokens.Colors.ice.opacity(dark ? 0.12 : 0.18), .clear],
                center: iceCenter,
                startRadius: 8,
                endRadius: 200
            )
        }
        .drawingGroup()
        .accessibilityHidden(true)
    }

    // MARK: - Single Persistent Morphing Surface

    private var morphingSurface: some View {
        let shape = RoundedRectangle(cornerRadius: cardCornerRadius, style: .continuous)

        return ZStack {
            switch surface {
            case .compact:
                compactContent
                    .transition(.opacity)
            case .expanded:
                expandedContent
                    .transition(.opacity)
            case .lockScreen:
                lockScreenContent
                    .transition(.opacity)
            }
        }
        .background(cardFill, in: shape)
        .clipShape(shape)
        .overlay {
            shape.strokeBorder(cardBorderColor, lineWidth: 1)
        }
        .compositingGroup()
        .shadow(
            color: .black.opacity(isDarkCard ? (scheme == .dark ? 0.50 : 0.20) : (scheme == .dark ? 0.30 : 0.08)),
            radius: 14,
            y: 6
        )
    }

    private var compactContent: some View {
        Button {
            manualSelectionFeedback += 1
            manualPauseGeneration += 1
            switchSurface(to: .expanded)
        } label: {
            HStack(spacing: 42) {
                CodeActivityMark(size: 19)
                    .environment(\.colorScheme, .dark)
                    .matchedGeometryEffect(id: "activityMark", in: morph)

                CodeIslandCompactTrailingContent(
                    displayCode: sampleCode,
                    isStale: false,
                    isCopied: simulatedCopied
                )
                .environment(\.colorScheme, .dark)
                .matchedGeometryEffect(id: "codeDigits", in: morph, properties: .position)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .contentShape(Capsule())
        }
        .buttonStyle(PressFeedbackStyle())
        .accessibilityLabel("灵动岛收起预览")
    }

    private var expandedContent: some View {
        VStack(spacing: 6) {
            HStack(alignment: .center) {
                CodeActivityMark(size: 23)
                    .environment(\.colorScheme, .dark)
                    .matchedGeometryEffect(id: "activityMark", in: morph)

                Spacer(minLength: 12)

                if !simulatedCopied {
                    Text("验证码")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(CodeActivityStyle.islandAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(CodeActivityStyle.islandSurface, in: Capsule())
                        .matchedGeometryEffect(id: "codeBadge", in: morph)
                        .transition(.opacity.combined(with: .scale(scale: 0.85)))
                }
            }

            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: layout == .large ? 2 : 4) {
                    Text(sampleService)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(CodeActivityStyle.onIsland.opacity(0.76))
                        .lineLimit(1)
                        .matchedGeometryEffect(id: "serviceTitle", in: morph, properties: .position)

                    if simulatedCopied {
                        Text("已复制验证码")
                            .font(.headline.weight(.semibold))
                            .foregroundStyle(CodeActivityStyle.islandSuccess)
                            .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .leading)))
                    } else {
                        IslandDigits(
                            value: layout.displayedCode(sampleCode),
                            font: .system(layout == .large ? .largeTitle : .title2, design: .rounded, weight: .bold)
                        )
                        .contentTransition(reduceMotion ? .identity : .numericText())
                        .matchedGeometryEffect(id: "codeDigits", in: morph, properties: .position)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                trailingCopyControl(iconOnly: layout == .large, onDarkSurface: true)
            }
            .padding(.top, 4)
            .environment(\.colorScheme, .dark)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    private var lockScreenContent: some View {
        HStack(spacing: 14) {
            CodeActivityMark(size: 40)
                .frame(width: 42, height: 42)
                .matchedGeometryEffect(id: "activityMark", in: morph)
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    Text(sampleService)
                        .font(.headline)
                        .lineLimit(1)
                        .matchedGeometryEffect(id: "serviceTitle", in: morph, properties: .position)

                    if !simulatedCopied {
                        Text("验证码")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(.secondary.opacity(0.14), in: Capsule())
                            .matchedGeometryEffect(id: "codeBadge", in: morph)
                    }
                }

                if simulatedCopied {
                    Label("已复制到剪贴板", systemImage: "checkmark")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(DesignTokens.Colors.successText)
                        .transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .leading)))
                } else {
                    Text("轻点右侧一键复制")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .foregroundStyle(DesignTokens.Colors.ink)
            .frame(maxWidth: .infinity, alignment: .leading)

            trailingCopyControl(iconOnly: false, onDarkSurface: false)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity)
    }

    @ViewBuilder
    private func trailingCopyControl(iconOnly: Bool, onDarkSurface: Bool) -> some View {
        if simulatedCopied {
            CodeActivityCopyReceipt(onDarkSurface: onDarkSurface)
                .matchedGeometryEffect(id: "copyControl", in: morph, properties: .position)
                .transition(.scale(scale: 0.72).combined(with: .opacity))
        } else {
            Button {
                guard allowInteractiveCopy else { return }
                manualPauseGeneration += 1
                triggerSimulatedCopy()
            } label: {
                CodeActivityCopyLabel(iconOnly: iconOnly)
                    .padding(.horizontal, iconOnly ? 8 : 12)
                    .background(CodeActivityStyle.copyButtonTint, in: Capsule())
            }
            .buttonStyle(PressFeedbackStyle())
            .disabled(!allowInteractiveCopy)
            .matchedGeometryEffect(id: "copyControl", in: morph, properties: .position)
            .transition(.scale(scale: 0.85).combined(with: .opacity))
        }
    }

    // MARK: - State Transitions

    private func switchSurface(to next: ActivityPreviewSurface) {
        resetTask?.cancel()
        withAnimation(morphAnimation) {
            simulatedCopied = false
            surface = next
        }
    }

    private func triggerSimulatedCopy() {
        resetTask?.cancel()
        copyCount += 1
        withAnimation(detailAnimation) {
            simulatedCopied = true
        }
        resetTask = Task {
            do { try await Task.sleep(for: .seconds(2.0)) } catch { return }
            withAnimation(detailAnimation) {
                simulatedCopied = false
            }
        }
    }
}
