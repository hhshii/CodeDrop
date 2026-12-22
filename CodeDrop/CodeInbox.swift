import ActivityKit
import CryptoKit
import Foundation
import Observation
import UIKit
import UserNotifications
import UniformTypeIdentifiers
import WidgetKit

enum CodeDropError: Error, CustomLocalizedStringResourceConvertible {
    case unrecognizedCode
    case unavailableCode
    case storageUnavailable
    case clipboardUnavailable
    case copyAutomationUnavailable

    var localizedStringResource: LocalizedStringResource {
        switch self {
        case .unrecognizedCode: "没有识别到唯一的验证码。"
        case .unavailableCode: "验证码已过期或已被替换。"
        case .storageUnavailable: "暂时无法保存验证码，请解锁设备后再试。"
        case .clipboardUnavailable: "请回到 CodeDrop 后再试。"
        case .copyAutomationUnavailable: "暂时无法从实时活动复制。请打开 CodeDrop，轻点卡片上的「复制」。"
        }
    }
}

@MainActor @Observable
final class CodeInbox {
    static let shared = CodeInbox()
    static let backgroundCopyPreference = "backgroundCopyEnabled"
    static let backupCopyShortcutPreference = "backupCopyShortcutEnabled"
    static let localCopyOnlyPreference = "localCopyOnly"
    static let crossDeviceCopyPreference = "crossDeviceCopyEnabled"
    static let autoCopyOnReceivePreference = "autoCopyOnReceiveEnabled"
    static let receiveShortcutVerifiedKey = "receiveShortcutVerified"
    static let copyShortcutVerifiedKey = "copyShortcutVerified"
    static var localCopyOnly: Bool {
        get {
            if let explicit = UserDefaults.standard.object(forKey: localCopyOnlyPreference) as? Bool {
                return explicit
            }
            if let legacyCrossDevice = UserDefaults.standard.object(forKey: crossDeviceCopyPreference) as? Bool {
                return !legacyCrossDevice
            }
            return true
        }
        set {
            UserDefaults.standard.set(newValue, forKey: localCopyOnlyPreference)
            UserDefaults.standard.set(!newValue, forKey: crossDeviceCopyPreference)
        }
    }
    static var isAutoCopyOnReceiveEnabled: Bool {
        UserDefaults.standard.object(forKey: autoCopyOnReceivePreference) as? Bool ?? true
    }
    nonisolated static let copyNotificationTitle = "CodeDrop 剪贴板请求"
    nonisolated static let receiveTestNotificationTitle = "CodeDrop 收码测试"
    static let expiryPreference = "scheduleActivityExpiry"
    static let expiryNotificationTitle = "CodeDrop 活动到期"

    private(set) var current: CapturedCode?
    private(set) var history: [CapturedCode] = []
    private(set) var historyUnavailable = false
    private(set) var notificationStatus: UNAuthorizationStatus?
    var notificationsAllowed: Bool { notificationStatus == .authorized }
    private(set) var liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
    private(set) var autoFillEnabled = false
    private(set) var receiveShortcutVerified = UserDefaults.standard.bool(forKey: CodeInbox.receiveShortcutVerifiedKey)
    private(set) var copyShortcutVerified = UserDefaults.standard.bool(forKey: CodeInbox.copyShortcutVerifiedKey)
    private(set) var shortcutVersionStatus: ShortcutVersionStatus = .notConfigured
    private(set) var isShortcutUpdateSnoozed = false
    var isReceiveShortcutReady: Bool { receiveShortcutVerified || latestShortcutCode != nil }
    var isCopyShortcutReady: Bool { copyShortcutVerified && notificationsAllowed }
    var shouldShowHomeShortcutUpdateBanner: Bool {
        shortcutVersionStatus.needsUpdate && !isShortcutUpdateSnoozed
    }
    var shouldShowSettingsUpdateBadge: Bool {
        shortcutVersionStatus.needsUpdate && !isShortcutUpdateSnoozed
    }
    struct CopyReceipt: Equatable {
        let id: String
        let codeID: String
        let issuedAt: Date

        init(id: String = UUID().uuidString, codeID: String, issuedAt: Date) {
            self.id = id
            self.codeID = codeID
            self.issuedAt = issuedAt
        }
    }

    private(set) var copyReceipt: CopyReceipt?
    @ObservationIgnored private var widgetCopyReceipt: CopyReceipt?
    @ObservationIgnored private var receiptTask: Task<Void, Never>?

    var latestShortcutCode: CapturedCode? { history.first { $0.source == .shortcut } }

    private static let maxHistoryCount = 200

    @ObservationIgnored private var expirationTask: Task<Void, Never>?
    private(set) var historyLoaded = false
    @ObservationIgnored private var lastAutomaticDigest: SHA256.Digest?
    @ObservationIgnored private var lastAutomaticActivity: Activity<CodeActivityAttributes>?
    @ObservationIgnored private var historyGeneration = 0
    private let requestFile = URL.cachesDirectory.appending(path: "activity-copy-request.json")
    private let historyStorage = CodeHistory()
    @ObservationIgnored private let shortcutVersionTracker = ShortcutVersionTracker()
    private let notificationCenter = UNUserNotificationCenter.current()
    @ObservationIgnored private let notificationPresenter = ForegroundNotificationPresenter()

    private init() {
        notificationCenter.delegate = notificationPresenter
        refreshShortcutVersionStatus()
    }

    private func pendingRequest() -> SharedClipboardRequest? {
        if let shared = SharedClipboardRequestStore.load() {
            return shared
        }
        guard let data = try? Data(contentsOf: requestFile) else { return nil }
        return try? JSONDecoder().decode(SharedClipboardRequest.self, from: data)
    }

