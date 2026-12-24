import AppIntents
import Foundation
import os
import UIKit
import UniformTypeIdentifiers
import UserNotifications

@available(iOS 27.0, *)
struct WidgetCopyIntent: AppIntent {
    static let title: LocalizedStringResource = "复制验证码"
    static let isDiscoverable = false
    static let supportedModes: IntentModes = .background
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
        let logger = Logger(subsystem: "app.fawen.codedrop.Activity", category: "WidgetCopyIntent")
        var snapshot = WidgetCodeStore.load()
        guard let code = snapshot.codes.first(where: { $0.id == codeID }) else {
            return
        }

        let now = Date.now
        if writeToClipboard(code.value, localOnly: snapshot.localCopyOnly ?? true) {
            if let old = SharedClipboardRequestStore.load() {
                SharedClipboardRequestStore.clear()
                let center = UNUserNotificationCenter.current()
                center.removePendingNotificationRequests(withIdentifiers: [old.id])
                center.removeDeliveredNotifications(withIdentifiers: [old.id])
            }
            snapshot.copiedEventID = UUID().uuidString
            snapshot.copiedCodeID = codeID
            snapshot.copiedAt = now
            snapshot.copiedUntil = now.addingTimeInterval(20)
            WidgetCodeStore.save(snapshot)
            logger.notice("Direct clipboard copy succeeded in widget extension")
            return
        }

        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        let allowed: Bool = switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: true
        default: false
        }
        guard allowed else {
            logger.error("Notification permission unavailable in widget extension; disabling fast path")
            snapshot.zeroJumpCopyReady = false
            WidgetCodeStore.save(snapshot)
            return
        }

        if let previous = SharedClipboardRequestStore.load(),
           previous.validUntil > now,
           previous.codeID == codeID {
            let createdAt = previous.createdAt ?? previous.validUntil.addingTimeInterval(-30)
            let age = now.timeIntervalSince(createdAt)
            if age >= 0, age < 2.0 {
                logger.notice("Skipping duplicate shortcut copy request within 2s")
                return
            }
            if !previous.wasRead, age >= 3.0 {
                logger.error("Previous shortcut copy request went unread; disabling fast path for foreground fallback")
                SharedClipboardRequestStore.clear()
                center.removePendingNotificationRequests(withIdentifiers: [previous.id])
                center.removeDeliveredNotifications(withIdentifiers: [previous.id])
                snapshot.zeroJumpCopyReady = false
                WidgetCodeStore.save(snapshot)
                return
            }
        }

        if let old = SharedClipboardRequestStore.load() {
            SharedClipboardRequestStore.clear()
            center.removePendingNotificationRequests(withIdentifiers: [old.id])
            center.removeDeliveredNotifications(withIdentifiers: [old.id])
        }

        let request = SharedClipboardRequest(
            id: UUID().uuidString,
            codeID: codeID,
            validUntil: now.addingTimeInterval(30),
            createdAt: now
        )
        try SharedClipboardRequestStore.save(request)

        let content = UNMutableNotificationContent()
        content.title = AutomationNotification.copyRequest.title
        content.body = request.id
        content.subtitle = now.addingTimeInterval(45).ISO8601Format()
        content.interruptionLevel = .passive

        do {
            try await center.add(UNNotificationRequest(identifier: request.id, content: content, trigger: nil))
            logger.notice("Posted passive shortcut copy notification from widget extension")
        } catch {
            if SharedClipboardRequestStore.load()?.id == request.id {
                SharedClipboardRequestStore.clear()
            }
            logger.error("Failed to post notification from widget extension: \(error.localizedDescription, privacy: .public)")
            snapshot.zeroJumpCopyReady = false
            WidgetCodeStore.save(snapshot)
            return
        }

        snapshot.copiedEventID = UUID().uuidString
        snapshot.copiedCodeID = codeID
        snapshot.copiedAt = now
        snapshot.copiedUntil = now.addingTimeInterval(20)
        WidgetCodeStore.save(snapshot)
        #else
        _ = try await CodeInbox.shared.beginActivityCopy(id: codeID)
        #endif
    }

    #if CODEDROP_WIDGET
    @MainActor
    private func writeToClipboard(_ value: String, localOnly: Bool) -> Bool {
        let markerType = "app.fawen.codedrop.copy-receipt"
        let marker = Data(UUID().uuidString.utf8)
        let pasteboard = UIPasteboard.general
        let expiration = Date.now.addingTimeInterval(45)
        pasteboard.setItems(
            [[UTType.plainText.identifier: value, markerType: marker]],
            options: [.localOnly: localOnly, .expirationDate: expiration]
        )
        return pasteboard.data(forPasteboardType: markerType) == marker
    }
    #endif
}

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
