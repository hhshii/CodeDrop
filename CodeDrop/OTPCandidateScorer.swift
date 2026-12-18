import Foundation

enum OTPScoreDecision: Equatable, Sendable {
    case accept(String, confidence: Float)
    case grayZone(best: String?, confidence: Float)
    case reject
}

enum OTPCandidateScorer: Sendable {
    private static let sameClauseMaxBytes = 64
    private static let crossClauseMaxBytes = 128

    private static let copulaLiterals: Set<String> = [
        "is", "was", "is your", "is the",
        "est", "ist", "lautet", "es", "é", "è", "là",
        "adalah", "ialah", "to", "je", "este", "är", "on",
        "είναι", "คือ", "هو", "است", "है", "הוא",
        "为", "為", "是", "为您的", "為您的", "是您的",
        "は", "는", "은",
    ]

    private static let alternativeTokens: Set<String> = [
        "or", "and", "ou", "o", "oder", "или", "أو", "یا", "หรือ",
        "或", "或者", "二选一", "和", "与", "與", "及", "/",
    ]

    private struct CandidateUTF8 {
        let startUTF8: Int
        let endUTF8: Int
        let compact: String
        let isGrouped: Bool
    }

    static func code(in normalized: String) -> String? {
        if case .accept(let code, _) = evaluate(in: normalized) {
            return code
        }
        return nil
    }

    static func evaluate(
        in normalized: String,
        candidates: [Range<String.Index>]? = nil,
        hits: [OTPLexiconHit]? = nil
    ) -> OTPScoreDecision {
        let ranges = candidates ?? OTPText.candidates(in: normalized)
        guard !ranges.isEmpty else { return .reject }
        let lexiconHits = hits ?? OTPLexiconAutomaton.scan(normalized)

        if let decision = normalized.utf8.withContiguousStorageIfAvailable({ bytes in
            evaluate(bytes: bytes, text: normalized, ranges: ranges, hits: lexiconHits)
        }) {
            return decision
        }
        let copy = Array(normalized.utf8)
        return copy.withUnsafeBufferPointer { bytes in
            evaluate(bytes: bytes, text: normalized, ranges: ranges, hits: lexiconHits)
        }
    }

    /// Diagnostic helper for testing parity with Python feature extraction.
    static func scoredCandidates(
        in normalized: String,
        candidates: [Range<String.Index>]? = nil,
        hits: [OTPLexiconHit]? = nil
    ) -> [(code: String, features: [Float], probability: Float)] {
        let ranges = candidates ?? OTPText.candidates(in: normalized)
        guard !ranges.isEmpty else { return [] }
        let lexiconHits = hits ?? OTPLexiconAutomaton.scan(normalized)

        if let result = normalized.utf8.withContiguousStorageIfAvailable({ bytes in
            scoredCandidates(bytes: bytes, text: normalized, ranges: ranges, hits: lexiconHits)
        }) {
            return result
        }
        let copy = Array(normalized.utf8)
        return copy.withUnsafeBufferPointer { bytes in
            scoredCandidates(bytes: bytes, text: normalized, ranges: ranges, hits: lexiconHits)
        }
    }

    private static func makeCandidatesUTF8(
        in text: String,
        ranges: [Range<String.Index>]
    ) -> [CandidateUTF8] {
        var result: [CandidateUTF8] = []
        result.reserveCapacity(ranges.count)
        let startIdx = text.startIndex
        for range in ranges {
            let startUTF8 = text.utf8.distance(from: startIdx, to: range.lowerBound)
            let endUTF8 = text.utf8.distance(from: startIdx, to: range.upperBound)
            let raw = String(text[range])
            let compact = OTPText.compactCode(raw)
            let isGrouped = raw.utf8.contains(0x20) || raw.utf8.contains(0x2D)
            result.append(
                CandidateUTF8(
                    startUTF8: startUTF8,
                    endUTF8: endUTF8,
                    compact: compact,
                    isGrouped: isGrouped
                )
            )
        }
        return result
    }

