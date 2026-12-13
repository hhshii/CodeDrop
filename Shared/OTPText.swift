import Foundation

enum OTPText {
    static func normalized(_ text: String) -> String {
        // Avoid rebuilding messages whose scalars are NFC-stable and need no mapping.
        if !needsNormalization(text) { return text }
        var result = ""
        result.reserveCapacity(text.utf8.count)
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x20, 0x09:
                if result.last != " " { result.append(" ") }
            case 0...0x7F, 0x4E00...0x9FFF:
                result.unicodeScalars.append(scalar)
            case 0x061C, 0x200B, 0x200E, 0x200F, 0x202A...0x202E, 0x2060, 0x2066...0x2069, 0xFEFF:
                // Ignore invisible separators and direction marks. Preserve script joiners.
                continue
            case 0xFF0C:
                result.append("、") // A clause break, even between two numbers.
            case 0xFF01...0xFF5E:
                result.unicodeScalars.append(UnicodeScalar(scalar.value - 0xFEE0)!)
            case 0x2010...0x2013, 0x2212:
                result.append("-")
            default:
                // Decimal digits only. Compatibility folding also converts fractions and superscripts.
                if scalar.properties.numericType == .decimal, let digit = scalar.properties.numericValue {
                    result.unicodeScalars.append(UnicodeScalar(48 + Int(digit))!)
                } else if scalar.properties.generalCategory == .spaceSeparator {
                    if result.last != " " { result.append(" ") }
                } else {
                    result.unicodeScalars.append(scalar)
                }
            }
        }
        return result.precomposedStringWithCanonicalMapping.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func needsNormalization(_ text: String) -> Bool {
        var space = true
        for scalar in text.unicodeScalars {
            switch scalar.value {
            case 0x20:
                if space { return true }
                space = true
            case 0x21...0x7E, 0xA1...0xFF, 0x3001...0x301F, 0x4E00...0x9FFF, 0xAC00...0xD7A3:
                space = false
            default:
                return true
            }
        }
        return space
    }

    static func maskedDigits(in text: String) -> String {
        // A UTF-8 byte substitution preserves both the model's UTF-16 offsets and the original spelling.
        var bytes = Array(text.utf8)
        for i in bytes.indices where (48...57).contains(bytes[i]) {
            if isStandaloneDigit(at: i, in: bytes, text: text) { bytes[i] = 48 }
        }
        return String(decoding: bytes, as: UTF8.self)
    }

    // Do not split keycap emoji, combining marks or script-specific grapheme clusters.
    private static func isStandaloneDigit(at i: Int, in bytes: [UInt8], text: String) -> Bool {
        if (i > 0 && bytes[i - 1] >= 0x80) || (i + 1 < bytes.count && bytes[i + 1] >= 0x80) {
            let start = text.utf8.index(text.startIndex, offsetBy: i)
            return String.Index(start, within: text) != nil && text[start].isASCII
        }
        return true
    }

    static func compactCode(_ raw: String) -> String {
        if raw.utf8.allSatisfy({ (48...57).contains($0) }) { return raw }
        return String(raw.filter { $0.isASCII && $0.isNumber })
    }

    // Longest complete token first, so 0012 3456 cannot become two model candidates.
    // A partial match inside a phone number, decimal, date or ID is never eligible.
    private static let token = try! NSRegularExpression(
        pattern: #"(?<![a-z0-9])(?<![0-9][.,،٫٬/\- ])(?:[0-9]{4}[- ][0-9]{4}|[0-9]{3}[- ][0-9]{3}|[0-9]{2}(?: [0-9]{2}){2,3}|[0-9](?: [0-9]){3,7}|[0-9]{4,8})(?![a-z0-9]|[.,،٫٬/\-][0-9]| (?![0-9]{1,3} *(?:分钟|分鐘|分内|秒|minutes?\b|mins?\b|seconds?\b))[0-9])"#,
        options: .caseInsensitive
    )

    // Scan ordinary digit runs without bridging the entire SMS to UTF-16. Defer
    // separated digits and unfamiliar Unicode boundaries to the complete pattern.
    private static func simpleCandidates(_ bytes: UnsafeBufferPointer<UInt8>, in text: String) -> [Range<String.Index>]? {
        var result: [Range<String.Index>] = []
        var i = 0
        while i < bytes.count {
            guard (48...57).contains(bytes[i]) else { i += 1; continue }
            let start = i
            repeat { i += 1 } while i < bytes.count && (48...57).contains(bytes[i])
            if start >= 2 && (48...57).contains(bytes[start - 2]) { return nil }
            guard (4...8).contains(i - start) else { continue }
            let before = start > 0 ? bytes[start - 1] : 0
            let after = i < bytes.count ? bytes[i] : 0
            if isASCIILetter(before) || isASCIILetter(after) { continue }
            let lower = text.utf8.index(text.startIndex, offsetBy: start)
            let upper = text.utf8.index(lower, offsetBy: i - start)
            if before >= 0x80 {
                let previous = text.unicodeScalars.index(before: lower)
                if !isSimpleBoundary(text.unicodeScalars[previous]) { return nil }
            }
            if after >= 0x80 && !isSimpleBoundary(text.unicodeScalars[upper]) { return nil }
            result.append(lower..<upper)
        }
        return result
    }

    private static func isASCIILetter(_ byte: UInt8) -> Bool {
        (65...90).contains(byte) || (97...122).contains(byte)
    }

    private static func isSimpleBoundary(_ scalar: UnicodeScalar) -> Bool {
        switch scalar.value {
        case 0x3001...0x301F, 0x4E00...0x9FFF, 0xAC00...0xD7A3: return true
        default: return false
        }
    }

    static func candidates(in text: String) -> [Range<String.Index>] {
        let simple = text.utf8.withContiguousStorageIfAvailable { simpleCandidates($0, in: text) }
        if case .some(.some(let ranges)) = simple { return ranges }
        return token.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }
}
