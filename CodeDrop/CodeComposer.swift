import Foundation
import Observation
import UIKit

/// The inline editor and the system paste button share one pending operation.
/// A failed clipboard write can be retried without issuing a second receipt.
@MainActor @Observable
final class CodeComposer {
    enum Operation { case paste, recognize, copy }
    struct Candidate: Equatable {
        let value: String
        let service: String?
    }

    var text = "" {
        didSet {
            guard oldValue != text else { return }
            savedID = nil
            issue = nil
            let input = trimmed
            if !input.isEmpty,
               case .found(let value, let service) = OTPParser.recognize(in: input, acceptsBareCode: true) {
                candidate = Candidate(value: value, service: service)
            } else { candidate = nil }
        }
    }
    private(set) var candidate: Candidate?
    private(set) var savedID: String?
    private(set) var operation: Operation?
    private(set) var issue: LocalizedStringResource?
    private var lastPaste: (id: String, fingerprint: Int)?

    var trimmed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    var isBusy: Bool { operation != nil }
    var hasDraft: Bool { !text.isEmpty || issue != nil }

    func reset() {
        text = ""
        savedID = nil
        issue = nil
    }

    func read(_ provider: NSItemProvider?, completion: @escaping @MainActor (String) -> Void) {
        guard !isBusy else { return }
        guard let provider, provider.canLoadObject(ofClass: NSString.self) else {
            issue = "请只粘贴一条短信。"
            return
        }
        operation = .paste
        _ = provider.loadObject(ofClass: String.self) { [weak self] value, _ in
            Task { @MainActor in
                guard let self else { return }
                self.operation = nil
                guard let value, !value.isEmpty else {
                    self.issue = "无法粘贴，请重新复制短信。"
                    return
                }
                completion(value)
            }
        }
    }

    func duplicate(_ input: String, in entries: [CapturedCode], selectedID: String?) -> CapturedCode? {
        let message = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let fingerprint = message.hashValue
        func matches(_ code: CapturedCode) -> Bool {
            code.isActive && (code.value == message ||
                (lastPaste?.id == code.id && lastPaste?.fingerprint == fingerprint))
        }
        return entries.first { $0.id == selectedID && matches($0) } ?? entries.first { matches($0) }
    }

    func submit(to inbox: CodeInbox, copy: Bool, pasted: String? = nil) async -> Bool {
        guard !isBusy else { return false }
        let input = pasted?.trimmingCharacters(in: .whitespacesAndNewlines) ?? trimmed
        guard !input.isEmpty else {
            issue = "请粘贴一条短信，或输入 4 至 8 位数字。"
            return false
        }
        operation = copy ? .copy : .recognize
        defer { operation = nil }
        issue = nil
        do {
            let retryID = pasted == nil ? savedID : nil
            let id = retryID ?? UUID().uuidString
            if retryID == nil {
                _ = try await inbox.receive(input, fromAutomation: false, id: id)
                if pasted != nil { lastPaste = (id, input.hashValue) }
                savedID = id
            }
            guard inbox.current?.id == id else { throw CodeDropError.unavailableCode }
            if copy { try await inbox.copy(id: id) }
            reset()
            return true
        } catch {
            if let pasted { text = pasted }
            if case CodeDropError.unrecognizedCode = error {
                issue = "没有找到唯一的验证码。请保留一条短信，或输入 4 至 8 位数字。"
            } else if case CodeDropError.unavailableCode = error {
                issue = "这条验证码已失效，请输入新的短信。"
            } else if savedID != nil {
                issue = "已保存，复制未完成。请重试复制。"
            } else {
                issue = (error as? CodeDropError)?.localizedStringResource ?? "识别失败，请稍后重试。"
            }
            return false
        }
    }
}