    private static func evaluate(
        bytes: UnsafeBufferPointer<UInt8>,
        text: String,
        ranges: [Range<String.Index>],
        hits: [OTPLexiconHit]
    ) -> OTPScoreDecision {
        let candidates = makeCandidatesUTF8(in: text, ranges: ranges)
        let candCount = candidates.count
        var valueCounts: [String: Int] = [:]
        valueCounts.reserveCapacity(candCount)
        for c in candidates {
            valueCounts[c.compact, default: 0] += 1
        }

        var bestByCode: [String: (prob: Float, isAlt: Bool)] = [:]
        bestByCode.reserveCapacity(candCount)

        withUnsafeTemporaryAllocation(of: Float.self, capacity: OTPGBDTModel.featureCount) { rawBuf in
            for idx in 0..<candCount {
                extractFeatures(
                    into: rawBuf,
                    bytes: bytes,
                    candidates: candidates,
                    index: idx,
                    valueCounts: valueCounts,
                    hits: hits
                )
                let isHardRef = rawBuf[33] > 0.5 || rawBuf[21] >= 0.75
                let prob: Float = isHardRef ? 0.0 : OTPGBDTModel.probability(UnsafeBufferPointer(rawBuf))
                let isAlt = rawBuf[32] > 0.5
                let code = candidates[idx].compact
                if let prev = bestByCode[code] {
                    bestByCode[code] = (max(prev.prob, prob), prev.isAlt || isAlt)
                } else {
                    bestByCode[code] = (prob, isAlt)
                }
            }
        }

        guard !bestByCode.isEmpty else { return .reject }
        var ranked: [(code: String, prob: Float, isAlt: Bool)] = bestByCode.map {
            ($0.key, $0.value.prob, $0.value.isAlt)
        }
        ranked.sort { $0.prob > $1.prob }

        let best = ranked[0]
        let secondProb: Float = ranked.count > 1 ? ranked[1].prob : 0.0
        let margin: Float = best.prob - secondProb

        if best.isAlt {
            return .reject
        }

        if best.prob >= OTPGBDTModel.acceptThreshold {
            if ranked.count == 1 || margin >= OTPGBDTModel.minMargin {
                return .accept(best.code, confidence: best.prob)
            }
            if secondProb >= OTPGBDTModel.acceptThreshold {
                return .reject
            }
            return .grayZone(best: best.code, confidence: best.prob)
        }

        if best.prob >= OTPGBDTModel.grayZoneFloor {
            if ranked.count > 1 && margin < OTPGBDTModel.minMargin * 0.5 {
                return .grayZone(best: nil, confidence: best.prob)
            }
            return .grayZone(best: best.code, confidence: best.prob)
        }

        return .reject
    }

    private static func scoredCandidates(
        bytes: UnsafeBufferPointer<UInt8>,
        text: String,
        ranges: [Range<String.Index>],
        hits: [OTPLexiconHit]
    ) -> [(code: String, features: [Float], probability: Float)] {
        let candidates = makeCandidatesUTF8(in: text, ranges: ranges)
        var valueCounts: [String: Int] = [:]
        valueCounts.reserveCapacity(candidates.count)
        for c in candidates {
            valueCounts[c.compact, default: 0] += 1
        }
        var output: [(code: String, features: [Float], probability: Float)] = []
        output.reserveCapacity(candidates.count)
        withUnsafeTemporaryAllocation(of: Float.self, capacity: OTPGBDTModel.featureCount) { rawBuf in
            for idx in 0..<candidates.count {
                extractFeatures(
                    into: rawBuf,
                    bytes: bytes,
                    candidates: candidates,
                    index: idx,
                    valueCounts: valueCounts,
                    hits: hits
                )
                let prob = OTPGBDTModel.probability(UnsafeBufferPointer(rawBuf))
                output.append((candidates[idx].compact, Array(rawBuf), prob))
            }
        }
        return output
    }

    // ---- Feature Extraction (1:1 mirror of Training/train_gbdt.py) ----

    @inline(__always)
    private static func proximity(_ byteDist: Int, divisor: Float) -> Float {
        let t1: Float = Float(byteDist) / divisor
        let t2: Float = Float(1.0) + t1
        return Float(1.0) / t2
    }

