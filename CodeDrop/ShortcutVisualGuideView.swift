import AVFoundation
import SwiftUI
import UIKit

enum ShortcutGuideTopic: String, CaseIterable, Identifiable {
    case autoReceive

    var id: String { rawValue }

    var title: LocalizedStringKey {
        switch self {
        case .autoReceive: "自动收码"
        }
    }

    var videoResourceName: String {
        switch self {
        case .autoReceive: "GuideAutoReceive"
        }
    }

}

/// Interactive walkthrough video player backed by AVPlayer with tap-to-pause,
/// explicit play/pause button, scrubbing progress bar, and restart control.
struct GuideVideoCard: View {
    let topic: ShortcutGuideTopic

    /// The recording has Chinese captions burned in; other languages rely on the illustrated steps.
    static var isAvailable: Bool {
        Bundle.main.preferredLocalizations.first?.hasPrefix("zh") ?? true
    }

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @State private var controller = GuideVideoController()

    var body: some View {
        let cardShape = RoundedRectangle(cornerRadius: DesignTokens.Layout.cardRadius, style: .continuous)

        VStack(spacing: 0) {
            // Video Viewport (3:2 aspect matching 960x640 asset)
            ZStack {
                if let player = controller.player {
                    GuideVideoLayerView(player: player)
                        .aspectRatio(3 / 2, contentMode: .fit)
                } else {
                    DesignTokens.Colors.accentSoft
                        .aspectRatio(3 / 2, contentMode: .fit)
                        .overlay {
                            ProgressView()
                        }
                }

                // Centered play badge when paused so pause state is unmistakable
                if !controller.isPlaying {
                    Circle()
                        .fill(.ultraThinMaterial)
                        .frame(width: 58, height: 58)
                        .overlay {
                            Image(systemName: "play.fill")
                                .font(.title2.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.ink)
                                .offset(x: 2)
                        }
                        .shadow(color: .black.opacity(0.16), radius: 12, y: 4)
                        .transition(.scale(scale: 0.85).combined(with: .opacity))
                }
            }
            .contentShape(Rectangle())
            .onTapGesture {
                controller.togglePlayback()
            }
            .accessibilityLabel("操作演示视频")
            .accessibilityHint(controller.isPlaying ? "轻点暂停演示视频" : "轻点继续播放演示视频")

            // Clean single-row playback control bar
            HStack(spacing: 6) {
                Button {
                    controller.togglePlayback()
                } label: {
                    Image(systemName: controller.isPlaying ? "pause.fill" : "play.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .frame(width: 32, height: 32)
                        .background(DesignTokens.Colors.accentSoft, in: Circle())
                        .minimumTouchTarget()
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel(controller.isPlaying ? "暂停演示视频" : "播放演示视频")

                GeometryReader { proxy in
                    let width = max(1, proxy.size.width)
                    let fraction = controller.progress
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(DesignTokens.Colors.ink.opacity(0.12))
                            .frame(height: 5)
                        Capsule()
                            .fill(DesignTokens.Colors.brandAccent)
                            .frame(width: max(5, width * fraction), height: 5)
                    }
                    .frame(maxHeight: .infinity)
                    .contentShape(Rectangle())
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { value in
                                let ratio = max(0, min(1, value.location.x / width))
                                controller.seek(toFraction: ratio)
                            }
                    )
                }
                .frame(height: DesignTokens.Layout.touchTarget)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("播放进度")
                .accessibilityValue(Text(verbatim: controller.timeLabel))
                .accessibilityAdjustableAction { direction in
                    switch direction {
                    case .increment: controller.seek(toFraction: min(1, controller.progress + 0.1))
                    case .decrement: controller.seek(toFraction: max(0, controller.progress - 0.1))
                    @unknown default: break
                    }
                }

                Text(controller.timeLabel)
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize()

                Button {
                    controller.restart()
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .frame(width: 28, height: 28)
                        .background(DesignTokens.Colors.ink.opacity(0.07), in: Circle())
                        .minimumTouchTarget()
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel("重播演示视频")
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(DesignTokens.Colors.elevatedSurface)
        }
        .clipShape(cardShape)
        .overlay {
            cardShape.strokeBorder(
                colorScheme == .dark ? Color.white.opacity(0.08) : Color.black.opacity(0.06),
                lineWidth: 0.75
            )
        }
        .animation(reduceMotion ? nil : .snappy(duration: 0.22), value: controller.isPlaying)
        .onAppear {
            controller.load(resourceName: topic.videoResourceName, autoPlay: !reduceMotion)
        }
        .onChange(of: topic) { _, newTopic in
            controller.load(resourceName: newTopic.videoResourceName, autoPlay: !reduceMotion)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active {
                controller.pause()
            }
        }
        .onDisappear {
            controller.teardown()
        }
    }
}

@MainActor
@Observable
private final class GuideVideoController {
    private(set) var player: AVQueuePlayer?
    private(set) var isPlaying = false
    private(set) var currentTime: Double = 0
    private(set) var duration: Double = 12

    @ObservationIgnored private var looper: AVPlayerLooper?
    @ObservationIgnored private var timeObserver: Any?
    @ObservationIgnored private var loadedResource: String?

    var progress: Double {
        guard duration > 0 else { return 0 }
        return max(0, min(1, currentTime / duration))
    }

    var timeLabel: String {
        let cur = Int(currentTime.rounded(.down))
        let total = max(1, Int(duration.rounded(.down)))
        return String(format: "%d:%02d / %d:%02d", cur / 60, cur % 60, total / 60, total % 60)
    }

    func load(resourceName: String, autoPlay: Bool) {
        if loadedResource == resourceName, let player {
            if autoPlay && !isPlaying {
                player.play()
                isPlaying = true
            }
            return
        }
        teardown()
        guard let url = Bundle.main.url(forResource: resourceName, withExtension: "mp4") else {
            return
        }

        // Keep ambient audio untouched (do not pause user's music/podcasts)
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])

        let item = AVPlayerItem(url: url)
        let queuePlayer = AVQueuePlayer(playerItem: item)
        queuePlayer.isMuted = true
        queuePlayer.actionAtItemEnd = .none
        queuePlayer.preventsDisplaySleepDuringVideoPlayback = false

        let playerLooper = AVPlayerLooper(player: queuePlayer, templateItem: item)

        self.player = queuePlayer
        self.looper = playerLooper
        self.loadedResource = resourceName
        self.currentTime = 0
        self.duration = 12

        let interval = CMTime(seconds: 0.1, preferredTimescale: 600)
        timeObserver = queuePlayer.addPeriodicTimeObserver(forInterval: interval, queue: .main) { [weak self] time in
            MainActor.assumeIsolated {
                guard let self else { return }
                let sec = time.seconds
                if sec.isFinite && sec >= 0 {
                    self.currentTime = sec
                }
                if let itemDuration = self.player?.currentItem?.duration.seconds,
                   itemDuration.isFinite && itemDuration > 0 {
                    self.duration = itemDuration
                }
            }
        }

        if autoPlay {
            queuePlayer.play()
            isPlaying = true
        } else {
            queuePlayer.pause()
            isPlaying = false
        }
    }

