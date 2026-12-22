import Foundation

@MainActor private var failures = 0
@MainActor private var passedChecks = 0

@MainActor
private func check(_ condition: @autoclosure () -> Bool, _ label: String, detail: @autoclosure () -> String = "") {
    if condition() {
        passedChecks += 1
    } else {
        failures += 1
        let extra = detail()
        if extra.isEmpty {
            print("FAIL [\(label)]")
        } else {
            print("FAIL [\(label)] \(extra)")
        }
    }
}

private func hasUnmaskedNonZeroDigitOutsidePlaceholders(_ masked: String) -> Bool {
    guard let regex = try? NSRegularExpression(pattern: #"\[C[1-9][0-9]*\]"#) else { return false }
    let stripped = regex.stringByReplacingMatches(
        in: masked,
        range: NSRange(masked.startIndex..., in: masked),
        withTemplate: ""
    )
    return stripped.utf8.contains { $0 >= 49 && $0 <= 57 }
}

private struct CorpusCase: Decodable {
    let id: String
    let category: String
    let language: String
    let expected_code: String?
    let message: String
}

@MainActor
private func runAutomatonTests() {
    // 1. Script-mask coverage across all 7 bit flags
    let maskSamples: [(String, OTPScriptMask)] = [
        ("Northstar verification code 482916", [.asciiLetter]),
        ("ÉtoileBanque code de vérification 482916", [.asciiLetter, .latinExtended]),
        ("【青松云】登录验证码 482916", [.han]),
        ("【さくら銀行】認証コード 482916", [.han, .kana]),
        ("[별빛페이] 인증번호 482916", [.hangul]),
        ("ЗвездаБанк код подтверждения 482916", [.cyrillic]),
        ("بنك النجمة رمز التحقق 482916", [.otherScript]),
    ]
    for (msg, expectedBits) in maskSamples {
        let norm = OTPText.normalized(msg)
        let mask = OTPLexiconAutomaton.scriptMask(of: norm)
        check(mask.contains(expectedBits), "Automaton.scriptMask", detail: "msg=\(msg) mask=\(mask.rawValue)")
    }

    // 2. UTF-8 byte offsets stay strictly within bounds and never crash on multibyte text
    let multibyteSamples = [
        "【青松云】登录验证码 004819，请勿泄露。",
        "بنك النجمة: رمز التحقق الخاص بك هو ٤٨٢٩١٦",
        "तारा पे: आपका सत्यापन कोड ४८२९१६ है।",
        "🧾验证码\u{200B}004819。",
    ]
    for msg in multibyteSamples {
        let norm = OTPText.normalized(msg)
        let byteLen = norm.utf8.count
        let hits = OTPLexiconAutomaton.scan(norm)
        check(!hits.isEmpty, "Automaton.multibyteNonEmpty", detail: "msg=\(msg)")
        for h in hits {
            check(h.startUTF8 >= 0 && h.startUTF8 < h.endUTF8 && h.endUTF8 <= byteLen,
                  "Automaton.utf8Bounds", detail: "hit=\(h) len=\(byteLen)")
        }
    }

    // 3. ASCII word-boundary traps must NOT emit positive OTP label/purpose cues
    let positiveCats: Set<OTPLexiconCategory> = [.strongLabel, .shortLabel, .authPurpose]
    let wbTraps = [
        "barcode 482916",
        "shipping 482916",
        "photoshop 482916",
        "decode 482916",
        "encode 482916",
        "codex 482916",
        "spindle 482916",
        "opinions 482916",
        "postcode 482916",
    ]
    for trap in wbTraps {
        let hits = OTPLexiconAutomaton.scan(OTPText.normalized(trap))
        let bad = hits.filter { positiveCats.contains($0.category) }
        check(bad.isEmpty, "Automaton.wordBoundaryTrap", detail: "trap=\(trap) badHits=\(bad)")
    }

    // 4. Non-ASCII ALL-CAPS folding works for German, French, Cyrillic, Greek
    let upperCases = [
        ("NORDLICHT: IHR BESTÄTIGUNGSCODE IST 482916.", OTPLexiconCategory.strongLabel),
        ("ÉTOILEBANQUE: VOTRE CODE DE VÉRIFICATION EST 482916.", OTPLexiconCategory.strongLabel),
        ("ЗВЕЗДАБАНК: ОДНОРАЗОВЫЙ КОД 482916.", OTPLexiconCategory.strongLabel),
        ("ASTEROBANK: ΚΩΔΙΚΟΣ ΕΠΑΛΗΘΕΥΣΗΣ 482916.", OTPLexiconCategory.strongLabel),
    ]
    for (msg, expectedCat) in upperCases {
        let hits = OTPLexiconAutomaton.scan(OTPText.normalized(msg))
        check(hits.contains { $0.category == expectedCat }, "Automaton.nonAsciiUpper", detail: "msg=\(msg) hits=\(hits)")
    }
}

@MainActor
private func runGBDTScorerTests() {
    // 1. Model constants & calibrated threshold sanity
    check(OTPGBDTModel.featureCount == 34, "GBDT.featureCount")
    check(OTPGBDTModel.acceptThreshold == 0.65, "GBDT.acceptThreshold")
    check(OTPGBDTModel.minMargin == 0.30, "GBDT.minMargin")
    check(OTPGBDTModel.grayZoneFloor == 0.25, "GBDT.grayZoneFloor")
    check(OTPGBDTModel.grayZoneFloor < OTPGBDTModel.acceptThreshold, "GBDT.thresholdOrdering")

    // 2. Direct .accept tier (including grouped, leading zero, and implicit multilingual)
    let acceptCases: [(String, String, String)] = [
        ("zh_implicit", "【青松云】检测到新终端登录请求。为确认本人操作，请将 004819 填入当前页面，切勿泄露。", "004819"),
        ("en_grouped_leading_zero", "Northstar: enter 004-819 to verify your login request.", "004819"),
        ("ja_implicit", "さくら銀行：本人確認のため 004819 を入力してください。5分間有効、他人に共有しないでください。", "004819"),
        ("ru_implicit", "ЗвездаБанк: для подтверждения входа используйте 004819. Действителен 5 минут.", "004819"),
        ("colon_clause_ok", "【明月驿站】取件服务登录提醒：您的登录验证码为 004819，3分钟有效。", "004819"),
    ]
    for (name, msg, expected) in acceptCases {
        let decision = OTPCandidateScorer.evaluate(in: OTPText.normalized(msg))
        if case let .accept(code, conf) = decision {
            check(code == expected && conf >= OTPGBDTModel.acceptThreshold, "GBDT.accept.\(name)",
                  detail: "expected=\(expected) got=\(code)@\(conf)")
        } else {
            check(false, "GBDT.accept.\(name)", detail: "expected .accept(\(expected)) got \(decision)")
        }
    }

    // 3. Genuine .grayZone tier (confidence in [grayZoneFloor, acceptThreshold))
    let grayZoneCases: [(String, String, String)] = [
        ("de_implicit_gz", "Geben Sie 741161 ein, um Ihre Anmeldung bei CloudDesk zu bestätigen.", "741161"),
        ("fr_implicit_gz", "ÉtoileBanque : pour valider votre authentification, tapez 113213. Valable 5 minutes, ne partagez jamais.", "113213"),
        ("en_transfer_gz", "Transaction 648638 for $2,350.00. To authorize this transfer on your phone, type 578351 within 5 minutes.", "578351"),
    ]
    for (name, msg, expected) in grayZoneCases {
        let norm = OTPText.normalized(msg)
        let decision = OTPCandidateScorer.evaluate(in: norm)
        if case let .grayZone(best, conf) = decision {
            check(best == expected, "GBDT.grayZoneBest.\(name)", detail: "expected=\(expected) got=\(best ?? "nil")")
            check(conf >= OTPGBDTModel.grayZoneFloor && conf < OTPGBDTModel.acceptThreshold,
                  "GBDT.grayZoneConf.\(name)", detail: "conf=\(conf)")
        } else {
            check(false, "GBDT.grayZone.\(name)", detail: "expected .grayZone(\(expected)) got \(decision)")
        }
    }

    // 4. Hard .reject tier (URL, immediate destination, alternatives, dual strong conflict, passive status, delivery/promo)
    let rejectCases: [(String, String)] = [
        ("url_param", "Verify your CloudDesk account at https://auth.example.invalid/verify?code=482916"),
        ("url_path", "Complete login: https://signin.example.invalid/otp/482916"),
        ("dest_zh", "验证短信请发至 10086，运营商不收取额外费用。"),
        ("alt_or", "Your Northstar verification code is 482916 or 918273."),
        ("alt_zh", "【青松云】登录验证码 482916 或 918273，请任选其一。"),
        ("dual_strong", "Login code: 482916. Recovery code: 918273."),
        ("passive_en", "CloudDesk: Your sign-in succeeded on a new device. Session ID 482916. No action required."),
        ("passive_zh", "【青松云】登录成功通知：设备编号 482916 已上线，如非本人操作请及时修改密码。"),
        ("delivery_en", "482916 is your delivery verification code for the courier. Do not share before receiving the package."),
        ("delivery_de", "Nordlicht Paket: Ihr Abholcode für die Packstation lautet 482916."),
        ("promo_en", "SolisShop Flash Sale! Enter promo code 482916 at checkout for 25% off."),
        ("promo_ru", "ЗвездаМаркет: ваш код скидки 482916 на первый заказ."),
        ("secrecy_trap", "【海棠钱包】您尾号 6218 的账户已扣款 1999 元。安全提醒：切勿向任何人泄露短信验证码。"),
    ]
    for (name, msg) in rejectCases {
        let decision = OTPCandidateScorer.evaluate(in: OTPText.normalized(msg))
        check(decision == .reject, "GBDT.reject.\(name)", detail: "got \(decision)")
    }

    // 5. Feature extraction invariants
    let urlNorm = OTPText.normalized("Verify at https://auth.example.invalid/verify?code=482916")
    let urlScored = OTPCandidateScorer.scoredCandidates(in: urlNorm)
    check(urlScored.count == 1 && urlScored[0].features[33] == 1.0, "GBDT.feature.isInURL",
          detail: "scored=\(urlScored.map { ($0.code, $0.features[33]) })")

    let repNorm = OTPText.normalized("【青松云】登录验证码 482-916，再次确认验证码为 482916。")
    let repScored = OTPCandidateScorer.scoredCandidates(in: repNorm)
    check(repScored.count == 2 && repScored[0].features[2] == 1.0 && repScored[0].features[4] == 1.0 && repScored[1].features[4] == 1.0,
          "GBDT.feature.groupedAndRepeated")
}

@MainActor
private func runStage3GrayZoneContractTests() {
    // 1. Placeholder mapping & non-candidate digit masking
    let msg1 = OTPText.normalized("Transaction 648638 for $2,350.00. To authorize this transfer on your phone, type 578351 within 5 minutes.")
    if let cands = AppleIntelligenceOTP.Candidates(msg1) {
        check(cands.values.values.contains("578351"), "Stage3.containsTarget", detail: "values=\(cands.values)")
        check(!cands.values.values.contains("648638"), "Stage3.excludesReference", detail: "values=\(cands.values)")
        check(cands.message.contains("[C1]"), "Stage3.hasPlaceholder", detail: "masked=\(cands.message)")
        check(!hasUnmaskedNonZeroDigitOutsidePlaceholders(cands.message), "Stage3.masksAllOtherDigits",
              detail: "masked=\(cands.message)")
    } else {
        check(false, "Stage3.candidatesNotNil")
    }

    // 2. Duplicate candidate value receives the same [C1] placeholder
    let dupMsg = OTPText.normalized("Northstar check: 482-916 confirmed as 482916 in 5 minutes.")
    if let dupCands = AppleIntelligenceOTP.Candidates(dupMsg) {
        check(dupCands.values.count == 1 && dupCands.values["C1"] == "482916", "Stage3.dedupPlaceholder",
              detail: "values=\(dupCands.values) msg=\(dupCands.message)")
        let c1Count = dupCands.message.components(separatedBy: "[C1]").count - 1
        check(c1Count == 2, "Stage3.dedupOccurrences", detail: "msg=\(dupCands.message)")
    } else {
        check(false, "Stage3.dedupNotNil")
    }

    // 3. Hard candidate cap: 8 unique values allowed, 9 unique values MUST return nil
    let eightMsg = OTPText.normalized("Values: 111111; 222222; 333333; 444444; 555555; 666666; 777777; 888888.")
    let nineMsg = OTPText.normalized("Values: 111111; 222222; 333333; 444444; 555555; 666666; 777777; 888888; 999999.")
    check(AppleIntelligenceOTP.Candidates(eightMsg)?.values.count == 8, "Stage3.cap8Allowed",
          detail: "count=\(AppleIntelligenceOTP.Candidates(eightMsg)?.values.count ?? -1)")
    check(AppleIntelligenceOTP.Candidates(nineMsg) == nil, "Stage3.cap9Rejected")

    // 4. Letter-presence guard: digit-only / symbol-only returns nil
    check(AppleIntelligenceOTP.Candidates(OTPText.normalized("123456 / 654321")) == nil, "Stage3.noLettersRejected")
    check(AppleIntelligenceOTP.Candidates(OTPText.normalized("482916")) == nil, "Stage3.bareDigitsRejected")

    // 5. End-to-end Stage 1 -> Stage 2 -> Stage 3 gray-zone routing invariant
    let gzRoutingMsg = "Geben Sie 741161 ein, um Ihre Anmeldung bei CloudDesk zu bestätigen."
    OTPParser.clearTemplates()
    if case let .unresolved(norm) = OTPParser.recognize(in: gzRoutingMsg, acceptsBareCode: false) {
        if case let .grayZone(best, _) = OTPContextRanker.evaluate(in: norm) {
            check(best == "741161", "Stage3.routingBest")
            let s3 = AppleIntelligenceOTP.Candidates(norm)
            check(s3 != nil && s3!.values["C1"] == "741161", "Stage3.routingCandidatesValid")
        } else {
            check(false, "Stage3.routingExpectedGrayZone")
        }
    } else {
        check(false, "Stage3.routingExpectedUnresolved")
    }

    // 6. Stage 1 hard rejection MUST NOT fall through to Stage 2 or Stage 3
    let stage1HardRejects = [
        "Your Northstar verification code is 482916 or 918273.",
        "Your verification code is 482916.\n@auth.northstar.example #918273",
        "Your 2FA backup recovery codes: 482916, 918273, 102938. Store safely.",
        "To verify your carrier, send this OTP to 88421 from your registered phone.",
        "Never forward your verification code to 99412 or any unknown number.",
    ]
    for msg in stage1HardRejects {
        OTPParser.clearTemplates()
        let s1 = OTPParser.recognize(in: msg, acceptsBareCode: false)
        if case .rejected = s1 {
            check(true, "Stage1.hardRejectBlocksFallback")
        } else {
            check(false, "Stage1.hardRejectBlocksFallback", detail: "msg=\(msg) s1=\(s1)")
        }
    }
}

@MainActor
private func runCorpusRatchetCheck(corpusPath: String) throws {
    let raw = try String(contentsOfFile: corpusPath, encoding: .utf8)
    let decoder = JSONDecoder()
    var cases: [CorpusCase] = []
    for line in raw.split(whereSeparator: \.isNewline) {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty { continue }
        cases.append(try decoder.decode(CorpusCase.self, from: Data(trimmed.utf8)))
    }
    check(cases.count >= 250, "Corpus.size", detail: "count=\(cases.count)")

    var positives = 0
    var correct = 0
    var falseAccepts = 0
    var grayNeg = 0
    var unmaskedDigits = 0
    var nonDeterministic = 0

    for item in cases {
        OTPParser.clearTemplates()
        let first = OTPParser.recognize(in: item.message, acceptsBareCode: false)
        OTPParser.clearTemplates()
        let second = OTPParser.recognize(in: item.message, acceptsBareCode: false)

        let outcome1: String
        var directCode: String?
        var isGray = false
        switch first {
        case .found(let code, _):
            outcome1 = "found:\(code)"
            directCode = code
        case .rejected:
            outcome1 = "rejected"
        case .unresolved(let norm):
            switch OTPContextRanker.evaluate(in: norm) {
            case .accept(let code, _):
                outcome1 = "s2:\(code)"
                directCode = code
            case .reject:
                outcome1 = "s2:reject"
            case .grayZone(let best, _):
                outcome1 = "s2:gz:\(best ?? "")"
                isGray = true
                if let cands = AppleIntelligenceOTP.Candidates(norm),
                   hasUnmaskedNonZeroDigitOutsidePlaceholders(cands.message) {
                    unmaskedDigits += 1
                }
            }
        }

        let outcome2: String
        switch second {
        case .found(let code, _): outcome2 = "found:\(code)"
        case .rejected: outcome2 = "rejected"
        case .unresolved(let norm):
            switch OTPContextRanker.evaluate(in: norm) {
            case .accept(let code, _): outcome2 = "s2:\(code)"
            case .reject: outcome2 = "s2:reject"
            case .grayZone(let best, _): outcome2 = "s2:gz:\(best ?? "")"
            }
        }
        if outcome1 != outcome2 { nonDeterministic += 1 }

        if let exp = item.expected_code {
            positives += 1
            if let direct = directCode {
                if direct == exp {
                    correct += 1
                } else {
                    falseAccepts += 1
                }
            }
        } else {
            if directCode != nil {
                falseAccepts += 1
            } else if isGray {
                grayNeg += 1
            }
        }
    }

    // Build 16 ratchet assertions (must never regress; tighten as fixes land)
    check(nonDeterministic == 0, "Corpus.deterministic", detail: "nonDeterministic=\(nonDeterministic)")
    check(unmaskedDigits == 0, "Corpus.stage3Masking", detail: "unmaskedDigits=\(unmaskedDigits)")
    check(falseAccepts <= 2, "Corpus.ratchet.falseAccepts", detail: "FA=\(falseAccepts) (baseline=2)")
    check(grayNeg == 0, "Corpus.ratchet.grayNeg", detail: "grayNeg=\(grayNeg)")
    check(correct >= 129, "Corpus.ratchet.directRecall", detail: "correct=\(correct)/\(positives) (baseline=129/144)")
}

@main
struct OTPBenchmarkTests {
    @MainActor
    static func main() throws {
        runAutomatonTests()
        runGBDTScorerTests()
        runStage3GrayZoneContractTests()

        let corpusPath = CommandLine.arguments.count >= 2 ? CommandLine.arguments[1] : "Benchmark/corpus.jsonl"
        if FileManager.default.fileExists(atPath: corpusPath) {
            try runCorpusRatchetCheck(corpusPath: corpusPath)
        } else {
            check(false, "Corpus.exists", detail: "Missing \(corpusPath)")
        }

        if failures > 0 {
            print("OTPBenchmark regression suite FAILED: \(failures) failed, \(passedChecks) passed.")
            exit(1)
        }
        print("OTPBenchmark Swift 6 回归测试全部通过：\(passedChecks) 项检查（Aho-Corasick / GBDT / Apple Intelligence Stage 3 灰区契约 / 独立语料棘轮校验）。")
    }
}