    private static func extractFeatures(
        into feats: UnsafeMutableBufferPointer<Float>,
        bytes: UnsafeBufferPointer<UInt8>,
        candidates: [CandidateUTF8],
        index idx: Int,
        valueCounts: [String: Int],
        hits: [OTPLexiconHit]
    ) {
        for i in 0..<OTPGBDTModel.featureCount {
            feats[i] = 0.0
        }

        let totalUTF8 = bytes.count
        let candCount = candidates.count
        let cand = candidates[idx]
        let prevBound = idx > 0 ? candidates[idx - 1].endUTF8 : 0
        let nextBound = idx + 1 < candCount ? candidates[idx + 1].startUTF8 : totalUTF8

        // Group A: Candidate intrinsics (0..5)
        let digitLen = cand.compact.utf8.count
        feats[0] = Float(digitLen)
        feats[1] = digitLen == 6 ? 1.0 : 0.0
        feats[2] = cand.isGrouped ? 1.0 : 0.0
        feats[3] = Float(min(candCount, 8))
        feats[4] = (valueCounts[cand.compact] ?? 0) > 1 ? 1.0 : 0.0
        feats[5] = Float(cand.startUTF8) / Float(max(1, totalUTF8))

        // Clause and cross-clause UTF-8 boundaries
        let leftClauseStart = computeLeftClauseStart(bytes, prevBound: prevBound, candStart: cand.startUTF8)
        let rightClauseEnd = computeRightClauseEnd(bytes, candEnd: cand.endUTF8, nextBound: nextBound)
        let crossLeftStart = computeCrossLeftStart(bytes, prevBound: prevBound, candStart: cand.startUTF8)
        let crossRightEnd = computeCrossRightEnd(bytes, candEnd: cand.endUTF8, nextBound: nextBound)

        // Blocker scan inside same-clause gaps
        var maxLeftBlockerEnd = -1
        var minRightBlockerEnd = totalUTF8 + 1
        var hasCrossLeftPassive = false

        for h in hits {
            if h.startUTF8 >= leftClauseStart && h.endUTF8 <= cand.startUTF8 {
                switch h.category {
                case .refBefore, .destination, .otherPurpose, .distraction:
                    if h.endUTF8 > maxLeftBlockerEnd {
                        maxLeftBlockerEnd = h.endUTF8
                    }
                default:
                    break
                }
            } else if h.startUTF8 >= cand.endUTF8 && h.endUTF8 <= rightClauseEnd {
                switch h.category {
                case .secrecy, .distraction, .refAfter, .otherPurpose, .destination:
                    if h.endUTF8 < minRightBlockerEnd {
                        minRightBlockerEnd = h.endUTF8
                    }
                default:
                    break
                }
            } else if h.startUTF8 >= crossLeftStart && h.endUTF8 <= leftClauseStart {
                if h.category == .passiveStatus {
                    hasCrossLeftPassive = true
                }
            }
        }

        var hasImmSep = false

        // Group B (6..23) and Group C (24..29)
        for h in hits {
            if h.startUTF8 >= leftClauseStart && h.endUTF8 <= cand.startUTF8 {
                let dist = cand.startUTF8 - h.endUTF8
                let score = proximity(dist, divisor: 24.0)
                switch h.category {
                case .strongLabel:
                    if h.endUTF8 > maxLeftBlockerEnd {
                        if score > feats[6] { feats[6] = score }
                        if !hasImmSep && isImmediateConnector(bytes, start: h.endUTF8, end: cand.startUTF8) {
                            hasImmSep = true
                        }
                    }
                case .shortLabel:
                    if h.endUTF8 > maxLeftBlockerEnd {
                        if score > feats[8] { feats[8] = score }
                        if !hasImmSep && isImmediateConnector(bytes, start: h.endUTF8, end: cand.startUTF8) {
                            hasImmSep = true
                        }
                    }
                case .authPurpose:
                    if h.endUTF8 > maxLeftBlockerEnd && score > feats[10] {
                        feats[10] = score
                    }
                case .inputAction:
                    if score > feats[12] { feats[12] = score }
                case .expiry:
                    if score > feats[14] { feats[14] = score }
                case .secrecy:
                    if score > feats[16] { feats[16] = score }
                case .refBefore:
                    if score > feats[18] { feats[18] = score }
                case .otherPurpose:
                    if score > feats[20] { feats[20] = score }
                case .destination:
                    if score > feats[21] { feats[21] = score }
                case .passiveStatus:
                    if score > feats[22] { feats[22] = score }
                case .distraction:
                    if score > feats[23] { feats[23] = score }
                case .refAfter:
                    break
                }
            } else if h.startUTF8 >= cand.endUTF8 && h.endUTF8 <= rightClauseEnd {
                let dist = h.startUTF8 - cand.endUTF8
                let score = proximity(dist, divisor: 24.0)
                switch h.category {
                case .strongLabel:
                    if h.startUTF8 < minRightBlockerEnd && score > feats[7] {
                        feats[7] = score
                    }
                case .shortLabel:
                    if h.startUTF8 < minRightBlockerEnd && score > feats[9] {
                        feats[9] = score
                    }
                case .authPurpose:
                    if h.startUTF8 < minRightBlockerEnd && score > feats[11] {
                        feats[11] = score
                    }
                case .inputAction:
                    if score > feats[13] { feats[13] = score }
                case .expiry:
                    if score > feats[15] { feats[15] = score }
                case .secrecy:
                    if score > feats[17] { feats[17] = score }
                case .refAfter:
                    if score > feats[19] { feats[19] = score }
                case .otherPurpose:
                    if score > feats[20] { feats[20] = score }
                case .passiveStatus:
                    if score > feats[22] { feats[22] = score }
                case .distraction:
                    if score > feats[23] { feats[23] = score }
                case .refBefore, .destination:
                    break
                }
            } else if h.startUTF8 >= crossLeftStart && h.endUTF8 <= leftClauseStart {
                let dist = cand.startUTF8 - h.endUTF8
                let score = proximity(dist, divisor: 48.0)
                switch h.category {
                case .strongLabel:
                    if score > feats[24] { feats[24] = score }
                case .authPurpose:
                    if !hasCrossLeftPassive && score > feats[25] { feats[25] = score }
                case .expiry:
                    if score > feats[26] { feats[26] = score }
                case .secrecy:
                    if score > feats[27] { feats[27] = score }
                case .passiveStatus:
                    if score > feats[28] { feats[28] = score }
                case .otherPurpose:
                    if score > feats[29] { feats[29] = score }
                default:
                    break
                }
            } else if h.startUTF8 >= rightClauseEnd && h.endUTF8 <= crossRightEnd {
                let dist = h.startUTF8 - cand.endUTF8
                let score = proximity(dist, divisor: 48.0)
                switch h.category {
                case .strongLabel:
                    if score > feats[24] { feats[24] = score }
                case .authPurpose:
                    if score > feats[25] { feats[25] = score }
                case .expiry:
                    if score > feats[26] { feats[26] = score }
                case .secrecy:
                    if score > feats[27] { feats[27] = score }
                case .passiveStatus:
                    if score > feats[28] { feats[28] = score }
                case .otherPurpose:
                    if score > feats[29] { feats[29] = score }
                default:
                    break
                }
            }
        }

        // Group D: Structural & relational signals (30..33)
        feats[30] = hasBracketedLabelRight(bytes, candEnd: cand.endUTF8, nextBound: nextBound, hits: hits) ? 1.0 : 0.0
        feats[31] = hasImmSep ? 1.0 : 0.0

        var isAlt = false
        if idx > 0 && candidates[idx - 1].compact != cand.compact {
            if isAlternativeBetween(bytes, start: candidates[idx - 1].endUTF8, end: cand.startUTF8) {
                isAlt = true
            }
        }
        if !isAlt && idx + 1 < candCount && candidates[idx + 1].compact != cand.compact {
            if isAlternativeBetween(bytes, start: cand.endUTF8, end: candidates[idx + 1].startUTF8) {
                isAlt = true
            }
        }
        feats[32] = isAlt ? 1.0 : 0.0
        feats[33] = isInURL(bytes, candStart: cand.startUTF8) ? 1.0 : 0.0
    }

