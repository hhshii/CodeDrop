import Foundation
import OtpXtract

enum OTPParser: Sendable {
    struct Match: Equatable, Sendable {
        let code: String
        let service: String?
        let domain: String?
        let expiresIn: Int?
        let intent: String?
        let confidence: Double
    }

    enum Recognition: Equatable, Sendable {
        case found(Match)
        case uncertain(Escalation, bestGuess: String?, confidence: Double)
        case rejected
    }

    /// CodeDrop defaults to numeric 4-8 digit OTPs and auto-detects plain text vs HTML emails.
    static func options(
        acceptsBareCode: Bool,
        alphanumeric: Bool = false,
        format: InputFormat = .auto
    ) -> Options {
        Options(
            allowBareCode: acceptsBareCode,
            alphanumeric: alphanumeric,
            maxLength: nil,
            format: format
        )
    }

    static func analyze(
        in raw: String,
        acceptsBareCode: Bool = false,
        alphanumeric: Bool = false,
        format: InputFormat = .auto
    ) -> Analysis {
        OTPX.analyze(
            raw,
            options: options(
                acceptsBareCode: acceptsBareCode,
                alphanumeric: alphanumeric,
                format: format
            )
        )
    }

    static func match(from result: ExtractResult, in raw: String) -> Match {
        Match(
            code: result.code,
            service: normalizedService(result.provider, in: raw),
            domain: result.domain,
            expiresIn: result.expiresIn,
            intent: result.intent,
            confidence: result.confidence
        )
    }

    static func recognize(
        in raw: String,
        acceptsBareCode: Bool,
        alphanumeric: Bool = false,
        format: InputFormat = .auto
    ) -> Recognition {
        let analysis = analyze(
            in: raw,
            acceptsBareCode: acceptsBareCode,
            alphanumeric: alphanumeric,
            format: format
        )
        switch analysis.decision {
        case .accept:
            guard let result = analysis.result else { return .rejected }
            return .found(match(from: result, in: raw))
        case .uncertain:
            guard let escalation = analysis.escalation() else { return .rejected }
            return .uncertain(
                escalation,
                bestGuess: analysis.bestGuess,
                confidence: analysis.confidence
            )
        case .reject:
            return .rejected
        }
    }

    static func metadata(
        in raw: String,
        forCode code: String,
        acceptsBareCode: Bool = false,
        alphanumeric: Bool = false,
        format: InputFormat = .auto
    ) -> Match? {
        let analysis = analyze(
            in: raw,
            acceptsBareCode: acceptsBareCode,
            alphanumeric: alphanumeric,
            format: format
        )
        guard let result = analysis.metadata(forCode: code) else { return nil }
        return match(from: result, in: raw)
    }

    static func code(
        in text: String,
        acceptsBareCode: Bool = false,
        alphanumeric: Bool = false,
        format: InputFormat = .auto,
        infer: (Escalation) -> String? = { _ in nil }
    ) -> String? {
        switch recognize(
            in: text,
            acceptsBareCode: acceptsBareCode,
            alphanumeric: alphanumeric,
            format: format
        ) {
        case .found(let match):
            return match.code
        case .uncertain(let escalation, _, _):
            return infer(escalation)
        case .rejected:
            return nil
        }
    }

    static func normalizedService(_ provider: String?, in text: String) -> String? {
        guard let provider else { return nil }
        if provider == "新浪微博" { return "微博" }
        if provider == "新浪",
           text.contains("微博登录") || text.contains("微博登入") || text.contains("微博登錄") {
            return "微博"
        }
        return provider
    }
}
