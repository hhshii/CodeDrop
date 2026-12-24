import SwiftUI
import UIKit
import UserNotifications

struct SetupView: View {
    let inbox: CodeInbox

    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(CodeIslandLayout.preferenceKey) private var layout = CodeIslandLayout.large
    @AppStorage(ActivityDuration.preferenceKey) private var duration = ActivityDuration.selected(in: .standard)
    @AppStorage(AppleIntelligenceOTP.preferenceKey) private var intelligenceEnabled = false
    @AppStorage(CodeInbox.autoCopyOnReceivePreference) private var autoCopyOnReceive = true
    @AppStorage(CodeInbox.localCopyOnlyPreference) private var localCopyOnly = true

    @State private var editingDuration = false
    @State private var showingOnboarding = false
    @State private var activePermissionSheet: PermissionInfoKind?

    private var crossDeviceCopyBinding: Binding<Bool> {
        Binding(
            get: {
                if UserDefaults.standard.object(forKey: CodeInbox.localCopyOnlyPreference) == nil {
                    return !CodeInbox.localCopyOnly
                }
                return !localCopyOnly
            },
            set: { allowCrossDevice in
                localCopyOnly = !allowCrossDevice
            }
        )
    }

    var body: some View {
        SettingsPage {
            // MARK: - 1. 权限与更多（置顶）
            SettingsSection("权限与更多") {
                SettingsCard {
                    AutomationStatusRows(inbox: inbox) { kind in
                        activePermissionSheet = kind
                    }

                    SettingsDivider()
                    Button {
                        activePermissionSheet = .autoFill
                    } label: {
                        SettingsRow("系统自动填充", symbol: "key.fill") {
                            DisclosureStatus(text: inbox.autoFillEnabled ? "已开启" : "未开启",
                                             positive: inbox.autoFillEnabled)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                    .accessibilityHint("查看开启说明，在标准验证码输入框直接填入而无需经过剪贴板")

                    if AppleIntelligenceOTP.isAvailable || intelligenceEnabled {
                        SettingsDivider()
                        Toggle(isOn: $intelligenceEnabled) {
                            SettingsLabel("Apple 智能辅助识别", symbol: "sparkles")
                        }
                        .tint(DesignTokens.Colors.brandAccent)
                        .frame(minHeight: DesignTokens.Layout.actionHeight)
                    }

                    SettingsDivider()
                    Button {
                        showingOnboarding = true
                    } label: {
                        SettingsRow("重新查看引导", symbol: "hand.wave.fill") {
                            DisclosureChevron()
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }

            // MARK: - 2. 剪贴板（自动复制 + 跨设备通用剪贴板）
            SettingsSection(
                "剪贴板",
                footer: "开启后，收到验证码时会自动写入剪贴板（45 秒后自动清除）；若不想覆盖当前剪贴板，可关闭并改用灵动岛点按复制或系统自动填充。默认仅限本机剪贴板；开启「允许跨设备粘贴」后，新复制的验证码会通过通用剪贴板同步至 Mac 或 iPad。"
            ) {
                SettingsCard {
                    Toggle(isOn: $autoCopyOnReceive) {
                        SettingsLabel("收到验证码后自动复制", symbol: "doc.on.clipboard.fill")
                    }
                    .tint(DesignTokens.Colors.brandAccent)
                    .frame(minHeight: DesignTokens.Layout.actionHeight)
                    .padding(.vertical, 4)

                    SettingsDivider()

                    Toggle(isOn: crossDeviceCopyBinding) {
                        SettingsLabel("允许跨设备粘贴", symbol: "laptopcomputer.and.iphone")
                    }
                    .tint(DesignTokens.Colors.brandAccent)
                    .frame(minHeight: DesignTokens.Layout.actionHeight)
                    .padding(.vertical, 4)
                    .onChange(of: localCopyOnly) { inbox.refreshWidgetClipboardScope() }
                }
            }

            // MARK: - 3. 灵动岛与实时活动（自动轮播预览，无提示文案，默认大字 + 始终显示复制按钮）
            SettingsSection("灵动岛与实时活动", footer: "仅控制灵动岛和锁屏实时活动的停留时长；App 内历史记录随时可复制。") {
                LiveActivityPreviewStage(
                    layout: layout,
                    duration: duration,
                    isAutoCycling: !showingOnboarding
                )

                IslandLayoutSelector(selection: $layout)
                    .onChange(of: layout) {
                        Task { await inbox.refreshIslandLayout() }
                    }

                SettingsCard {
                    Button {
                        editingDuration = true
                    } label: {
                        SettingsRow("灵动岛停留时长", symbol: "clock") {
                            HStack(spacing: 6) {
                                Text(duration.label).monospacedDigit()
                                DisclosureChevron()
                            }
                            .foregroundStyle(DesignTokens.Colors.brandAccent)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                    .accessibilityHint("控制灵动岛和锁屏实时活动的自动收起时长")
                    .sheet(isPresented: $editingDuration) {
                        CopyDurationEditor(initial: duration) { duration = $0 }
                    }
                    .sensoryFeedback(.selection, trigger: duration)
                }
            }

            // MARK: - 4. 快捷指令（1 条全能自动化）
            SettingsSection(
                "快捷指令",
                footer: "仅需 1 条自动化，即可同时支持自动收码、自动复制（45 秒后自动清除）、灵动岛点按免跳转复制与到期自动收起。"
            ) {
                SettingsCard {
                    NavigationLink {
                        ShortcutSettings(inbox: inbox)
                    } label: {
                        SettingsRow("自动收码快捷指令", symbol: "bolt.fill") {
                            HStack(spacing: 6) {
                                shortcutStatusBadge
                                DisclosureChevron()
                            }
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())

                    SettingsDivider()
                    NavigationLink {
                        ShortcutVisualGuideView()
                    } label: {
                        SettingsRow("图文设置教程", symbol: "book.pages.fill") {
                            DisclosureChevron()
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }
        }
        .navigationTitle("设置")
        .toolbarTitleDisplayMode(.inlineLarge)
        .task { await inbox.refreshSystemStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await inbox.refreshSystemStatus() }
            }
        }
        .sheet(item: $activePermissionSheet) { kind in
            PermissionCompactSheet(kind: kind, inbox: inbox)
        }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow(inbox: inbox, isReplay: true) {
                showingOnboarding = false
            }
        }
    }

    @ViewBuilder
    private var shortcutStatusBadge: some View {
        switch inbox.shortcutVersionStatus {
        case .notConfigured:
            StatusPill(text: "待配置", positive: false)
        case .upToDate(_, let version):
            StatusPill(text: "已就绪 · v\(version)", positive: true)
        case .updateAvailable(_, _, let latest):
            WarningStatusPill(text: "可更新 v\(latest)")
        case .legacyDuplicateActive:
            WarningStatusPill(text: "含旧版")
        }
    }
}

enum PermissionInfoKind: String, Identifiable {
    case liveActivity
    case notification
    case autoFill

    var id: String { rawValue }
}

private struct PermissionCompactSheet: View {
    let kind: PermissionInfoKind
    let inbox: CodeInbox

    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var requestingNotification = false
    @State private var notificationRequestFailed = false

    private var title: LocalizedStringKey {
        switch kind {
        case .liveActivity: "实时活动"
        case .notification: "备用通知"
        case .autoFill: "系统自动填充"
        }
    }

    private var summary: LocalizedStringKey {
        switch kind {
        case .liveActivity:
            "让验证码自动浮现在灵动岛和锁屏，无需切回 App 即可一眼查看。"
        case .notification:
            "灵动岛暂不可用时兜底提醒，也是免跳转复制和收码测试的触发通道。"
        case .autoFill:
            "在「设置 → 通用 → 自动填充与密码」开启 CodeDrop，键盘上方直接填码，不经过剪贴板。"
        }
    }

    private var isPositive: Bool {
        switch kind {
        case .liveActivity: inbox.liveActivitiesEnabled
        case .notification: inbox.notificationsAllowed
        case .autoFill: inbox.autoFillEnabled
        }
    }

    private var statusText: LocalizedStringKey {
        switch kind {
        case .liveActivity:
            return inbox.liveActivitiesEnabled ? "已开启" : "已关闭"
        case .notification:
            switch inbox.notificationStatus {
            case nil: return "检查中"
            case .notDetermined: return "未开启"
            case .denied: return "已关闭"
            case .authorized: return "已允许"
            case .provisional: return "静默投递"
            case .ephemeral: return "临时允许"
            @unknown default: return "查看设置"
            }
        case .autoFill:
            return inbox.autoFillEnabled ? "已开启" : "未开启"
        }
    }

    private var actionTitle: LocalizedStringKey {
        switch kind {
        case .liveActivity:
            return inbox.liveActivitiesEnabled ? "管理设置" : "前往系统设置"
        case .notification:
            if inbox.notificationStatus == .notDetermined {
                return requestingNotification ? "请求中…" : "允许通知"
            }
            return inbox.notificationsAllowed ? "管理通知设置" : "前往通知设置"
        case .autoFill:
            return inbox.autoFillEnabled ? "管理设置" : "前往系统设置"
        }
    }

    private var compactHeight: CGFloat {
        switch kind {
        case .liveActivity: 384
        case .notification: 384
        case .autoFill: 400
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .frame(width: 30, height: 30)
                        .background(DesignTokens.Colors.ink.opacity(colorScheme == .dark ? 0.14 : 0.08), in: Circle())
                        .frame(width: 44, height: 44)
                        .contentShape(Circle())
                }
                .buttonStyle(PressFeedbackStyle())
                .accessibilityLabel("关闭")
            }
            .padding(.top, 6)
            .padding(.trailing, 8)

            ScrollView {
                VStack(spacing: 16) {
                    PermissionFeatureDemoView(kind: kind)

                    VStack(spacing: 8) {
                        let titleLayout = typeSize.isAccessibilitySize
                            ? AnyLayout(VStackLayout(spacing: 6))
                            : AnyLayout(HStackLayout(spacing: 8))
                        titleLayout {
                            Text(title)
                                .font(.title3.weight(.bold))
                                .foregroundStyle(DesignTokens.Colors.ink)

                            StatusPill(text: statusText, positive: isPositive)
                        }

                        Text(summary)
                            .font(.subheadline)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 6)
                    }
                }
                .padding(.horizontal, 22)
                .padding(.bottom, 14)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(.hidden)

            Button(action: performPrimaryAction) {
                Text(actionTitle)
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(DesignTokens.Colors.action)
            .buttonBorderShape(.capsule)
            .controlSize(.large)
            .disabled(kind == .notification && (requestingNotification || inbox.notificationStatus == nil))
            .padding(.horizontal, 22)
            .padding(.bottom, 8)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .presentationDetents(typeSize >= .xxLarge ? [.medium, .large] : [.height(compactHeight)])
        .presentationDragIndicator(.hidden)
        .task { await inbox.refreshSystemStatus() }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                Task { await inbox.refreshSystemStatus() }
            }
        }
        .alert("未能申请通知权限", isPresented: $notificationRequestFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请稍后重试，或在系统设置中允许通知。")
        }
    }

    private func performPrimaryAction() {
        switch kind {
        case .liveActivity, .autoFill:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                openURL(url)
            }
        case .notification:
            guard inbox.notificationStatus == .notDetermined else {
                if let url = URL(string: UIApplication.openNotificationSettingsURLString) {
                    openURL(url)
                }
                return
            }
            requestingNotification = true
            Task {
                defer { requestingNotification = false }
                do {
                    try await inbox.requestNotificationPermission()
                    if inbox.notificationsAllowed {
                        dismiss()
                    }
                } catch {
                    notificationRequestFailed = true
                }
            }
        }
    }
}

private struct PermissionFeatureDemoView: View {
    let kind: PermissionInfoKind

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var phase = 0

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: colorScheme == .dark
                            ? [Color.white.opacity(0.08), DesignTokens.Colors.brandAccent.opacity(0.14)]
                            : [DesignTokens.Colors.accentSoft.opacity(0.75), Color.white.opacity(0.92)],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )
                )
                .overlay {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .strokeBorder(DesignTokens.Colors.ink.opacity(colorScheme == .dark ? 0.12 : 0.06), lineWidth: 0.75)
                }

            switch kind {
            case .liveActivity:
                liveActivityStage
            case .notification:
                notificationStage
            case .autoFill:
                autoFillStage
            }
        }
        .frame(height: 152)
        .clipped()
        .accessibilityHidden(true)
        .task(id: kind) {
            phase = reduceMotion ? 1 : 0
            guard !reduceMotion else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(900))
                guard !Task.isCancelled else { break }
                withAnimation(.spring(duration: 0.55, bounce: 0.16)) {
                    phase = 1
                }
                try? await Task.sleep(for: .milliseconds(1600))
                guard !Task.isCancelled else { break }
                withAnimation(.spring(duration: 0.45, bounce: 0.1)) {
                    phase = 2
                }
                try? await Task.sleep(for: .milliseconds(1500))
                guard !Task.isCancelled else { break }
                withAnimation(.spring(duration: 0.45, bounce: 0.08)) {
                    phase = 0
                }
                try? await Task.sleep(for: .milliseconds(700))
            }
        }
    }

    private var liveActivityStage: some View {
        let expanded = phase >= 1
        let copied = phase == 2

        return VStack(spacing: 12) {
            ZStack {
                if expanded {
                    HStack(spacing: 12) {
                        Image(systemName: "drop.fill")
                            .font(.system(size: 16, weight: .semibold))
                            .foregroundStyle(CodeActivityStyle.islandAccent)
                            .frame(width: 30, height: 30)
                            .background(CodeActivityStyle.islandAccent.opacity(0.18), in: Circle())

                        VStack(alignment: .leading, spacing: 2) {
                            Text("Apple")
                                .font(.caption2.weight(.medium))
                                .foregroundStyle(Color.white.opacity(0.65))
                            Text(verbatim: "482 916")
                                .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.white)
                        }

                        Spacer(minLength: 8)

                        HStack(spacing: 4) {
                            Image(systemName: copied ? "checkmark" : "doc.on.doc.fill")
                                .font(.caption2.weight(.bold))
                            Text(copied ? "已复制" : "复制")
                                .font(.caption2.weight(.semibold))
                        }
                        .foregroundStyle(.white)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(
                            copied ? DesignTokens.Colors.success : DesignTokens.Colors.action,
                            in: Capsule()
                        )
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 12)
                    .frame(width: 248)
                    .background(Color.black, in: .rect(cornerRadius: 28, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 28, style: .continuous)
                            .strokeBorder(CodeActivityStyle.islandAccent.opacity(0.32), lineWidth: 0.8)
                    }
                    .shadow(color: .black.opacity(0.24), radius: 14, y: 6)
                    .transition(.scale(scale: 0.86).combined(with: .opacity))
                } else {
                    HStack(spacing: 10) {
                        Image(systemName: "drop.fill")
                            .font(.caption.weight(.bold))
                            .foregroundStyle(CodeActivityStyle.islandAccent)
                        Text(verbatim: "482916")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 34)
                    .background(Color.black, in: Capsule())
                    .overlay {
                        Capsule()
                            .strokeBorder(CodeActivityStyle.islandAccent.opacity(0.28), lineWidth: 0.75)
                    }
                    .shadow(color: .black.opacity(0.22), radius: 10, y: 4)
                    .transition(.scale(scale: 0.92).combined(with: .opacity))
                }
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(expanded ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.secondaryText.opacity(0.4))
                    .frame(width: 5, height: 5)
                Text(copied ? "轻点即可完成复制" : (expanded ? "验证码自动展开到灵动岛" : "灵动岛常驻预览"))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }
        }
        .padding(.horizontal, 14)
    }

    private var notificationStage: some View {
        let visible = phase >= 1
        let highlighted = phase == 2

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .fill(DesignTokens.Colors.action)
                    Image(systemName: "drop.fill")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
                .frame(width: 34, height: 34)

                VStack(alignment: .leading, spacing: 2) {
                    HStack {
                        Text("CodeDrop")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Spacer()
                        Text("现在")
                            .font(.caption2)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                    }
                    Text(verbatim: "Apple 验证码 482 916")
                        .font(.caption.weight(.medium).monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .frame(width: 248)
            .background(
                DesignTokens.Colors.elevatedSurface.opacity(colorScheme == .dark ? 0.94 : 0.98),
                in: .rect(cornerRadius: 20, style: .continuous)
            )
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .strokeBorder(
                        highlighted ? DesignTokens.Colors.brandAccent.opacity(0.45) : DesignTokens.Colors.hairline,
                        lineWidth: highlighted ? 1.2 : 0.75
                    )
            }
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.35 : 0.1), radius: 12, y: 6)
            .offset(y: visible ? 0 : -22)
            .opacity(visible ? 1 : 0.25)
            .scaleEffect(highlighted ? 1.02 : (visible ? 1.0 : 0.94))

            HStack(spacing: 6) {
                Image(systemName: "bell.badge.fill")
                    .font(.caption2)
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                Text(highlighted ? "支持兜底提醒与后台触发" : "通知横幅即时送达")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }
        }
        .padding(.horizontal, 14)
    }

    private var autoFillStage: some View {
        let digits = ["4", "8", "2", "9", "1", "6"]
        let tapped = phase == 1
        let filled = phase == 2

        return VStack(spacing: 12) {
            HStack(spacing: 6) {
                ForEach(Array(digits.enumerated()), id: \.offset) { index, digit in
                    ZStack {
                        RoundedRectangle(cornerRadius: 9, style: .continuous)
                            .fill(DesignTokens.Colors.elevatedSurface)
                            .overlay {
                                RoundedRectangle(cornerRadius: 9, style: .continuous)
                                    .strokeBorder(
                                        filled
                                            ? DesignTokens.Colors.success.opacity(0.5)
                                            : (index == 0 ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.hairline),
                                        lineWidth: (filled || index == 0) ? 1.2 : 0.8
                                    )
                            }
                        if filled {
                            Text(verbatim: digit)
                                .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                                .foregroundStyle(DesignTokens.Colors.ink)
                                .transition(.scale(scale: 0.7).combined(with: .opacity))
                        } else if index == 0 {
                            Capsule()
                                .fill(DesignTokens.Colors.brandAccent)
                                .frame(width: 2, height: 16)
                                .opacity(tapped ? 0.3 : 1)
                        }
                    }
                    .frame(width: 30, height: 36)
                }
            }

            HStack(spacing: 8) {
                Image(systemName: filled ? "checkmark.circle.fill" : "key.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(filled ? DesignTokens.Colors.successText : DesignTokens.Colors.brandAccent)

                VStack(alignment: .leading, spacing: 1) {
                    Text(filled ? "已直接填入 · 未经过剪贴板" : "来自 CodeDrop")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(filled ? DesignTokens.Colors.successText : DesignTokens.Colors.secondaryText)
                    if !filled {
                        Text(verbatim: "482 916")
                            .font(.caption.weight(.bold).monospacedDigit())
                            .foregroundStyle(DesignTokens.Colors.ink)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(
                DesignTokens.Colors.elevatedSurface,
                in: Capsule()
            )
            .overlay {
                Capsule()
                    .strokeBorder(
                        tapped
                            ? DesignTokens.Colors.brandAccent
                            : (filled ? DesignTokens.Colors.success.opacity(0.4) : DesignTokens.Colors.hairline),
                        lineWidth: tapped ? 1.5 : 0.8
                    )
            }
            .scaleEffect(tapped ? 0.94 : 1.0)
            .shadow(color: .black.opacity(colorScheme == .dark ? 0.28 : 0.08), radius: 8, y: 4)
        }
        .padding(.horizontal, 14)
    }
}

private struct CopyDurationEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var minutes: Int
    @State private var seconds: Int
    let save: (ActivityDuration) -> Void

    init(initial: ActivityDuration, save: @escaping (ActivityDuration) -> Void) {
        _minutes = State(initialValue: initial.rawValue / 60)
        _seconds = State(initialValue: initial.rawValue % 60)
        self.save = save
    }

    private var draft: ActivityDuration? {
        ActivityDuration(rawValue: minutes * 60 + seconds)
    }

    var body: some View {
        NavigationStack {
            SettingsPage {
                SettingsSection("常用时长") {
                    let columns = Array(repeating: GridItem(.flexible(), spacing: 8),
                                        count: typeSize.isAccessibilitySize ? 1 : (typeSize >= .xxLarge ? 2 : 3))
                    LazyVGrid(columns: columns, spacing: 8) {
                        ForEach(ActivityDuration.presets, id: \.rawValue) { option in
                            Button { apply(option) } label: {
                                Text(option.label)
                                    .font(.subheadline.weight(.medium))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 3)
                                    .frame(maxWidth: .infinity, minHeight: DesignTokens.Layout.touchTarget)
                                    .foregroundStyle(option == draft ? Color.white : DesignTokens.Colors.ink)
                                    .background(option == draft ? DesignTokens.Colors.action : DesignTokens.Colors.elevatedSurface,
                                                in: .rect(cornerRadius: 14, style: .continuous))
                                    .overlay {
                                        if option != draft {
                                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                                .strokeBorder(DesignTokens.Colors.hairline, lineWidth: 1)
                                        }
                                    }
                            }
                            .buttonStyle(PressFeedbackStyle())
                            .accessibilityAddTraits(option == draft ? .isSelected : [])
                            .accessibilityHint("立即保存并关闭")
                        }
                    }
                }
                SettingsSection("自定义") {
                    SettingsCard {
                        HStack(spacing: 0) {
                            Picker("分钟", selection: $minutes) {
                                ForEach(0...(ActivityDuration.range.upperBound / 60), id: \.self) { minute in
                                    Text("\(minute) 分").tag(minute)
                                }
                            }
                            Picker("秒", selection: $seconds) {
                                ForEach(0..<60, id: \.self) { second in
                                    Text("\(second) 秒").tag(second)
                                }
                            }
                        }
                        .pickerStyle(.wheel)
                        .labelsHidden()
                        .frame(height: 156)
                        .clipped()
                    }
                    Group {
                        if draft == nil {
                            Label("请选择 30 秒到 60 分钟之间的时长。", systemImage: "exclamationmark.circle")
                                .foregroundStyle(DesignTokens.Colors.error)
                        } else {
                            Text("仅控制灵动岛和锁屏实时活动的自动收起时长，不影响 App 内随时复制。")
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                        }
                    }
                    .font(.footnote)
                    .padding(.horizontal, 4)
                    .fixedSize(horizontal: false, vertical: true)
                }
            }
            .navigationTitle("灵动岛停留时长")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") {
                        if let draft { apply(draft) }
                    }
                    .disabled(draft == nil)
                }
            }
        }
        .presentationDetents(typeSize >= .xxLarge ? [.large] : [.height(545), .large])
        .presentationDragIndicator(.visible)
    }

    private func apply(_ value: ActivityDuration) {
        save(value)
        dismiss()
    }
}