    private func saveRequest(_ request: SharedClipboardRequest) throws {
        try SharedClipboardRequestStore.save(request)
    }

    static let copyStatusKey = "lastActivityCopyStatus"
    private func recordCopyStatus(_ message: String) {
        UserDefaults.standard.set(Date.now.formatted(date: .omitted, time: .standard) + "  " + message,
                                  forKey: Self.copyStatusKey)
    }

    func restore() async {
        if let request = pendingRequest(), request.validUntil <= .now {
            cancelBackgroundCopy()
            recordCopyStatus("复制请求已超时，请检查通知自动化")
        }
        do {
            try loadHistoryIfNeeded()
            if let code = history.first, code.dismissed != true {
                if code.expiresAt > .now {
                    current = code
                    scheduleExpiration(for: code)
                } else {
                    await expire(code)
                }
            } else {
                current = nil
            }
        } catch {
            historyUnavailable = true
        }
        await refreshNotificationPermission()
        refreshShortcutVersionStatus()
        syncWidgetSnapshot()
        await AutoFillBridge.sync(history: history)
        // Restore visible content before waiting on ActivityKit and notification services.
        await Self.dismissExpiredActivities()
        await refreshSystemStatus()
    }

    func refreshSystemStatus() async {
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        autoFillEnabled = await AutoFillBridge.isEnabled()
        await refreshNotificationPermission()
    }

    private static func parseNotificationFields(_ text: String) -> (title: String, subtitle: String, body: String)? {
        let lines = text.components(separatedBy: "\n")
        guard lines.count >= 2 else { return nil }
        let title = lines[0].trimmingCharacters(in: .whitespacesAndNewlines)
        if lines.count >= 3 {
            let subtitle = lines[1].trimmingCharacters(in: .whitespacesAndNewlines)
            let body = lines.dropFirst(2).joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
            return (title, subtitle, body)
        }
        let body = lines[1].trimmingCharacters(in: .whitespacesAndNewlines)
        return (title, "", body)
    }

    /// Processes an incoming automation notification or SMS message.
    /// Unified 3-in-1 notification automation routes:
    /// - expiry trigger -> dismisses expired Live Activities and returns nil
    /// - background copy trigger -> validates unlocked request and returns code to copy
    /// - external SMS/app notification -> parses OTP, starts Live Activity, returns code when auto-copy is enabled
    /// Fully backward-compatible with unversioned / legacy shortcuts (which pass `templateVersion == nil`).
    func receiveForAutomation(
        _ text: String,
        templateVersion: Int? = nil,
        templateKind: String? = nil
    ) async throws -> String? {
        recordShortcutInvocation(
            version: templateVersion,
            flavor: ShortcutTemplateFlavor(rawParameter: templateKind)
        )
        if let fields = Self.parseNotificationFields(text) {
            if fields.title == Self.expiryNotificationTitle {
                await Self.dismissExpiredActivities()
                return nil
            }
            if fields.title == Self.copyNotificationTitle {
                recordCopyStatus("合一自动化已收到剪贴板请求")
                guard UIApplication.shared.isProtectedDataAvailable, !fields.body.isEmpty else {
                    recordCopyStatus("设备未解锁或请求标识为空")
                    return nil
                }
                return try? readBackgroundCopy(requestID: fields.body)
            }
            if fields.title == String(localized: "收到验证码") {
                return nil
            }
        }

        let previousID = current?.id
        _ = try await receive(text, fromAutomation: true)
        guard Self.isAutoCopyOnReceiveEnabled,
              let code = current,
              code.expiresAt > .now else {
            return nil
        }
        if let previousID, previousID == code.id {
            return nil
        }
        return code.value
    }

    /// Runs after the unified shortcut finishes writing to the system clipboard.
    func confirmAutomationCopy(_ text: String, templateVersion: Int? = nil) async {
        recordShortcutInvocation(
            version: templateVersion,
            flavor: templateVersion != nil ? .notification : .legacy
        )
        guard let fields = Self.parseNotificationFields(text),
              fields.title == Self.copyNotificationTitle,
              !fields.body.isEmpty else {
            return
        }
        try? await finishBackgroundCopy(requestID: fields.body)
    }

    func recordShortcutInvocation(version: Int?, flavor: ShortcutTemplateFlavor) {
        let status = shortcutVersionTracker.recordInvocation(reportedVersion: version, flavor: flavor)
        shortcutVersionStatus = status
        isShortcutUpdateSnoozed = shortcutVersionTracker.isUpdateSnoozed(for: status)
    }

    func recordLegacyAuxiliaryShortcutInvocation() {
        recordShortcutInvocation(version: nil, flavor: .legacy)
    }

    func refreshShortcutVersionStatus() {
        let hasLegacyEvidence = receiveShortcutVerified || copyShortcutVerified || latestShortcutCode != nil
        let status = shortcutVersionTracker.status(hasLegacyEvidence: hasLegacyEvidence)
        shortcutVersionStatus = status
        isShortcutUpdateSnoozed = shortcutVersionTracker.isUpdateSnoozed(for: status)
    }

    func snoozeShortcutUpdateBanner() {
        guard case .updateAvailable(_, _, let latest) = shortcutVersionStatus else { return }
        shortcutVersionTracker.snoozeUpdateBanner(for: latest)
        isShortcutUpdateSnoozed = true
    }

    func dismissLegacyDuplicateNotice() {
        shortcutVersionTracker.dismissLegacyDuplicateNotice()
        refreshShortcutVersionStatus()
    }

