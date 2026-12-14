import SwiftUI
import UIKit
import UserNotifications

struct SetupView: View {
    let inbox: CodeInbox

    @AppStorage(CodeIslandLayout.preferenceKey) private var layout = CodeIslandLayout.large
    @AppStorage(ActivityDuration.preferenceKey) private var duration = ActivityDuration.selected(in: .standard)
    @AppStorage(CodeInbox.backupCopyShortcutPreference) private var zeroJumpCopyEnabled = true
    @AppStorage(CodeInbox.crossDeviceCopyPreference) private var crossDeviceCopy = false
    @AppStorage(AppleIntelligenceOTP.preferenceKey) private var intelligenceEnabled = false

    @State private var editingDuration = false
    @State private var showingOnboarding = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        SettingsPage {
            // MARK: - 1. 通知权限与更多（置顶）
            SettingsSection("通知权限与更多") {
                SettingsCard {
                    AutomationStatusRows(inbox: inbox)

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
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }

            SettingsSection("剪贴板", footer: "默认只在本机复制。开启后，附近登录同一 Apple 账户并开启接力的设备也可以粘贴验证码。更改仅对之后的复制生效。") {
                SettingsCard {
                    Toggle(isOn: $crossDeviceCopy) {
                        SettingsLabel("跨设备复制", symbol: "macbook.and.iphone")
                    }
                    .tint(DesignTokens.Colors.brandAccent)
                    .frame(minHeight: DesignTokens.Layout.actionHeight)

                    if #available(iOS 27.0, *), crossDeviceCopy, let url = ShortcutCatalog.copyTemplate {
                        SettingsDivider()
                        ShareLink(item: url) {
                            SettingsRow("更新「验证码复制」快捷指令", symbol: "square.and.arrow.up") {
                                Image(systemName: "chevron.forward").font(.caption)
                            }
                        }
                        .buttonStyle(PressFeedbackStyle())
                        Text("使用旧版免跳转复制时，请停用旧自动化并导入新版一次。之后只需调整上方开关。")
                            .font(.footnote)
                            .foregroundStyle(DesignTokens.Colors.secondaryText)
                            .padding(.bottom, 12)
                    }
                }
            }

            // MARK: - 2. 灵动岛与实时活动（自动轮播预览，无提示文案，默认大字 + 始终显示复制按钮）
            SettingsSection("灵动岛与实时活动", footer: "停留时长仅用于避免灵动岛长期占用通知栏；App 内和历史记录随时可复制。") {
                LiveActivityPreviewStage(
                    layout: layout,
                    duration: duration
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
                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                                    .accessibilityHidden(true)
                            }
                            .foregroundStyle(DesignTokens.Colors.brandAccent)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                    .accessibilityHint("控制灵动岛和锁屏实时活动的停留时长，避免长期占用通知栏")
                    .sheet(isPresented: $editingDuration) {
                        CopyDurationEditor(initial: duration) { duration = $0 }
                    }
                    .sensoryFeedback(.selection, trigger: duration)
                }
            }