struct AutomationStatusRows: View {
    let inbox: CodeInbox
    var onSelect: ((PermissionInfoKind) -> Void)? = nil
    @State private var fallbackSheet: PermissionInfoKind?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                present(.liveActivity)
            } label: {
                SettingsRow("实时活动", symbol: "rectangle.topthird.inset.filled") {
                    DisclosureStatus(text: inbox.liveActivitiesEnabled ? "已开启" : "已关闭",
                                     positive: inbox.liveActivitiesEnabled)
                }
            }
            .buttonStyle(PressFeedbackStyle())
            .accessibilityHint("查看实时活动说明与设置")

            SettingsDivider()
            NotificationPermission(inbox: inbox) {
                present(.notification)
            }
        }
        .sheet(item: $fallbackSheet) { kind in
            PermissionCompactSheet(kind: kind, inbox: inbox)
        }
    }

    private func present(_ kind: PermissionInfoKind) {
        if let onSelect {
            onSelect(kind)
        } else {
            fallbackSheet = kind
        }
    }
}

struct NotificationPermission: View {
    let inbox: CodeInbox
    var onTap: (() -> Void)? = nil
    @Environment(\.openURL) private var openURL
    @State private var requesting = false
    @State private var requestFailed = false

    private var status: LocalizedStringKey {
        switch inbox.notificationStatus {
        case nil: "检查中"
        case .notDetermined: "未开启"
        case .denied: "已关闭"
        case .authorized: "已允许"
        case .provisional: "静默投递"
        case .ephemeral: "临时允许"
        @unknown default: "查看设置"
        }
    }