    func receive(_ text: String, fromAutomation: Bool, id: String = UUID().uuidString) async throws -> Bool {
        let now = Date.now
        let generation = historyGeneration
        guard text.utf16.count <= 4096 else { throw CodeDropError.unrecognizedCode }
        let digest = fromAutomation ? SHA256.hash(data: Data(text.utf8)) : nil
        if let duplicate = duplicateResult(digest, at: now) { return duplicate }
        let value: String
        let service: String?
        switch OTPParser.recognize(in: text, acceptsBareCode: !fromAutomation) {
        case .found(let code, let name):
            value = code
            service = name
        case .rejected: throw CodeDropError.unrecognizedCode
        case .unresolved(let normalized):
            switch OTPContextRanker.evaluate(in: normalized) {
            case .accept(let code, _):
                value = code
            case .reject:
                throw CodeDropError.unrecognizedCode
            case .grayZone:
                guard let code = await AppleIntelligenceOTP.resolve(normalized),
                      generation == historyGeneration, !Task.isCancelled,
                      UserDefaults.standard.bool(forKey: AppleIntelligenceOTP.preferenceKey) else {
                    throw CodeDropError.unrecognizedCode
                }
                // Another trigger may have finished while the system model ran.
                if let duplicate = duplicateResult(digest, at: now) { return duplicate }
                value = code
            }
            service = MessageService.name(in: normalized, code: value)
        }
        let duration = ActivityDuration.selected(in: .standard)
        let code = CapturedCode(
            id: id,
            value: value,
            receivedAt: now,
            expiresAt: now.addingTimeInterval(duration.timeInterval),
            source: fromAutomation ? .shortcut : .manual,
            service: service
        )
        do {
            try loadHistoryIfNeeded()
            var updatedHistory = history
            let index = history.firstIndex { $0.receivedAt <= now } ?? history.endIndex
            updatedHistory.insert(code, at: index)
            if updatedHistory.count > Self.maxHistoryCount {
                updatedHistory.removeLast(updatedHistory.count - Self.maxHistoryCount)
            }
            try historyStorage.save(updatedHistory)
            history = updatedHistory
            if fromAutomation {
                markReceiveShortcutVerified()
            }
            syncWidgetSnapshot()
        } catch {
            throw CodeDropError.storageUnavailable
        }

        guard history.first?.id == code.id else {
            await AutoFillBridge.sync(history: history)
            return false
        }
        let previousCodeID = current?.id ?? history.dropFirst().first?.id
        lastAutomaticDigest = digest
        cancelBackgroundCopy()
        current = code
        scheduleExpiration(for: code)

        let previousActivities = Activity<CodeActivityAttributes>.activities
        var previousIDs = Set(previousActivities.map(\.attributes.codeID))
        if let previousCodeID { previousIDs.insert(previousCodeID) }
        notificationCenter.removePendingNotificationRequests(withIdentifiers: Array(previousIDs))
        notificationCenter.removeDeliveredNotifications(withIdentifiers: Array(previousIDs))

        let content = ActivityContent(
            state: CodeActivityAttributes.ContentState(
                expiresAt: code.expiresAt,
                backgroundCopyEnabled: true,
                service: code.service,
                displayCode: code.value,
                layout: CodeIslandLayout.selected
            ),
            staleDate: code.expiresAt
        )
        let activity = try? Activity.request(
            attributes: CodeActivityAttributes(codeID: code.id),
            content: content,
            pushType: nil
        )

        lastAutomaticActivity = fromAutomation ? activity : nil
        let shouldScheduleExpiry = (UserDefaults.standard.object(forKey: Self.expiryPreference) as? Bool) ?? copyShortcutVerified
        if let activity, shouldScheduleExpiry, notificationsAllowed {
            await scheduleDismissal(for: activity.attributes.codeID, at: code.expiresAt)
        }
        await Self.endActivities(for: previousIDs, hasActivities: !previousActivities.isEmpty)
        await AutoFillBridge.sync(history: history)

        if activity != nil { return true }
        guard fromAutomation, current?.id == code.id else { return false }
        return await sendFallbackNotification(for: code)
    }

    private func duplicateResult(_ digest: SHA256.Digest?, at now: Date) -> Bool? {
        guard let digest, digest == lastAutomaticDigest, let latest = history.first,
              latest.source == .shortcut, abs(now.timeIntervalSince(latest.receivedAt)) < 5 else { return nil }
        guard let activity = lastAutomaticActivity, activity.attributes.codeID == latest.id else { return false }
        return activity.activityState == .active || activity.activityState == .stale
    }

    func refreshIslandLayout() async {
        for activity in Activity<CodeActivityAttributes>.activities {
            var state = activity.content.state
            guard state.expiresAt > .now, state.copied != true else { continue }
            state.layout = .selected
            await activity.update(ActivityContent(state: state, staleDate: state.expiresAt))
        }
    }

    func copy(id: String) async throws {
        if current == nil { await restore() }
        guard let code = current, code.id == id else {
            throw CodeDropError.unavailableCode
        }
        try await copyFromHistory(code)
    }

    func copyFromHistory(_ entry: CapturedCode) async throws {
        guard let code = history.first(where: { $0.id == entry.id }), code.expiresAt > .now else {
            throw CodeDropError.unavailableCode
        }
        guard UIApplication.shared.applicationState == .active else {
            throw CodeDropError.clipboardUnavailable
        }
        guard writeToClipboard(code) else { throw CodeDropError.clipboardUnavailable }
        confirmCopy(of: code.id)
        if current?.id == code.id {
            notificationCenter.removeDeliveredNotifications(withIdentifiers: [code.id])
            await Self.endActivities(for: [code.id])
        }
    }

