import SwiftUI
import UIKit
import UserNotifications

struct OnboardingFlow: View {
    static let completedKey = "hasCompletedOnboarding"

    let inbox: CodeInbox
    var isReplay: Bool = false
    let onFinish: () -> Void

    enum Step: Int, CaseIterable {
        case permissions
        case triggerChoice
        case autoReceive
        case zeroJumpCopy
    }

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Step = .permissions
    @State private var goingForward = true
    @State private var triggerMode: ShortcutTriggerMode = .notification
    @State private var languagePack: ShortcutLanguagePack = .systemDefault
    @State private var sharedAutoTemplate = false
    @State private var sharedCopyTemplate = false
    @State private var requestingNotifications = false
    @State private var notificationError = false
    @State private var testingFlow = false
    @State private var flowTestOutcome: CodeInbox.FlowTestOutcome?
    @State private var activeTestCodeID: String?
    @State private var completionHaptic = 0

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 8)
                .padding(.bottom, 6)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    stepContent
                        .id(step)
                        .transition(stepTransition)
                }
                .frame(maxWidth: DesignTokens.Layout.column)
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 10)
                .padding(.bottom, 28)
                .frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .foregroundStyle(DesignTokens.Colors.ink)
        .background { WaterField(focused: step == .permissions) }
        .safeAreaBar(edge: .bottom) {
            bottomBar
                .frame(maxWidth: DesignTokens.Layout.column)
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 10)
                .padding(.bottom, 12)
                .frame(maxWidth: .infinity)
        }
        .sensoryFeedback(.selection, trigger: step)
        .sensoryFeedback(.selection, trigger: triggerMode)
        .sensoryFeedback(.success, trigger: completionHaptic)
        .task { await inbox.refreshSystemStatus() }
        .alert("未能申请通知权限", isPresented: $notificationError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请稍后重试，或在系统设置中允许通知。")
        }
    }

    private var stepTransition: AnyTransition {
        if reduceMotion { return .opacity }
        return .asymmetric(
            insertion: .move(edge: goingForward ? .trailing : .leading).combined(with: .opacity),
            removal: .move(edge: goingForward ? .leading : .trailing).combined(with: .opacity)
        )
    }

    // MARK: - Top Navigation Bar

    private var topBar: some View {
        HStack {
            Group {
                if step != .permissions {
                    Button {
                        move(to: Step(rawValue: step.rawValue - 1) ?? .permissions, forward: false)
                    } label: {
                        Image(systemName: "chevron.backward")
                            .font(.body.weight(.semibold))
                            .frame(width: 22, height: 22)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel("上一步")
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }

            Spacer(minLength: 8)

            HStack(spacing: 6) {
                ForEach(Step.allCases, id: \.self) { item in
                    Capsule()
                        .fill(item == step ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.ink.opacity(0.14))
                        .frame(width: item == step ? 22 : 7, height: 7)
                }
            }
            .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: step)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("引导进度")
            .accessibilityValue("第 \(step.rawValue + 1) 步，共 \(Step.allCases.count) 步")

            Spacer(minLength: 8)

            Group {
                if step != .zeroJumpCopy || isReplay {
                    Button(isReplay ? "关闭" : "跳过") {
                        finish()
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .frame(minWidth: 44, minHeight: 44)
                    .contentShape(Rectangle())
                } else {
                    Color.clear.frame(width: 44, height: 44)
                }
            }
        }
    }

    // MARK: - Step Views

    @ViewBuilder
    private var stepContent: some View {
        switch step {
        case .permissions:
            permissionsStep
        case .triggerChoice:
            triggerChoiceStep
        case .autoReceive:
            autoReceiveStep
        case .zeroJumpCopy:
            zeroJumpCopyStep
        }
    }

    // Step 1: 开启通知和实时活动
    private var permissionsStep: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 14) {
                CodeActivityMark(size: 56)
                OnboardingHeader(
                    eyebrow: "第 1 步 · 权限准备",
                    title: "开启通知与实时活动",
                    subtitle: "用于灵动岛实时显示验证码，并支持后台免跳转复制。"
                )
            }

            OnboardingCard {
                OnboardingPermissionRow(
                    symbol: "rectangle.topthird.inset.filled",
                    title: "实时活动",
                    detail: "在灵动岛和锁屏呈现验证码",
                    isEnabled: inbox.liveActivitiesEnabled,
                    actionTitle: inbox.liveActivitiesEnabled ? "已开启" : "前往开启"
                ) {
                    if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
                }

                Divider()
                    .overlay(DesignTokens.Colors.hairline)
                    .padding(.leading, 50)

                OnboardingPermissionRow(
                    symbol: "bell.badge.fill",
                    title: "通知权限",
                    detail: "驱动免跳转复制与备用提醒",
                    isEnabled: inbox.notificationsAllowed,
                    actionTitle: notificationActionTitle,
                    isBusy: requestingNotifications,
                    action: handleNotificationPermission
                )
            }
        }
        .task { await inbox.refreshSystemStatus() }
    }

    // Step 2: 单独选择触发方式（通知 vs 短信关键词）并展示对应支持范围
    private var triggerChoiceStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingHeader(
                eyebrow: "第 2 步 · 触发方式",
                title: "选择自动收码方式",
                subtitle: "先选择你偏好的触发形式，下一步按所选方式一键添加。"
            )

            VStack(spacing: 12) {
                TriggerOptionCard(
                    symbol: "bell.badge.fill",
                    title: "通知触发",
                    badge: "推荐",
                    summary: "支持几乎所有会推送通知的 App",
                    selected: triggerMode == .notification
                ) {
                    withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
                        triggerMode = .notification
                    }
                }

                TriggerOptionCard(
                    symbol: "message.fill",
                    title: "短信关键词触发",
                    badge: nil,
                    summary: "仅支持系统「信息」App 短信",
                    selected: triggerMode == .message
                ) {
                    withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
                        triggerMode = .message
                    }
                }
            }

            // Dynamic Support Scope Preview for the selected trigger mode
            triggerSupportCard
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: triggerMode)
        }
    }

    @ViewBuilder
    private var triggerSupportCard: some View {
        OnboardingCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text("支持形式")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                    Spacer()
                    Text(triggerMode == .notification ? "几乎所有 App" : "仅限系统「信息」")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(
                            triggerMode == .notification
                                ? DesignTokens.Colors.successText
                                : DesignTokens.Colors.secondaryText
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(
                            triggerMode == .notification
                                ? DesignTokens.Colors.successText.opacity(0.12)
                                : DesignTokens.Colors.ink.opacity(0.06),
                            in: Capsule()
                        )
                }

                if triggerMode == .notification {
                    // Visual supported-apps strip
                    HStack(spacing: 10) {
                        supportAppChip(symbol: "message.fill", label: "信息", tint: .green)
                        supportAppChip(symbol: "envelope.fill", label: "邮件", tint: DesignTokens.Colors.brandAccent)
                        supportAppChip(symbol: "bubble.left.and.bubble.right.fill", label: "社交", tint: .teal)
                        supportAppChip(symbol: "creditcard.fill", label: "银行", tint: .orange)
                        supportAppChip(symbol: "ellipsis", label: "更多", tint: DesignTokens.Colors.secondaryText)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        supportBullet(positive: true, text: "支持几乎所有支持通知推送的 App，不限于短信")
                        supportBullet(positive: true, text: "仅需 1 条自动化，无需维护关键词列表")
                        supportBullet(positive: false, text: "需在系统设置中允许对应 App 通知显示预览")
                    }
                } else {
                    HStack(spacing: 10) {
                        supportAppChip(symbol: "message.fill", label: "信息", tint: .green)
                        supportAppChip(symbol: "envelope.fill", label: "邮件", tint: DesignTokens.Colors.secondaryText, dimmed: true)
                        supportAppChip(symbol: "bubble.left.and.bubble.right.fill", label: "社交", tint: DesignTokens.Colors.secondaryText, dimmed: true)
                        supportAppChip(symbol: "creditcard.fill", label: "银行", tint: DesignTokens.Colors.secondaryText, dimmed: true)
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        supportBullet(positive: true, text: "仅在收到包含验证码关键词的短信时触发")
                        supportBullet(positive: false, text: "仅限系统「信息」App，不支持其他 App 的通知验证码")
                        supportBullet(positive: false, text: "仅匹配所选语言的核心关键词")
                    }

                    Divider().overlay(DesignTokens.Colors.hairline)

                    HStack {
                        Text("短信语言")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        Menu {
                            ForEach(ShortcutLanguagePack.allCases) { pack in
                                Button {
                                    languagePack = pack
                                } label: {
                                    if pack == languagePack {
                                        Label(pack.displayName, systemImage: "checkmark")
                                    } else {
                                        Text(pack.displayName)
                                    }
                                }
                            }
                        } label: {
                            HStack(spacing: 5) {
                                Text(languagePack.displayName)
                                    .font(.subheadline.weight(.semibold))
                                Image(systemName: "chevron.up.chevron.down")
                                    .font(.caption2.weight(.semibold))
                            }
                            .foregroundStyle(DesignTokens.Colors.brandAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(DesignTokens.Colors.accentSoft, in: Capsule())
                        }
                    }
                }
            }
            .padding(.vertical, 16)
        }
    }

    private func supportAppChip(symbol: String, label: LocalizedStringKey, tint: Color, dimmed: Bool = false) -> some View {
        VStack(spacing: 5) {
            Image(systemName: symbol)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(dimmed ? DesignTokens.Colors.secondaryText.opacity(0.45) : tint)
                .frame(width: 38, height: 38)
                .background(
                    dimmed ? DesignTokens.Colors.ink.opacity(0.04) : tint.opacity(0.13),
                    in: .rect(cornerRadius: 11, style: .continuous)
                )
            Text(label)
                .font(.caption2.weight(.medium))
                .foregroundStyle(dimmed ? DesignTokens.Colors.secondaryText.opacity(0.5) : DesignTokens.Colors.secondaryText)
        }
        .frame(maxWidth: .infinity)
    }

    private func supportBullet(positive: Bool, text: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: positive ? "checkmark" : "info")
                .font(.caption2.weight(.bold))
                .foregroundStyle(positive ? DesignTokens.Colors.successText : DesignTokens.Colors.secondaryText)
                .frame(width: 16, height: 16)
                .padding(.top, 1)
            Text(text)
                .font(.footnote)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // Step 3: 自动收码（直接内联 1-2-3 图文步骤，无额外教程弹窗）
    private var autoReceiveStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingHeader(
                eyebrow: "第 3 步 · 自动收码",
                title: triggerMode == .notification ? "添加通知收码" : "添加\(languagePack.displayName)短信收码",
                subtitle: "按下面 3 步完成添加即可自动识别。"
            )

            InlineShortcutVisualSteps(
                shortcutName: triggerMode == .notification ? "CodeDrop 通知收码" : "CodeDrop 短信收码",
                shortcutDetail: triggerMode == .notification
                    ? "收到 App 通知 → 自动识别验证码"
                    : "收到包含关键词短信 → 自动识别验证码"
            )
        }
    }

    // Step 4: 免跳转复制（直接内联 1-2-3 图文步骤 + 真实流程测试）
    private var zeroJumpCopyStep: some View {
        VStack(alignment: .leading, spacing: 18) {
            OnboardingHeader(
                eyebrow: "第 4 步 · 免跳转复制",
                title: "免跳转复制与测试",
                subtitle: "点按灵动岛或小组件「复制」时无需切回 App。"
            )

            InlineShortcutVisualSteps(
                shortcutName: "CodeDrop 免跳转复制",
                shortcutDetail: "收到剪贴板请求 → 后台写入剪贴板",
                step3Subtitle: "开启后，在灵动岛或桌面点「复制」将全程免跳转"
            )

            if #available(iOS 27.0, *),
               let copyURL = Bundle.main.url(forResource: "CodeDropBackgroundCopy", withExtension: "shortcut") {
                ShareLink(item: copyURL) {
                    HStack(spacing: 8) {
                        Image(systemName: sharedCopyTemplate ? "checkmark" : "plus")
                            .font(.subheadline.weight(.bold))
                        Text(sharedCopyTemplate ? "重新添加免跳转复制模板" : "点击添加免跳转复制模板")
                            .font(.subheadline.weight(.semibold))
                    }
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.capsule)
                .controlSize(.large)
                .simultaneousGesture(TapGesture().onEnded {
                    UserDefaults.standard.set(true, forKey: CodeInbox.backupCopyShortcutPreference)
                    sharedCopyTemplate = true
                })
            }

            flowTestCard
        }
    }

    private var flowTestCard: some View {
        OnboardingCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .frame(width: 32, height: 32)
                        .background(DesignTokens.Colors.accentSoft, in: .rect(cornerRadius: 9, style: .continuous))
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 2) {
                        Text("测试以上流程")
                            .font(.subheadline.weight(.semibold))
                        Text("弹出一条测试灵动岛并验证免跳转复制")
                            .font(.caption)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                    }

                    Spacer(minLength: 6)

                    Button {
                        runFlowTest()
                    } label: {
                        if testingFlow {
                            ProgressView()
                                .controlSize(.small)
                                .frame(width: 48)
                        } else {
                            Text(flowTestOutcome == nil ? "测试" : "重测")
                                .font(.subheadline.weight(.semibold))
                        }
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .disabled(testingFlow)
                }

                if testingFlow {
                    HStack(spacing: 8) {
                        ProgressView().controlSize(.small)
                        Text("正在弹出灵动岛并测试免跳转复制…")
                            .font(.footnote)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                    }
                } else if let outcome = flowTestOutcome {
                    flowTestResultView(outcome)
                }
            }
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private func flowTestResultView(_ outcome: CodeInbox.FlowTestOutcome) -> some View {
        switch outcome {
        case .fullSuccess:
            Label("测试通过：灵动岛已弹出，免跳转复制已写入剪贴板。", systemImage: "checkmark.circle.fill")
                .font(.footnote.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.successText)
                .fixedSize(horizontal: false, vertical: true)

        case .shortcutNotResponding(_, let liveActivityStarted):
            Label(
                liveActivityStarted
                    ? "灵动岛已弹出，但免跳转快捷指令未响应。请确认已在「自动化」开启并设为立即运行。"
                    : "未检测到实时活动与免跳转响应，请检查权限与快捷指令自动化。",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.footnote)
            .foregroundStyle(DesignTokens.Colors.error)
            .fixedSize(horizontal: false, vertical: true)

        case .missingNotifications(_, let liveActivityStarted):
            Label(
                liveActivityStarted
                    ? "灵动岛已弹出，但尚未开启通知权限，无法测试免跳转复制。"
                    : "尚未开启通知权限，请返回第 1 步开启后再测试。",
                systemImage: "bell.slash"
            )
            .font(.footnote)
            .foregroundStyle(DesignTokens.Colors.error)
            .fixedSize(horizontal: false, vertical: true)

        case .failed(let reason):
            Label(reason, systemImage: "exclamationmark.circle")
                .font(.footnote)
                .foregroundStyle(DesignTokens.Colors.error)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    // MARK: - Bottom Bar

    @ViewBuilder
    private var bottomBar: some View {
        GlassEffectContainer(spacing: 10) {
            VStack(spacing: 10) {
                switch step {
                case .permissions:
                    if inbox.notificationStatus == .notDetermined {
                        primaryActionButton(
                            requestingNotifications ? "正在请求通知权限…" : "允许通知并继续",
                            symbol: "bell.badge"
                        ) {
                            requestNotificationAndAdvance()
                        }
                        .disabled(requestingNotifications)
                    } else {
                        primaryActionButton("继续", symbol: "arrow.right") {
                            move(to: .triggerChoice, forward: true)
                        }
                    }

                case .triggerChoice:
                    primaryActionButton("继续", symbol: "arrow.right") {
                        move(to: .autoReceive, forward: true)
                    }

                case .autoReceive:
                    if let template = ShortcutCatalog.template(for: triggerMode, language: languagePack) {
                        ShareLink(item: template) {
                            Label(
                                triggerMode == .notification
                                    ? "添加通知收码模板"
                                    : "添加\(languagePack.displayName)模板",
                                systemImage: "plus"
                            )
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .tint(DesignTokens.Colors.action)
                        .buttonBorderShape(.capsule)
                        .controlSize(.large)
                        .simultaneousGesture(TapGesture().onEnded {
                            sharedAutoTemplate = true
                        })
                    }

                    Button {
                        move(to: .zeroJumpCopy, forward: true)
                    } label: {
                        Text(sharedAutoTemplate ? "我已添加，下一步" : "下一步")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)

                case .zeroJumpCopy:
                    primaryActionButton("开始使用 CodeDrop", symbol: "checkmark") {
                        finish()
                    }
                }
            }
        }
    }

    private func primaryActionButton(
        _ title: LocalizedStringKey,
        symbol: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                Text(title)
                Image(systemName: symbol)
                    .font(.subheadline.weight(.bold))
                    .accessibilityHidden(true)
            }
            .font(.headline)
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.glassProminent)
        .tint(DesignTokens.Colors.action)
        .buttonBorderShape(.capsule)
        .controlSize(.large)
    }

    // MARK: - Actions

    private var notificationActionTitle: LocalizedStringKey {
        switch inbox.notificationStatus {
        case nil: "检查中"
        case .notDetermined: requestingNotifications ? "请求中…" : "允许"
        case .authorized: "已允许"
        case .denied: "前往开启"
        case .provisional: "静默投递"
        case .ephemeral: "临时允许"
        @unknown default: "查看"
        }
    }

    private func move(to next: Step, forward: Bool) {
        goingForward = forward
        withAnimation(reduceMotion ? nil : DesignTokens.Motion.spatial) {
            step = next
        }
    }

    private func handleNotificationPermission() {
        guard inbox.notificationStatus == .notDetermined else {
            if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
            return
        }
        requestingNotifications = true
        Task {
            defer { requestingNotifications = false }
            do { try await inbox.requestNotificationPermission() }
            catch { notificationError = true }
        }
    }

    private func requestNotificationAndAdvance() {
        requestingNotifications = true
        Task {
            defer { requestingNotifications = false }
            do { try await inbox.requestNotificationPermission() }
            catch { notificationError = true; return }
            move(to: .triggerChoice, forward: true)
        }
    }

    private func runFlowTest() {
        testingFlow = true
        flowTestOutcome = nil
        Task {
            let outcome = await inbox.runEndToEndFlowTest(previousTestID: activeTestCodeID)
            activeTestCodeID = outcome.testCodeID
            testingFlow = false
            withAnimation(reduceMotion ? nil : DesignTokens.Motion.feedback) {
                flowTestOutcome = outcome
            }
            if case .fullSuccess = outcome {
                completionHaptic += 1
            }
        }
    }

    private func finish() {
        let testIDToClean = activeTestCodeID
        activeTestCodeID = nil
        completionHaptic += 1
        Task { await inbox.cleanupFlowTest(id: testIDToClean) }
        onFinish()
    }
}

