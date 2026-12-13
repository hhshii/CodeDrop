import Foundation
import SwiftUI

// This executable has its own bundle and container. All messages are synthetic.
@main
struct ReceiveBenchmark: App {
    var body: some Scene {
        WindowGroup { Text("CodeDrop receive benchmark").task { await run() } }
    }

    struct Failure: Error { let reason: String }

    struct Message {
        let body: String
        let code: String
        let service: String

        init(index: Int) {
            let value = String(format: "%06d", 841 + 911 * index)
            code = value
            switch index % 8 {
            case 0:
                body = "【青松银行】订单号 651843，认证码 \(value)，请勿泄露。"
                service = "青松银行"
            case 1:
                body = "Your Blue Garden sign-in code is \(value.prefix(3))‑\(value.suffix(3))."
                service = "Blue Garden"
            case 2:
                body = "\(value)为您的微信登录验证码，请勿泄露。"
                service = "微信"
            case 3:
                body = "Votre code de vérification Airbnb est \(value)."
                service = "Airbnb"
            case 4:
                body = "【Amazon】認証コード：\(value)。"
                service = "Amazon"
            case 5:
                body = "आपका Flipkart सत्यापन कोड \(value) है।"
                service = "Flipkart"
            case 6:
                body = "Your verification code is \(value).\n@accounts.google.com #\(value)"
                service = "Google"
            default:
                body = "[Nova] رمز التحقق الخاص بك هو \(value)"
                service = "Nova"
            }
        }
    }

    struct Sample: Codable {
        let first: UInt64
        let fresh: [UInt64]
        let duplicate: [UInt64]
        let notified: Int
        let saved: Int
    }

    @MainActor
    func measure() async throws -> Sample {
        let inbox = CodeInbox.shared
        let storage = CodeHistory()
        let warmup = 8
        let messages = (0..<(warmup + 16)).map { Message(index: $0) }
        // Reset storage before the first receive but leave inbox history unloaded.
        try storage.save([])
        var first: UInt64 = 0
        var fresh = [UInt64]()
        var duplicate = [UInt64]()
        var notified = 0
        var records = [CapturedCode]()
        for (index, message) in messages.enumerated() {
            let start = DispatchTime.now().uptimeNanoseconds
            let displayed = try await inbox.receive(message.body, fromAutomation: true)
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            guard let entry = inbox.current,
                  inbox.history.count == index + 1, entry.value == message.code,
                  entry.service == message.service, entry.source == .shortcut else {
                throw Failure(reason: "unexpected result at index \(index)")
            }
            records.append(entry)
            if index == 0 { first = elapsed }
            guard index >= warmup else { continue }
            if displayed { notified += 1 }
            fresh.append(elapsed)

            let again = DispatchTime.now().uptimeNanoseconds
            _ = try await inbox.receive(message.body, fromAutomation: true)
            duplicate.append(DispatchTime.now().uptimeNanoseconds - again)
            guard inbox.current == entry, inbox.history.count == index + 1 else {
                throw Failure(reason: "duplicate created a second record at index \(index)")
            }
        }
        let saved = try storage.load()
        guard saved.elementsEqual(records.reversed()), saved == inbox.history else {
            throw Failure(reason: "persisted history mismatch")
        }
        return Sample(first: first, fresh: fresh, duplicate: duplicate, notified: notified, saved: saved.count)
    }

    @MainActor
    func run() async {
        let file = URL.documentsDirectory.appending(path: "round-\(CommandLine.arguments.last!).json")
        let result: Data
        do { result = try JSONEncoder().encode(await measure()) }
        catch { result = Data("FAIL \(error)".utf8) }
        try? result.write(to: file, options: .atomic)
    }
}