    // ---- UTF-8 Byte Helpers ----

    @inline(__always)
    private static func isASCIIWS(_ b: UInt8) -> Bool {
        b == 0x20 || b == 0x09 || b == 0x0D || b == 0x0A
    }

    @inline(__always)
    private static func utf8CharStep(_ b: UInt8) -> Int {
        if b < 0x80 { return 1 }
        if (b & 0xE0) == 0xC0 { return 2 }
        if (b & 0xF0) == 0xE0 { return 3 }
        if (b & 0xF8) == 0xF0 { return 4 }
        return 1
    }

    @inline(__always)
    private static func alignUTF8Forward(_ bytes: UnsafeBufferPointer<UInt8>, pos: Int, limit: Int) -> Int {
        var p = pos
        while p < limit && (bytes[p] & 0xC0) == 0x80 {
            p += 1
        }
        return p
    }

    private static func pureSepLength(_ bytes: UnsafeBufferPointer<UInt8>, at pos: Int, limit: Int) -> Int {
        let b = bytes[pos]
        switch b {
        case 0x20, 0x09, 0x28, 0x5B, 0x22, 0x27, 0x23, 0x3D, 0x2D:
            return 1
        case 0xE2:
            if pos + 2 < limit && bytes[pos + 1] == 0x80 && bytes[pos + 2] == 0x94 {
                return 3
            }
        case 0xE3:
            if pos + 2 < limit && bytes[pos + 1] == 0x80 {
                let b2 = bytes[pos + 2]
                if b2 == 0x90 || b2 == 0x8C || b2 == 0x8E {
                    return 3
                }
            }
        default:
            break
        }
        return 0
    }