// MARK: - Trigger Choice Option Card

private struct TriggerOptionCard: View {
    let symbol: String
    let title: LocalizedStringKey
    let badge: LocalizedStringKey?
    let summary: LocalizedStringKey
    let selected: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(selected ? .white : DesignTokens.Colors.brandAccent)
                    .frame(width: 42, height: 42)
                    .background(
                        selected ? DesignTokens.Colors.action : DesignTokens.Colors.accentSoft,
                        in: .rect(cornerRadius: 12, style: .continuous)
                    )
                    .accessibilityHidden(true)

                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Text(title)
                            .font(.headline)
                            .foregroundStyle(DesignTokens.Colors.ink)
                        if let badge {
                            Text(badge)
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.brandAccent)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(DesignTokens.Colors.accentSoft, in: Capsule())
                        }
                    }
                    Text(summary)
                        .font(.footnote)
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Spacer(minLength: 6)

                Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(selected ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.secondaryText.opacity(0.45))
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 22, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(
                        selected
                            ? DesignTokens.Colors.brandAccent
                            : (colorScheme == .dark ? Color.white.opacity(0.06) : Color.clear),
                        lineWidth: selected ? 1.8 : 0.5
                    )
            }
            .contentShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
        }
        .buttonStyle(PressFeedbackStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Shared Clean Numbered 1-2-3 Step Card (used in Settings subpages)

struct NumberedThreeStepsCard: View {
    let step1Title: LocalizedStringKey
    let step1Detail: LocalizedStringKey
    let step2Title: LocalizedStringKey
    let step2Detail: LocalizedStringKey
    let step3Title: LocalizedStringKey
    let step3Detail: LocalizedStringKey

    var body: some View {
        OnboardingCard {
            VStack(alignment: .leading, spacing: 14) {
                row(number: 1, title: step1Title, detail: step1Detail)
                Divider().overlay(DesignTokens.Colors.hairline).padding(.leading, 40)
                row(number: 2, title: step2Title, detail: step2Detail)
                Divider().overlay(DesignTokens.Colors.hairline).padding(.leading, 40)
                row(number: 3, title: step3Title, detail: step3Detail)
            }
            .padding(.vertical, 14)
        }
    }

    private func row(number: Int, title: LocalizedStringKey, detail: LocalizedStringKey) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(number)")
                .font(.footnote.weight(.bold).monospacedDigit())
                .foregroundStyle(DesignTokens.Colors.brandAccent)
                .frame(width: 28, height: 28)
                .background(DesignTokens.Colors.accentSoft, in: Circle())
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                Text(detail)
                    .font(.footnote)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct OnboardingCard<Content: View>: View {
    @ViewBuilder var content: Content
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
            }
        }
    }
}

