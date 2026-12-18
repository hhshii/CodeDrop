import Foundation
import CryptoKit

enum OTPParser {
    enum Recognition {
        case found(String, service: String?)
        case unresolved(String)
        case rejected
    }

    /// All ranges belong to this one normalized string. A shortened service-name
    /// search (e.g. a paste containing two messages) must compute its own ranges.
    struct Scan {
        let text: String
        let numbers: [Range<String.Index>]
        let web: [(code: String, host: String)]
        let labels: [Range<String.Index>]

        init(_ normalized: String) {
            text = normalized
            numbers = OTPText.candidates(in: normalized)
            web = normalized.utf8.contains(64) ? webCodes(in: normalized) : []
            labels = numbers.isEmpty ? [] : labelRanges(in: normalized)
        }
    }

    @MainActor
    static func code(in text: String, acceptsBareCode: Bool = false,
                     infer: @MainActor (String) -> String? = { OTPContextRanker.code(in: $0) }) -> String? {
        switch recognize(in: text, acceptsBareCode: acceptsBareCode) {
        case .found(let code, _): return code
        case .unresolved(let normalized): return infer(normalized)
        case .rejected: return nil
        }
    }

    // Only the code may vary. A byte that cannot occur in UTF-8 marks its
    // position and length. Never retain the message, code, or a model decision.
    private struct Template {
        let digest: SHA256.Digest
        let code: String

        init?(_ raw: String) {
            guard raw.utf8.count <= 512 else { return nil }
            var bytes = Array(raw.utf8)
            var slot: Range<Int>?
            var otherDigits = 0
            var i = 0
            while i < bytes.count {
                guard (48...57).contains(bytes[i]) else { i += 1; continue }
                let start = i
                repeat { i += 1 } while i < bytes.count && (48...57).contains(bytes[i])
                let length = i - start
                if (4...8).contains(length), slot == nil {
                    slot = start..<i
                } else {
                    otherDigits += length
                    guard otherDigits <= 2 else { return nil }
                }
            }
            guard let slot, slot.count < bytes.count else { return nil }
            code = String(decoding: bytes[slot], as: UTF8.self)
            for j in slot { bytes[j] = 0xff }
            digest = SHA256.hash(data: bytes)
        }
    }

    @MainActor private static var services: [SHA256.Digest: String] = [:]

    @MainActor
    static func clearTemplates() {
        services.removeAll()
    }

    @MainActor
    static func recognize(in raw: String, acceptsBareCode: Bool) -> Recognition {
        guard raw.utf16.count <= 4096 else { return .rejected }
        let template = Template(raw)
        if let template, let service = services[template.digest] {
            return .found(template.code, service: service)
        }
        let text = OTPText.normalized(raw)
        if text.utf8.allSatisfy({ $0 == 32 || $0 == 45 || (48...57).contains($0) }) {
            let digits = OTPText.compactCode(text)
            return acceptsBareCode && (4...8).contains(digits.count) ? .found(digits, service: nil) : .rejected
        }
        let scan = Scan(text)
        let ranges = scan.numbers
        guard !ranges.isEmpty else { return .rejected }

        // Treat a domain-bound line as evidence, not permission to ignore a conflicting code.
        var winner: String?
        for item in scan.web {
            if let winner, winner != item.code { return .rejected }
            winner = item.code
        }
        var canInfer = false
        var previous: String?
        for (index, range) in ranges.enumerated() {
            let context = Context(text, ranges: ranges, index: index)
            guard !context.isReference else {
                previous = nil
                continue
            }
            canInfer = true
            let value = OTPText.compactCode(String(text[range]))
            if let previous, context.isAlternative, value != previous { return .rejected }
            previous = value
            if context.hasLabel(scan.labels, in: text) || context.hasShortLabel
                || context.hasAuthenticationAction || context.hasConfidentialShortCode {
                if let winner, winner != value { return .rejected }
                winner = value
            }
        }
        guard let winner else { return canInfer ? .unresolved(text) : .rejected }
        let service = MessageService.name(in: scan, code: winner)
        // Confirm the variable slot is the sole candidate. At most two other
        // digits (e.g. "5 minutes") cannot form an alternative or a grouped code.
        if let template, let service, ranges.count == 1, text[ranges[0]] == template.code,
           text.utf8.lazy.filter({ (48...57).contains($0) }).count <= template.code.utf8.count + 2 {
            if services.count >= 32 { clearTemplates() }
            services[template.digest] = service
        }
        return .found(winner, service: service)
    }