    private static func allPureSep(_ bytes: UnsafeBufferPointer<UInt8>, start: Int, end: Int) -> Bool {
        var p = start
        while p < end {
            let step = pureSepLength(bytes, at: p, limit: end)
            if step == 0 { return false }
            p += step
        }
        return true
    }

    /// Returns (byteLen, kind): 0 = none, 1 = hard delimiter, 2 = colon, 3 = newline
    private static func clauseDelimAt(_ bytes: UnsafeBufferPointer<UInt8>, pos: Int) -> (Int, Int) {
        let n = bytes.count
        let b = bytes[pos]
        if b < 0x80 {
            switch b {
            case 0x2C, 0x3B, 0x21, 0x3F, 0x0D:
                return (1, 1)
            case 0x0A:
                return (1, 3)
            case 0x3A:
                return (1, 2)
            case 0x2E:
                if pos + 1 >= n { return (1, 1) }
                let nxt = bytes[pos + 1]
                switch nxt {
                case 0x20, 0x09, 0x0D, 0x0A, 0x29, 0x5D, 0x22, 0x27:
                    return (1, 1)
                case 0xE3:
                    if pos + 3 < n && bytes[pos + 2] == 0x80 {
                        let b3 = bytes[pos + 3]
                        if b3 == 0x91 || b3 == 0x8D || b3 == 0x8F {
                            return (1, 1)
                        }
                    }
                default:
                    break
                }
            default:
                break
            }
            return (0, 0)
        }
        if pos + 2 < n {
            let b1 = bytes[pos + 1]
            let b2 = bytes[pos + 2]
            if b == 0xE3 && b1 == 0x80 && (b2 == 0x81 || b2 == 0x82) {
                return (3, 1)
            }
            if b == 0xEF && b1 == 0xBC {
                if b2 == 0x8C || b2 == 0x9B || b2 == 0x81 || b2 == 0x9F {
                    return (3, 1)
                }
                if b2 == 0x9A {
                    return (3, 2)
                }
            }
            if b == 0xE0 && b1 == 0xA5 && b2 == 0xA4 {
                return (3, 1)
            }
        }
        return (0, 0)
    }

    private static func computeLeftClauseStart(
        _ bytes: UnsafeBufferPointer<UInt8>,
        prevBound: Int,
        candStart: Int
    ) -> Int {
        let rawMin = max(prevBound, candStart - sameClauseMaxBytes)
        let minLeft = alignUTF8Forward(bytes, pos: rawMin, limit: candStart)
        var clauseStart = minLeft
        var p = minLeft
        while p < candStart {
            let (dlen, kind) = clauseDelimAt(bytes, pos: p)
            if kind == 1 {
                clauseStart = p + dlen
                p += dlen
                continue
            }
            if kind == 2 {
                if !allPureSep(bytes, start: p + dlen, end: candStart) {
                    clauseStart = p + dlen
                }
                p += dlen
                continue
            }
            if kind == 3 {
                let prevIsNL = p > minLeft && (bytes[p - 1] == 0x0A || bytes[p - 1] == 0x0D)
                if prevIsNL || !allPureSep(bytes, start: p + dlen, end: candStart) {
                    clauseStart = p + dlen
                }
                p += dlen
                continue
            }
            p += utf8CharStep(bytes[p])
        }
        return clauseStart
    }

    private static func computeRightClauseEnd(
        _ bytes: UnsafeBufferPointer<UInt8>,
        candEnd: Int,
        nextBound: Int
    ) -> Int {
        let maxRight = min(nextBound, candEnd + sameClauseMaxBytes)
        var p = candEnd
        while p < maxRight {
            let (_, kind) = clauseDelimAt(bytes, pos: p)
            if kind != 0 {
                return p
            }
            let step = utf8CharStep(bytes[p])
            if p + step > maxRight {
                return p
            }
            p += step
        }
        return maxRight
    }

