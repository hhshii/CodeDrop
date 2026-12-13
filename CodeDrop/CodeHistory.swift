import Foundation

struct ActivityDuration: RawRepresentable, Hashable {
    static let preferenceKey = "activityDurationSeconds"
    static let range = 30...3600
    static let presets = [30, 45, 60, 90, 120, 180, 300, 600, 900].compactMap(Self.init(rawValue:))
    static let defaultValue = Self(rawValue: 180)!

    let rawValue: Int

    init?(rawValue: Int) {
        guard Self.range.contains(rawValue) else { return nil }
        self.rawValue = rawValue
    }

    static func selected(in defaults: UserDefaults) -> Self {
        if defaults.object(forKey: preferenceKey) != nil {
            return Self(rawValue: defaults.integer(forKey: preferenceKey)) ?? defaultValue
        }
        let minutes = defaults.integer(forKey: "activityDurationMinutes")
        guard [1, 2, 3, 5].contains(minutes) else { return defaultValue }
        return Self(rawValue: minutes * 60) ?? defaultValue
    }

    var timeInterval: TimeInterval { TimeInterval(rawValue) }

    var label: String {
        let (minutes, seconds) = rawValue.quotientAndRemainder(dividingBy: 60)
        if minutes == 0 { return String(localized: "\(seconds) 秒") }
        if seconds == 0 { return String(localized: "\(minutes) 分钟") }
        return String(localized: "\(minutes) 分 \(seconds) 秒")
    }
}

struct CapturedCode: Codable, Identifiable, Equatable, Hashable {
    enum Source: String, Codable, Hashable {
        case shortcut, manual, legacy
    }

    let id: String
    let value: String
    let receivedAt: Date
    let expiresAt: Date
    let source: Source
    var service: String? = nil
    var dismissed: Bool? = nil

    var groupedDisplayValue: String {
        guard value.count >= 6 else { return value }
        let split = value.index(value.startIndex, offsetBy: value.count / 2)
        return "\(value[..<split]) \(value[split...])"
    }

    var isActive: Bool {
        expiresAt > .now
    }

    var displayOrigin: String {
        if let service, !service.isEmpty { return service }
        switch source {
        case .shortcut: return String(localized: "短信验证码")
        case .manual: return String(localized: "手动识别")
        case .legacy: return String(localized: "验证码")
        }
    }
}

enum MessageService {
    private static let bracketPairs: [(open: String, close: String)] = [
        ("【", "】"), ("〖", "〗"), ("[", "]"),
        ("『", "』"), ("「", "」"), ("〈", "〉"), ("《", "》")
    ]

    private static let carrierNoise: Set<String> = [
        "web발신", "국외발신", "국제발신", "광고", "성인",
        "sms", "notice", "alert", "info", "notification", "reminder", "warning",
        "通知", "提醒", "系统通知", "系統通知", "短信", "簡訊", "公告", "安全提醒", "温馨提示", "溫馨提示",
        "安全验证", "安全驗證", "登录保护", "登入保護", "个人信息保护", "身份验证", "身份驗證", "身份认证", "身份認證",
        "境外短信", "国际短信", "國際簡訊", "海外短信", "广告", "廣告", "sms alert", "security alert"
    ]

