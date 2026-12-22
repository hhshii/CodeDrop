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
        case automation
    }

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var step: Step = .permissions
    @State private var goingForward = true
    @State private var scrollPosition = ScrollPosition(edge: .top)
    @State private var triggerMode: ShortcutTriggerMode = .notification
    @State private var languagePack: ShortcutLanguagePack = .systemDefault
    @State private var requestingNotifications = false
    @State private var notificationError = false
    @State private var receiveTestPassed = false
    @State private var completionHaptic = 0

    var body: some View {
        VStack(spacing: 0) {
            topBar
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 8)
                .padding(.bottom, 6)

            GeometryReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        stepContent
                        Spacer(minLength: 16)
                        bottomBar
                    }
                    .id(step)
                    .transition(stepTransition)
                    .frame(maxWidth: DesignTokens.Layout.column)
                    .padding(.horizontal, DesignTokens.Layout.inset)
                    .padding(.top, 10)
                    .padding(.bottom, 24)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height, alignment: .top)
                }
                .scrollPosition($scrollPosition)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .foregroundStyle(DesignTokens.Colors.ink)
        .background { WaterField(focused: step == .permissions) }
        .sensoryFeedback(.selection, trigger: step)
        .sensoryFeedback(.selection, trigger: triggerMode)
        .sensoryFeedback(.success, trigger: completionHaptic)
        .task { await inbox.refreshSystemStatus() }
        .onChange(of: step) { _, _ in
            scrollPosition.scrollTo(edge: .top)
        }
        .onChange(of: triggerMode) { _, _ in
            receiveTestPassed = false
        }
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
                if isReplay {
                    Button("关闭") {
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
        case .automation:
            automationStep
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
                    subtitle: "用于灵动岛实时显示验证码，并支持用 1 条自动化完成自动收码与免跳转复制。"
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

            // Animated Left-to-Right Hero Recognition Pipeline + Mode Details
            triggerSupportCard
                .animation(reduceMotion ? nil : DesignTokens.Motion.spatial, value: triggerMode)
        }
    }

    @ViewBuilder
    private var triggerSupportCard: some View {
        OnboardingCard {
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Text(triggerMode == .notification ? "通知识别流水线" : "短信全文识别流水线")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                    Spacer()
                    Text(triggerMode == .notification ? "标题 · 副标题 · 预览" : "信息 · 关键词 · 全文")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(
                            triggerMode == .notification
                                ? DesignTokens.Colors.brandAccent
                                : DesignTokens.Colors.successText
                        )
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(
                            triggerMode == .notification
                                ? DesignTokens.Colors.accentSoft
                                : DesignTokens.Colors.successText.opacity(0.12),
                            in: Capsule()
                        )
                }

                TriggerPipelineHeroView(mode: triggerMode)

                Divider().overlay(DesignTokens.Colors.hairline)

                if triggerMode == .notification {
                    VStack(alignment: .leading, spacing: 7) {
                        supportBullet(positive: true, text: "从任意 App 通知的「标题 / 副标题 / 预览」拆出服务商与验证码")
                        supportBullet(positive: true, text: "仅需 1 条自动化，无需维护关键词列表")
                        supportBullet(positive: false, text: "通知为摘要预览（非全文），需开启 App 通知显示预览")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 7) {
                        supportBullet(positive: true, text: "读取系统「信息」完整短信全文，长短信不会被预览截断")
                        supportBullet(positive: true, text: "仅在命中「验证码」等触发关键词时运行")
                        supportBullet(positive: false, text: "仅限系统「信息」App，不支持其他 App 推送通知")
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

    // Step 2: 唯一 1 条全能自动化（收码 + 自动复制 + 免跳转复制 + 到期收起）
    private var automationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeader(
                eyebrow: "第 2 步 · 自动化配置",
                title: "添加全能自动收码",
                subtitle: "只需导入 1 条模板并在「资料库 → 自动化」中打开开关，即可同时支持自动收码、自动复制（45 秒后自动清除）和灵动岛点按免跳转复制。"
            )

            AutoReceiveShortcutPanel(
                inbox: inbox,
                triggerMode: $triggerMode,
                languagePack: $languagePack,
                showsModePicker: false,
                onPassedChange: { receiveTestPassed = $0 },
                onTestSuccess: { completionHaptic += 1 }
            )

            Text("需要按短信关键词匹配 12 种语言？随时可在「设置 → 自动收码快捷指令」中切换。")
                .font(.caption)
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .padding(.horizontal, 4)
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
                            move(to: .automation, forward: true)
                        }
                    }

                    secondaryActionButton("稍后配置，先进入 App") {
                        finish()
                    }

                case .automation:
                    primaryActionButton(
                        receiveTestPassed ? "开始使用 CodeDrop" : "先跳过，稍后在设置里配置",
                        symbol: receiveTestPassed ? "checkmark" : "arrow.right"
                    ) {
                        finish()
                    }
                }
            }
        }
    }

    private func secondaryActionButton(
        _ title: LocalizedStringKey,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.secondaryText)
                .frame(maxWidth: .infinity, minHeight: DesignTokens.Layout.touchTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(PressFeedbackStyle())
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
            move(to: .automation, forward: true)
        }
    }

    private func finish() {
        completionHaptic += 1
        onFinish()
    }
}

// MARK: - Reusable Shortcut Setup & Test Panels (shared by Onboarding & Settings)

