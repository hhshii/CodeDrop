import AppIntents

@available(iOS 27.0, *)
struct DismissExpiredActivityIntent: AppIntent {
    static let title: LocalizedStringResource = "收起已过期的验证码活动"
    static let supportedModes: IntentModes = .background
    static let allowedExecutionTargets: IntentExecutionTargets = .main

    @MainActor
    func perform() async throws -> some IntentResult {
        CodeInbox.shared.recordLegacyAuxiliaryShortcutInvocation()
        await CodeInbox.dismissExpiredActivities()
        return .result()
    }
}

@available(iOS 27.0, *)
struct ReadActivityCopyIntent: AppIntent {
    static let allowedExecutionTargets: IntentExecutionTargets = .main
    static let title: LocalizedStringResource = "读取这次复制的验证码"
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "复制请求标识")
    var requestID: String

    static var parameterSummary: some ParameterSummary {
        Summary("读取复制请求 \(\.$requestID) 的验证码")
    }

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<String> {
        CodeInbox.shared.recordLegacyAuxiliaryShortcutInvocation()
        return .result(value: try CodeInbox.shared.readBackgroundCopy(requestID: requestID))
    }
}

struct ReadLocalCopyOnlyIntent: AppIntent {
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    static let title: LocalizedStringResource = "读取验证码复制的仅限本地设置"
    static let supportedModes: IntentModes = .background

    @MainActor
    func perform() async throws -> some IntentResult & ReturnsValue<Bool> {
        .result(value: CodeInbox.localCopyOnly)
    }
}

@available(iOS 27.0, *)
struct FinishActivityCopyIntent: AppIntent {
    static let allowedExecutionTargets: IntentExecutionTargets = .main
    static let title: LocalizedStringResource = "完成实时活动复制"
    static let supportedModes: IntentModes = .background
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "复制请求标识")
    var requestID: String

    static var parameterSummary: some ParameterSummary {
        Summary("完成复制请求 \(\.$requestID)")
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        CodeInbox.shared.recordLegacyAuxiliaryShortcutInvocation()
        try await CodeInbox.shared.finishBackgroundCopy(requestID: requestID)
        return .result()
    }
}

struct ConfirmShortcutCopyIntent: AppIntent {
    @available(iOS 27.0, *)
    static var allowedExecutionTargets: IntentExecutionTargets { .main }
    static let title: LocalizedStringResource = "确认验证码复制完成"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background

    @Parameter(title: "通知内容")
    var message: String

    @Parameter(title: "模板版本")
    var templateVersion: Int?

    static var parameterSummary: some ParameterSummary {
        Summary("确认来自 \(\.$message) 的复制") {
            \.$templateVersion
        }
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        await CodeInbox.shared.confirmAutomationCopy(message, templateVersion: templateVersion)
        return .result()
    }
}