    var body: some View {
        Button {
            if let onTap {
                onTap()
            } else {
                managePermission()
            }
        } label: {
            SettingsRow("备用通知", symbol: "bell.badge.fill") {
                DisclosureStatus(text: requesting ? "请求中…" : status, positive: inbox.notificationsAllowed)
            }
        }
        .buttonStyle(PressFeedbackStyle())
        .disabled(onTap == nil && (requesting || inbox.notificationStatus == nil))
        .accessibilityHint("查看备用通知说明与设置")
        .alert("未能申请通知权限", isPresented: $requestFailed) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请稍后重试，或在系统设置中允许通知。")
        }
    }

    private func managePermission() {
        guard inbox.notificationStatus == .notDetermined else {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            return
        }
        requesting = true
        Task {
            defer { requesting = false }
            do { try await inbox.requestNotificationPermission() }
            catch { requestFailed = true }
        }
    }
}

struct ShortcutSettings: View {
    let inbox: CodeInbox
    @State private var notificationMode: ShortcutTriggerMode = .notification
    @State private var languagePack: ShortcutLanguagePack = .systemDefault

    var body: some View {
        SettingsPage {
            ShortcutVersionStatusCard(inbox: inbox)

            if !ShortcutCatalog.hasAnyTemplate {
                SettingsSection("手动创建自动化", footer: "当前系统版本不支持直接导入模板，请按上面的步骤在快捷指令中创建。") {
                    ManualShortcutSetup()
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                AutoReceiveShortcutPanel(
                    inbox: inbox,
                    triggerMode: $notificationMode,
                    languagePack: $languagePack,
                    showsModePicker: false,
                    showsGuideVideo: false
                )

                SettingsNote("仅需 1 条自动化，支持系统「信息」及任意 App 通知。")
                    .padding(.horizontal, 6)
            }

            SettingsCard {
                NavigationLink {
                    ShortcutVisualGuideView()
                } label: {
                    SettingsRow("演示视频与图文教程", symbol: "play.rectangle.fill") {
                        Image(systemName: "chevron.forward")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                            .accessibilityHidden(true)
                    }
                }
                .buttonStyle(PressFeedbackStyle())

                SettingsDivider()

                NavigationLink {
                    MessageShortcutFallbackView(inbox: inbox)
                } label: {
                    SettingsRow("短信关键词触发", symbol: "message.fill") {
                        HStack(spacing: 6) {
                            messageFallbackBadge
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                                .accessibilityHidden(true)
                        }
                    }
                }
                .buttonStyle(PressFeedbackStyle())
            }
        }
        .navigationTitle("自动收码快捷指令")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task {
            inbox.refreshShortcutVersionStatus()
        }
    }

    @ViewBuilder
    private var messageFallbackBadge: some View {
        switch inbox.shortcutVersionStatus {
        case .updateAvailable(let flavor, _, let latest) where flavor == .message:
            WarningStatusPill(text: "可更新 v\(latest)")
        case .upToDate(let flavor, _) where flavor == .message:
            StatusPill(text: "使用中", positive: true)
        default:
            Text("兼容")
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
        }
    }
}

private struct MessageShortcutFallbackView: View {
    let inbox: CodeInbox
    @State private var messageMode: ShortcutTriggerMode = .message
    @State private var languagePack: ShortcutLanguagePack = .systemDefault