    func togglePlayback() {
        guard let player else { return }
        if isPlaying {
            player.pause()
            isPlaying = false
        } else {
            player.play()
            isPlaying = true
        }
    }

    func pause() {
        player?.pause()
        isPlaying = false
    }

    func restart() {
        guard let player else { return }
        player.seek(to: .zero, toleranceBefore: .zero, toleranceAfter: .zero)
        currentTime = 0
        player.play()
        isPlaying = true
    }

    func seek(toFraction fraction: Double) {
        guard let player, duration > 0 else { return }
        let targetSeconds = duration * fraction
        currentTime = targetSeconds
        let target = CMTime(seconds: targetSeconds, preferredTimescale: 600)
        player.seek(to: target, toleranceBefore: .zero, toleranceAfter: .zero)
    }

    func teardown() {
        if let observer = timeObserver, let player {
            player.removeTimeObserver(observer)
        }
        timeObserver = nil
        player?.pause()
        looper?.disableLooping()
        looper = nil
        player = nil
        loadedResource = nil
        isPlaying = false
        currentTime = 0
    }
}

private struct GuideVideoLayerView: UIViewRepresentable {
    let player: AVQueuePlayer

    func makeUIView(context: Context) -> PlayerContainerView {
        let view = PlayerContainerView()
        view.playerLayer.videoGravity = .resizeAspectFill
        view.playerLayer.player = player
        return view
    }