    private static func computeCrossLeftStart(
        _ bytes: UnsafeBufferPointer<UInt8>,
        prevBound: Int,
        candStart: Int
    ) -> Int {
        let rawMin = max(prevBound, candStart - crossClauseMaxBytes)
        let minLeft = alignUTF8Forward(bytes, pos: rawMin, limit: candStart)
        var crossStart = minLeft
        var p = minLeft
        while p < candStart {
            if bytes[p] == 0x0A {
                var q = p + 1
                while q < candStart && (bytes[q] == 0x20 || bytes[q] == 0x09 || bytes[q] == 0x0D) {
                    q += 1
                }
                if q < candStart && bytes[q] == 0x0A {
                    crossStart = q + 1
                    p = q + 1
                    continue
                }
            }
            p += 1
        }
        return crossStart
    }

    private static func computeCrossRightEnd(
        _ bytes: UnsafeBufferPointer<UInt8>,
        candEnd: Int,
        nextBound: Int
    ) -> Int {
        let maxRight = min(nextBound, candEnd + crossClauseMaxBytes)
        var p = candEnd
        while p < maxRight {
            if bytes[p] == 0x0A {
                var q = p + 1
                while q < maxRight && (bytes[q] == 0x20 || bytes[q] == 0x09 || bytes[q] == 0x0D) {
                    q += 1
                }
                if q < maxRight && bytes[q] == 0x0A {
                    return p
                }
            }
            p += 1
        }
        return maxRight
    }

    private static func hasBracketedLabelRight(
        _ bytes: UnsafeBufferPointer<UInt8>,
        candEnd: Int,
        nextBound: Int,
        hits: [OTPLexiconHit]
    ) -> Bool {
        var p = candEnd
        while p < nextBound && (bytes[p] == 0x20 || bytes[p] == 0x09) {
            p += 1
        }
        guard p < nextBound else { return false }

        let innerStart: Int
        var closeASCII: UInt8 = 0
        var closeUTF8B2: UInt8 = 0
        if bytes[p] == 0x28 { // (
            innerStart = p + 1
            closeASCII = 0x29 // )
        } else if bytes[p] == 0x5B { // [
            innerStart = p + 1
            closeASCII = 0x5D // ]
        } else if bytes[p] == 0xE3 && p + 2 < nextBound && bytes[p + 1] == 0x80 && bytes[p + 2] == 0x90 { // 【
            innerStart = p + 3
            closeUTF8B2 = 0x91 // 】
        } else {
            return false
        }

        let limit = min(nextBound, innerStart + 64)
        var q = innerStart
        var innerEnd = -1
        while q < limit {
            if closeASCII != 0 {
                if bytes[q] == closeASCII {
                    innerEnd = q
                    break
                }
            } else {
                if bytes[q] == 0xE3 && q + 2 < limit && bytes[q + 1] == 0x80 && bytes[q + 2] == closeUTF8B2 {
                    innerEnd = q
                    break
                }
            }
            let (_, kind) = clauseDelimAt(bytes, pos: q)
            if kind != 0 {
                return false
            }
            q += utf8CharStep(bytes[q])
        }

        guard innerEnd > innerStart else { return false }

        var hasStrongNearEnd = false
        for h in hits {
            if h.startUTF8 < innerStart || h.endUTF8 > innerEnd { continue }
            switch h.category {
            case .secrecy, .distraction, .otherPurpose, .refAfter, .destination, .passiveStatus:
                return false
            case .strongLabel:
                if innerEnd - h.endUTF8 <= 6 {
                    hasStrongNearEnd = true
                }
            default:
                break
            }
        }
        return hasStrongNearEnd
    }