    private static let stopWords: Set<String> = [
        "your", "the", "this", "that", "a", "an", "my", "our", "new", "one",
        "account", "login", "log-in", "sign-in", "signin", "verification", "verify",
        "security", "confirmation", "confirm", "authentication", "auth", "access",
        "one-time", "onetime", "temporary", "temp", "single-use", "2fa", "mfa",
        "sms", "text", "message", "email", "phone", "mobile", "device", "app", "service",
        "code", "passcode", "password", "otp", "pin", "token", "id", "api",
        "use", "enter", "type", "input", "is", "are", "was", "for", "from", "with", "to", "in", "on", "at", "of",
        "est", "votre", "le", "la", "un", "une", "pour", "de",
        "ist", "ihr", "dein", "der", "die", "das", "für", "von", "lautet",
        "es", "tu", "su", "el", "para", "del",
        "é", "seu", "do", "da", "o",
        "è", "il", "tuo", "suo", "di", "per",
        "ваш", "твой", "код", "для", "от", "twój", "twoj", "uw", "je", "anda", "kode",
        "please", "here", "never", "not", "share", "valid", "expires", "sent", "requested", "following",
        "váš", "vas", "vás", "vaš", "din", "ditt", "dit", "jouw", "ihre", "sizin",
        "pickup", "delivery", "reservation", "collection", "postal", "discount", "promo", "zip", "coupon",
        "order", "ref", "reference", "transaction", "warning", "alert", "note", "notice", "reminder", "dear",
        "card", "bank", "payment", "request", "recovery", "reset", "activation", "two-factor", "pass",
        "口令", "通行证", "通行證", "手机号码", "信息", "短信通知", "提示", "一次性密码", "用户", "用戶", "支付", "交易", "本次登录",
        "新的", "业务", "業務", "访客", "訪客", "会员", "會員", "为您", "為您", "是您", "您在", "您本次",
        "登录时", "登入時", "登录验证", "登入驗證", "激活", "啟用", "另一个", "另一個", "이메일", "수신된",
        "您的", "你的", "本次", "当前", "當前", "本机", "本機", "短信", "簡訊", "手机", "手機",
        "账号", "帐号", "账户", "帳戶", "登录", "登入", "登錄", "注册", "註冊", "安全", "动态", "動態",
        "一次性", "验证码", "驗證碼", "校验码", "校驗碼", "动态码", "動態碼", "确认码", "確認碼", "请勿", "請勿",
        "アカウント", "あなた", "ログイン", "認証", "確認", "セキュリティ", "ワンタイム",
        "본인", "인증", "로그인", "보안", "확인", "일회용"
    ]

    private static let trailingFillers: [String] = [
        " account", " id", " api", " app", " service", " online", " banking", " security",
        "账号", "帐号", "账户", "帐户", "帳戶", "帳號", "アカウント", "계정"
    ]

    private static let canonicalBrands: [String: String] = [
        "apple": "Apple", "icloud": "Apple",
        "google": "Google", "gmail": "Google", "youtube": "YouTube",
        "github": "GitHub", "gitlab": "GitLab",
        "openai": "OpenAI", "chatgpt": "ChatGPT", "anthropic": "Claude", "claude": "Claude",
        "microsoft": "Microsoft", "outlook": "Microsoft", "live": "Microsoft", "azure": "Microsoft", "xbox": "Xbox",
        "amazon": "Amazon", "aws": "AWS",
        "meta": "Meta", "facebook": "Facebook", "instagram": "Instagram", "whatsapp": "WhatsApp", "threads": "Threads",
        "x": "X", "twitter": "X",
        "paypal": "PayPal", "stripe": "Stripe", "wise": "Wise", "revolut": "Revolut", "coinbase": "Coinbase", "binance": "Binance",
        "discord": "Discord", "telegram": "Telegram", "slack": "Slack", "signal": "Signal", "line": "LINE", "kakao": "Kakao",
        "uber": "Uber", "airbnb": "Airbnb", "booking": "Booking.com", "expedia": "Expedia", "grab": "Grab",
        "netflix": "Netflix", "spotify": "Spotify", "steam": "Steam", "nintendo": "Nintendo", "playstation": "PlayStation",
        "cloudflare": "Cloudflare", "vercel": "Vercel", "supabase": "Supabase", "figma": "Figma", "notion": "Notion", "linear": "Linear",
        "linkedin": "LinkedIn", "tiktok": "TikTok", "reddit": "Reddit", "snapchat": "Snapchat", "shopify": "Shopify",
        "yahoo": "Yahoo", "rakuten": "Rakuten", "mercari": "Mercari", "dhl": "DHL", "fedex": "FedEx", "ups": "UPS",
        "wechat": "WeChat", "weixin": "微信", "qq": "QQ", "tencent": "腾讯",
        "alipay": "Alipay", "taobao": "淘宝", "tmall": "天猫", "aliyun": "阿里云", "alibabacloud": "Alibaba Cloud",
        "jd": "京东", "meituan": "美团", "douyin": "抖音", "bilibili": "哔哩哔哩", "xiaohongshu": "小红书",
        "weibo": "微博", "sina": "新浪", "zhihu": "知乎", "baidu": "百度", "netease": "网易", "xiaomi": "小米", "huawei": "华为"
    ]