            // MARK: - 3. 快捷指令与教程
            SettingsSection("快捷指令与教程", footer: "支持在主屏幕添加小号或中号桌面小组件，直接查看并免跳转复制验证码。") {
                SettingsCard {
                    NavigationLink {
                        ShortcutSettings(inbox: inbox)
                    } label: {
                        SettingsRow("自动收码", symbol: "bolt.fill") {
                            HStack(spacing: 6) {
                                if inbox.latestShortcutCode != nil {
                                    StatusPill(text: "已就绪", positive: true)
                                } else {
                                    Text("去配置")
                                        .font(.subheadline.weight(.medium))
                                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                                }
                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())

                    if #available(iOS 27.0, *) {
                        SettingsDivider()
                        NavigationLink {
                            BackgroundAutomationSettings(inbox: inbox)
                        } label: {
                            SettingsRow("免跳转复制", symbol: "doc.on.clipboard") {
                                HStack(spacing: 6) {
                                    if zeroJumpCopyEnabled && inbox.notificationsAllowed {
                                        StatusPill(text: "默认优先", positive: true)
                                    } else {
                                        Text("去配置")
                                            .font(.subheadline.weight(.medium))
                                            .foregroundStyle(DesignTokens.Colors.brandAccent)
                                    }
                                    Image(systemName: "chevron.forward")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(DesignTokens.Colors.secondaryText)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        .buttonStyle(PressFeedbackStyle())
                    }

                    SettingsDivider()
                    NavigationLink {
                        ShortcutVisualGuideView()
                    } label: {
                        SettingsRow("图文设置教程", symbol: "book.pages.fill") {
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }
        }
        .navigationTitle("设置")
        .toolbarTitleDisplayMode(.inlineLarge)
        .task { await inbox.refreshSystemStatus() }
        .fullScreenCover(isPresented: $showingOnboarding) {
            OnboardingFlow(inbox: inbox, isReplay: true) {
                showingOnboarding = false
            }
            .accessibilityHidden(phase != .active)
            .overlay {
                if phase != .active {
                    FlowBackground().overlay { CodeActivityMark(size: 54) }
                        .accessibilityHidden(true)
                }
            }
        }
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
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            } label: {
                SettingsRow("实时活动", symbol: "rectangle.topthird.inset.filled") {
                    if inbox.liveActivitiesEnabled {
                        StatusPill(text: "已开启", positive: true)
                    } else {
                        ExternalStatus(text: "已关闭")
                    }
                }
            }
            .buttonStyle(PressFeedbackStyle())
            .accessibilityHint("打开系统设置")

            SettingsDivider()
            NotificationPermission(inbox: inbox)
        }
    }
}

struct NotificationPermission: View {
    let inbox: CodeInbox
    @Environment(\.openURL) private var openURL
    @State private var requesting = false
    @State private var requestFailed = false

    private var status: LocalizedStringKey {
        switch inbox.notificationStatus {
        case nil: "检查中"
        case .notDetermined: "允许通知"
        case .denied: "已关闭"
        case .authorized: "已允许"
        case .provisional: "静默投递"
        case .ephemeral: "临时允许"
        @unknown default: "查看设置"
        }
    }

    var body: some View {
        Button(action: managePermission) {
            SettingsRow("备用通知", symbol: "bell.badge.fill") {
                if inbox.notificationStatus == .notDetermined {
                    Text(requesting ? "请求中…" : "允许通知")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(DesignTokens.Colors.brandAccent)
                } else if inbox.notificationsAllowed {
                    StatusPill(text: status, positive: true)
                } else {
                    ExternalStatus(text: status)
                }
            }
        }
        .buttonStyle(PressFeedbackStyle())
        .disabled(requesting || inbox.notificationStatus == nil)
        .accessibilityHint(inbox.notificationStatus == .notDetermined ? "申请通知权限" : "打开系统通知设置")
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

    var body: some View {
        SettingsPage {
            if let latest = inbox.latestShortcutCode {
                SettingsSection("信息自动化") {
                    SettingsCard {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                StatusPill(text: "已收到自动短信", positive: true)
                                Spacer()
                                Text(latest.receivedAt, format: .dateTime.month().day().hour().minute())
                                    .font(.caption.monospacedDigit())
                                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                                    .privacySensitive()
                            }
                            if let service = latest.service {
                                Text("最近来源：\(service)")
                                    .font(.subheadline.weight(.medium))
                                    .privacySensitive()
                            }
                            Text("可在系统「快捷指令」的「自动化」中查看或调整触发关键词与运行方式。")
                                .font(.footnote)
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .padding(.vertical, 12)
                    }
                    OpenShortcutsButton()
                }
            } else {
                SettingsSection("连接信息自动化") {
                    ShortcutSetup()
                }
            }

            if inbox.latestShortcutCode != nil || ShortcutCatalog.hasAnyTemplate {
                SettingsSection("帮助与进阶", footer: "如需在锁屏时接收，请在快捷指令的隐私设置中允许锁定时运行。") {
                    SettingsCard {
                        NavigationLink {
                            ShortcutVisualGuideView(initialTopic: .autoReceive)
                        } label: {
                            SettingsRow("查看图文设置教程", symbol: "book.pages.fill") {
                                Image(systemName: "chevron.forward")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(DesignTokens.Colors.secondaryText)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(PressFeedbackStyle())

                        if inbox.latestShortcutCode != nil {
                            SettingsDivider()
                            DisclosureGroup("切换或重新导入模板") {
                                VStack(alignment: .leading, spacing: 12) {
                                    SettingsNote("重新添加前，请先停用旧的同类自动化，避免重复提醒。")
                                    ShortcutSetup()
                                }
                                .padding(.vertical, 10)
                            }
                            .frame(minHeight: DesignTokens.Layout.actionHeight)
                        }

                        if ShortcutCatalog.hasAnyTemplate {
                            SettingsDivider()
                            DisclosureGroup("查看手动创建步骤") {
                                ManualShortcutSetup()
                                    .padding(.vertical, 10)
                            }
                            .frame(minHeight: DesignTokens.Layout.actionHeight)
                        }
                    }
                }
            }
        }
        .navigationTitle("信息自动化")
        .navigationBarTitleDisplayMode(.inline)
    }
}

@available(iOS 27.0, *)
private struct BackgroundAutomationSettings: View {
    let inbox: CodeInbox
    @AppStorage(CodeInbox.backupCopyShortcutPreference) private var useBackupCopyShortcut = true
    @AppStorage(CodeInbox.expiryPreference) private var scheduleExpiry = false
    @AppStorage(CodeInbox.copyStatusKey) private var copyStatus = ""
    @State private var testing = false
    @State private var outcome: CodeInbox.FlowTestOutcome?
    @State private var activeTestID: String?

    var body: some View {
        SettingsPage {
            if !inbox.notificationsAllowed {
                SettingsSection("前置权限", footer: "免跳转复制需要通知权限。") {
                    SettingsCard {
                        NotificationPermission(inbox: inbox)
                    }
                }
            }

            SettingsSection("配置步骤") {
                NumberedThreeStepsCard(
                    step1Title: "点击添加",
                    step1Detail: "点下方按钮打开分享菜单",
                    step2Title: "选择快捷指令，保存",
                    step2Detail: "选「快捷指令」并确认添加",
                    step3Title: "自动化开启",
                    step3Detail: "在「自动化」中开启并设为立即运行"
                )

                if let url = ShortcutCatalog.copyTemplate {
                    ShareLink(item: url) {
                        Label("添加免跳转复制模板", systemImage: "plus")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .tint(DesignTokens.Colors.action)
                    .buttonBorderShape(.capsule)
                    .controlSize(.large)
                    .simultaneousGesture(TapGesture().onEnded {
                        useBackupCopyShortcut = true
                    })
                }
            }

            SettingsSection("开关与测试") {
                SettingsCard {
                    Toggle(isOn: $useBackupCopyShortcut) {
                        SettingsLabel("优先免跳转后台复制", symbol: "bolt.badge.checkmark")
                    }
                    .tint(DesignTokens.Colors.brandAccent)
                    .disabled(!inbox.notificationsAllowed && !useBackupCopyShortcut)
                    .frame(minHeight: DesignTokens.Layout.actionHeight)

                    SettingsDivider()
                    Button {
                        runTest()
                    } label: {
                        SettingsRow("测试免跳转复制", symbol: "play.fill") {
                            if testing {
                                ProgressView().controlSize(.small)
                            } else {
                                Text(outcome == nil ? "测试" : "重测")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                            }
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                    .disabled(testing)

                    if let outcome {
                        SettingsDivider()
                        Group {
                            switch outcome {
                            case .fullSuccess:
                                Label("测试通过：灵动岛已弹出且免跳转复制成功", systemImage: "checkmark.circle.fill")
                                    .foregroundStyle(DesignTokens.Colors.successText)
                            case .shortcutNotResponding(_, let live):
                                Label(
                                    live ? "灵动岛已弹出，但免跳转快捷指令未响应" : "未检测到实时活动与免跳转响应",
                                    systemImage: "exclamationmark.triangle.fill"
                                )
                                .foregroundStyle(DesignTokens.Colors.error)
                            case .missingNotifications:
                                Label("请先开启通知权限", systemImage: "bell.slash")
                                    .foregroundStyle(DesignTokens.Colors.error)
                            case .failed(let msg):
                                Label(msg, systemImage: "exclamationmark.circle")
                                    .foregroundStyle(DesignTokens.Colors.error)
                            }
                        }
                        .font(.footnote)
                        .padding(.vertical, 10)
                    }

                    if !copyStatus.isEmpty {
                        SettingsDivider()
                        VStack(alignment: .leading, spacing: 4) {
                            Text("最近状态")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                            Text(copyStatus)
                                .font(.footnote.monospacedDigit())
                                .foregroundStyle(DesignTokens.Colors.ink)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.vertical, 10)
                    }

                    SettingsDivider()
                    NavigationLink {
                        ShortcutVisualGuideView(initialTopic: .zeroJumpCopy)
                    } label: {
                        SettingsRow("查看图文教程", symbol: "book.pages.fill") {
                            Image(systemName: "chevron.forward")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(DesignTokens.Colors.secondaryText)
                                .accessibilityHidden(true)
                        }
                    }
                    .buttonStyle(PressFeedbackStyle())
                }
            }

            SettingsSection("后台到期自动收起", footer: "到期时自动收起灵动岛，从下一条验证码起生效。") {
                SettingsCard {
                    Toggle(isOn: $scheduleExpiry) {
                        SettingsLabel("后台到期收起", symbol: "clock.badge.checkmark")
                    }
                    .tint(DesignTokens.Colors.brandAccent)
                    .disabled(!inbox.notificationsAllowed && !scheduleExpiry)
                    .frame(minHeight: DesignTokens.Layout.actionHeight)

                    if let url = ShortcutCatalog.expiryTemplate {
                        SettingsDivider()
                        ShareLink(item: url) {
                            SettingsRow("添加到期收起模板", symbol: "square.and.arrow.down") {
                                Image(systemName: "square.and.arrow.up")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(DesignTokens.Colors.brandAccent)
                                    .accessibilityHidden(true)
                            }
                        }
                        .buttonStyle(PressFeedbackStyle())
                    }
                }
            }
        }
        .navigationTitle("免跳转静默复制")
        .navigationBarTitleDisplayMode(.inline)
        .task { await inbox.refreshSystemStatus() }
        .onDisappear {
            let id = activeTestID
            activeTestID = nil
            Task { await inbox.cleanupFlowTest(id: id) }
        }
    }

    private func runTest() {
        testing = true
        outcome = nil
        Task {
            let result = await inbox.runEndToEndFlowTest(previousTestID: activeTestID)
            activeTestID = result.testCodeID
            testing = false
            outcome = result
        }
    }
}

// MARK: - Settings Layout Primitives

private struct SettingsPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) { content }
                .frame(maxWidth: DesignTokens.Layout.column)
                .padding(.horizontal, DesignTokens.Layout.inset)
                .padding(.top, 10)
                .padding(.bottom, 32)
                .frame(maxWidth: .infinity)
        }
        .scrollBounceBehavior(.basedOnSize)
        .foregroundStyle(DesignTokens.Colors.ink)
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
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 2)
        .background(DesignTokens.Colors.elevatedSurface, in: .rect(cornerRadius: 22, style: .continuous))
        .overlay {
            if colorScheme == .dark {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.06), lineWidth: 0.5)
            }
        }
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
        }
    }
}

private struct StatusPill: View {
    let text: LocalizedStringKey
    let positive: Bool

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: positive ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                .font(.caption2.weight(.semibold))
                .accessibilityHidden(true)
            Text(text)
                .font(.caption.weight(.semibold))
        }
        .foregroundStyle(positive ? DesignTokens.Colors.successText : DesignTokens.Colors.error)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .background(
            (positive ? DesignTokens.Colors.successText : DesignTokens.Colors.error).opacity(0.12),
            in: Capsule()
        )
    }
}

private struct ExternalStatus: View {
    let text: LocalizedStringKey
    var body: some View {
        HStack(spacing: 4) {
            Text(text).font(.subheadline)
            Image(systemName: "arrow.up.right").font(.caption.bold()).accessibilityHidden(true)
        }
        .foregroundStyle(DesignTokens.Colors.secondaryText)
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
