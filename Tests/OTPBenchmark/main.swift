import Foundation
import OtpXtract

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
    guard let regex = try? NSRegularExpression(pattern: #"⟦C[1-9][0-9]*⟧"#) else { return false }
    let stripped = regex.stringByReplacingMatches(
        in: masked,
        range: NSRange(masked.startIndex..., in: masked),
        withTemplate: ""
    )
    for scalar in stripped.unicodeScalars {
        if scalar.properties.numericType == .decimal,
           let value = scalar.properties.numericValue,
           value != 0 {
            return true
        }
    }
    return false
}

private struct CorpusCase: Decodable {
    let id: String
    let category: String
    let language: String
    let expected_code: String?
    let message: String
}

@MainActor
private func runOtpXtractIntegrationTests() {
    // 1. Direct .found tier (including all v0.0.2 recall & provider fixes)
    let acceptCases: [(String, String, String, String?, Int?)] = [
        ("zh_implicit", "【青松云】检测到新终端登录请求。为确认本人操作，请将 004819 填入当前页面，切勿泄露。", "004819", "青松云", nil),
        ("zh_shield_code", "【青松云】本次密盾码为 420047，3分钟内有效，请勿向他人泄露。", "420047", "青松云", 180),
        ("en_grouped_leading_zero", "Northstar: enter 004-819 to verify your login request.", "004819", "Northstar", nil),
        ("en_apple_id", "Your Apple ID code is: 123456.", "123456", "Apple", nil),
        ("en_openai_api", "Your OpenAI API verification code is: 729104", "729104", "OpenAI", nil),
        ("ja_implicit", "さくら銀行：本人確認のため 004819 を入力してください。5分間有効、他人に共有しないでください。", "004819", "さくら銀行", 300),
        ("ja_continue_login", "【さくら銀行】ログインを続けるには、画面に 850478 を入力してください。", "850478", "さくら銀行", nil),
        ("ru_implicit", "ЗвездаБанк: для подтверждения входа используйте 004819. Действителен 5 минут.", "004819", "ЗвездаБанк", 300),
        ("ru_page_login", "Введите 173757 на странице, чтобы подтвердить вход в аккаунт ЗвездаБанк.", "173757", nil, nil),
        ("de_implicit", "Geben Sie 741161 ein, um Ihre Anmeldung bei CloudDesk zu bestätigen.", "741161", nil, nil),
        ("fr_implicit", "ÉtoileBanque : pour valider votre authentification, tapez 113213. Valable 5 minutes, ne partagez jamais.", "113213", "ÉtoileBanque", 300),
        ("fr_airbnb", "Votre code de vérification Airbnb est 391842.", "391842", "Airbnb", nil),
        ("id_gojek", "Kode verifikasi Gojek Anda adalah 418293.", "418293", "Gojek", nil),
        ("ar_possessive", "رمز التحقق الخاص بك من نجم هو ٤٨٢٧١٦", "482716", "نجم", nil),
        ("en_transfer", "Transaction 648638 for $2,350.00. To authorize this transfer on your phone, type 578351 within 5 minutes.", "578351", nil, 300),
        ("colon_clause_ok", "【明月驿站】取件服务登录提醒：您的登录验证码为 004819，3分钟有效。", "004819", "明月驿站", 180),
        ("card_suffix_provider", "【青松银行】卡片尾号 6518。认证码 482716。", "482716", "青松银行", nil),
        ("cooldown_guard", "您的验证码为 123456，60秒内请勿重复获取，5分钟内有效。", "123456", nil, 300),
        ("html_email", "<p>Your Stripe security code:</p><div style='font-size:28px;font-weight:bold'>004819</div><p>Valid for 10 minutes.</p>", "004819", "Stripe", 600),
    ]
    for (name, msg, expectedCode, expectedService, expectedExpiresIn) in acceptCases {
        let rec = OTPParser.recognize(in: msg, acceptsBareCode: false)
        if case let .found(match) = rec {
            check(match.code == expectedCode, "OtpXtract.accept.code.\(name)", detail: "expected=\(expectedCode) got=\(match.code)")
            if let expectedService {
                check(match.service == expectedService, "OtpXtract.accept.service.\(name)", detail: "expected=\(expectedService) got=\(match.service ?? "nil")")
            }
            if let expectedExpiresIn {
                check(match.expiresIn == expectedExpiresIn, "OtpXtract.accept.expiresIn.\(name)", detail: "expected=\(expectedExpiresIn) got=\(match.expiresIn.map(String.init) ?? "nil")")
            }
        } else {
            check(false, "OtpXtract.accept.\(name)", detail: "expected .found(\(expectedCode)) got \(rec)")
        }
    }

    // 2. Hard .rejected tier (URL, destination, alternatives, dual conflict, passive status, delivery/promo, alphanumeric default)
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
        ("backup_codes", "Your 2FA backup recovery codes: 482916, 918273, 102938. Store safely."),
        ("send_otp", "To verify your carrier, send this OTP to 88421 from your registered phone."),
        ("forward_otp", "Never forward your verification code to 99412 or any unknown number."),
        ("webotp_conflict", "Your verification code is 482916.\n@auth.northstar.example #918273"),
        ("bare_disabled", "482916"),
        ("alnum_default_disabled", "Your verification code is X7K9M2."),
    ]
    for (name, msg) in rejectCases {
        let rec = OTPParser.recognize(in: msg, acceptsBareCode: false)
        check(rec == .rejected, "OtpXtract.reject.\(name)", detail: "got \(rec)")
    }

    // 3. Explicit opt-in for alphanumeric codes works when requested
    if case let .found(match) = OTPParser.recognize(in: "Your verification code is X7K9M2.", acceptsBareCode: false, alphanumeric: true) {
        check(match.code == "X7K9M2", "OtpXtract.alphanumericOptIn")
    } else {
        check(false, "OtpXtract.alphanumericOptIn")
    }

    // 4. WebOTP domain extraction
    if case let .found(match) = OTPParser.recognize(in: "Code: 482916\n@auth.northstar.example #482916", acceptsBareCode: false) {
        check(match.code == "482916" && match.domain == "auth.northstar.example", "OtpXtract.webOtpDomain", detail: "got \(match)")
    } else {
        check(false, "OtpXtract.webOtpDomain")
    }
}

