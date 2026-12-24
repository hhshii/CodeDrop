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

    // Step 2: 唯一 1 条全能自动化（收码 + 自动复制 + 免跳转复制 + 到期收起）
    private var automationStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            OnboardingHeader(
                eyebrow: "第 2 步 · 自动化配置",
                title: "添加全能自动收码",
                subtitle: ShortcutCatalog.hasAnyTemplate
                    ? "只需导入 1 条模板并在「资料库 → 自动化」中打开开关，即可同时支持自动收码、自动复制（45 秒后自动清除）和灵动岛点按免跳转复制。"
                    : "当前系统版本不支持直接导入模板，按下面的步骤在快捷指令中创建即可自动收码。"
            )

            if !ShortcutCatalog.hasAnyTemplate {
                ManualShortcutSetup()
            }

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

    private var template: URL? {
        ShortcutCatalog.template(for: triggerMode, language: languagePack)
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

            if showsGuideVideo && GuideVideoCard.isAvailable {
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
                                .minimumTouchTarget()
                            }
                            .accessibilityLabel("选择短信关键词语言")
                            .accessibilityValue(languagePack.displayName)
                        }
                        .padding(.vertical, 6)
                        Divider().overlay(DesignTokens.Colors.hairline)
                    }

                    // Step 1: Add Template
                    if let template {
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
                                PanelStepBadge(number: template == nil ? 1 : 2, completed: passed)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text("一键测试全流程")
                                        .font(.subheadline.weight(.semibold))
                                    Text("同时验证自动收码、灵动岛与免跳转复制")
                                        .font(.caption)
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                Spacer(minLength: 6)

                                Button {
                                    runReceiveTest()
                                } label: {
                                    Text(testingReceive ? "测试中…" : (receiveTestOutcome == nil ? "测试" : "重新测试"))
                                        .font(.subheadline.weight(.semibold))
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
                                PanelStepBadge(number: template == nil ? 1 : 2, completed: passed)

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
                .foregroundStyle(DesignTokens.Colors.warningText)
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
                Text(verbatim: "\(number)")
                    .font(.caption.weight(.bold).monospacedDigit())
                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                    .frame(width: 28, height: 28)
                    .background(DesignTokens.Colors.accentSoft, in: Circle())
            }
        }
        .accessibilityHidden(true)
    }
}

// MARK: - Shared Clean Numbered 1-2-3 Step Card (used in Settings subpages)

private struct OnboardingCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .cardSurface()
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