    private static let twoPartTLDs: Set<String> = [
        "co.jp", "ne.jp", "or.jp", "co.uk", "org.uk", "com.cn", "net.cn", "org.cn",
        "com.hk", "com.tw", "com.au", "com.br", "com.sg", "com.my", "co.kr", "co.in", "com.mx", "com.tr",
        "co.nz", "co.id", "com.ar", "com.sa", "co.za", "com.vn", "co.th", "com.ph", "com.pk"
    ]

    // A service belongs to the selected code. Don't borrow a signature, domain or
    // prefix from another message pasted into the same field.
    static func name(in text: String, code: String? = nil) -> String? {
        guard text.utf16.count <= 4_096 else { return nil }
        return name(in: OTPParser.Scan(OTPText.normalized(text)), code: code)
    }

    static func name(in scan: OTPParser.Scan, code: String?) -> String? {
        let normalized = scan.text
        guard !normalized.isEmpty else { return nil }
        let selected = messageSection(in: scan, code: code)
        let body = selected.hasPrefix("<#>")
            ? String(selected.dropFirst(3)).trimmingCharacters(in: .whitespacesAndNewlines)
            : selected
        if let signature = extractFromBrackets(in: body) {
            return applyContextOverrides(signature, in: body)
        }
        let hosts = Set(scan.web.compactMap { item in
            code == nil || item.code == code ? item.host.lowercased() : nil
        })
        if !hosts.isEmpty {
            guard let host = hosts.first, hosts.count == 1 else { return nil }
            return domainBrand(host)
        }

        if let header = capture(leadingColon, in: body), let brand = cleanCandidate(header) {
            return applyContextOverrides(brand, in: body)
        }

        let unchanged = body.utf8.count == normalized.utf8.count
        let labels = unchanged && !scan.numbers.isEmpty ? scan.labels : OTPParser.labelRanges(in: body)
        for label in labels {
            if let brand = adjacentBrand(to: label, in: body) { return brand }
        }
        // Short labels are useful for "Telegram code", but aren't authentication
        // evidence on their own. Never parse a short noun inside a longer label.
        for match in shortLabel.matches(in: body, range: NSRange(body.startIndex..., in: body)) {
            guard let range = Range(match.range, in: body), !labels.contains(where: { $0.overlaps(range) }) else { continue }
            if let brand = adjacentBrand(to: range, in: body) { return brand }
        }
        let numbers = unchanged ? scan.numbers : OTPText.candidates(in: body)
        if let number = numbers.first(where: {
            code == nil || OTPText.compactCode(String(body[$0])) == code
        }) {
            let right = String(body[number.upperBound...].prefix(64))
            if let raw = capture(serviceAfterNumber, in: right), let brand = cleanCandidate(raw) { return brand }
        }
        for pattern in actionPatterns {
            if let raw = capture(pattern, in: body), let brand = cleanCandidate(raw) { return brand }
        }
        if let prefix = capture(prefixedBrand, in: body) {
            return ["G": "Google", "FB": "Facebook", "IG": "Instagram", "WA": "WhatsApp", "TW": "X"][prefix]
        }
        return nil
    }

