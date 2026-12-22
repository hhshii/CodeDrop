import Foundation

struct InputCase: Decodable {
    let id: String
    let message: String
    let expected_code: String?
}

struct ScoredCandidateOutput: Encodable {
    let code: String
    let probability: Float
    let features: [Float]
}

struct LexiconHitOutput: Encodable {
    let cat: UInt8
    let start: Int
    let end: Int
}

struct EvalResult: Encodable {
    let id: String
    let normalized: String
    let script_mask: UInt8
    let lexicon_hits: [LexiconHitOutput]

    let stage1_status: String
    let stage1_code: String?
    let stage1_service: String?

    let stage2_decision: String
    let stage2_code: String?
    let stage2_confidence: Float
    let stage2_candidates: [ScoredCandidateOutput]

    let pipeline_outcome: String
    let pipeline_direct_code: String?
    let pipeline_gray_best: String?
    let pipeline_gray_confidence: Float

    let stage3_candidates_eligible: Bool
    let stage3_candidates_count: Int
    let stage3_candidates_values: [String: String]
    let stage3_contains_expected: Bool
    let stage3_masked_message: String?
    let stage3_placeholder_collision: Bool
    let stage3_unmasked_nonzero_digit: Bool

    let stage1_us: Double
    let automaton_us: Double
    let scorer_us: Double
    let pipeline_us: Double
}

private func hasLiteralPlaceholder(_ text: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: #"\[C[1-9][0-9]*\]"#) else { return false }
    return regex.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
}

private func hasUnmaskedNonZeroDigitOutsidePlaceholders(_ masked: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: #"\[C[1-9][0-9]*\]"#) else { return false }
    let stripped = regex.stringByReplacingMatches(
        in: masked,
        range: NSRange(masked.startIndex..., in: masked),
        withTemplate: ""
    )
    for b in stripped.utf8 where b >= 49 && b <= 57 {
        return true
    }
    return false
}

