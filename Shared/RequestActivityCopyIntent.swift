import AppIntents
import Foundation

@available(iOS 27.0, *)
struct RequestActivityCopyIntent: LiveActivityIntent {
    static let title: LocalizedStringResource = "复制验证码"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = [.background, .foreground(.dynamic)]
    static let allowedExecutionTargets: IntentExecutionTargets = .main
    static let authenticationPolicy: IntentAuthenticationPolicy = .requiresLocalDeviceAuthentication

    @Parameter(title: "活动标识")
    var codeID: String

    init() {}

    init(codeID: String) {
        self.codeID = codeID
    }

    @MainActor
    func perform() async throws -> some IntentResult {
        try await requestCopy()
        return .result()
    }

    @MainActor
    private func requestCopy() async throws {
        #if CODEDROP_WIDGET
        throw CocoaError(.featureUnsupported)
        #else
        switch try await CodeInbox.shared.beginActivityCopy(id: codeID) {
        case .completed:
            return
        case .needsForeground:
            guard systemContext.currentMode.canContinueInForeground else {
                throw needsToContinueInForegroundError("打开 CodeDrop 复制验证码", alwaysConfirm: false)
            }
            try await continueInForeground("打开 CodeDrop 复制验证码", alwaysConfirm: false)
            try await CodeInbox.shared.completeForegroundCopy(id: codeID)
        }
        #endif
    }
}