    var body: some View {
        SettingsPage {
            VStack(alignment: .leading, spacing: 10) {
                AutoReceiveShortcutPanel(
                    inbox: inbox,
                    triggerMode: $messageMode,
                    languagePack: $languagePack,
                    showsModePicker: false,
                    showsGuideVideo: false
                )

                SettingsNote("仅在希望读取系统「信息」完整长短信且不想开启通知预览时使用，按当前语言关键词触发。")
                    .padding(.horizontal, 6)
            }
        }
        .navigationTitle("短信关键词触发")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar(.hidden, for: .tabBar)
        .task {
            inbox.refreshShortcutVersionStatus()
        }
    }
}

private struct ShortcutVersionStatusCard: View {
    let inbox: CodeInbox
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.openURL) private var openURL

    private var warningStroke: Color {
        DesignTokens.Colors.warningText.opacity(colorScheme == .dark ? 0.34 : 0.24)
    }

    var body: some View {
        switch inbox.shortcutVersionStatus {
        case .notConfigured:
            EmptyView()

        case .upToDate(let flavor, let version):
            SettingsCard {
                HStack(spacing: 12) {
                    Image(systemName: "checkmark.seal.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.successText)
                        .frame(width: 28, height: 28)
                        .background(
                            DesignTokens.Colors.successText.opacity(0.14),
                            in: .rect(cornerRadius: 8, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("快捷指令已就绪")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                        Text(flavor.displayName)
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                    }

                    Spacer(minLength: 8)

                    Text(verbatim: "v\(version)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.successText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(DesignTokens.Colors.successText.opacity(0.12), in: Capsule())
                }
                .padding(.vertical, 12)
            }

        case .updateAvailable(_, let installed, let latest):
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.warningText)
                        .frame(width: 28, height: 28)
                        .background(
                            DesignTokens.Colors.warningText.opacity(0.15),
                            in: .rect(cornerRadius: 8, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    Text("模板有更新")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)

                    Spacer(minLength: 6)

                    Text(verbatim: "v\(installed) → v\(latest)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.warningText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(DesignTokens.Colors.warningText.opacity(0.14), in: Capsule())
                }

                Text("旧版仍可兼容。点击下方更新后，在「快捷指令 → 自动化」中关闭旧版即可。")
                    .font(.footnote)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .cardSurface(stroke: warningStroke)

        case .legacyDuplicateActive(_, let latest, let legacy):
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.warningText)
                        .frame(width: 28, height: 28)
                        .background(
                            DesignTokens.Colors.warningText.opacity(0.15),
                            in: .rect(cornerRadius: 8, style: .continuous)
                        )
                        .accessibilityHidden(true)

                    Text("检测到旧版仍在运行")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.ink)

                    Spacer(minLength: 6)

                    Text(verbatim: "v\(legacy) / v\(latest)")
                        .font(.caption.weight(.semibold).monospacedDigit())
                        .foregroundStyle(DesignTokens.Colors.warningText)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 4)
                        .background(DesignTokens.Colors.warningText.opacity(0.14), in: Capsule())
                }

                Text("建议在「快捷指令 → 自动化」中关闭或删除旧版（v\(legacy)），避免重复触发。")
                    .font(.footnote)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)