@MainActor
private func evaluateAll(corpusPath: String, timingRepeats: Int) throws {
    let content = try String(contentsOfFile: corpusPath, encoding: .utf8)
    let decoder = JSONDecoder()
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]

    var inputs: [InputCase] = []
    for rawLine in content.split(whereSeparator: \.isNewline) {
        let line = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
        if line.isEmpty { continue }
        let data = Data(line.utf8)
        inputs.append(try decoder.decode(InputCase.self, from: data))
    }

    // Warm up automaton tables and regexes once before timing.
    _ = OTPLexiconAutomaton.scan("warmup verification code 123456")
    _ = OTPParser.recognize(in: "warmup verification code 123456", acceptsBareCode: false)
    OTPParser.clearTemplates()

    let clock = ContinuousClock()
    let repeats = max(1, timingRepeats)

    for item in inputs {
        OTPParser.clearTemplates()
        let normalized = OTPText.normalized(item.message)
        let mask = OTPLexiconAutomaton.scriptMask(of: normalized).rawValue
        let hits = OTPLexiconAutomaton.scan(normalized)
        let hitOutputs = hits.map { LexiconHitOutput(cat: $0.category.rawValue, start: $0.startUTF8, end: $0.endUTF8) }

        // Stage 1: OTPParser.recognize (automation mode: acceptsBareCode = false)
        let s1 = OTPParser.recognize(in: item.message, acceptsBareCode: false)
        let stage1Status: String
        let stage1Code: String?
        let stage1Service: String?
        let unresolvedText: String?
        switch s1 {
        case .found(let code, let service):
            stage1Status = "found"
            stage1Code = code
            stage1Service = service
            unresolvedText = nil
        case .unresolved(let norm):
            stage1Status = "unresolved"
            stage1Code = nil
            stage1Service = nil
            unresolvedText = norm
        case .rejected:
            stage1Status = "rejected"
            stage1Code = nil
            stage1Service = nil
            unresolvedText = nil
        }

        // Stage 2 standalone: OTPCandidateScorer.evaluate directly on normalized text
        let s2 = OTPCandidateScorer.evaluate(in: normalized)
        let stage2Decision: String
        let stage2Code: String?
        let stage2Conf: Float
        switch s2 {
        case .accept(let code, let conf):
            stage2Decision = "accept"
            stage2Code = code
            stage2Conf = conf
        case .grayZone(let best, let conf):
            stage2Decision = "grayZone"
            stage2Code = best
            stage2Conf = conf
        case .reject:
            stage2Decision = "reject"
            stage2Code = nil
            stage2Conf = 0.0
        }

        let scoredCands = OTPCandidateScorer.scoredCandidates(in: normalized).map {
            ScoredCandidateOutput(code: $0.code, probability: $0.probability, features: $0.features)
        }

        // Exact production pipeline routing (mirrors CodeInbox.receive(fromAutomation: true))
        let pipelineOutcome: String
        let pipelineDirectCode: String?
        let pipelineGrayBest: String?
        let pipelineGrayConf: Float
        switch s1 {
        case .found(let code, _):
            pipelineOutcome = "stage1_found"
            pipelineDirectCode = code
            pipelineGrayBest = nil
            pipelineGrayConf = 0.0
        case .rejected:
            pipelineOutcome = "rejected_stage1"
            pipelineDirectCode = nil
            pipelineGrayBest = nil
            pipelineGrayConf = 0.0
        case .unresolved(let norm):
            switch OTPContextRanker.evaluate(in: norm) {
            case .accept(let code, _):
                pipelineOutcome = "stage2_accept"
                pipelineDirectCode = code
                pipelineGrayBest = nil
                pipelineGrayConf = 0.0
            case .reject:
                pipelineOutcome = "rejected_stage2"
                pipelineDirectCode = nil
                pipelineGrayBest = nil
                pipelineGrayConf = 0.0
            case .grayZone(let best, let conf):
                pipelineOutcome = "stage3_gray_zone"
                pipelineDirectCode = nil
                pipelineGrayBest = best
                pipelineGrayConf = conf
            }
        }

        // Stage 3 Candidates contract check (AppleIntelligenceOTP.Candidates)
        let s3Input = unresolvedText ?? normalized
        let s3Candidates = AppleIntelligenceOTP.Candidates(s3Input)
        let s3Eligible = s3Candidates != nil
        let s3Values = s3Candidates?.values ?? [:]
        let s3Masked = s3Candidates?.message
        let s3ContainsExpected: Bool
        if let exp = item.expected_code, let cands = s3Candidates {
            s3ContainsExpected = cands.values.values.contains(exp)
        } else {
            s3ContainsExpected = false
        }
        let s3Collision = hasLiteralPlaceholder(s3Input)
        let s3Unmasked = s3Masked.map { hasUnmaskedNonZeroDigitOutsidePlaceholders($0) } ?? false

        // Micro-timings (cold: clearTemplates before each Stage 1 / pipeline iteration)
        let tAutoStart = clock.now
        for _ in 0..<repeats {
            _ = OTPLexiconAutomaton.scan(normalized)
        }
        let autoElapsed = clock.now - tAutoStart

        let tScorerStart = clock.now
        for _ in 0..<repeats {
            _ = OTPCandidateScorer.evaluate(in: normalized)
        }
        let scorerElapsed = clock.now - tScorerStart

        let tS1Start = clock.now
        for _ in 0..<repeats {
            OTPParser.clearTemplates()
            _ = OTPParser.recognize(in: item.message, acceptsBareCode: false)
        }
        let s1Elapsed = clock.now - tS1Start

        let tPipeStart = clock.now
        for _ in 0..<repeats {
            OTPParser.clearTemplates()
            if case .unresolved(let norm) = OTPParser.recognize(in: item.message, acceptsBareCode: false) {
                _ = OTPContextRanker.evaluate(in: norm)
            }
        }
        let pipeElapsed = clock.now - tPipeStart

        func toMicros(_ d: Duration) -> Double {
            let comps = d.components
            let totalSec = Double(comps.seconds) + Double(comps.attoseconds) * 1e-18
            return (totalSec * 1_000_000.0) / Double(repeats)
        }

        let res = EvalResult(
            id: item.id,
            normalized: normalized,
            script_mask: mask,
            lexicon_hits: hitOutputs,
            stage1_status: stage1Status,
            stage1_code: stage1Code,
            stage1_service: stage1Service,
            stage2_decision: stage2Decision,
            stage2_code: stage2Code,
            stage2_confidence: stage2Conf,
            stage2_candidates: scoredCands,
            pipeline_outcome: pipelineOutcome,
            pipeline_direct_code: pipelineDirectCode,
            pipeline_gray_best: pipelineGrayBest,
            pipeline_gray_confidence: pipelineGrayConf,
            stage3_candidates_eligible: s3Eligible,
            stage3_candidates_count: s3Values.count,
            stage3_candidates_values: s3Values,
            stage3_contains_expected: s3ContainsExpected,
            stage3_masked_message: s3Masked,
            stage3_placeholder_collision: s3Collision,
            stage3_unmasked_nonzero_digit: s3Unmasked,
            stage1_us: toMicros(s1Elapsed),
            automaton_us: toMicros(autoElapsed),
            scorer_us: toMicros(scorerElapsed),
            pipeline_us: toMicros(pipeElapsed)
        )
        let data = try encoder.encode(res)
        if let line = String(data: data, encoding: .utf8) {
            print(line)
        }
    }
}

@main
struct SwiftEvalCLI {
    @MainActor
    static func main() throws {
        let args = CommandLine.arguments
        guard args.count >= 2 else {
            fputs("Usage: SwiftEval <corpus.jsonl> [timing-repeats]\n", stderr)
            exit(2)
        }
        let corpusPath = args[1]
        let repeats = args.count >= 3 ? (Int(args[2]) ?? 5) : 5
        try evaluateAll(corpusPath: corpusPath, timingRepeats: repeats)
    }
}