    func copySaved(_ entry: CapturedCode) async throws {
        if !historyLoaded { await restore() }
        guard let code = history.first(where: { $0.id == entry.id }) else {
            throw CodeDropError.unavailableCode
        }
        guard UIApplication.shared.applicationState == .active else {
            throw CodeDropError.clipboardUnavailable
        }
        guard writeToClipboard(code, honorCodeExpiry: false) else { throw CodeDropError.clipboardUnavailable }
        confirmCopy(of: code.id)
        if current?.id == code.id {
            notificationCenter.removeDeliveredNotifications(withIdentifiers: [code.id])
            await Self.endActivities(for: [code.id])
        }
    }

    private func writeToClipboard(_ code: CapturedCode, honorCodeExpiry: Bool = true) -> Bool {
        let markerType = "app.fawen.codedrop.copy-receipt"
        let marker = Data(UUID().uuidString.utf8)
        let pasteboard = UIPasteboard.general
        let expiration = honorCodeExpiry
            ? min(code.expiresAt, .now.addingTimeInterval(45))
            : Date.now.addingTimeInterval(45)
        pasteboard.setItems([[UTType.plainText.identifier: code.value, markerType: marker]],
                            options: [.localOnly: Self.localCopyOnly, .expirationDate: expiration])
        return pasteboard.data(forPasteboardType: markerType) == marker
    }

    private static let inAppCopyReceiptDuration: TimeInterval = 2.5
    private static let widgetCopyFreshnessWindow: TimeInterval = 20.0
    private static let staleShortcutRetryThreshold: TimeInterval = 3.0