                HStack(spacing: 10) {
                    Button {
                        if let url = URL(string: "shortcuts://") {
                            openURL(url)
                        }
                    } label: {
                        Label("打开快捷指令", systemImage: "arrow.up.forward.app")
                    }
                    .buttonStyle(CompactPillButtonStyle(prominence: .secondary))

                    Button("我已清理") {
                        inbox.dismissLegacyDuplicateNotice()
                    }
                    .buttonStyle(CompactPillButtonStyle(prominence: .secondary))
                }
            }
            .padding(16)
            .cardSurface(stroke: warningStroke)
        }
    }
}

// MARK: - Settings Layout Primitives

private struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) { content }
                .frame(maxWidth: DesignTokens.Layout.column)
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 10)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .tint(DesignTokens.Colors.brandAccent)
        .background { FlowBackground() }
    }
}

private struct SettingsSection<Content: View>: View {
    let title: LocalizedStringKey
    var footer: LocalizedStringKey? = nil
    @ViewBuilder var content: Content

    init(_ title: LocalizedStringKey, footer: LocalizedStringKey? = nil, @ViewBuilder content: () -> Content) {
        self.title = title
        self.footer = footer
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title)
                .font(.footnote.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .padding(.horizontal, 6)
                .accessibilityAddTraits(.isHeader)

            VStack(alignment: .leading, spacing: 12) {
                content
            }

            if let footer {
                SettingsNote(footer)
                    .padding(.horizontal, 6)
            }
        }
    }
}

