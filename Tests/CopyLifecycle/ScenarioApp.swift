import Foundation
import SwiftUI

// Run in a dedicated simulator app container so the test can relaunch between phases.
@main
struct ScenarioApp: App {
    var body: some Scene {
        WindowGroup { Text("CodeDrop simulator checks").task { await run() } }
    }

    struct Failure: Error { let name: String }
    func check(_ value: Bool, _ name: String) throws {
        guard value else { throw Failure(name: name) }
    }

    @MainActor
    func run() async {
        let inbox = CodeInbox.shared
        let docs = URL.documentsDirectory
        let requestFile = URL.cachesDirectory.appending(path: "activity-copy-request.json")
        let phase = CommandLine.arguments.last ?? ""
        var report = "PASS"
        do {
            func fixture(_ record: CapturedCode, until: Date, consumed: Bool = false) throws {
                let data = try JSONSerialization.data(withJSONObject: [
                    "id": "synthetic-request", "codeID": record.id,
                    "validUntil": until.timeIntervalSinceReferenceDate, "wasRead": consumed
                ])
                try data.write(to: requestFile, options: .atomic)
            }
            func refuses(_ id: String) -> Bool {
                do { _ = try inbox.readBackgroundCopy(requestID: id); return false }
                catch { return true }
            }
            switch phase {
            case "seed":
                let preference = CodeInbox.crossDeviceCopyPreference
                UserDefaults.standard.removeObject(forKey: preference)
                try check(CodeInbox.localCopyOnly, "local clipboard by default")
                UserDefaults.standard.set(true, forKey: preference)
                try check(!CodeInbox.localCopyOnly, "allow universal clipboard")
                UserDefaults.standard.set(false, forKey: preference)
                try check(CodeInbox.localCopyOnly, "restore local clipboard")
                UserDefaults.standard.removeObject(forKey: preference)
                try check(CodeIslandLayout.large.displayedCode("012345") == "012 345", "grouped six-digit code")
                try check(CodeIslandLayout.large.displayedCode("00123456") == "0012 3456", "grouped eight-digit code")
                try check(CodeIslandLayout.inline.displayedCode("012345") == "012345", "inline code")
                let legacyState = try JSONDecoder().decode(CodeActivityAttributes.ContentState.self,
                    from: Data(#"{"expiresAt":12345,"displayCode":"012345"}"#.utf8))
                try check(legacyState.layout == nil && legacyState.copied == nil, "restore legacy activity")
                try await inbox.clearHistory()
                let candidates = try require(AppleIntelligenceOTP.Candidates("订单 934716，登录时输入 004201，再次输入 004201。"))
                try check(candidates.values == ["C1": "004201"], "exclude order IDs and preserve leading zero")
                try check(!candidates.message.contains("934716") && !candidates.message.contains("004201"), "masked input")
                try check(AppleIntelligenceOTP.Candidates("004201") == nil, "bare automatic input")
                UserDefaults.standard.set(false, forKey: AppleIntelligenceOTP.preferenceKey)
                let disabled = await AppleIntelligenceOTP.resolve("登录时输入 004201")
                try check(disabled == nil, "disabled Apple Intelligence")
                if !AppleIntelligenceOTP.isAvailable {
                    UserDefaults.standard.set(true, forKey: AppleIntelligenceOTP.preferenceKey)
                    let unavailable = await AppleIntelligenceOTP.resolve("登录时输入 004201")
                    try check(unavailable == nil, "unavailable even with saved preference")
                }
                UserDefaults.standard.removeObject(forKey: AppleIntelligenceOTP.preferenceKey)
                let messages: [(String, String, String?)] = [
                    ("验证码：047281", "047281", nil),
                    ("校验码 047281", "047281", nil),
                    ("动态码 047281", "047281", nil),
                    ("驗證碼 047281", "047281", nil),
                    ("OTP: 047281", "047281", nil),
                    ("Your verification code is 047281", "047281", nil),
                    ("【青松银行】订单号 651843，认证码 ０１４２７５。", "014275", "青松银行"),
                    ("Your Blue Garden sign-in code is 006‑219.", "006219", "Blue Garden"),
                    ("[Nova] رمز التحقق الخاص بك هو ٠٤١٢٩٦", "041296", "Nova"),
                    ("आपका Flipkart सत्यापन कोड ०१४२७५ है।", "014275", "Flipkart")
                ]
                for (message, value, service) in messages {
                    let intent = ReceiveCodeIntent()
                    intent.message = message
                    _ = try await intent.perform()
                    try check(inbox.current?.value == value && inbox.current?.source == .shortcut, "shortcut input")
                    try check(inbox.current?.service == service, "shortcut service")
                }
                try check(inbox.history.count == messages.count, "distinct message bodies")
                let automatic = try require(inbox.latestShortcutCode)
                try check(automatic == inbox.current, "most recent shortcut receipt shown on overview")
                _ = try await inbox.receive("验证码 034278", fromAutomation: false)
                try check(inbox.latestShortcutCode == automatic, "manual input does not replace last automatic receipt")
                if let manual = inbox.current { try await inbox.deleteHistory(id: manual.id) }
                let unrelated = ReceiveCodeIntent()
                for text in ["如何设置验证码？请参阅使用说明。", "验证码 013456 或 247189。", "门店自提请出示确认码 123456。"] {
                    unrelated.message = text
                    _ = try await unrelated.perform()
                }
                try check(inbox.history.count == messages.count, "trigger matched but no code")
                do {
                    _ = try await inbox.receive("订单编号 047281，取件时请出示。", fromAutomation: true)
                    throw Failure(name: "incorrect acceptance")
                } catch CodeDropError.unrecognizedCode {}
                try await inbox.clearHistory()
                try check(inbox.latestShortcutCode == nil, "cleared history has no shortcut evidence")
                let composer = CodeComposer()
                let firstPaste = await composer.submit(to: inbox, copy: false, pasted: "【青松银行】认证码 001234")
                let firstCode = try require(inbox.current)
                let secondPaste = await composer.submit(to: inbox, copy: false, pasted: "Your GitHub verification code is 005678.")
                try check(firstPaste && secondPaste && inbox.history.map(\.value) == ["005678", "001234"],
                          "two distinct system pastes create two records in order")
                let repeated = composer.duplicate("001234", in: inbox.history, selectedID: firstCode.id)
                try check(repeated == firstCode, "pasting selected digits preserves the original deadline")
                try await inbox.clearHistory()
                try await checkDurations(inbox)
                for (text, service) in [("【中国银行】验证码 0912", "中国银行"), ("验证码 0012〖支付宝〗", "支付宝"), ("[Alipay] Your code is 0012", "Alipay"), ("【新浪】短信验证码：1234", "新浪")] {
                    try check(MessageService.name(in: text) == service, "service signature")
                }
                try check(MessageService.name(in: "验证码 1234") == nil, "unknown service")
                let sms = "【新浪】047281（微博登录验证码），仅限登录。"
                _ = try await inbox.receive(sms, fromAutomation: true)
                _ = try await inbox.receive(sms, fromAutomation: true)
                try check(inbox.history.count == 1, "duplicate trigger")
                let record = try require(inbox.current)
                try check(record.service == "微博" && record.value == "047281", "provider and leading zero")
                if #available(iOS 27.0, *) {
                    UserDefaults.standard.set(false, forKey: CodeInbox.backgroundCopyPreference)
                    do {
                        try await inbox.requestBackgroundCopy(id: record.id)
                        throw Failure(name: "disabled copy")
                    } catch CodeDropError.copyAutomationUnavailable {}
                    UserDefaults.standard.removeObject(forKey: CodeInbox.backgroundCopyPreference)
                    do {
                        try await inbox.requestBackgroundCopy(id: "stale-activity-id")
                        throw Failure(name: "replaced activity tap")
                    } catch CodeDropError.unavailableCode {}
                }
                try fixture(record, until: Date.now.addingTimeInterval(30))
            case "restart":
                try check(inbox.current == nil, "fresh process")
                try check(refuses("incorrect-request"), "incorrect nonce")
                let value = try inbox.readBackgroundCopy(requestID: "synthetic-request")
                try check(value == "047281", "restart redemption")
                try check(refuses("synthetic-request"), "single use")
                try await inbox.finishBackgroundCopy(requestID: "synthetic-request")
                try check(!FileManager.default.fileExists(atPath: requestFile.path), "completion cleanup")
                await inbox.restore()
                let old = try require(inbox.current)
                try fixture(old, until: Date.now.addingTimeInterval(-1))
                try check(refuses("synthetic-request"), "expired request")
                try fixture(old, until: Date.now.addingTimeInterval(30))
                _ = try await inbox.receive("【京东】验证码 032918", fromAutomation: false)
                try check(refuses("synthetic-request"), "replaced request")
                try fixture(old, until: Date.now.addingTimeInterval(30))
                try check(refuses("synthetic-request"), "stale activity identifier")
                let expired = CapturedCode(id: old.id, value: old.value, receivedAt: old.receivedAt,
                                           expiresAt: Date.now.addingTimeInterval(-1), source: .shortcut)
                try CodeHistory().save([expired])
                try check(refuses("synthetic-request"), "expired code with live request")
                try await inbox.clearHistory()
                try check(inbox.history.isEmpty && refuses("synthetic-request"), "clear")
            case "deadline":
                for _ in 0..<20 where UIApplication.shared.applicationState != .active {
                    try await Task.sleep(for: .milliseconds(100))
                }
                let now = Date.now
                let record = CapturedCode(id: UUID().uuidString, value: "013784", receivedAt: now,
                                          expiresAt: now.addingTimeInterval(4), source: .manual)
                try CodeHistory().save([record])
                await inbox.restore()
                try await inbox.copy(id: record.id)
                try check(UIPasteboard.general.string == record.value, "clipboard before deadline")
                try check(inbox.copyReceipt?.codeID == record.id, "one verified copy receipt")
                try await Task.sleep(for: .seconds(6))
                try check(UIPasteboard.general.string != record.value, "clipboard expired")
                try check(inbox.copyReceipt == nil, "expired receipt cleared")
                try check(inbox.current == nil && inbox.history.first == record, "expired history retained")
                do {
                    try await inbox.copyFromHistory(record)
                    throw Failure(name: "copied expired history")
                } catch CodeDropError.unavailableCode {}
                _ = try await inbox.receive("验证码 617804", fromAutomation: false)
                let latest = try require(inbox.current)
                try check(inbox.latestShortcutCode == nil, "manual entry does not verify shortcut input")
                try await inbox.dismissCurrent(id: latest.id)
                await inbox.restore()
                try check(inbox.current == nil && inbox.history.first?.id == latest.id, "dismissal survived restore")
                try check(try CodeHistory().load().first?.dismissed == true, "persisted dismissal")
                try await inbox.copyFromHistory(latest)
                try check(UIPasteboard.general.string == latest.value, "copy unexpired dismissed entry")
                try check(inbox.copyReceipt?.codeID == latest.id, "history and home share a receipt")
                _ = try await inbox.receive("验证码 847302", fromAutomation: false)
                let second = try require(inbox.current)
                try await inbox.copyFromHistory(latest)
                try await inbox.copy(id: second.id)
                try check(inbox.copyReceipt?.codeID == second.id && UIPasteboard.general.string == second.value,
                          "second copy replaces first")
                try await inbox.deleteHistory(id: second.id)
                try check(inbox.copyReceipt == nil, "no receipt for deleted code")
                try await inbox.deleteHistory(id: latest.id)
                do {
                    try await inbox.copyFromHistory(latest)
                    throw Failure(name: "copied deleted entry")
                } catch CodeDropError.unavailableCode {}
                try await inbox.clearHistory()
            default: throw Failure(name: "unknown phase")
            }
        } catch { report = "FAIL \(error)" }
        try? report.write(to: docs.appending(path: phase + ".result"), atomically: true, encoding: .utf8)
    }

    @MainActor
    private func checkDurations(_ inbox: CodeInbox) async throws {
        let defaults = UserDefaults.standard
        let legacyKey = "activityDurationMinutes"
        let key = ActivityDuration.preferenceKey
        defaults.removeObject(forKey: key)
        defaults.removeObject(forKey: legacyKey)
        defer {
            defaults.removeObject(forKey: key)
            defaults.removeObject(forKey: legacyKey)
        }
        try check(ActivityDuration.selected(in: defaults).timeInterval == 180, "default duration")
        for minutes in [1, 2, 3, 5] {
            defaults.removeObject(forKey: key)
            defaults.set(minutes, forKey: legacyKey)
            try check(ActivityDuration.selected(in: defaults).timeInterval == Double(minutes * 60), "legacy duration")
        }
        let choices = [30, 45, 60, 90, 120, 180, 300, 600, 900]
        try check(ActivityDuration.presets.map(\.rawValue) == choices, "duration presets")
        for seconds in choices + [31, 137, 3599, 3600] {
            try check(ActivityDuration(rawValue: seconds)?.rawValue == seconds, "valid duration \(seconds)")
            defaults.set(seconds, forKey: key)
            try check(ActivityDuration.selected(in: defaults).timeInterval == Double(seconds), "duration in seconds")
        }
        for seconds in [-1, 0, 29, 3601] {
            try check(ActivityDuration(rawValue: seconds) == nil, "invalid duration \(seconds)")
            defaults.set(seconds, forKey: key)
            try check(ActivityDuration.selected(in: defaults).timeInterval == 180, "invalid duration falls back to default")
        }

        defaults.set(30, forKey: key)
        _ = try await inbox.receive("验证码 087123", fromAutomation: true)
        let first = try require(inbox.current)
        try check(first.expiresAt == first.receivedAt.addingTimeInterval(30), "30-second copy window")
        defaults.set(137, forKey: key)
        try check(inbox.current == first, "preference change keeps current deadline")
        _ = try await inbox.receive("验证码 463718", fromAutomation: true)
        let custom = try require(inbox.current)
        try check(custom.expiresAt == custom.receivedAt.addingTimeInterval(137), "custom copy window")
        defaults.set(90, forKey: key)
        try check(inbox.current == custom, "switching back to a preset keeps custom deadline")
        _ = try await inbox.receive("验证码 561903", fromAutomation: true)
        let next = try require(inbox.current)
        try check(next.id != custom.id && next.expiresAt == next.receivedAt.addingTimeInterval(90), "next copy window")
        let saved = try CodeHistory().load()
        try check(saved == [next, custom, first], "persist preset and custom deadlines")
        try await inbox.clearHistory()
    }

    func require<T>(_ optional: T?) throws -> T {
        guard let optional else { throw Failure(name: "missing fixture") }
        return optional
    }
}