private struct OnboardingHeader: View {
    let eyebrow: LocalizedStringKey
    let title: LocalizedStringKey
    let subtitle: LocalizedStringKey

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(eyebrow)
                .font(.caption.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.brandAccent)
            Text(title)
                .font(.title.bold())
            Text(subtitle)
                .font(.subheadline)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct OnboardingPermissionRow: View {
    let symbol: String
    let title: LocalizedStringKey
    let detail: LocalizedStringKey
    let isEnabled: Bool
    let actionTitle: LocalizedStringKey
    var isBusy: Bool = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.body.weight(.semibold))
                .foregroundStyle(isEnabled ? DesignTokens.Colors.successText : DesignTokens.Colors.brandAccent)
                .frame(width: 36, height: 36)
                .background(
                    (isEnabled ? DesignTokens.Colors.successText.opacity(0.14) : DesignTokens.Colors.accentSoft),
                    in: .rect(cornerRadius: 10, style: .continuous)
                )
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            if isEnabled {
                Label(actionTitle, systemImage: "checkmark")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(DesignTokens.Colors.successText)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(DesignTokens.Colors.successText.opacity(0.12), in: Capsule())
            } else {
                Button(action: action) {
                    Text(actionTitle)
                        .font(.caption.weight(.semibold))
                }
                .buttonStyle(.glassProminent)
                .tint(DesignTokens.Colors.action)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .disabled(isBusy)
            }
        }
        .padding(.vertical, 13)
    }
}