    private static func messageSection(in scan: OTPParser.Scan, code: String?) -> String {
        let text = scan.text
        guard let code, scan.numbers.count > 1 else { return text }
        var numbers = scan.numbers
        // A payment, order or card suffix in the same SMS doesn't start a new message.
        if numbers.count > 1, !text.contains(where: \.isNewline) {
            numbers = OTPParser.eligibleRanges(in: text)
        }
        guard numbers.count > 1, let index = numbers.firstIndex(where: {
            OTPText.compactCode(String(text[$0])) == code
        }) else { return text }

        let selected = numbers[index]
        let boundaries = "。!?;."
        var start = text.startIndex
        var end = text.endIndex
        if index > 0 {
            let gap = text[numbers[index - 1].upperBound..<selected.lowerBound]
            if let mark = gap.firstIndex(where: { $0.isNewline || boundaries.contains($0) }) {
                start = text.index(after: mark)
            }
        }
        if index + 1 < numbers.count {
            let gap = text[selected.upperBound..<numbers[index + 1].lowerBound]
            if let mark = gap.lastIndex(where: { $0.isNewline || boundaries.contains($0) }) {
                end = mark
            }
        }
        return String(text[start..<end]).trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func domainBrand(_ host: String) -> String? {
        let parts = host.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        let suffix = parts.suffix(2).joined(separator: ".")
        let offset = twoPartTLDs.contains(suffix) ? 3 : 2
        guard parts.count >= offset else { return nil }
        let label = String(parts[parts.count - offset])
        if let canonical = canonicalBrands[label] { return canonical }
        guard let name = cleanCandidate(label) else { return nil }
        return name.prefix(1).uppercased() + name.dropFirst()
    }

    private static let leadingColon = try! NSRegularExpression(
        pattern: #"^([\p{L}0-9][\p{L}\p{M}0-9 .&'!/+-]{0,23}):"#
    )
    private static let shortLabel = try! NSRegularExpression(
        pattern: #"(?i)\b(?:code|pin|passcode|otp|c[óo]digo|codice|код|kod|kode)\b"#
    )
    private static let prefixedBrand = try! NSRegularExpression(
        pattern: #"(?<![A-Za-z0-9])(G|FB|IG|WA|TW)-[0-9]{4,8}(?![A-Za-z0-9])"#
    )

    // Both sides share the parser's authentication noun. Only keep short name
    // phrases, with locale-specific possessives and prepositions outside the capture.
    private static let nameWord = #"(?:[\p{Lu}\p{Lt}]|[a-z]{1,3}(?=[A-Z])|[0-9]{1,3}(?=\p{L}))[\p{L}\p{M}0-9.&'’!-]{0,23}"#
    private static let namePhrase = nameWord
        + #"(?: +(?:(?:of|and|de|du|et|y|del|von|da|do|&) +)?(?!Anda\b|Is\b|Code\b)"# + nameWord + "){0,2}"
    private static let beforeLabel = try! NSRegularExpression(
        pattern: #"(?:^|[\s(\[【:。、,])("# + namePhrase + #")(?:['’]s)?[ \t-]+$"#
    )
    private static let afterLabel = try! NSRegularExpression(
        pattern: #"^[ \t]+(?:(?i:for(?: your)?|from|of|pour|de|para|do|da|di|per|f[üu]r|von|van|voor|dla|для|от|в|của|untuk|الخاص بك من|من|برای)[ \t]+|[dD]['’])?("#
            + namePhrase + #")(?=$|[\s:;,。、])"#
    )
    private static let serviceAfterNumber = try! NSRegularExpression(
        pattern: #"^ +(?i:for|from|pour|para|per|für|для) +("# + namePhrase + #")(?=$|[\s:;,。、])"#
    )
    private static let knownAfterLabel = try! NSRegularExpression(
        pattern: #"^ +(?i:for(?: your)?|from|pour|de|para|per|für|для) +([a-z0-9._-]{1,24})(?=$|[\s:;,。、])"#
    )
    private static let localizedAfterLabel = try! NSRegularExpression(
        pattern: #"^[ \t]*(?:(?:الخاص بك )?(?:من|لدى|لتطبيق|لـ)|برای|עבור|ของ(?!คุณ))[ \t]*([\p{Arabic}\p{Hebrew}\p{Thai}]{2,24})"#
    )
    private static let eastAsianBeforeLabel = try! NSRegularExpression(
        pattern: #"(?:^|[\s(\[\]【】「」:。、,]|(?<=[0-9])[是为為は])(?:[是为為]?(?:您的|你的)|は?あなたの)?(?![0-9]{4})([\p{Han}\p{Katakana}\p{Hiragana}\p{Hangul}A-Za-z0-9·.-]{2,24}?)(?:的|の|의)?[ \t]*$"#
    )
    private static let actionPatterns: [NSRegularExpression] = [
        try! NSRegularExpression(
            pattern: #"(?i:\b(?:to verify your|to sign[ -]?in to|to log[ -]?in to|for your|to log into|for (?:log(?:ging)?|sign(?:ing)?) ?in to|for login to))\s+("# + namePhrase + #")\b"#
        ),
        try! NSRegularExpression(
            pattern: #"(?:正在|欢迎|歡迎|用于|用於)(?:登录|登入|登錄|注册|註冊)[ \t]*([\p{Han}A-Za-z0-9·.-]{2,20})(?=[,、。\s]|$)"#
        )
    ]

    private static func adjacentBrand(to label: Range<String.Index>, in text: String) -> String? {
        let left = String(text[..<label.lowerBound].suffix(64))
        let right = String(text[label.upperBound...].prefix(64))
        if let raw = capture(knownAfterLabel, in: right), let known = canonicalBrands[raw] { return known }
        for (pattern, context) in [(afterLabel, right), (localizedAfterLabel, right),
                                   (beforeLabel, left), (eastAsianBeforeLabel, left)] {
            guard let raw = capture(pattern, in: context), let brand = cleanCandidate(raw) else { continue }
            if pattern === eastAsianBeforeLabel, raw.allSatisfy(\.isASCII),
               canonicalBrands[raw.lowercased()] == nil, raw.first?.isUppercase != true { continue }
            return brand
        }
        return nil
    }

    private static func capture(_ pattern: NSRegularExpression, in text: String) -> String? {
        guard let match = pattern.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              let range = Range(match.range(at: 1), in: text) else { return nil }
        return String(text[range])
    }

    private static func extractFromBrackets(in text: String) -> String? {
        // Scan up to 3 consecutive leading bracket groups to skip carrier tags like [Web발신] [네이버]
        var cursor = text[...]
        for _ in 0..<3 {
            let trimmedHead = cursor.drop(while: { $0.isWhitespace })
            var matchedAny = false
            for (open, close) in bracketPairs {
                guard trimmedHead.hasPrefix(open),
                      let end = trimmedHead.firstIndex(of: Character(close)) else { continue }
                matchedAny = true
                let raw = String(trimmedHead[trimmedHead.index(after: trimmedHead.startIndex)..<end])
                cursor = trimmedHead[trimmedHead.index(after: end)...]
                let candidate = raw.trimmingCharacters(in: .whitespaces)
                if carrierNoise.contains(candidate.lowercased()) {
                    break
                }
                if let valid = cleanCandidate(candidate, signed: true) {
                    return valid
                }
                break
            }
            if !matchedAny { break }
        }

        // Check trailing brackets (ignoring trailing period/exclamation marks)
        var tail = text[...]
        while let last = tail.last, "。.!！?？ \t\r\n".contains(last) {
            tail = tail.dropLast()
        }
        for (open, close) in bracketPairs {
            guard tail.hasSuffix(close),
                  let start = tail.lastIndex(of: Character(open)) else { continue }
            let raw = String(tail[tail.index(after: start)..<tail.index(before: tail.endIndex)])
            if let valid = cleanCandidate(raw, signed: true) {
                return valid
            }
        }
        return nil
    }

    private static let digitCount = try! NSRegularExpression(pattern: #"[0-9] *位"#)
    private static let warningWords = try! NSRegularExpression(
        pattern: "请|請|您的|你的|本次|正在|不要|切勿|泄露|洩露|提供|转发|轉發|有效|提醒|提示|用户|用戶|索要|索取|告知"
    )
    private static let sentenceWords = try! NSRegularExpression(
        pattern: "绑定|綁定|密码|密碼|填入|键入|輸入|输入|生成|操作|完成|修改|核验|核驗|发送|设备|訂單|订单|号码|號碼|记录|截止|通知|快递|一次性"
    )

    private static func cleanCandidate(_ raw: String, signed: Bool = false) -> String? {
        var value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        let originalKey = value.lowercased()
        guard (1...32).contains(value.count), !stopWords.contains(originalKey), !carrierNoise.contains(originalKey) else { return nil }
        if let known = canonicalBrands[originalKey] { return known }
        guard OTPParser.labelRanges(in: value).isEmpty,
              shortLabel.firstMatch(in: value, range: NSRange(value.startIndex..., in: value)) == nil else { return nil }
        if !signed {
            value = value.trimmingCharacters(in: CharacterSet(charactersIn: ".,:;!?-—–()[]【】「」『』\"'"))
            var key = value.lowercased()
            for filler in trailingFillers where key.hasSuffix(filler) && value.count > filler.count {
                value = String(value.dropLast(filler.count)).trimmingCharacters(in: .whitespaces)
                key = value.lowercased()
            }
            // English possessives and filler words can be inside a title-cased phrase.
            if value.hasSuffix("'s") || value.hasSuffix("’s") { value.removeLast(2) }
            if let first = value.firstIndex(of: " "),
               ["your", "the", "votre", "ihr", "dein", "tu", "su", "seu", "ваш", "twój"].contains(value[..<first].lowercased()) {
                value = String(value[value.index(after: first)...])
            }
        }
        let lower = value.lowercased()
        guard (1...28).contains(value.count), signed || value.count >= 2 || canonicalBrands[lower] != nil,
              value.contains(where: \.isLetter),
              value.unicodeScalars.allSatisfy({ CharacterSet.letters.contains($0) || CharacterSet.nonBaseCharacters.contains($0)
                  || CharacterSet.decimalDigits.contains($0) || " ·.&_'’-/!+".unicodeScalars.contains($0) }),
              !stopWords.contains(lower), !carrierNoise.contains(lower),
              !lower.split(separator: " ").allSatisfy({ stopWords.contains(String($0)) }),
              OTPText.compactCode(value).count < 4 else { return nil }
        if !value.utf8.allSatisfy({ $0 < 128 }) {
            let range = NSRange(value.startIndex..., in: value)
            if digitCount.firstMatch(in: value, range: range) != nil
                || warningWords.firstMatch(in: value, range: range) != nil
                || (!signed && sentenceWords.firstMatch(in: value, range: range) != nil) { return nil }
        }
        return canonicalBrands[lower] ?? value
    }

    private static func applyContextOverrides(_ value: String, in text: String) -> String {
        if value == "新浪微博" { return "微博" }
        if value == "新浪", ["微博登录", "微博登入", "微博登錄"].contains(where: text.contains) { return "微博" }
        return value
    }
}

struct CodeHistory {
    private let directory: URL
    private let legacyFile: URL

    init(
        directory: URL = .applicationSupportDirectory.appending(path: "CodeHistory", directoryHint: .isDirectory),
        legacyFile: URL = .cachesDirectory.appending(path: "current-code.json")
    ) {
        self.directory = directory
        self.legacyFile = legacyFile
    }

    func load() throws -> [CapturedCode] {
        do {
            return try JSONDecoder().decode([CapturedCode].self, from: Data(contentsOf: file))
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return try migrateLegacyCode()
        }
    }

    func save(_ history: [CapturedCode]) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var localDirectory = directory
        var resourceValues = URLResourceValues()
        resourceValues.isExcludedFromBackup = true
        try localDirectory.setResourceValues(resourceValues)
        try JSONEncoder().encode(history).write(
            to: file,
            options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication]
        )
    }

    private var file: URL { directory.appending(path: "codes.json") }

    private func migrateLegacyCode() throws -> [CapturedCode] {
        struct LegacyCode: Decodable {
            let id: String
            let value: String
            let expiresAt: Date
        }

        let data: Data
        do {
            data = try Data(contentsOf: legacyFile)
        } catch let error as CocoaError where error.code == .fileReadNoSuchFile {
            return []
        }
        let legacy = try JSONDecoder().decode(LegacyCode.self, from: data)
        let history = [CapturedCode(
            id: legacy.id,
            value: legacy.value,
            receivedAt: legacy.expiresAt.addingTimeInterval(-180),
            expiresAt: legacy.expiresAt,
            source: .legacy
        )]
        try save(history)
        try? FileManager.default.removeItem(at: legacyFile)
        return history
    }
}