    private func confirmCopy(of id: String, reloadTimeline: Bool = true) {
        let receipt = CopyReceipt(codeID: id, issuedAt: .now)
        receiptTask?.cancel()
        copyReceipt = receipt
        widgetCopyReceipt = receipt
        syncWidgetSnapshot(reloadTimeline: reloadTimeline)
        receiptTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(Self.inAppCopyReceiptDuration)) } catch { return }
            if self?.copyReceipt == receipt {
                // Only clear the in-app highlight; keep `widgetCopyReceipt` in WidgetCodeStore
                // so a delayed post-intent WidgetKit reload never loses the badge before reading it.
                self?.copyReceipt = nil
            }
        }
    }

    private func clearCopyReceipt() {
        receiptTask?.cancel()
        receiptTask = nil
        copyReceipt = nil
        widgetCopyReceipt = nil
        syncWidgetSnapshot()
    }

    func dismissCurrent(id: String) async throws {
        guard let code = current, code.id == id, history.first?.id == id else { return }
        var updated = history
        updated[0].dismissed = true
        do {
            try historyStorage.save(updated)
        } catch {
            throw CodeDropError.storageUnavailable
        }
        history = updated
        expirationTask?.cancel()
        expirationTask = nil
        current = nil
        lastAutomaticActivity = nil
        cancelBackgroundCopy()
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [code.id])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [code.id])
        syncWidgetSnapshot()
        await AutoFillBridge.sync(history: history)
        await Self.endActivities(for: [code.id])
    }

    func deleteHistory(id: String) async throws {
        try loadHistoryIfNeeded()
        var updatedHistory = history
        updatedHistory.removeAll { $0.id == id }
        try historyStorage.save(updatedHistory)
        history = updatedHistory
        OTPParser.clearTemplates()
        if lastAutomaticActivity?.attributes.codeID == id { lastAutomaticActivity = nil }
        if copyReceipt?.codeID == id { clearCopyReceipt() }
        if current?.id == id {
            expirationTask?.cancel()
            expirationTask = nil
            current = nil
            cancelBackgroundCopy()
            notificationCenter.removePendingNotificationRequests(withIdentifiers: [id])
            notificationCenter.removeDeliveredNotifications(withIdentifiers: [id])
            await Self.endActivities(for: [id])
        }
        syncWidgetSnapshot()
        await AutoFillBridge.sync(history: history)
    }

    enum ActivityCopyOutcome {
        case completed
        case needsForeground
    }

    static var isZeroJumpCopyEnabled: Bool {
        UserDefaults.standard.object(forKey: backupCopyShortcutPreference) as? Bool ?? true
    }

    @available(iOS 27.0, *)
    func beginActivityCopy(id: String) async throws -> ActivityCopyOutcome {
        recordCopyStatus("已收到点按复制请求")
        try? loadHistoryIfNeeded()
        guard let code = history.first(where: { $0.id == id }) else {
            recordCopyStatus("验证码已被移除")
            throw CodeDropError.unavailableCode
        }
        if writeToClipboard(code, honorCodeExpiry: false) {
            cancelBackgroundCopy()
            recordCopyStatus("已直接写入剪贴板")
            confirmCopy(of: id)
            Task { [weak self] in
                await self?.showCopySuccess(for: id)
            }
            return .completed
        }

        if Self.isZeroJumpCopyEnabled {
            await refreshNotificationPermission()
            if notificationsAllowed {
                if copyShortcutVerified {
                    if let previous = pendingRequest(), previous.validUntil > .now, previous.codeID == id {
                        let createdAt = previous.createdAt ?? previous.validUntil.addingTimeInterval(-30)
                        let age = Date.now.timeIntervalSince(createdAt)
                        if age >= 0, age < 2.0 {
                            recordCopyStatus("已有免跳转复制请求正在处理")
                            return .completed
                        }
                        if !previous.wasRead, age >= Self.staleShortcutRetryThreshold {
                            cancelBackgroundCopy()
                            recordCopyStatus("免跳转快捷指令未响应，自动切回前台复制")
                            return .needsForeground
                        }
                    }
                    // Automation is verified: post the notification, persist the widget copied
                    // receipt before returning so WidgetKit's immediate post-intent reload flips
                    // the button to "已复制", and exit right away so RequestActivityCopyIntent
                    // releases the main-app intent execution slot without contending with the
                    // incoming shortcut intent or timing out into a foreground app launch.
                    cancelBackgroundCopy()
                    _ = try await requestShortcutCopy(id: id, notificationPermissionChecked: true)
                    confirmCopy(of: id)
                    return .completed
                }

                cancelBackgroundCopy()
                let requestID = try await requestShortcutCopy(id: id, notificationPermissionChecked: true)
                // Give an unverified Shortcuts automation enough time to pick up the request
                // before falling back to foreground copy.
                var pickedUp = false
                for _ in 0..<35 {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard let currentRequest = pendingRequest(), currentRequest.id == requestID else {
                        pickedUp = true
                        break
                    }
                    if currentRequest.wasRead {
                        pickedUp = true
                        break
                    }
                }
                if pickedUp {
                    // Wait briefly for finishBackgroundCopy to complete if still in progress.
                    for _ in 0..<20 {
                        if pendingRequest()?.id != requestID { break }
                        try? await Task.sleep(for: .milliseconds(80))
                    }
                    return .completed
                }
                if pendingRequest()?.id == requestID {
                    cancelBackgroundCopy()
                }
                recordCopyStatus("免跳转快捷指令未响应，自动切回前台复制")
            }
        } else {
            recordCopyStatus("后台剪贴板受限，正在前台完成复制")
        }

        return .needsForeground
    }

    func completeForegroundCopy(id: String) async throws {
        try? loadHistoryIfNeeded()
        guard let code = history.first(where: { $0.id == id }) else {
            recordCopyStatus("验证码已被移除")
            throw CodeDropError.unavailableCode
        }

        // Wait briefly for the scene transition into .active after continueInForeground / widgetURL.
        var attempts = 0
        while UIApplication.shared.applicationState != .active, attempts < 30 {
            try? await Task.sleep(for: .milliseconds(50))
            attempts += 1
        }

        guard writeToClipboard(code, honorCodeExpiry: false) else {
            recordCopyStatus("前台写入剪贴板未确认")
            throw CodeDropError.clipboardUnavailable
        }

        cancelBackgroundCopy()
        recordCopyStatus("已写入剪贴板")
        confirmCopy(of: id)
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [id])
        await showCopySuccess(for: id)
    }

    @available(iOS 27.0, *)
    func requestBackgroundCopy(id: String) async throws {
        let outcome = try await beginActivityCopy(id: id)
        if outcome == .needsForeground {
            _ = try await requestShortcutCopy(id: id)
        }
    }

    @discardableResult
    private func requestShortcutCopy(id: String, notificationPermissionChecked: Bool = false) async throws -> String {
        if !notificationPermissionChecked {
            await refreshNotificationPermission()
        }
        guard notificationsAllowed else {
            recordCopyStatus("未确认写入，免跳转复制需要通知权限")
            throw CodeDropError.copyAutomationUnavailable
        }
        let now = Date.now
        guard history.contains(where: { $0.id == id }) else {
            throw CodeDropError.unavailableCode
        }
        let request = SharedClipboardRequest(id: UUID().uuidString, codeID: id,
                                             validUntil: now.addingTimeInterval(30),
                                             createdAt: now)
        try saveRequest(request)
        recordCopyStatus("等待免跳转快捷指令写入剪贴板")

        let content = UNMutableNotificationContent()
        content.title = Self.copyNotificationTitle
        content.body = request.id
        content.subtitle = now.addingTimeInterval(45).ISO8601Format()
        content.interruptionLevel = .passive
        do {
            try await notificationCenter.add(UNNotificationRequest(identifier: request.id, content: content, trigger: nil))
            if pendingRequest()?.id != request.id {
                notificationCenter.removeDeliveredNotifications(withIdentifiers: [request.id])
            }
            return request.id
        } catch {
            if pendingRequest()?.id == request.id { cancelBackgroundCopy() }
            recordCopyStatus("通知发送失败")
            throw CodeDropError.copyAutomationUnavailable
        }
    }

    func readBackgroundCopy(requestID: String) throws -> String {
        guard var request = pendingRequest(), request.id == requestID, !request.wasRead,
              request.validUntil > .now,
              let code = try historyStorage.load().first(where: { $0.id == request.codeID }) else {
            recordCopyStatus("请求已失效、被替换或已读取")
            throw CodeDropError.unavailableCode
        }
        request.wasRead = true
        try saveRequest(request)
        recordCopyStatus("快捷指令已读取有效验证码")
        WidgetCenter.shared.reloadTimelines(ofKind: "CodeDropCodesWidget")
        return code.value
    }

    func finishBackgroundCopy(requestID: String) async throws {
        guard let request = pendingRequest(), request.id == requestID, request.wasRead,
              request.validUntil > .now else {
            throw CodeDropError.unavailableCode
        }
        try loadHistoryIfNeeded()
        guard history.contains(where: { $0.id == request.codeID }) else {
            throw CodeDropError.unavailableCode
        }
        cancelBackgroundCopy()
        markCopyShortcutVerified()
        recordCopyStatus("免跳转复制已完成")
        let hasRecentMemoryReceipt = widgetCopyReceipt.map {
            $0.codeID == request.codeID && Date.now.timeIntervalSince($0.issuedAt) < Self.widgetCopyFreshnessWindow
        } ?? false
        let existingSnapshot = WidgetCodeStore.load()
        let hasRecentSharedReceipt = existingSnapshot.copiedCodeID == request.codeID
            && (existingSnapshot.copiedAt.map { Date.now.timeIntervalSince($0) < Self.widgetCopyFreshnessWindow } ?? false)
        if hasRecentMemoryReceipt || hasRecentSharedReceipt {
            WidgetCenter.shared.reloadTimelines(ofKind: "CodeDropCodesWidget")
        } else {
            confirmCopy(of: request.codeID)
        }
        Task {
            try? await Task.sleep(for: .milliseconds(350))
            WidgetCenter.shared.reloadTimelines(ofKind: "CodeDropCodesWidget")
        }
        await showCopySuccess(for: request.codeID)
    }

    private func markReceiveShortcutVerified() {
        receiveShortcutVerified = true
        UserDefaults.standard.set(true, forKey: Self.receiveShortcutVerifiedKey)
        refreshShortcutVersionStatus()
    }

    private func markCopyShortcutVerified() {
        let wasVerified = copyShortcutVerified
        copyShortcutVerified = true
        UserDefaults.standard.set(true, forKey: Self.copyShortcutVerifiedKey)
        refreshShortcutVersionStatus()
        if !wasVerified && historyLoaded {
            syncWidgetSnapshot(reloadTimeline: false)
        }
    }

    nonisolated private func showCopySuccess(for id: String) async {
        guard let activity = Activity<CodeActivityAttributes>.activities.first(where: { $0.attributes.codeID == id }) else { return }
        var state = activity.content.state
        if state.expiresAt > .now {
            state.copied = true
            await activity.update(ActivityContent(state: state, staleDate: state.expiresAt))
            try? await Task.sleep(for: .milliseconds(1600))
        }
        await Self.endActivities(for: [id])
    }

    private func cancelBackgroundCopy() {
        guard let request = pendingRequest() else {
            SharedClipboardRequestStore.clear()
            try? FileManager.default.removeItem(at: requestFile)
            return
        }
        SharedClipboardRequestStore.clear()
        try? FileManager.default.removeItem(at: requestFile)
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [request.id])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [request.id])
    }

    enum FlowTestOutcome: Equatable {
        case fullSuccess(testCodeID: String)
        case shortcutNotResponding(testCodeID: String, liveActivityStarted: Bool)
        case missingNotifications(testCodeID: String, liveActivityStarted: Bool)
        case failed(String)

        var testCodeID: String? {
            switch self {
            case .fullSuccess(let id),
                 .shortcutNotResponding(let id, _),
                 .missingNotifications(let id, _):
                return id
            case .failed:
                return nil
            }
        }
    }

    /// Runs a real end-to-end verification: starts a Live Activity on the Dynamic Island
    /// and invokes the zero-jump copy notification automation to confirm background clipboard write.
    func runEndToEndFlowTest(previousTestID: String? = nil) async -> FlowTestOutcome {
        if let previousTestID {
            try? await deleteHistory(id: previousTestID)
        }
        await refreshSystemStatus()

        let testID = "codedrop-test-\(UUID().uuidString)"
        let liveActivityStarted: Bool
        do {
            liveActivityStarted = try await receive(
                "【CodeDrop 测试】验证码 482916，用于验证灵动岛与免跳转复制。",
                fromAutomation: false,
                id: testID
            )
        } catch {
            return .failed("无法启动测试验证码，请解锁 iPhone 后重试。")
        }

        guard notificationsAllowed else {
            return .missingNotifications(testCodeID: testID, liveActivityStarted: liveActivityStarted)
        }

        do {
            let requestID = try await requestShortcutCopy(id: testID)
            var pickedUp = false
            for _ in 0..<25 {
                try? await Task.sleep(for: .milliseconds(100))
                guard let currentRequest = pendingRequest(), currentRequest.id == requestID else {
                    pickedUp = true
                    break
                }
                if currentRequest.wasRead {
                    pickedUp = true
                    break
                }
            }
            if pickedUp {
                for _ in 0..<15 {
                    if pendingRequest()?.id != requestID { break }
                    try? await Task.sleep(for: .milliseconds(80))
                }
                markCopyShortcutVerified()
                return .fullSuccess(testCodeID: testID)
            }
            if pendingRequest()?.id == requestID {
                cancelBackgroundCopy()
            }
            return .shortcutNotResponding(testCodeID: testID, liveActivityStarted: liveActivityStarted)
        } catch {
            return .shortcutNotResponding(testCodeID: testID, liveActivityStarted: liveActivityStarted)
        }
    }

    func cleanupFlowTest(id: String?) async {
        guard let id else { return }
        try? await deleteHistory(id: id)
    }

    enum ReceiveTestOutcome: Equatable {
        case matched(testCodeID: String, code: String)
        case shortcutNotResponding
        case missingNotifications
        case failed(String)

        var testCodeID: String? {
            if case .matched(let id, _) = self { return id }
            return nil
        }
    }

    /// Posts a simulated verification-code notification from CodeDrop itself to verify
    /// that the user's Notification Trigger shortcut detects and forwards codes into CodeInbox.
    func runReceiveShortcutTest(previousTestID: String? = nil) async -> ReceiveTestOutcome {
        if let previousTestID {
            try? await deleteHistory(id: previousTestID)
        }
        await refreshSystemStatus()
        guard notificationsAllowed else {
            return .missingNotifications
        }

        let startedAt = Date.now
        let testCode = String(format: "%06d", Int.random(in: 100_000...999_999))
        let notificationID = "receive-test-\(UUID().uuidString)"

        let content = UNMutableNotificationContent()
        content.title = Self.receiveTestNotificationTitle
        content.body = "【CodeDrop 测试】您的验证码是 \(testCode)，用于验证自动识别快捷指令。"
        content.sound = .default
        content.interruptionLevel = .active

        do {
            try await notificationCenter.add(
                UNNotificationRequest(identifier: notificationID, content: content, trigger: nil)
            )
        } catch {
            return .failed("无法发送测试通知，请稍后重试。")
        }

        for _ in 0..<35 {
            try? await Task.sleep(for: .milliseconds(100))
            if let matched = history.first(where: {
                $0.source == .shortcut &&
                $0.value == testCode &&
                $0.receivedAt >= startedAt.addingTimeInterval(-1)
            }) {
                markReceiveShortcutVerified()
                notificationCenter.removeDeliveredNotifications(withIdentifiers: [notificationID])
                return .matched(testCodeID: matched.id, code: matched.value)
            }
        }

        return .shortcutNotResponding
    }

    enum UnifiedTestOutcome: Equatable {
        case fullSuccess(testCodeID: String, code: String)
        case receiveOnly(testCodeID: String, code: String)
        case shortcutNotResponding
        case missingNotifications
        case failed(String)

        var testCodeID: String? {
            switch self {
            case .fullSuccess(let id, _), .receiveOnly(let id, _):
                return id
            case .shortcutNotResponding, .missingNotifications, .failed:
                return nil
            }
        }

        var isPassed: Bool {
            switch self {
            case .fullSuccess, .receiveOnly: true
            case .shortcutNotResponding, .missingNotifications, .failed: false
            }
        }
    }

    /// Verifies the unified 3-in-1 notification automation in one pass:
    /// 1) Posts a simulated code notification to verify auto-receive + Live Activity
    /// 2) Posts a background copy request on that code to verify zero-jump clipboard write
    func runUnifiedAutomationTest(previousTestID: String? = nil) async -> UnifiedTestOutcome {
        let receiveOutcome = await runReceiveShortcutTest(previousTestID: previousTestID)
        switch receiveOutcome {
        case .missingNotifications:
            return .missingNotifications
        case .shortcutNotResponding:
            return .shortcutNotResponding
        case .failed(let reason):
            return .failed(reason)
        case .matched(let testID, let code):
            // Let the first shortcut invocation finish its auto-copy steps before firing the copy trigger.
            try? await Task.sleep(for: .milliseconds(900))
            do {
                let requestID = try await requestShortcutCopy(id: testID)
                var pickedUp = false
                for _ in 0..<35 {
                    try? await Task.sleep(for: .milliseconds(100))
                    guard let currentRequest = pendingRequest(), currentRequest.id == requestID else {
                        pickedUp = true
                        break
                    }
                    if currentRequest.wasRead {
                        pickedUp = true
                        break
                    }
                }
                if pickedUp {
                    for _ in 0..<20 {
                        if pendingRequest()?.id != requestID { break }
                        try? await Task.sleep(for: .milliseconds(80))
                    }
                    markCopyShortcutVerified()
                    return .fullSuccess(testCodeID: testID, code: code)
                }
                if pendingRequest()?.id == requestID {
                    cancelBackgroundCopy()
                }
                return .receiveOnly(testCodeID: testID, code: code)
            } catch {
                return .receiveOnly(testCodeID: testID, code: code)
            }
        }
    }

    func requestNotificationPermission() async throws {
        try await notificationCenter.requestAuthorization(options: [.alert, .sound])
        await refreshNotificationPermission()
    }

    func clearHistory() async throws {
        try historyStorage.save([])
        historyGeneration += 1
        let activeIDs = Set(Activity<CodeActivityAttributes>.activities.map(\.attributes.codeID))
        var notificationIDs = activeIDs.union(history.prefix(20).map(\.id))
        if let currentID = current?.id { notificationIDs.insert(currentID) }
        history = []
        UserDefaults.standard.removeObject(forKey: Self.copyStatusKey)
        current = nil
        clearCopyReceipt()
        lastAutomaticDigest = nil
        lastAutomaticActivity = nil
        OTPParser.clearTemplates()
        cancelBackgroundCopy()
        historyLoaded = true
        historyUnavailable = false
        expirationTask?.cancel()
        expirationTask = nil
        notificationCenter.removePendingNotificationRequests(withIdentifiers: Array(notificationIDs))
        notificationCenter.removeDeliveredNotifications(withIdentifiers: Array(notificationIDs))
        syncWidgetSnapshot()
        await AutoFillBridge.clear()
        await Self.endActivities(for: activeIDs)
    }

    private var isWidgetZeroJumpReady: Bool {
        copyShortcutVerified && notificationsAllowed && Self.isZeroJumpCopyEnabled
    }

    private func syncWidgetSnapshot(reloadTimeline: Bool = true) {
        let recentItems = Array(
            history
                .lazy
                .prefix(3)
                .map {
                    WidgetCodeItem(
                        id: $0.id,
                        value: $0.value,
                        service: $0.service,
                        displayOrigin: $0.displayOrigin,
                        receivedAt: $0.receivedAt,
                        expiresAt: $0.expiresAt
                    )
                }
        )
        let latest = latestShortcutCode
        let existing = WidgetCodeStore.load()
        let copiedEventID: String?
        let copiedCodeID: String?
        let copiedAt: Date?
        let copiedUntil: Date?
        if let receipt = widgetCopyReceipt {
            copiedEventID = receipt.id
            copiedCodeID = receipt.codeID
            copiedAt = receipt.issuedAt
            copiedUntil = receipt.issuedAt.addingTimeInterval(Self.widgetCopyFreshnessWindow)
        } else if let existingCodeID = existing.copiedCodeID,
                  recentItems.contains(where: { $0.id == existingCodeID }),
                  let existingAt = existing.copiedAt,
                  Date.now.timeIntervalSince(existingAt) < Self.widgetCopyFreshnessWindow {
            copiedEventID = existing.copiedEventID
            copiedCodeID = existingCodeID
            copiedAt = existingAt
            copiedUntil = existing.copiedUntil
        } else {
            copiedEventID = nil
            copiedCodeID = nil
            copiedAt = nil
            copiedUntil = nil
        }
        let snapshot = WidgetCodeSnapshot(
            codes: recentItems,
            latestShortcutService: latest?.service,
            latestShortcutDate: latest?.receivedAt,
            copiedEventID: copiedEventID,
            copiedCodeID: copiedCodeID,
            copiedAt: copiedAt,
            copiedUntil: copiedUntil,
            zeroJumpCopyReady: isWidgetZeroJumpReady
        )
        WidgetCodeStore.save(snapshot)
        if reloadTimeline {
            WidgetCenter.shared.reloadTimelines(ofKind: "CodeDropCodesWidget")
        }
    }

    private func refreshNotificationPermission() async {
        let previousReady = isWidgetZeroJumpReady
        let settings = await notificationCenter.notificationSettings()
        notificationStatus = settings.authorizationStatus
        if historyLoaded && (isWidgetZeroJumpReady != previousReady || WidgetCodeStore.load().zeroJumpCopyReady != isWidgetZeroJumpReady) {
            syncWidgetSnapshot()
        }
    }

    private func loadHistoryIfNeeded() throws {
        guard !historyLoaded else { return }
        history = try historyStorage.load()
        historyLoaded = true
        historyUnavailable = false
    }

    private func scheduleExpiration(for code: CapturedCode) {
        expirationTask?.cancel()
        expirationTask = Task { [weak self] in
            do {
                try await Task.sleep(for: .seconds(max(0, code.expiresAt.timeIntervalSinceNow)))
                await self?.expire(code)
            } catch is CancellationError {
                return
            } catch {
                return
            }
        }
    }

    private func expire(_ code: CapturedCode) async {
        guard current == nil || current?.id == code.id else { return }
        if copyReceipt?.codeID == code.id { clearCopyReceipt() }
        current = nil
        lastAutomaticActivity = nil
        cancelBackgroundCopy()
        notificationCenter.removePendingNotificationRequests(withIdentifiers: [code.id])
        notificationCenter.removeDeliveredNotifications(withIdentifiers: [code.id])
        syncWidgetSnapshot()
        await AutoFillBridge.sync(history: history)
        await Self.endActivities(for: [code.id])
    }

    private func scheduleDismissal(for id: String, at deadline: Date) async {
        guard #available(iOS 27.0, *), deadline > .now else { return }
        let content = UNMutableNotificationContent()
        content.title = Self.expiryNotificationTitle
        content.body = String(localized: "验证码的可复制时间已结束。")
        content.interruptionLevel = .passive
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, deadline.timeIntervalSinceNow), repeats: false)
        let identifier = Self.expiryIdentifier(id)
        do {
            try await notificationCenter.add(.init(identifier: identifier, content: content, trigger: trigger))
            if current?.id != id || !Activity<CodeActivityAttributes>.activities.contains(where: { $0.attributes.codeID == id }) {
                notificationCenter.removePendingNotificationRequests(withIdentifiers: [identifier])
                notificationCenter.removeDeliveredNotifications(withIdentifiers: [identifier])
            }
        } catch {
            // Foreground expiration and cleanup on the next activation still apply.
        }
    }

    nonisolated private static func expiryIdentifier(_ id: String) -> String { "expiry-" + id }

    nonisolated static func dismissExpiredActivities() async {
        let activities = Activity<CodeActivityAttributes>.activities
        let expired = Set(activities.filter { $0.content.state.expiresAt <= .now }.map(\.attributes.codeID))
        await endActivities(for: expired)
        let center = UNUserNotificationCenter.current()
        let delivered = await center.deliveredNotifications().map(\.request.identifier)
        let reminders = delivered.filter { $0.hasPrefix("expiry-") }
        guard !reminders.isEmpty else { return }
        let active = Set(Activity<CodeActivityAttributes>.activities.map { expiryIdentifier($0.attributes.codeID) })
        let obsolete = reminders.filter { !active.contains($0) }
        if !obsolete.isEmpty { center.removeDeliveredNotifications(withIdentifiers: obsolete) }
    }

    nonisolated private static func endActivities(for ids: Set<String>, hasActivities: Bool = true) async {
        guard !ids.isEmpty else { return }
        let reminders = ids.map(expiryIdentifier)
        let center = UNUserNotificationCenter.current()
        center.removePendingNotificationRequests(withIdentifiers: reminders)
        if hasActivities {
            for activity in Activity<CodeActivityAttributes>.activities where ids.contains(activity.attributes.codeID) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        center.removeDeliveredNotifications(withIdentifiers: reminders)
    }

    private func sendFallbackNotification(for code: CapturedCode) async -> Bool {
        await refreshNotificationPermission()
        guard notificationsAllowed, current?.id == code.id, code.expiresAt > .now else { return false }

        let content = UNMutableNotificationContent()
        content.title = String(localized: "收到验证码")
        content.body = String(localized: "打开 CodeDrop 复制。")
        content.sound = .default
        let request = UNNotificationRequest(identifier: code.id, content: content, trigger: nil)
        do {
            try await notificationCenter.add(request)
            if current?.id != code.id {
                notificationCenter.removeDeliveredNotifications(withIdentifiers: [code.id])
                return false
            }
            return true
        } catch {
            return false
        }
    }
}

private final class ForegroundNotificationPresenter: NSObject, UNUserNotificationCenterDelegate, Sendable {
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        let title = notification.request.content.title
        if title == CodeInbox.receiveTestNotificationTitle {
            return [.banner, .list, .sound]
        }
        if title == CodeInbox.copyNotificationTitle {
            return [.list]
        }
        return []
    }
}