    // Apply the same exclusions when a model is asked to choose among mixed references.
    static func eligibleRanges(in text: String) -> [Range<String.Index>] {
        let ranges = OTPText.candidates(in: text)
        return ranges.indices.compactMap { i in
            Context(text, ranges: ranges, index: i).isReference ? nil : ranges[i]
        }
    }

    private static let webPattern = regex(
        #"(?:^|[\r\n])@([a-z0-9](?:[a-z0-9-]*[a-z0-9])?(?:\.[a-z0-9](?:[a-z0-9-]*[a-z0-9])?)+) +#([0-9]{3}[- ][0-9]{3}|[0-9]{4}[- ][0-9]{4}|[0-9]{4,8})(?= *(?:@[a-z0-9.-]+)? *(?:[\r\n]|$))"#
    )

    static func webCodes(in text: String) -> [(code: String, host: String)] {
        webPattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).compactMap { match in
            guard let domain = Range(match.range(at: 1), in: text),
                  let code = Range(match.range(at: 2), in: text) else { return nil }
            return (OTPText.compactCode(String(text[code])), String(text[domain]).lowercased())
        }
    }

    private static func regex(_ pattern: String) -> NSRegularExpression {
        try! NSRegularExpression(pattern: pattern, options: .caseInsensitive)
    }

    // The span is the name of the credential, never the brand or the digits.
    // Keep label matching independent of sentence order and number formatting.
    static func labelRanges(in text: String) -> [Range<String.Index>] {
        let mask = OTPLexiconAutomaton.scriptMask(of: text)
        let expression: NSRegularExpression
        if mask.isDisjoint(with: [.han, .kana, .hangul, .cyrillic, .otherScript]) {
            expression = latinLabel
        } else if mask.isDisjoint(with: [.asciiLetter, .latinExtended, .cyrillic, .otherScript]) {
            expression = hanLabels
        } else if mask.isDisjoint(with: [.latinExtended, .cyrillic, .otherScript]) {
            expression = cjkAsciiLabels
        } else if mask.isDisjoint(with: [.cyrillic, .otherScript]) {
            expression = cjkLatinLabels
        } else if mask.isDisjoint(with: [.han, .kana, .hangul, .otherScript]) {
            expression = cyrillicLatinLabels
        } else {
            expression = allLabels
        }
        return expression.matches(in: text, range: NSRange(text.startIndex..., in: text))
            .compactMap { Range($0.range, in: text) }
    }

    private static let chinese =
        // Chinese purpose + credential. A bare 码, password or arbitrary PIN is too broad.
        #"(?:短信|簡訊|登录|登入|登錄|注册|註冊|支付|交易|身份|身分|账号|帳號|账户|帳戶|手机|手機|快捷|绑定|綁定|找回|重置|安全|动态|動態|一次性){0,3}"#
            + #"(?:(?:验证|驗證|校验|校驗|认证|認證|核验|核驗|确认|確認|授权|授權|鉴权|鑑權|验证用|驗證用)(?:代码|代碼|码|碼|口令|密码|密碼|序号|序號|数字|數字|编号|編號)"#
            + #"|(?:动态|動態|一次性|临时|臨時|随机|隨機|安全|登录|登入|登錄|短信|簡訊|注册|註冊|支付|交易|绑定|綁定|重置|二次验证|二次驗證)(?:代码|代碼|通行码|通行碼|码|碼|口令)"#
            + #"|(?:一次性|动态|動態|随机|隨機|临时|臨時)(?:密码|密碼|密钥|密鑰|令牌)|通行码|通行碼|短信密码|簡訊密碼|身份识别码|身分識別碼)"#
    private static let eastAsian = [
        #"(?:(?:sms|2段階|二段階|本人確認|ログイン|セキュリティ|ワンタイム)?(?:認証|認證|確認|本人確認|セキュリティ|ログイン|ワンタイム)(?:用)?(?:コード|番号|パスワード)|パスコード)"#,
        #"(?:(?:본인|로그인|보안|2단계|이중|일회용|휴대폰|문자) *)?(?:(?:인증|보안|확인|로그인) *(?:번호|코드)|일회용 *(?:비밀번호|코드|패스워드)|패스코드)"#,
    ]
    private static let latin = [
        #"(?<![a-z])(?:(?:verification|security|log[ -]?in|sign[ -]?in|sign[ -]?up|auth(?:entication|orization)?|confirmation|confirm|activation|validation|recovery|reset|access|identity|account|2fa|two[ -](?:factor|step)|mfa|sms|one[ -]?time|single[ -]use|temporary)[ -]){1,3}"#
            + #"(?:code|pass[ -]?code|password|pin|otp|token)\b|\b(?:passcode|otp|totp|mTAN|sms[- ]?TAN|2fa|mfa)\b"#,
        #"\bcode (?:de (?:v[ée]rification|s[ée]curit[ée]|confirmation|connexion|validation|r[ée]cup[ée]ration)|d['’](?:authentification|acc[èe]s|activation|identification)|[àa] usage unique|secret|unique|otp)\b"#,
        #"(?:best[äa]tigungs|verifizierungs|sicherheits|anmelde|einmal|pr[üu]f|freischalt|zugangs|identifikations|login|sms)[- ]?(?:code|passwort|pin|nummer)|einmaliger? (?:code|passwort)"#,
        #"c[óo]digo (?:de (?:verificaci[óo]n|verifica[çc][ãa]o|seguridad|seguran[çc]a|confirmaci[óo]n|confirma[çc][ãa]o|acceso|acesso|activaci[óo]n|ativa[çc][ãa]o|autenticaci[óo]n|autentica[çc][ãa]o|inicio de sesi[óo]n|recuperaci[óo]n|recupera[çc][ãa]o|un solo uso|uso [úu]nico)|[úu]nico|otp)|senha (?:temporária|de uso único)"#,
        #"codice (?:di (?:verifica|sicurezza|conferma|accesso|attivazione|autenticazione)|monouso|temporaneo|otp)"#,
        #"(?:verificatie|beveiligings|bevestigings|inlog|toegangs|activerings)[- ]?code|eenmalige (?:code|wachtwoord)"#,
    ]
    private static let cyrillic =
        #"код (?:подтверждения|безопасности|проверки|входа|доступа|авторизации|активации|восстановления|для входа|підтвердження|перевірки|безпеки|для входу)|одноразов(?:ый|ий) (?:код|пароль)"#
    private static let otherLatin = [
        #"(?:do[ğg]rulama|g[üu]venlik|onay|giri[şs]|tek kullan[ıi]ml[ıi]k|aktivasyon) kod(?:unuz|u)?"#,
        #"kod (?:weryfikacyjny|bezpiecze[ńn]stwa|potwierdzaj[ąa]cy|logowania|dost[ęe]pu|jednorazowy|autoryzacyjny)|jednorazowy (?:kod|has[łl]o)"#,
        #"(?:ověřovací|ověřovaci|overovaci|bezpečnostní|potvrzovací|overovací|prihlasovací) k[óo]d|cod(?:ul)? de (?:verificare|confirmare|securitate|autentificare)|κωδικ[όο]ς (?:επαλήθευσης|επιβεβαίωσης|ασφαλείας|σύνδεσης)"#,
        #"(?:verifierings|bekräftelse|s[äa]kerhets|engangs|engångs|bekreftelses|verifiserings|bekræftelses|sikkerheds|bekreftelse)kod(?:en)?|(?:verifikations|bekræftelses|sikkerheds|engangs|verifiserings|bekreftelses)kode(?:n)?|(?:vahvistus|varmennus|turva|kirjautumis)koodi(?:si)?"#,
        #"kode (?:verifikasi|keamanan|konfirmasi|akses|masuk|otp|rahasia)|kod (?:pengesahan|keselamatan|log masuk|otp)"#,
        #"m[ãa] (?:x[áa]c minh|x[áa]c nh[ậa]n|b[ảa]o m[ậa]t|[đd][ăa]ng nh[ậa]p|otp|k[íi]ch ho[ạa]t|x[áa]c th[ựu]c)|รหัส(?:ยืนยัน(?:ตัวตน)?|ความปลอดภัย|ผ่านครั้งเดียว|เข้าสู่ระบบ| *otp)"#,
    ]
    private static let otherScripts = [
        #"(?:رمز|كود) (?:التحقق|التأكيد|التوثيق|المصادقة|الأمان|الامان|الدخول|التفعيل)|كلمة (?:المرور|السر) لمرة واحدة|کد (?:ت[اأ]یید|تصدیق|ورود|امنیتی|فعال[‌ ]?سازی)|رمز یک[‌ ]?بار مصرف|تصدیقی کوڈ|کد تایید"#,
        #"קוד (?:ה?אימות|ה?אישור|ה?אבטחה|חד[- ]פעמי)|(?:सत्यापन|पुष्टि|सुरक्षा|वेरिफिकेशन|लॉगिन) कोड|ओटीपी|(?:যাচাইকরণ|নিরাপত্তা|ভেরিফিকেশন) কোড|ওটিপি|சரிபார்ப்புக்? குறியீடு|ధృవీకరణ కోడ్|ਪੁਸ਼ਟੀਕਰਨ ਕੋਡ|ચકાસણી કોડ"#,
    ]

    // Japanese labels such as 確認番号 can be written entirely in Han characters.
    private static let hanLabels = regex(([chinese] + eastAsian).joined(separator: "|"))
    private static let latinLabel = regex((latin + otherLatin).joined(separator: "|"))
    private static let cjkAsciiLabels = regex(([chinese] + eastAsian + latin).joined(separator: "|"))
    private static let cjkLatinLabels = regex(([chinese] + eastAsian + latin + otherLatin).joined(separator: "|"))
    private static let cyrillicLatinLabels = regex(([cyrillic] + latin + otherLatin).joined(separator: "|"))
    private static let allLabels = regex(
        ([chinese] + eastAsian + latin + [cyrillic] + otherLatin + otherScripts).joined(separator: "|")
    )

    private struct Context {
        let left: Substring
        let right: Substring

        init(_ text: String, ranges: [Range<String.Index>], index: Int) {
            let start = index > 0 ? ranges[index - 1].upperBound : text.startIndex
            let end = index + 1 < ranges.count ? ranges[index + 1].lowerBound : text.endIndex
            left = text[start..<ranges[index].lowerBound].suffix(80)
            right = text[ranges[index].upperBound..<end].prefix(80)
        }

        private static let referenceBefore = regex(
            #"(?:订单(?:编号|号)?|訂單(?:編號|號)?|金额|金額|余额|餘額|流水|尾[号號码碼]|卡号|卡號|后四位|後四位|取件[码碼]|取餐[码碼]|提货码|快递|運單|运单|优惠券|電話|电话|手机|手機|拨打|撥打|致电|致電|会员号|會員號|手机号|手機號|分机|分機|联系|聯繫|热线|熱線|编号|編號|单号|單號|账单|積分|积分|[¥$£€₹+]"#
                + #"|\b(?:reference|ref|order|tracking|ticket|invoice|transaction|session|case|request|customer id|member id|device id|parcel|pickup|amount|price|total|balance|ending(?: in)?|last four|tel\.?|phone|call|usd|eur|gbp|cny|inr)(?: *(?:id|no\.?|number|is))?"#
                + #"|注文番号|お荷物|주문번호|운송장|bestellnummer|sendungsnummer|num[ée]ro de commande|n[úu]mero de pedido|номер заказа)[ :#=\-]*$"#
        )
        private static let destination = regex(
            #"(?:发至|發至|发送到|發送到|发送至|發送至|转发到|轉發至|[码碼]到|\b(?:send|forward|text|share|sent)\b[^.!?\n]{0,35}\bto)[ :]*$"#
        )
        private static let referenceAfter = regex(
            #"^[ (\[【「]*(?:取件|取餐|提货|領件|领取包裹|元|块|塊|美元|日元|円|원|年|秒|分钟|分鐘|%|usd\b|eur\b|gbp\b|jpy\b|cny\b|rmb\b|inr\b|(?:seconds?|minutes?|hours?|secs?|mins?)\b|订单编号|訂單編號|尾号|尾號|取件[码碼]|取餐[码碼]|提货码|优惠券|parcel|order (?:number|id)|pickup code)"#
        )

        // Scope purpose exclusions to the candidate's clause. Another order or parcel in
        // the same message should not suppress an independently labelled login code.
        private static let otherPurpose = regex(
            #"(?:活动码|活動碼|邀请码|邀請碼|分享码|分享碼|取件|取餐|提货|取货|取貨|取物|自提|核销|核銷|兑换|兌換|优惠|優惠|折扣|抵用|快递柜|快遞櫃|領件|领取包裹|預約|预约|预订|預訂"#
                + #"|\b(?:pick[- ]?up|collection|delivery|locker|coupon|promo(?:tional)?|discount|voucher|referral|reservation|gift|postal|zip|tracking|area|product|flight|bar|qr|item|parcel|order|booking|reference|reward|invitation|invite|device|error|country|support|ticket)(?:[ -]+(?:confirmation|verification|security|access|auth|number|id))?[ -]+(?:code|pin|otp|passcode)\b"#
                + #"|\bcode (?:postal|promo|de retrait|de r[ée]duction)|c[óo]digo (?:postal|promocional|de (?:descuento|desconto|recogida|retiro))|abholcode|rabattcode|код (?:скидки|получения)|受取コード|クーポン|수령번호)"#
        )
        private static let promotion = regex(#"^(?: *for | *to (?:get|save|claim) )[^.!?\n]{0,32}(?:%|off\b|discount|cashback)|^ *(?:领取|領取|享受|立减|立減|抵扣)"#)
        private static let alternatives = regex(#"^\s*(?:或(?:者)?|和|与|與|及|、|,|/|or|and|ou|o|oder|или|أو|یا|หรือ)\s*$"#)
        private static let link = regex(#"(?:https?://|www\.|[?&](?:code|otp|pin)=)[^\s<>]*$"#)
        private static let reversePurpose = regex(#"^ *(?:is (?:your |the )?|为|為|是|[\[(【])"#)
        private static let clause = "。、，,;；!?！？\r\n"
        private static let pureSeparators = " \t([【「『\"'#=-—"

        private static func clauseStart(in left: Substring) -> Substring.Index {
            var start = left.lastIndex(where: Self.clause.contains).map { left.index(after: $0) } ?? left.startIndex
            var cursor = start
            while cursor < left.endIndex {
                let ch = left[cursor]
                let next = left.index(after: cursor)
                if ch == ":" || ch == "：" {
                    if !left[next...].allSatisfy({ Self.pureSeparators.contains($0) }) {
                        start = next
                    }
                }
                cursor = next
            }
            return start
        }

        var isReference: Bool {
            if !left.isEmpty {
                if Self.referenceBefore.matches(left) || Self.destination.matches(left) { return true }
                if left.utf8.contains(47) || left.utf8.contains(46) || left.utf8.contains(61) {
                    if Self.link.matches(left) { return true }
                }
                let start = Self.clauseStart(in: left)
                if Self.otherPurpose.matches(left[start...]) { return true }
            }
            guard let first = right.first, !Self.clause.contains(first) else { return false }
            if Self.referenceAfter.matches(right) || Self.promotion.matches(right) { return true }
            return Self.reversePurpose.matches(right)
                && Self.otherPurpose.matches(right.prefix { !Self.clause.contains($0) })
        }

        var isAlternative: Bool { Self.alternatives.matches(left) }

        private static let separators = #"[\s:;=#—\-【】\[\]「」『』()<>《》\"“”'*]*"#
        private static let forward = regex(
            "^" + separators
            + #"(?:[\p{L}\p{M}'’&.\-]{1,24} +){0,4}(?:[\p{L}\p{M}'’&\-]{1,24})?"#
            + separators + #"(?:G|FB|IG|WA|TW)?-?$"#
        )
        private static let cardSuffix = regex(#"^ +for (?:your )?card ending(?: in)? +[0-9]{4} *: *$"#)
        private static let accountAddress = regex(#"^ +for +[^ @]+@[^ @]+ +is[: ]*$"#)
        private static let reverse = regex(
            #"^\s*(?:[—\-:]\s*)?(?:(?:is |was |est |ist |es |é |è |là |adalah |هو |ваш |твой |це |是|为|為|は|는|은|\(|\[|【|「|『)[\p{L}\p{M}0-9'’&.· -]{0,40})?$"#
        )
        private static let distraction = regex(
            #"[。!?,、，；;！？」]|\.(?:\s|$)|\b(?:never|expires?|expired|valid|minutes?|call|phone|support|help|contact|reference|ref|order|tracking|do not|don['’]t|share|disclose|sent to|requested|has been|customer|ticket|amount|balance|invalid|failed|attempts?)\b|请勿|請勿|不要|切勿|泄露|洩露|告诉|告訴|提醒|有效|过期|過期|失效|索要|已发送|已發送|客服|电话|電話|拨打|撥打|尾号|尾號|金额|金額|编号|編號|订单|訂單"#
        )

        func hasLabel(_ labels: [Range<String.Index>], in text: String) -> Bool {
            if let label = labels.last(where: { $0.upperBound <= left.endIndex }) {
                let gap = text[label.upperBound..<left.endIndex]
                if label.lowerBound >= left.startIndex {
                    if gap.isEmpty || gap == " " || gap == ":" || gap == ": " || gap == " is " || gap == "为" || gap == "是" { return true }
                    if gap.utf8.contains(64), Self.accountAddress.matches(gap) { return true }
                    if !Self.distraction.matches(gap), Self.forward.matches(gap) { return true }
                } else if gap.utf8.count <= 48, Self.cardSuffix.matches(gap) {
                    // Only cross a numeric boundary for an explicitly marked card suffix.
                    return true
                }
            }
            if let label = labels.first(where: { $0.lowerBound >= right.startIndex }),
               label.upperBound <= right.endIndex {
                let gap = text[right.startIndex..<label.lowerBound]
                if !Self.distraction.matches(gap), Self.reverse.matches(gap) { return true }
            }
            return false
        }

        private static let shortBefore = regex(
            #"(?:\bcode(?: for (?:[\p{L}0-9.&'\-]+ ){0,2}[\p{L}0-9.&'\-]+)?|\byour (?:[\p{L}0-9.&'\-]+ ){0,2}pin|\b(?:votre code|(?:tu|su|seu) c[óo]digo|il (?:tuo|suo) codice|(?:ваш|твой) код|(?:ihr|dein|je|uw) (?:[\p{L}0-9.&'\-]+ )?code)(?: (?:de |do |da |pour |для )?[\p{L}0-9.&'\-]+){0,2})(?: (?:is|est|es|é|è|ist|lautet))?[\s:=#\[\(\-]*$"#
        )
        private static let shortAfter = regex(#"^\s*is (?:your|the) (?:[\p{L}0-9.&'\-]+ ){0,3}(?:code|pin)\b"#)
        var hasShortLabel: Bool {
            Self.shortBefore.matches(left) || (Self.shortAfter.matches(right) && !Self.otherPurpose.matches(right))
        }

        // An unfamiliar name is weak evidence. Require a short lifetime
        // and a confidentiality warning in the same local window.
        private static let unfamiliar = regex(#"(?:[\p{Han}]{1,8}[码碼]|口令|通行证|通行證)(?:为|為|是)?[ :\[]*$"#)
        private static let lifetime = regex(#"(?<![0-9])(?:[1-9]|[12][0-9]|[一二三五十两兩]+) *(?:分钟|分鐘|分|秒)(?:内|內|后|後)?(?:有效|失效|过期|過期)"#)
        private static let confidential = regex(#"(?:请勿|請勿|切勿|不要|不得|不可|勿)(?:向\p{Han}{1,6})?(?:泄露|洩露|外泄|外洩|转发|轉發|告知|透露|分享|转告|轉告|外传|外傳)"#)
        var hasConfidentialShortCode: Bool {
            Self.unfamiliar.matches(left) && Self.lifetime.matches(right) && Self.confidential.matches(right)
        }

        // Action + purpose also covers messages with no credential noun at all.
        private static let actionBefore = regex(
            #"(?:输入|輸入|填入|填写|填寫|键入|鍵入|请用|請用|使用|请填|請填|请将|請將|\b(?:enter|type|typing|input|use|provide|saisissez|entrez|ingresa|introduce|digite|inserisci|введите|masukkan|nhập|girin|wpisz)\b|入力|입력|กรอก|أدخل)(?:[\p{L}\p{M} -]{0,20})[: ]*$"#
        )
        private static let actionAfter = regex(#"^ *(?:输入|輸入|填入|键入|鍵入|填写|填寫|填到|可?用于|可?用於|完成|验证|驗證|核验|核驗|verifies\b|to (?:confirm|verify|authenticate|log|sign|approve)\b)"#)
        private static let authentication = regex(
            #"登录|登入|登錄|身份验证|身份驗證|身分驗證|验证身份|验证您的身份|确认本人|確認本人|认证|認證|验证(?:支付|本次|页面|新号码|您的所有权)|驗證支付|设备验证|核验|核驗|授权|授權|重置密码|重置页面|账户恢复|账户验证|解除账号锁定|账号安全|改绑账户|受信任|本次支付"#
                + #"|\b(?:sign[ -]?in|log[ -]?in(?:to)?|verif(?:y|ies|ication)|authenticat(?:e|ion)|account recovery|prove ownership|recovery of (?:your )?account|reset (?:your )?password|(?:confirm|approve) (?:your |the |this )?(?:payment|transfer|purchase|debit|account))\b"#
                + #"|認証|ログイン|인증|로그인|v[ée]rifi|connexion|anmeld|iniciar sesi[óo]n|подтвержд|вход|verifikasi|xác minh|ยืนยัน|التحقق"#
        )
        private static let directAction = regex(#"(?:身份验证|身分驗證|身份驗證|\bauthenticate with|\bverify (?:your )?(?:account|identity) with)[ :]*$"#)
        // A pending request can introduce a second sentence. Cross that boundary
        // only for a direct instruction with an approval or a short time limit.
        private static let pendingRequest = regex(
            #"(?:\b(?:log[ -]?in|sign[ -]?in|authentication) (?:request|attempt pending)|(?:登录|登入|登錄|认证|認證)(?:请求|請求))[.。!！\n] *(?:(?:please )?(?:provide|enter|type|input) |请(?:在[\p{Han}]{1,8})?(?:输入|填写)|請(?:在[\p{Han}]{1,8})?(?:輸入|填寫)) *$"#
        )
        private static let approval = regex(
            #"^ *(?:to (?:approve|authorize|confirm) (?:it|this|the request)\b|(?:on (?:your|this|the) (?:device|phone) )?within [0-9]{1,2} (?:minutes?|mins?)\b|以?(?:确认|確認|批准)(?:登录|登入|本次请求|本次請求))"#
        )
        private static let changeContact = regex(
            #"(?:正在|本次|为|為)(?:更换|更換|变更|變更|修改|改绑|改綁)(?:联系|聯絡|绑定|綁定|安全)?(?:邮箱|郵箱|電郵|电子邮件|手机号|手機號|手机号码|手機號碼)"#
        )
        private static let sentence = "。.!?！？;；\r\n"
        var hasAuthenticationAction: Bool {
            let before = left.split(omittingEmptySubsequences: false, whereSeparator: Self.sentence.contains).last ?? ""
            let after = right.prefix { !Self.sentence.contains($0) }
            if Self.directAction.matches(before) { return true }
            if Self.pendingRequest.matches(left), Self.approval.matches(after) || Self.lifetime.matches(after) {
                return true
            }
            let hasInput = Self.actionBefore.matches(before)
            if hasInput, Self.changeContact.matches(before) { return true }
            guard hasInput || Self.actionAfter.matches(after) else { return false }
            return Self.authentication.matches(before) || Self.authentication.matches(after)
        }
    }
}

private extension NSRegularExpression {
    func matches(_ fragment: Substring) -> Bool {
        let text = String(fragment)
        return firstMatch(in: text, range: NSRange(text.startIndex..., in: text)) != nil
    }
}