struct AutoReceiveShortcutPanel: View {
    let inbox: CodeInbox
    @Binding var triggerMode: ShortcutTriggerMode
    @Binding var languagePack: ShortcutLanguagePack
    var showsModePicker: Bool = false
    var showsGuideVideo: Bool = true
    var onPassedChange: ((Bool) -> Void)? = nil
    var onTestSuccess: (() -> Void)? = nil

    @Environment(\.openURL) private var openURL
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @State private var sharedTemplate = false
    @State private var requestingNotifications = false
    @State private var notificationError = false
    @State private var testingReceive = false
    @State private var receiveTestOutcome: CodeInbox.UnifiedTestOutcome?
    @State private var activeReceiveTestID: String?
    @State private var messageEnteredAt = Date.now
    @State private var messageTestPassedCode: String?
    @State private var localSuccessHaptic = 0

    private var passed: Bool {
        if receiveTestOutcome?.isPassed == true { return true }
        if triggerMode == .message, messageTestPassedCode != nil { return true }
        return false
    }

    private var targetTemplateVersion: Int {
        triggerMode == .notification
            ? ShortcutVersionCatalog.currentNotificationVersion
            : ShortcutVersionCatalog.currentMessageVersion
    }

    private var isUpdatingCurrentMode: Bool {
        guard case .updateAvailable(let flavor, _, _) = inbox.shortcutVersionStatus else {
            return false
        }
        switch triggerMode {
        case .notification: return flavor != .message
        case .message: return flavor == .message
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if showsModePicker {
                Picker("触发方式", selection: $triggerMode) {
                    ForEach(ShortcutTriggerMode.allCases) { item in
                        Text(item.title).tag(item)
                    }
                }
                .pickerStyle(.segmented)
                .sensoryFeedback(.selection, trigger: triggerMode)
            }

            if showsGuideVideo {
                GuideVideoCard(topic: .autoReceive)
            }

            OnboardingCard {
                VStack(alignment: .leading, spacing: 0) {
                    if triggerMode == .notification && !inbox.notificationsAllowed {
                        notificationPermissionBanner
                        Divider().overlay(DesignTokens.Colors.hairline)
                    }

                    if triggerMode == .message {
                        HStack {
                            Text("短信关键词语言")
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
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(DesignTokens.Colors.accentSoft, in: Capsule())
                            }
                        }
                        .padding(.vertical, 12)
                        Divider().overlay(DesignTokens.Colors.hairline)
                    }

                    // Step 1: Add Template
                    if let template = ShortcutCatalog.template(for: triggerMode, language: languagePack) {
                        HStack(spacing: 12) {
                            PanelStepBadge(number: 1, completed: sharedTemplate)

                            VStack(alignment: .leading, spacing: 2) {
                                Text(
                                    triggerMode == .notification
                                        ? (isUpdatingCurrentMode ? "更新全能自动收码模板 (v\(targetTemplateVersion))" : "添加全能自动收码模板")
                                        : (isUpdatingCurrentMode ? "更新\(languagePack.displayName)短信模板 (v\(targetTemplateVersion))" : "添加\(languagePack.displayName)短信模板")
                                )
                                    .font(.subheadline.weight(.semibold))
                                Text(
                                    triggerMode == .notification
                                        ? "v\(targetTemplateVersion) · 1 条自动化完成收码、免跳转复制与到期收起"
                                        : "v\(targetTemplateVersion) · 导入后在「资料库 → 自动化」中打开开关"
                                )
                                    .font(.caption)
                                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                            }

                            Spacer(minLength: 6)

                            ShareLink(item: template) {
                                Text(sharedTemplate ? "重新添加" : (isUpdatingCurrentMode ? "更新" : "添加"))
                                    .font(.subheadline.weight(.semibold))
                            }
                            .buttonStyle(.glassProminent)
                            .tint(DesignTokens.Colors.action)
                            .buttonBorderShape(.capsule)
                            .controlSize(.small)
                            .simultaneousGesture(TapGesture().onEnded {
                                if triggerMode == .notification {
                                    UserDefaults.standard.set(true, forKey: CodeInbox.backupCopyShortcutPreference)
                                }
                                sharedTemplate = true
                            })
                        }
                        .padding(.vertical, 13)

                        Divider().overlay(DesignTokens.Colors.hairline).padding(.leading, 40)
                    }

                    // Step 2: Test Verification
                    VStack(alignment: .leading, spacing: 10) {
                        if triggerMode == .notification {
                            HStack(spacing: 12) {
                                PanelStepBadge(number: 2, completed: passed)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("一键测试全流程")
                                        .font(.subheadline.weight(.semibold))
                                    Text("同时验证自动收码、灵动岛与免跳转复制")
                                        .font(.caption)
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                }

                                Spacer(minLength: 6)

                                Button {
                                    runReceiveTest()
                                } label: {
                                    if testingReceive {
                                        ProgressView()
                                            .controlSize(.small)
                                            .frame(width: 44)
                                    } else {
                                        Text(receiveTestOutcome == nil ? "测试" : "重新测试")
                                            .font(.subheadline.weight(.semibold))
                                    }
                                }
                                .buttonStyle(.glass)
                                .buttonBorderShape(.capsule)
                                .controlSize(.small)
                                .disabled(testingReceive)
                            }

                            if testingReceive {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("正在验证自动收码与免跳转复制…")
                                        .font(.footnote)
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                }
                                .padding(.leading, 40)
                            } else if let outcome = receiveTestOutcome {
                                receiveResultView(outcome)
                                    .padding(.leading, 40)
                            }
                        } else {
                            HStack(spacing: 12) {
                                PanelStepBadge(number: 2, completed: passed)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("验证短信触发")
                                        .font(.subheadline.weight(.semibold))
                                    Text("给自己发一条含「验证码 123456」的短信")
                                        .font(.caption)
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                }
                            }

                            if let code = messageTestPassedCode {
                                if case .updateAvailable(_, let installed, let latest) = inbox.shortcutVersionStatus {
                                    Label(
                                        "已收到短信验证码 \(code)，但触发的是旧版模板（v\(installed)）。请添加上方 v\(latest) 模板并关闭旧自动化。",
                                        systemImage: "exclamationmark.triangle.fill"
                                    )
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(DesignTokens.Colors.warningText)
                                    .fixedSize(horizontal: false, vertical: true)
                                    .padding(.leading, 40)
                                } else {
                                    Label("测试通过：已收到最新版（v\(targetTemplateVersion)）短信验证码 \(code)。", systemImage: "checkmark.circle.fill")
                                        .font(.footnote.weight(.medium))
                                        .foregroundStyle(DesignTokens.Colors.successText)
                                        .padding(.leading, 40)
                                }
                            } else {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text("等待测试短信触发快捷指令…")
                                        .font(.footnote)
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                }
                                .padding(.leading, 40)
                            }
                        }
                    }
                    .padding(.vertical, 13)
                }
            }
        }
        .sensoryFeedback(.success, trigger: localSuccessHaptic)
        .task { await inbox.refreshSystemStatus() }
        .onChange(of: triggerMode) { _, _ in
            receiveTestOutcome = nil
            messageTestPassedCode = nil
            messageEnteredAt = Date.now
            onPassedChange?(false)
        }
        .onChange(of: inbox.latestShortcutCode?.id) { _, _ in
            guard triggerMode == .message,
                  let latest = inbox.latestShortcutCode,
                  latest.receivedAt >= messageEnteredAt.addingTimeInterval(-1) else { return }
            withAnimation(reduceMotion ? nil : DesignTokens.Motion.feedback) {
                messageTestPassedCode = latest.value
            }
            onPassedChange?(true)
            notifySuccess()
        }
        .onDisappear {
            let id = activeReceiveTestID
            activeReceiveTestID = nil
            Task { await inbox.cleanupFlowTest(id: id) }
        }
        .alert("未能申请通知权限", isPresented: $notificationError) {
            Button("好", role: .cancel) {}
        } message: {
            Text("请稍后重试，或在系统设置中允许通知。")
        }
    }

    private var notificationPermissionBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "bell.badge.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(DesignTokens.Colors.error)
            Text("测试需要开启通知权限")
                .font(.footnote.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.ink)
            Spacer(minLength: 6)
            Button(notificationActionTitle) {
                handleNotificationPermission()
            }
            .font(.caption.weight(.semibold))
            .buttonStyle(.glass)
            .buttonBorderShape(.capsule)
            .disabled(requestingNotifications)
        }
        .padding(.vertical, 12)
    }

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

    @ViewBuilder
    private func receiveResultView(_ outcome: CodeInbox.UnifiedTestOutcome) -> some View {
        switch outcome {
        case .fullSuccess(_, let code):
            if case .updateAvailable(_, let installed, let latest) = inbox.shortcutVersionStatus {
                Label(
                    "收到测试响应（\(code)），但运行的是旧版快捷指令（v\(installed)）。请添加上方 v\(latest) 模板，并在快捷指令中关闭旧自动化后再测试。",
                    systemImage: "exclamationmark.triangle.fill"
                )
                .font(.footnote.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.warningText)
                .fixedSize(horizontal: false, vertical: true)
            } else if case .legacyDuplicateActive(_, let latest, let legacy) = inbox.shortcutVersionStatus {
                Label(
                    "最新版（v\(latest)）测试通过（\(code)），但检测到旧版（v\(legacy)）仍在运行，建议在快捷指令中关闭旧自动化。",
                    systemImage: "checkmark.circle.fill"
                )
                .font(.footnote.weight(.medium))
                .foregroundStyle(DesignTokens.Colors.successText)
                .fixedSize(horizontal: false, vertical: true)
            } else {
                Label("测试通过：已验证最新版（v\(targetTemplateVersion)）自动收码、灵动岛与免跳转复制（\(code)）。", systemImage: "checkmark.circle.fill")
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(DesignTokens.Colors.successText)
                    .fixedSize(horizontal: false, vertical: true)
            }

        case .receiveOnly(_, let code):
            Label(
                "自动收码已通过（\(code)）。如需灵动岛点按免跳转复制，请轻点上方导入最新版（v\(targetTemplateVersion)）1 条模板。",
                systemImage: "checkmark.circle.fill"
            )
            .font(.footnote.weight(.medium))
            .foregroundStyle(DesignTokens.Colors.successText)
            .fixedSize(horizontal: false, vertical: true)

        case .shortcutNotResponding:
            Label(
                "已弹出测试通知，但快捷指令未响应。请确认已导入上方模板，并在快捷指令「资料库 → 自动化」中打开开关。",
                systemImage: "exclamationmark.triangle.fill"
            )
            .font(.footnote)
            .foregroundStyle(DesignTokens.Colors.error)
            .fixedSize(horizontal: false, vertical: true)

        case .missingNotifications:
            Label("尚未开启通知权限，请先开启通知权限后再测试。", systemImage: "bell.slash")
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

    private func runReceiveTest() {
        testingReceive = true
        receiveTestOutcome = nil
        onPassedChange?(false)
        Task {
            let outcome = await inbox.runUnifiedAutomationTest(previousTestID: activeReceiveTestID)
            activeReceiveTestID = outcome.testCodeID
            testingReceive = false
            withAnimation(reduceMotion ? nil : DesignTokens.Motion.feedback) {
                receiveTestOutcome = outcome
            }
            if outcome.isPassed {
                onPassedChange?(true)
                notifySuccess()
            }
        }
    }

    private func notifySuccess() {
        if let onTestSuccess {
            onTestSuccess()
        } else {
            localSuccessHaptic += 1
        }
    }
}

private struct PanelStepBadge: View {
    let number: Int
    let completed: Bool

    var body: some View {
        Group {
            if completed {
                Image(systemName: "checkmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(DesignTokens.Colors.successText)
                    .frame(width: 28, height: 28)
                    .background(DesignTokens.Colors.successText.opacity(0.15), in: Circle())
            } else {
                Text("\(number)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                    .frame(width: 28, height: 28)
                    .background(DesignTokens.Colors.accentSoft, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Left-to-Right Pipeline Recognition Hero Animation

private struct TriggerPipelineHeroView: View {
    let mode: ShortcutTriggerMode

    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var epoch = Date.now

    private static let cycleDuration: TimeInterval = 4.6

    var body: some View {
        TimelineView(.animation(paused: reduceMotion)) { context in
            let phase: Double = {
                if reduceMotion { return 0.78 }
                let elapsed = max(0, context.date.timeIntervalSince(epoch))
                return elapsed.truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration
            }()
            pipelineStage(phase: phase)
        }
        .onChange(of: mode) { _, _ in
            epoch = Date.now
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(
            mode == .notification
                ? "通知识别演示：从标题、副标题和预览三个字段提取服务商和验证码"
                : "短信识别演示：从系统信息完整正文与关键词提取服务商和验证码"
        )
    }

    // Phase timeline across 0.0 ... 1.0 (4.6s cycle):
    // 0.00 - 0.30 : Scanner sweeps left-to-right across source card & highlights Provider + Code
    // 0.28 - 0.56 : Two energy pulses travel left -> center CodeDrop hub -> right split outputs
    // 0.48 - 0.68 : Provider chip & Code chip spring in on the right
    // 0.68 - 0.90 : Hold crisp completed extraction state
    // 0.90 - 1.00 : Soft settle back for next loop
    private func pipelineStage(phase: Double) -> some View {
        let scanProgress = seg(phase, 0.04, 0.32)
        let highlightProvider = easeOut(seg(phase, 0.12, 0.22)) * (1 - easeIn(seg(phase, 0.92, 1.0)))
        let highlightCode = easeOut(seg(phase, 0.22, 0.32)) * (1 - easeIn(seg(phase, 0.92, 1.0)))
        let beamProgress = easeInOut(seg(phase, 0.28, 0.58))
        let beamActive = phase >= 0.28 && phase <= 0.62
        let hubPulse = sin(seg(phase, 0.36, 0.54) * .pi)
        let providerReveal = easeOutBack(seg(phase, 0.46, 0.60)) * (1 - easeIn(seg(phase, 0.92, 1.0)))
        let codeReveal = easeOutBack(seg(phase, 0.54, 0.68)) * (1 - easeIn(seg(phase, 0.92, 1.0)))

        let isDark = colorScheme == .dark
        let stageFill = isDark
            ? Color.white.opacity(0.045)
            : Color(red: 243 / 255, green: 247 / 255, blue: 254 / 255)
        let modeTint = mode == .notification ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.successText

        return ZStack {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .fill(stageFill)
                .overlay {
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .strokeBorder(
                            isDark ? Color.white.opacity(0.08) : modeTint.opacity(0.14),
                            lineWidth: 0.75
                        )
                }

            HStack(spacing: 6) {
                // LEFT: Mode-specific source input (Notification 3 fields vs SMS full text)
                sourceInputCard(
                    scanProgress: scanProgress,
                    scanning: phase >= 0.04 && phase <= 0.34,
                    highlightProvider: highlightProvider,
                    highlightCode: highlightCode,
                    modeTint: modeTint
                )
                .frame(maxWidth: .infinity)

                // CENTER: Left-to-right flowing pipeline connector + CodeDrop parser core
                pipelineConnector(
                    beamProgress: beamProgress,
                    beamActive: beamActive,
                    hubPulse: hubPulse,
                    modeTint: modeTint
                )
                .frame(width: 48)

                // RIGHT: Split extracted outputs (Provider + Verification Code)
                extractedOutputsColumn(
                    providerReveal: providerReveal,
                    codeReveal: codeReveal
                )
                .frame(width: 108)
            }
            .padding(10)
        }
        .frame(height: 152)
    }

    @ViewBuilder
    private func sourceInputCard(
        scanProgress: Double,
        scanning: Bool,
        highlightProvider: Double,
        highlightCode: Double,
        modeTint: Color
    ) -> some View {
        let isDark = colorScheme == .dark
        let cardBg = isDark ? Color.white.opacity(0.07) : Color.white

        Group {
            if mode == .notification {
                notificationSourceContent(
                    highlightProvider: highlightProvider,
                    highlightCode: highlightCode
                )
            } else {
                smsSourceContent(
                    highlightProvider: highlightProvider,
                    highlightCode: highlightCode
                )
            }
        }
        .padding(9)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(cardBg, in: .rect(cornerRadius: 14, style: .continuous))
        .overlay {
            if scanning {
                GeometryReader { proxy in
                    let x = proxy.size.width * scanProgress
                    LinearGradient(
                        colors: [.clear, modeTint.opacity(0.28), modeTint.opacity(0.65), .clear],
                        startPoint: .leading,
                        endPoint: .trailing
                    )
                    .frame(width: 24)
                    .offset(x: x - 12)
                }
                .allowsHitTesting(false)
            }
        }
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .strokeBorder(
                    scanning ? modeTint.opacity(0.45) : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.06)),
                    lineWidth: scanning ? 1.2 : 0.6
                )
        }
        .shadow(color: Color.black.opacity(isDark ? 0.18 : 0.04), radius: 6, y: 2)
    }

    // Notification Trigger: 3 distinct fields (Title, Subtitle, Truncated Preview Body)
    private func notificationSourceContent(highlightProvider: Double, highlightCode: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "bell.badge.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                Text("系统通知")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                Spacer(minLength: 2)
                Text("3 项字段")
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(DesignTokens.Colors.secondaryText)
            }

            notificationFieldRow(
                tag: "标题",
                value: "Apple",
                highlight: highlightProvider,
                tint: DesignTokens.Colors.brandAccent
            )

            notificationFieldRow(
                tag: "副标",
                value: "登录安全验证",
                highlight: 0,
                tint: DesignTokens.Colors.secondaryText
            )

            notificationFieldRow(
                tag: "预览",
                value: "验证码 482916…",
                highlight: highlightCode,
                tint: DesignTokens.Colors.successText,
                monospaced: true
            )
        }
    }

    private func notificationFieldRow(
        tag: String,
        value: String,
        highlight: Double,
        tint: Color,
        monospaced: Bool = false
    ) -> some View {
        HStack(spacing: 4) {
            Text(tag)
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(highlight > 0.1 ? tint : DesignTokens.Colors.secondaryText)
                .padding(.horizontal, 4)
                .padding(.vertical, 1.5)
                .background(
                    (highlight > 0.1 ? tint.opacity(0.16 * highlight) : DesignTokens.Colors.ink.opacity(0.06)),
                    in: .rect(cornerRadius: 4, style: .continuous)
                )
                .fixedSize()

            Text(value)
                .font(monospaced ? .system(size: 10, weight: .semibold, design: .rounded).monospacedDigit() : .system(size: 10, weight: .semibold))
                .foregroundStyle(highlight > 0.1 ? tint : DesignTokens.Colors.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 2.5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(
            tint.opacity(0.10 * highlight),
            in: .rect(cornerRadius: 6, style: .continuous)
        )
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .strokeBorder(tint.opacity(0.55 * highlight), lineWidth: 1)
        }
    }

    // Message Trigger: System Messages App + Keyword Hit + Full Uncut SMS Body
    private func smsSourceContent(highlightProvider: Double, highlightCode: Double) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                Image(systemName: "message.fill")
                    .font(.system(size: 9, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.successText)
                Text("信息全文")
                    .font(.system(size: 9.5, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.successText)
                Spacer(minLength: 2)
                Text("命中关键词")
                    .font(.system(size: 8, weight: .semibold))
                    .foregroundStyle(DesignTokens.Colors.successText)
                    .padding(.horizontal, 4.5)
                    .padding(.vertical, 1.5)
                    .background(DesignTokens.Colors.successText.opacity(0.13), in: Capsule())
            }

            // Full SMS bubble showing complete message (not truncated) with highlighted tokens
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 2) {
                    Text("【Apple】")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(highlightProvider > 0.1 ? DesignTokens.Colors.brandAccent : DesignTokens.Colors.ink)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 1)
                        .background(
                            DesignTokens.Colors.brandAccent.opacity(0.14 * highlightProvider),
                            in: .rect(cornerRadius: 4, style: .continuous)
                        )
                    Text("登录验证码")
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(DesignTokens.Colors.ink)
                        .underline(true, color: DesignTokens.Colors.successText.opacity(0.65))
                }
                .lineLimit(1)
                .minimumScaleFactor(0.75)

                HStack(spacing: 3) {
                    Text("482916")
                        .font(.system(size: 10.5, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(highlightCode > 0.1 ? DesignTokens.Colors.successText : DesignTokens.Colors.ink)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 1)
                        .background(
                            DesignTokens.Colors.successText.opacity(0.16 * highlightCode),
                            in: .rect(cornerRadius: 4, style: .continuous)
                        )
                    Text("5分钟内有效")
                        .font(.system(size: 9))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }

                Text("请勿泄露给他人，完整全文直传。")
                    .font(.system(size: 8.5))
                    .foregroundStyle(DesignTokens.Colors.secondaryText.opacity(0.85))
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(
                DesignTokens.Colors.ink.opacity(colorScheme == .dark ? 0.08 : 0.045),
                in: .rect(cornerRadius: 10, style: .continuous)
            )
        }
    }

    // Center Pipeline Connector with animated flowing particles -> Hub -> Split forks
    private func pipelineConnector(
        beamProgress: Double,
        beamActive: Bool,
        hubPulse: Double,
        modeTint: Color
    ) -> some View {
        ZStack {
            // Static subtle horizontal track + right split branches
            Canvas { context, size in
                let midY = size.height / 2
                let topY = size.height * 0.28
                let botY = size.height * 0.72
                let midX = size.width / 2

                var leftTrack = Path()
                leftTrack.move(to: CGPoint(x: 0, y: midY))
                leftTrack.addLine(to: CGPoint(x: midX, y: midY))
                context.stroke(leftTrack, with: .color(DesignTokens.Colors.ink.opacity(0.14)), lineWidth: 1.5)

                var upperBranch = Path()
                upperBranch.move(to: CGPoint(x: midX, y: midY))
                upperBranch.addCurve(
                    to: CGPoint(x: size.width, y: topY),
                    control1: CGPoint(x: midX + 10, y: midY),
                    control2: CGPoint(x: size.width - 10, y: topY)
                )
                context.stroke(upperBranch, with: .color(DesignTokens.Colors.brandAccent.opacity(0.24)), lineWidth: 1.5)

                var lowerBranch = Path()
                lowerBranch.move(to: CGPoint(x: midX, y: midY))
                lowerBranch.addCurve(
                    to: CGPoint(x: size.width, y: botY),
                    control1: CGPoint(x: midX + 10, y: midY),
                    control2: CGPoint(x: size.width - 10, y: botY)
                )
                context.stroke(lowerBranch, with: .color(DesignTokens.Colors.successText.opacity(0.26)), lineWidth: 1.5)

                // Animated traveling tokens along left-to-right pipeline
                if beamActive {
                    if beamProgress < 0.5 {
                        let p = beamProgress * 2
                        let x = p * midX
                        let dot = CGRect(x: x - 3.5, y: midY - 3.5, width: 7, height: 7)
                        context.fill(Path(ellipseIn: dot), with: .color(modeTint))
                    } else {
                        let p = (beamProgress - 0.5) * 2
                        let x = midX + p * (size.width - midX)
                        let yTop = midY + (topY - midY) * easeInOut(p)
                        let yBot = midY + (botY - midY) * easeInOut(p)
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 3.5, y: yTop - 3.5, width: 7, height: 7)),
                            with: .color(DesignTokens.Colors.brandAccent)
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: x - 3.5, y: yBot - 3.5, width: 7, height: 7)),
                            with: .color(DesignTokens.Colors.successText)
                        )
                    }
                }
            }

            // Central CodeDrop extraction engine badge
            ZStack {
                Circle()
                    .fill(modeTint.opacity(0.16 * hubPulse))
                    .frame(width: 38, height: 38)
                    .scaleEffect(1 + 0.18 * hubPulse)

                Circle()
                    .fill(colorScheme == .dark ? Color(white: 0.16) : Color.white)
                    .frame(width: 30, height: 30)
                    .shadow(color: Color.black.opacity(0.10), radius: 4, y: 2)
                    .overlay {
                        Circle().strokeBorder(modeTint.opacity(0.28 + 0.4 * hubPulse), lineWidth: 1.2)
                    }

                CodeActivityMark(size: 18)
                    .scaleEffect(1 + 0.08 * hubPulse)
            }
        }
    }

    // Right Output Column: Cleanly separated Provider + Verification Code chips
    private func extractedOutputsColumn(providerReveal: Double, codeReveal: Double) -> some View {
        let isDark = colorScheme == .dark
        let cardBg = isDark ? Color.white.opacity(0.08) : Color.white
        let pAlpha = max(0.32, min(1.0, 0.32 + 0.68 * providerReveal))
        let cAlpha = max(0.32, min(1.0, 0.32 + 0.68 * codeReveal))

        return VStack(spacing: 8) {
            // Provider chip
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "building.2.fill")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                    Text("来源")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                    Spacer(minLength: 2)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .opacity(providerReveal > 0.6 ? 1 : 0)
                }

                Text("Apple")
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(DesignTokens.Colors.ink)
                    .lineLimit(1)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(cardBg, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        DesignTokens.Colors.brandAccent.opacity(0.15 + 0.45 * max(0, min(1, providerReveal))),
                        lineWidth: 1.1
                    )
            }
            .scaleEffect(0.95 + 0.05 * max(0, min(1.04, providerReveal)))
            .offset(x: (1 - max(0, min(1, providerReveal))) * -6)
            .opacity(pAlpha)

            // Verification code chip
            VStack(alignment: .leading, spacing: 3) {
                HStack(spacing: 4) {
                    Image(systemName: "number")
                        .font(.system(size: 8.5, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.successText)
                    Text("验证码")
                        .font(.system(size: 9, weight: .semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                    Spacer(minLength: 2)
                    Image(systemName: "checkmark.circle.fill")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(DesignTokens.Colors.successText)
                        .opacity(codeReveal > 0.6 ? 1 : 0)
                }

                Text(verbatim: "482 916")
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundStyle(DesignTokens.Colors.ink)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 8)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background(cardBg, in: .rect(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(
                        DesignTokens.Colors.successText.opacity(0.15 + 0.50 * max(0, min(1, codeReveal))),
                        lineWidth: 1.1
                    )
            }
            .scaleEffect(0.95 + 0.05 * max(0, min(1.04, codeReveal)))
            .offset(x: (1 - max(0, min(1, codeReveal))) * -6)
            .opacity(cAlpha)
        }
    }

    // MARK: - Animation Curve Helpers

    private func seg(_ value: Double, _ start: Double, _ end: Double) -> Double {
        guard end > start else { return value >= end ? 1 : 0 }
        return max(0, min(1, (value - start) / (end - start)))
    }

    private func easeOut(_ t: Double) -> Double {
        1 - pow(1 - t, 3)
    }

    private func easeIn(_ t: Double) -> Double {
        t * t * t
    }

    private func easeInOut(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
    }

    private func easeOutBack(_ t: Double) -> Double {
        let c1 = 1.4
        let c3 = c1 + 1
        return 1 + c3 * pow(t - 1, 3) + c1 * pow(t - 1, 2)
    }
}

// MARK: - Zero-Jump Copy (No App Wake) Side-by-Side Comparison Hero Animation

struct ZeroJumpCopyComparisonHeroView: View {
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var epoch = Date.now

    private static let cycleDuration: TimeInterval = 4.6

    var body: some View {
        OnboardingCard {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text("免唤醒 App 对比")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                    Spacer()
                    Text("开启 vs 未开启")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                        .padding(.horizontal, 9)
                        .padding(.vertical, 3)
                        .background(DesignTokens.Colors.accentSoft, in: Capsule())
                }

                TimelineView(.animation(paused: reduceMotion)) { context in
                    let phase: Double = {
                        if reduceMotion { return 0.56 }
                        let elapsed = max(0, context.date.timeIntervalSince(epoch))
                        return elapsed.truncatingRemainder(dividingBy: Self.cycleDuration) / Self.cycleDuration
                    }()

                    HStack(spacing: 10) {
                        comparisonPane(enabled: true, phase: phase)
                        comparisonPane(enabled: false, phase: phase)
                    }
                }
            }
            .padding(.vertical, 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("免唤醒 App 效果对比动画：开启免跳转复制后点按灵动岛复制原地完成，未开启时会跳出当前页面打开 CodeDrop 前台再切回")
    }

    // Timeline across 0.0 ... 1.0 (4.6s loop):
    // 0.00 - 0.16 : Both stay on Login page with Dynamic Island showing "482 916 [复制]"
    // 0.16 - 0.28 : Finger taps "复制" simultaneously on both phones
    // 0.28 - 0.88 :
    //   - Enabled (left): Stays on Login page, Island turns green "✓ 已复制", field fills "482916" immediately
    //   - Disabled (right): Foreground CodeDrop App pops over Login page (0.28..0.64), then user switches back (0.64..0.76)
    // 0.88 - 1.00 : Smooth reset to initial state
    private func comparisonPane(enabled: Bool, phase: Double) -> some View {
        let isDark = colorScheme == .dark
        let screenBg = isDark
            ? Color.white.opacity(0.05)
            : Color(red: 244 / 255, green: 247 / 255, blue: 253 / 255)
        let cardBg = isDark ? Color.white.opacity(0.08) : Color.white
        let accentTint = enabled ? DesignTokens.Colors.successText : Color.orange

        let tapProgress = seg(phase, 0.17, 0.29)
        let tapped = phase >= 0.24 && phase < 0.92
        let enabledCopied = enabled && phase >= 0.26 && phase < 0.92

        // Disabled mode: CodeDrop app launches foreground over login page, then switches back
        let appWakeIn = easeOutCubic(seg(phase, 0.27, 0.39))
        let appWakeOut = easeInOutCubic(seg(phase, 0.62, 0.74))
        let appOverlayProgress = enabled ? 0.0 : max(0, appWakeIn - appWakeOut)
        let disabledCopiedAfterReturn = !enabled && phase >= 0.72 && phase < 0.92

        let fieldFilled = enabledCopied || disabledCopiedAfterReturn

        return VStack(spacing: 8) {
            // Header pill for each side
            HStack(spacing: 4) {
                Image(systemName: enabled ? "checkmark.circle.fill" : "arrow.up.forward.app.fill")
                    .font(.system(size: 10.5, weight: .bold))
                Text(enabled ? "已开启 · 免唤醒" : "未开启 · 会跳转")
                    .font(.system(size: 10.5, weight: .bold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .foregroundStyle(accentTint)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .frame(maxWidth: .infinity)
            .background(accentTint.opacity(0.12), in: Capsule())

            // Miniature phone viewport
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(screenBg)

                // Underlying user app (e.g. Login verification screen)
                VStack(spacing: 7) {
                    Spacer().frame(height: 44)

                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 4) {
                            Circle()
                                .fill(DesignTokens.Colors.ink.opacity(0.14))
                                .frame(width: 10, height: 10)
                            Text("正在登录")
                                .font(.system(size: 9.5, weight: .semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                            Spacer()
                        }

                        // OTP Input box
                        HStack(spacing: 4) {
                            Text(verbatim: fieldFilled ? "482916" : "输入验证码…")
                                .font(fieldFilled ? .system(size: 12, weight: .bold, design: .rounded).monospacedDigit() : .system(size: 9.5))
                                .foregroundStyle(fieldFilled ? DesignTokens.Colors.ink : DesignTokens.Colors.secondaryText.opacity(0.75))
                                .lineLimit(1)
                            Spacer(minLength: 2)
                            if fieldFilled {
                                Image(systemName: "checkmark.circle.fill")
                                    .font(.system(size: 10.5, weight: .bold))
                                    .foregroundStyle(DesignTokens.Colors.successText)
                            }
                        }
                        .padding(.horizontal, 7)
                        .padding(.vertical, 6)
                        .background(
                            DesignTokens.Colors.ink.opacity(isDark ? 0.08 : 0.045),
                            in: .rect(cornerRadius: 8, style: .continuous)
                        )
                        .overlay {
                            RoundedRectangle(cornerRadius: 8, style: .continuous)
                                .strokeBorder(
                                    fieldFilled ? DesignTokens.Colors.successText.opacity(0.6) : DesignTokens.Colors.ink.opacity(0.08),
                                    lineWidth: 1
                                )
                        }

                        // Submit button skeleton
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(fieldFilled ? DesignTokens.Colors.brandAccent.opacity(0.85) : DesignTokens.Colors.ink.opacity(0.08))
                            .frame(height: 16)
                            .overlay {
                                Text("确认登录")
                                    .font(.system(size: 8.5, weight: .semibold))
                                    .foregroundStyle(fieldFilled ? .white : DesignTokens.Colors.secondaryText)
                            }
                    }
                    .padding(8)
                    .background(cardBg, in: .rect(cornerRadius: 12, style: .continuous))
                    .padding(.horizontal, 8)
                    .scaleEffect(1.0 - 0.08 * appOverlayProgress)
                    .opacity(max(0, 1.0 - appOverlayProgress * 2.0))

                    Spacer(minLength: 0)
                }

                // Foreground CodeDrop App takeover (opaque slide-up sheet on Disabled side — zero text ghosting)
                if !enabled && appOverlayProgress > 0.005 {
                    VStack(spacing: 6) {
                        Spacer(minLength: 10)
                        CodeActivityMark(size: 26)
                        Text("跳转至 CodeDrop")
                            .font(.system(size: 10.5, weight: .bold))
                            .foregroundStyle(DesignTokens.Colors.ink)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Text("唤醒前台写入剪贴板…")
                            .font(.system(size: 8.5, weight: .medium))
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        HStack(spacing: 3) {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.system(size: 8, weight: .bold))
                            Text("需切回原 App")
                                .font(.system(size: 8.5, weight: .semibold))
                        }
                        .foregroundStyle(Color.orange)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.14), in: Capsule())
                        Spacer(minLength: 8)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(isDark ? Color(red: 24 / 255, green: 25 / 255, blue: 29 / 255) : Color.white)
                    .overlay {
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .strokeBorder(Color.orange.opacity(0.55), lineWidth: 1.2)
                    }
                    .clipShape(.rect(cornerRadius: 16, style: .continuous))
                    .padding(3)
                    .offset(y: (1 - appOverlayProgress) * 162)
                }

                // Top Dynamic Island (stays visible & turns green on enabled; slides away cleanly on disabled)
                HStack(spacing: 4) {
                    if enabledCopied {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Color(red: 66 / 255, green: 217 / 255, blue: 123 / 255))
                        Text("已原地复制")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundStyle(Color(red: 66 / 255, green: 217 / 255, blue: 123 / 255))
                            .lineLimit(1)
                    } else {
                        Text(verbatim: "482 916")
                            .font(.system(size: 10, weight: .bold, design: .rounded))
                            .monospacedDigit()
                            .foregroundStyle(.white)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Spacer(minLength: 2)
                        Text("复制")
                            .font(.system(size: 8.5, weight: .bold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2.5)
                            .background(DesignTokens.Colors.action, in: Capsule())
                    }
                }
                .padding(.horizontal, 8)
                .frame(height: 28)
                .frame(maxWidth: .infinity)
                .background(Color(red: 15 / 255, green: 16 / 255, blue: 20 / 255), in: Capsule())
                .padding(.horizontal, 8)
                .padding(.top, 8)
                .opacity(max(0, 1.0 - appOverlayProgress * 2.2))
                .scaleEffect(1.0 - 0.10 * appOverlayProgress)

                // Synchronized finger tap indicator on Dynamic Island "复制" button
                if tapProgress > 0 && tapProgress < 1 {
                    let rippleScale = 0.6 + 1.1 * easeOutCubic(tapProgress)
                    ZStack {
                        Circle()
                            .stroke(DesignTokens.Colors.brandAccent.opacity((1 - tapProgress) * 0.7), lineWidth: 2)
                            .frame(width: 22, height: 22)
                            .scaleEffect(rippleScale)
                        Circle()
                            .fill(.white.opacity(0.92))
                            .frame(width: 10, height: 10)
                            .overlay {
                                Circle().stroke(DesignTokens.Colors.brandAccent, lineWidth: 1.5)
                            }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                    .padding(.top, 11)
                    .padding(.trailing, 15)
                }
            }
            .frame(height: 158)
            .clipShape(.rect(cornerRadius: 18, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(
                        tapped
                            ? accentTint.opacity(enabled ? 0.45 : (appOverlayProgress > 0.1 ? 0.55 : 0.25))
                            : (isDark ? Color.white.opacity(0.08) : Color.black.opacity(0.07)),
                        lineWidth: tapped ? 1.2 : 0.75
                    )
            }

            // Bottom summary caption
            Text(enabled ? "0 次切换 · 原地粘贴" : "切出 App · 打断操作")
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(enabled ? DesignTokens.Colors.successText : DesignTokens.Colors.secondaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
        .frame(maxWidth: .infinity)
    }

    private func seg(_ value: Double, _ start: Double, _ end: Double) -> Double {
        guard end > start else { return value >= end ? 1 : 0 }
        return max(0, min(1, (value - start) / (end - start)))
    }

    private func easeOutCubic(_ t: Double) -> Double {
        1 - pow(1 - t, 3)
    }

    private func easeInOutCubic(_ t: Double) -> Double {
        t < 0.5 ? 4 * t * t * t : 1 - pow(-2 * t + 2, 3) / 2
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
