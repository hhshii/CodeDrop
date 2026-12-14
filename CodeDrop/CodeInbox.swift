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
    static let crossDeviceCopyPreference = "crossDeviceCopyEnabled"
    static var localCopyOnly: Bool {
        !UserDefaults.standard.bool(forKey: crossDeviceCopyPreference)
    }
    static let copyNotificationTitle = "CodeDrop 剪贴板请求"
    static let expiryPreference = "scheduleActivityExpiry"
    static let expiryNotificationTitle = "CodeDrop 活动到期"

    private(set) var current: CapturedCode?
    private(set) var history: [CapturedCode] = []
    private(set) var historyUnavailable = false
    private(set) var notificationStatus: UNAuthorizationStatus?
    var notificationsAllowed: Bool { notificationStatus == .authorized }
    private(set) var liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
    struct CopyReceipt: Equatable {
        let codeID: String
        let issuedAt: Date
    }

    private(set) var copyReceipt: CopyReceipt?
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
    private let notificationCenter = UNUserNotificationCenter.current()

    private init() {}

    private struct ClipboardRequest: Codable {
        let id: String
        let codeID: String
        let validUntil: Date
        var wasRead = false
    }

    private func pendingRequest() -> ClipboardRequest? {
        guard let data = try? Data(contentsOf: requestFile) else { return nil }
        return try? JSONDecoder().decode(ClipboardRequest.self, from: data)
    }

    private func saveRequest(_ request: ClipboardRequest) throws {
        try JSONEncoder().encode(request).write(to: requestFile, options: [.atomic, .completeFileProtection])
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
        syncWidgetSnapshot()
        // Restore visible content before waiting on ActivityKit and notification services.
        await Self.dismissExpiredActivities()
        await refreshSystemStatus()
    }

    func refreshSystemStatus() async {
        liveActivitiesEnabled = ActivityAuthorizationInfo().areActivitiesEnabled
        await refreshNotificationPermission()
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
            if let code = OTPContextRanker.code(in: normalized) {
                value = code
            } else {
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
            syncWidgetSnapshot()
        } catch {
            throw CodeDropError.storageUnavailable
        }

        guard history.first?.id == code.id else { return false }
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
        if let activity, UserDefaults.standard.bool(forKey: Self.expiryPreference) {
            await scheduleDismissal(for: activity.attributes.codeID, at: code.expiresAt)
        }
        await Self.endActivities(for: previousIDs, hasActivities: !previousActivities.isEmpty)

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

    private func confirmCopy(of id: String) {
        let receipt = CopyReceipt(codeID: id, issuedAt: .now)
        receiptTask?.cancel()
        copyReceipt = receipt
        syncWidgetSnapshot()
        receiptTask = Task { [weak self] in
            do { try await Task.sleep(for: .seconds(2.5)) } catch { return }
            if self?.copyReceipt == receipt {
                self?.copyReceipt = nil
                self?.syncWidgetSnapshot()
            }
        }
    }

    private func clearCopyReceipt() {
        receiptTask?.cancel()
        receiptTask = nil
        copyReceipt = nil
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
        if !historyLoaded { await restore() }
        guard let code = history.first(where: { $0.id == id }) else {
            recordCopyStatus("验证码已被移除")
            throw CodeDropError.unavailableCode
        }
        cancelBackgroundCopy()
        if writeToClipboard(code, honorCodeExpiry: false) {
            recordCopyStatus("已直接写入剪贴板")
            confirmCopy(of: id)
            await showCopySuccess(for: id)
            return .completed
        }

        if Self.isZeroJumpCopyEnabled {
            await refreshNotificationPermission()
            if notificationsAllowed {
                let requestID = try await requestShortcutCopy(id: id)
                // Give the zero-jump Shortcuts automation a short window to pick up the request.
                var pickedUp = false
                for _ in 0..<20 {
                    try? await Task.sleep(for: .milliseconds(80))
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
                    for _ in 0..<15 {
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
        if !historyLoaded { await restore() }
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
    private func requestShortcutCopy(id: String) async throws -> String {
        await refreshNotificationPermission()
        guard notificationsAllowed else {
            recordCopyStatus("未确认写入，免跳转复制需要通知权限")
            throw CodeDropError.copyAutomationUnavailable
        }
        let now = Date.now
        guard history.contains(where: { $0.id == id }) else {
            throw CodeDropError.unavailableCode
        }
        let request = ClipboardRequest(id: UUID().uuidString, codeID: id,
                                       validUntil: now.addingTimeInterval(30))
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
        return code.value
    }

    func finishBackgroundCopy(requestID: String) async throws {
        guard let request = pendingRequest(), request.id == requestID, request.wasRead,
              request.validUntil > .now,
              try historyStorage.load().contains(where: { $0.id == request.codeID }) else {
            throw CodeDropError.unavailableCode
        }
        cancelBackgroundCopy()
        recordCopyStatus("免跳转复制已完成")
        confirmCopy(of: request.codeID)
        await showCopySuccess(for: request.codeID)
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
        guard let request = pendingRequest() else { return }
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
        await Self.endActivities(for: activeIDs)
    }

    private func syncWidgetSnapshot() {
        let recentItems = history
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
        let latest = latestShortcutCode
        let receipt = copyReceipt
        let snapshot = WidgetCodeSnapshot(
            codes: Array(recentItems),
            latestShortcutService: latest?.service,
            latestShortcutDate: latest?.receivedAt,
            copiedCodeID: receipt?.codeID,
            copiedUntil: receipt?.issuedAt.addingTimeInterval(2.5)
        )
        WidgetCodeStore.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func refreshNotificationPermission() async {
        let settings = await notificationCenter.notificationSettings()
        notificationStatus = settings.authorizationStatus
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