private struct SettingsCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
        .cardSurface()
    }
}

private struct SettingsDivider: View {
    var body: some View {
        Divider()
            .overlay(DesignTokens.Colors.hairline)
            .padding(.leading, 40)
    }
}

private struct SettingsRow<Value: View>: View {
    let title: LocalizedStringKey
    let symbol: String
    @ViewBuilder let value: () -> Value
    @Environment(\.dynamicTypeSize) private var typeSize

    init(_ title: LocalizedStringKey, symbol: String, @ViewBuilder value: @escaping () -> Value) {
        self.title = title
        self.symbol = symbol
        self.value = value
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(spacing: 12))
        layout {
            SettingsLabel(title, symbol: symbol)
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            value()
        }
        .frame(maxWidth: .infinity, minHeight: DesignTokens.Layout.actionHeight, alignment: .leading)
        .padding(.vertical, typeSize.isAccessibilitySize ? 8 : 0)
        .contentShape(Rectangle())
    }
}

private struct SettingsLabel: View {
    let title: LocalizedStringKey
    let symbol: String

    init(_ title: LocalizedStringKey, symbol: String) {
        self.title = title
        self.symbol = symbol
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.brandAccent)
                .frame(width: 28, height: 28)
                .background(DesignTokens.Colors.accentSoft, in: .rect(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title)
                .font(.body)
                .foregroundStyle(DesignTokens.Colors.ink)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// Not being set up yet is neutral. Red is reserved for failures.
private struct StatusPill: View {
    let text: LocalizedStringKey
    let positive: Bool

    private var tint: Color {
        positive ? DesignTokens.Colors.successText : DesignTokens.Colors.secondaryText
    }

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: positive ? "checkmark.circle.fill" : "circle.dashed")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(tint)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(tint.opacity(0.12), in: Capsule())
    }
}

private struct WarningStatusPill: View {
    let text: LocalizedStringKey

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "arrow.triangle.2.circlepath")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(DesignTokens.Colors.warningText)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(DesignTokens.Colors.warningText.opacity(0.14), in: Capsule())
    }
}

private struct DisclosureChevron: View {
    var body: some View {
        Image(systemName: "chevron.forward")
            .font(.caption.weight(.semibold))
            .foregroundStyle(DesignTokens.Colors.secondaryText)
            .accessibilityHidden(true)
    }
}

/// Current value of a row that opens an in-app sheet.
private struct DisclosureStatus: View {
    let text: LocalizedStringKey
    let positive: Bool

    var body: some View {
        HStack(spacing: 6) {
            if positive {
                StatusPill(text: text, positive: true)
            } else {
                Text(text)
                    .font(.subheadline)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }
            DisclosureChevron()
        }
    }
}

private struct SettingsNote: View {
    let text: LocalizedStringKey
    init(_ text: LocalizedStringKey) { self.text = text }
    var body: some View {
        Text(text)
            .font(.footnote)
            .foregroundStyle(DesignTokens.Colors.secondaryText)
            .fixedSize(horizontal: false, vertical: true)
    }
}