    private static func isImmediateConnector(
        _ bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int
    ) -> Bool {
        var s = start
        var e = end
        trimLeft: while s < e {
            let b = bytes[s]
            switch b {
            case 0x20, 0x09, 0x0D, 0x0A, 0x3A, 0x3D, 0x2D, 0x23, 0x28, 0x5B, 0x22, 0x27:
                s += 1
            case 0xEF where s + 2 < e && bytes[s + 1] == 0xBC && bytes[s + 2] == 0x9A:
                s += 3
            case 0xE2 where s + 2 < e && bytes[s + 1] == 0x80 && bytes[s + 2] == 0x94:
                s += 3
            case 0xE3 where s + 2 < e && bytes[s + 1] == 0x80
                && (bytes[s + 2] == 0x90 || bytes[s + 2] == 0x8C || bytes[s + 2] == 0x8E):
                s += 3
            default:
                break trimLeft
            }
        }
        trimRight: while e > s {
            let b = bytes[e - 1]
            switch b {
            case 0x20, 0x09, 0x0D, 0x0A, 0x3A, 0x3D, 0x2D, 0x23, 0x28, 0x5B, 0x22, 0x27:
                e -= 1
            case 0x9A where e - 3 >= s && bytes[e - 3] == 0xEF && bytes[e - 2] == 0xBC:
                e -= 3
            case 0x94 where e - 3 >= s && bytes[e - 3] == 0xE2 && bytes[e - 2] == 0x80:
                e -= 3
            case 0x90, 0x8C, 0x8E:
                if e - 3 >= s && bytes[e - 3] == 0xE3 && bytes[e - 2] == 0x80 {
                    e -= 3
                } else {
                    break trimRight
                }
            default:
                break trimRight
            }
        }

        if s >= e { return true }
        let len = e - s
        if len > 12 { return false }

        var lower = [UInt8](repeating: 0, count: len)
        for i in 0..<len {
            let b = bytes[s + i]
            lower[i] = (b >= 65 && b <= 90) ? (b &+ 32) : b
        }
        return copulaLiterals.contains(String(decoding: lower, as: UTF8.self))
    }

    private static func isAlternativeBetween(
        _ bytes: UnsafeBufferPointer<UInt8>,
        start: Int,
        end: Int
    ) -> Bool {
        guard start < end, end - start <= 24 else { return false }
        var s = start
        var e = end
        while s < e && isASCIIWS(bytes[s]) { s += 1 }
        while e > s && isASCIIWS(bytes[e - 1]) { e -= 1 }
        guard s < e, e - s <= 16 else { return false }

        let len = e - s
        var lower = [UInt8](repeating: 0, count: len)
        for i in 0..<len {
            let b = bytes[s + i]
            lower[i] = (b >= 65 && b <= 90) ? (b &+ 32) : b
        }
        return alternativeTokens.contains(String(decoding: lower, as: UTF8.self))
    }

    private static func containsASCIISubsequence(_ haystack: UnsafeBufferPointer<UInt8>, _ needle: StaticString) -> Bool {
        let nLen = needle.utf8CodeUnitCount
        guard haystack.count >= nLen else { return false }
        let nPtr = needle.utf8Start
        let limit = haystack.count - nLen
        for i in 0...limit {
            var matched = true
            for j in 0..<nLen {
                if haystack[i + j] != nPtr[j] {
                    matched = false
                    break
                }
            }
            if matched { return true }
        }
        return false
    }

    private static func isInURL(_ bytes: UnsafeBufferPointer<UInt8>, candStart: Int) -> Bool {
        guard candStart > 0 else { return false }
        let minPos = max(0, candStart - 80)
        var p = candStart
        while p > minPos {
            let b = bytes[p - 1]
            switch b {
            case 0x20, 0x09, 0x0D, 0x0A, 0x3C, 0x3E, 0x28, 0x29, 0x5B, 0x5D, 0x22, 0x27:
                break
            default:
                p -= 1
                continue
            }
            break
        }
        let len = candStart - p
        guard len > 0 else { return false }

        return withUnsafeTemporaryAllocation(of: UInt8.self, capacity: len) { tok in
            var hasDot = false
            for i in 0..<len {
                let b = bytes[p + i]
                if b == 0x2E { hasDot = true }
                tok[i] = (b >= 65 && b <= 90) ? (b &+ 32) : b
            }
            let buf = UnsafeBufferPointer(tok)
            if containsASCIISubsequence(buf, "http://")
                || containsASCIISubsequence(buf, "https://")
                || containsASCIISubsequence(buf, "www.")
                || containsASCIISubsequence(buf, "?code=")
                || containsASCIISubsequence(buf, "&code=")
                || containsASCIISubsequence(buf, "?otp=")
                || containsASCIISubsequence(buf, "&otp=")
                || containsASCIISubsequence(buf, "?pin=")
                || containsASCIISubsequence(buf, "&pin=")
            {
                return true
            }
            if hasDot && buf[len - 1] == 0x2F {
                return true
            }
            return false
        }
    }
}