    func updateUIView(_ uiView: PlayerContainerView, context: Context) {
        if uiView.playerLayer.player !== player {
            uiView.playerLayer.player = player
        }
    }

    final class PlayerContainerView: UIView {
        override class var layerClass: AnyClass { AVPlayerLayer.self }
        var playerLayer: AVPlayerLayer { layer as! AVPlayerLayer }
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
            stepCard(1, title: "点击添加", subtitle: "轻点下方按钮，在分享菜单中选择「快捷指令」") {
                mockShareSheet(highlightedApp: "快捷指令")
            }

            stepCard(2, title: "选择快捷指令并保存", subtitle: "轻点「添加快捷指令」保存模板") {
                mockShortcutImportSheet(name: shortcutName, detail: shortcutDetail)
            }

            stepCard(3, title: "在自动化中打开开关", subtitle: "在快捷指令「资料库」进入「自动化」，打开右侧开关") {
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
        .cardSurface()
    }

    // MARK: - Miniature Screen Mockups

    private func mockShareSheet(highlightedApp: LocalizedStringKey) -> some View {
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
            HStack(spacing: 4) {
                Text("资料库 → 自动化")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                Spacer()
                Text("个人")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }
            .padding(.horizontal, 2)

            HStack(spacing: 7) {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 4) {
                        Image(systemName: "bell.fill")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.red)
                        Image(systemName: "arrow.right")
                            .font(.system(size: 7, weight: .bold))
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                        Image(systemName: "square.2.layers.3d.top.filled")
                            .font(.system(size: 8, weight: .bold))
                            .foregroundStyle(.white)
                            .frame(width: 14, height: 14)
                            .background(DesignTokens.Colors.brandAccent, in: .rect(cornerRadius: 3.5, style: .continuous))
                    }
                    Text("收到通知时")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)
                        .lineLimit(1)
                    Text(shortcutName)
                        .font(.system(size: 8))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                Capsule()
                    .fill(Color(red: 0.20, green: 0.78, blue: 0.35))
                    .frame(width: 28, height: 16)
                    .overlay(alignment: .trailing) {
                        Circle().fill(.white).frame(width: 13, height: 13).padding(.trailing, 1.5)
                    }
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 11, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color(red: 0.20, green: 0.78, blue: 0.35).opacity(0.75), lineWidth: 1.5)
            }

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
    init(initialTopic: ShortcutGuideTopic = .autoReceive) {
        _ = initialTopic
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                if GuideVideoCard.isAvailable {
                    GuideVideoCard(topic: .autoReceive)
                }

                InlineShortcutVisualSteps(
                    shortcutName: ShortcutCatalog.receiveName,
                    shortcutDetail: String(localized: "1 条自动化：收码、自动复制、免跳转复制与到期收起"),
                    step3Subtitle: "只需打开 1 个开关，之后收码与灵动岛点按复制均无需切回 App"
                )

                if let templateURL = currentTemplateURL {
                    ShareLink(item: templateURL) {
                        Label("添加全能自动收码模板", systemImage: "plus")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(DesignTokens.Colors.action)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .padding(.top, 4)
                }
            }
            .frame(maxWidth: DesignTokens.Layout.column)
            .padding(.horizontal, DesignTokens.Layout.inset)
            .padding(.top, 10)
            .padding(.bottom, 32)
            .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background { FlowBackground() }
        .navigationTitle("图文设置教程")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
    }

    private var currentTemplateURL: URL? {
        ShortcutCatalog.notificationTemplate ?? ShortcutLanguagePack.systemDefault.templateURL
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