@MainActor
private func runEscalationContractTests() {
    // 1. Gray-zone escalation masks all Unicode Nd scripts, escapes injection tokens, and restores full metadata via resolveResult
    let msg = "【星海银行】Reminder [C1] and ⟦C1⟧: Login security check. Check 014275. Valid for 5 minutes. Bengali ১২৩ Tamil ௧௨௩ Math \u{1D7D9}\u{1D7DA}\u{1D7DB}."
    let rec = OTPParser.recognize(in: msg, acceptsBareCode: false)
    if case let .uncertain(esc, bestGuess, _) = rec {
        check(bestGuess == "014275", "Escalation.bestGuess", detail: "got \(bestGuess ?? "nil")")
        check(esc.candidateMap.values.contains("014275"), "Escalation.containsTarget", detail: "map=\(esc.candidateMap)")
        check(esc.maskedText.contains("⟦C1⟧"), "Escalation.hasPlaceholder", detail: "masked=\(esc.maskedText)")
        check(!esc.maskedText.contains("[C1]"), "Escalation.escapesBracketPlaceholder", detail: "masked=\(esc.maskedText)")
        check(!esc.maskedText.contains("014275"), "Escalation.hidesRawDigits", detail: "masked=\(esc.maskedText)")
        check(!hasUnmaskedNonZeroDigitOutsidePlaceholders(esc.maskedText), "Escalation.zeroesAllUnicodeNdDigits", detail: "masked=\(esc.maskedText)")
        let resolved = esc.resolveResult("C1")
        check(resolved?.code == "014275" && resolved?.provider == "星海银行" && resolved?.expiresIn == 300 && resolved?.intent == "login",
              "Escalation.resolveResultMetadata", detail: "resolved=\(String(describing: resolved))")
        check(esc.resolveResult("⟦C1⟧")?.code == "014275" && esc.resolveResult("NONE") == nil, "Escalation.resolveResultEdge")
        check(OTPParser.metadata(in: msg, forCode: "014275")?.service == "星海银行", "Escalation.analysisMetadataForCode")
    } else {
        check(false, "Escalation.expectedUncertain", detail: "got \(rec)")
    }

    // 2. Non-letter and overflow inputs never escalate
    check(OTPParser.recognize(in: "123456 / 654321", acceptsBareCode: false) == .rejected, "Escalation.noLettersRejected")
    check(OTPParser.recognize(in: "482916", acceptsBareCode: false) == .rejected, "Escalation.bareDigitsRejected")
    let nine = "Backup numbers list: 291758, 390842, 183390, 383000, 962943, 884545, 367934, 128385, 426423."
    check(OTPParser.recognize(in: nine, acceptsBareCode: false) == .rejected, "Escalation.overflow9Rejected")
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
    var grayPos = 0
    var grayPosHasExpected = 0
    var grayNeg = 0
    var unmaskedDigits = 0
    var nonDeterministic = 0

    for item in cases {
        let first = OTPParser.recognize(in: item.message, acceptsBareCode: false)
        let second = OTPParser.recognize(in: item.message, acceptsBareCode: false)
        if first != second { nonDeterministic += 1 }

        var directCode: String?
        var isGray = false
        var escalation: Escalation?
        switch first {
        case .found(let match):
            directCode = match.code
        case .uncertain(let esc, _, _):
            isGray = true
            escalation = esc
            if hasUnmaskedNonZeroDigitOutsidePlaceholders(esc.maskedText) {
                unmaskedDigits += 1
            }
        case .rejected:
            break
        }

        if let exp = item.expected_code {
            positives += 1
            if let direct = directCode {
                if direct == exp {
                    correct += 1
                } else {
                    falseAccepts += 1
                }
            } else if isGray {
                grayPos += 1
                if let escalation, escalation.candidateMap.values.contains(exp) {
                    grayPosHasExpected += 1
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

    // OtpXtract v0.0.2 tightened ratchet assertions: 144/144 (100.0%) recall and 0/113 FA.
    check(nonDeterministic == 0, "Corpus.deterministic", detail: "nonDeterministic=\(nonDeterministic)")
    check(unmaskedDigits == 0, "Corpus.escalationMasking", detail: "unmaskedDigits=\(unmaskedDigits)")
    check(falseAccepts == 0, "Corpus.ratchet.falseAccepts", detail: "FA=\(falseAccepts)")
    check(grayNeg == 0, "Corpus.ratchet.grayNeg", detail: "grayNeg=\(grayNeg)")
    check(correct == positives, "Corpus.ratchet.directRecall", detail: "correct=\(correct)/\(positives)")
    check(grayPosHasExpected == grayPos, "Corpus.ratchet.grayPosEscalationCoverage", detail: "\(grayPosHasExpected)/\(grayPos)")
}

@main
struct OTPBenchmarkTests {
    @MainActor
    static func main() throws {
        runOtpXtractIntegrationTests()
        runEscalationContractTests()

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
        print("OTPBenchmark Swift 6 回归测试全部通过：\(passedChecks) 项检查（OtpXtract v0.0.2 集成 / 全脚本 Escalation+resolveResult 契约 / 独立语料 144/144 满分零误报棘轮）。")
    }
}
