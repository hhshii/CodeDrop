import Foundation

let cases: [(name: String, message: String, expected: String?)] = [
    ("纯汉字日文标签", "【楽天】確認番号 014275", "014275"),
    // Original Chinese & English regressions
    ("验证码在前，括号内是服务及用途", "【示例】047281（示例账号登录验证码），此验证码只用于登录，请勿转发。", "047281"),
    ("全角数字与方括号标签", "【示例】０６１９４８［账户登入驗證碼］。", "061948"),
    ("中文括号里的纯验证码标签", "【示例】006715（验证码），请在 5 分钟内输入。", "006715"),
    ("英文括号标签", "Reference 985731. 031482 (Example verification code).", "031482"),
    ("腾讯云模板风格，码在前", "056731为您的登录验证码，请于 5 分钟内填写。", "056731"),
    ("品牌夹在中间的中文反向句式", "056731为您的微信登录验证码，请勿泄露。", "056731"),
    ("验证码在后", "重置密码时，请填写您的动态验证码：004285。", "004285"),
    ("括号内金额提示仍可匹配前方明确验证码", "验证码：098247（付款金额 2178 元）。", "098247"),
    ("括号内订单和取件标签", "563192（订单编号），027135（包裹取件码）。", nil),
    ("括号内安全提醒不标记前面的订单号", "563192（登录安全提醒：请勿泄露验证码）。", nil),
    ("括号内句子不等同于标签", "订单号 563192（请勿向任何人提供验证码）。", nil),
    ("拒绝两个不同而且明确标记的码", "047281（登录验证码），006715（注册验证码）。", nil),
    ("同一验证码重复出现", "047281（登录验证码），验证码：047281。", "047281"),
    ("订单号后紧跟中文逗号与验证码", "订单编号 951623，047281（登录验证码）。", "047281"),
    ("拒绝小数和长号码", "6451.72（验证码），电话号码 13800138000。", nil),
    ("小数的小数部分不是独立验证码", "1.234567（验证码）", nil),
    ("拒绝短数字", "123（登录验证码）。", nil),
    ("自动化不接收裸码", "047281", nil),

    // Grouped / Prefixed / WebOTP formats
    ("连字符分组 6 位码 (WhatsApp/Stripe)", "Your Stripe verification code is: 482-716.", "482716"),
    ("空格分组 6 位码 (Apple/Discord)", "Your Apple Account Code is: 482 716. Do not share it.", "482716"),
    ("空格分组 8 位码", "Your security code is 0012 3456.", "00123456"),
    ("Google G- 前缀码", "G-482716 is your Google verification code.", "482716"),
    ("OpenAI 英文长前缀", "Your OpenAI API verification code is: 729104", "729104"),
    ("动词引导英文验证码", "Use 519204 to verify your Microsoft account.", "519204"),
    ("Telegram 简短 code:", "Telegram code: 640192. Do not give this code to anyone.", "640192"),
    ("WebOTP 跨语言标准格式", "Unrecognized language text 9999\n@accounts.google.com #084219", "084219"),

    // Multilingual OTP recognition
    ("日语 認証コード", "【Amazon】認証コード：482716。このコードは他人と共有しないでください。", "482716"),
    ("日语 確認番号 + です", "LINEの認証番号は 903418 です。", "903418"),
    ("日语 反向句式", "482716 はあなたのGoogle確認コードです。", "482716"),
    ("韩语 Web발신 + 方括号码", "[Web발신] [네이버] 인증번호 [047281]을 입력해주세요.", "047281"),
    ("韩语 常规句式", "카카오 인증번호는 582910 입니다.", "582910"),
    ("法语 code de vérification", "Votre code de vérification Airbnb est 391842.", "391842"),
    ("德语 Bestätigungscode", "Ihr Bestätigungscode für DHL lautet 726491.", "726491"),
    ("西班牙语 código de verificación", "Tu código de verificación de Mercado Libre es 814920.", "814920"),
    ("葡萄牙语 código de verificação", "Seu código de verificação do Nubank é 625190.", "625190"),
    ("意大利语 codice di verifica", "Il tuo codice di verifica per Poste è 194827.", "194827"),
    ("荷兰语 verificatiecode", "Je verificatiecode is 748291.", "748291"),
    ("俄语 код подтверждения", "Код подтверждения для Telegram: 382910.", "382910"),
    ("土耳其语 doğrulama kodu", "Trendyol doğrulama kodunuz: 519382.", "519382"),
    ("波兰语 kod weryfikacyjny", "Twój kod weryfikacyjny to: 682914.", "682914"),
    ("印尼语 kode verifikasi", "Kode verifikasi Gojek Anda adalah 418293.", "418293"),
    ("越南语 mã xác minh", "Mã xác minh của Shopee là 294817.", "294817"),
    ("泰语 รหัสยืนยัน", "รหัสยืนยันของคุณคือ 638291", "638291"),
    ("阿拉伯语 + 阿拉伯数字", "رمز التحقق الخاص بك هو ٤٨٢٧١٦", "482716"),

    // Multilingual negative false-positive guards
    ("拒绝英文优惠码与订单号", "Order #482716 confirmed. Use promo code 5512 for 10% off.", nil),
    ("拒绝电话号码与日期", "Call 010-1234-5678 on 2026-12-12 for support.", nil),
    ("拒绝德语订单号", "Ihre Bestellnummer 482716 wurde versendet.", nil),
    ("拒绝银行卡尾号误判", "Your card ending in 4242 was charged $25.00.", nil),
]

var failures = 0
for test in cases + CodeFixtures.cases {
    let actual = OTPParser.code(in: test.message)
    let second = OTPParser.code(in: test.message)
    if actual != test.expected || second != actual {
        failures += 1
        print("失败 [OTP] \(test.name)。期望 \(test.expected ?? "nil")，实际 \(actual ?? "nil")。")
    }
}

if OTPParser.code(in: "０４７２８１", acceptsBareCode: true) != "047281" {
    failures += 1
    print("失败 手动输入必须保留前导零。")
}
if OTPParser.code(in: "482 716", acceptsBareCode: true) != "482716" {
    failures += 1
    print("失败 手动输入分组 6 位码应去空格。")
}

let serviceCases: [(name: String, message: String, expected: String?)] = [
    ("中文方括号签名", "【中国银行】验证码 0912", "中国银行"),
    ("中文尾置六角括号", "验证码 0012〖支付宝〗", "支付宝"),
    ("中文尾置带句号", "您的验证码是 482716。【阿里云】。", "阿里云"),
    ("新浪微博上下文", "【新浪】047281（微博登录验证码），仅限登录。", "微博"),
    ("新浪普通短信", "【新浪】短信验证码：1234", "新浪"),
    ("无括号中文括号内服务", "047281（微信登录验证码），5分钟有效。", "微信"),
    ("无括号中文正文品牌", "您的阿里云登录验证码为 482716", "阿里云"),
    ("英文方括号", "[Alipay] Your code is 0012", "Alipay"),
    ("英文 Your Brand verification code", "482716 is your GitHub verification code.", "GitHub"),
    ("英文 OpenAI API", "Your OpenAI API verification code is: 729104", "OpenAI"),
    ("英文 Apple Account", "Your Apple Account Code is: 482 716.", "Apple"),
    ("英文 Brand: 前缀", "PayPal: Your security code is 482716.", "PayPal"),
    ("英文 Discord security code", "Discord security code: 482 716", "Discord"),
    ("英文 Telegram code:", "Telegram code: 640192", "Telegram"),
    ("英文 to verify your Brand", "Use 519204 to verify your Microsoft account.", "Microsoft"),
    ("英文 G- 前缀 Google", "G-482716 is your Google verification code.", "Google"),
    ("WebOTP 域名识别", "Code: 482716\n@accounts.google.com #482716", "Google"),
    ("WebOTP 双后缀域名", "認証コード: 482716\n@login.rakuten.co.jp #482716", "Rakuten"),
    ("日语 双引号括号", "『楽天』認証コード: 482716", "楽天"),
    ("日语 鉤括弧", "「メルカリ」確認コードは 482716 です。", "メルカリ"),
    ("日语 Brandの認証", "LINEの認証番号は 903418 です。", "LINE"),
    ("日语 あなたのBrand", "482716 はあなたのGoogle確認コードです。", "Google"),
    ("日语 Yahoo! JAPAN", "Yahoo! JAPAN 確認コード: 482716", "Yahoo! JAPAN"),
    ("韩语 跳过 Web발신", "[Web발신] [네이버] 인증번호 [047281]을 입력해주세요.", "네이버"),
    ("韩语 无括号", "카카오 인증번호는 582910 입니다.", "카카오"),
    ("法语 Airbnb", "Votre code de vérification Airbnb est 391842.", "Airbnb"),
    ("德语 DHL", "Ihr Bestätigungscode für DHL lautet 726491.", "DHL"),
    ("西班牙语 Mercado Libre", "Tu código de verificación de Mercado Libre es 814920.", "Mercado Libre"),
    ("葡萄牙语 Nubank", "Seu código de verificação do Nubank é 625190.", "Nubank"),
    ("俄语 Telegram", "Код подтверждения для Telegram: 382910.", "Telegram"),
    ("无来源纯验证码", "验证码 1234", nil),
    ("纯英文无品牌", "Your verification code is 482716.", nil),
]

for test in serviceCases + ServiceFixtures.cases {
    let selected = OTPParser.code(in: test.message)
    let actual = MessageService.name(in: test.message, code: selected)
    if case let .found(_, name) = OTPParser.recognize(in: test.message, acceptsBareCode: false), name != test.expected {
        failures += 1
        print("失败 [联合识别] \(test.name)")
    }
    if actual != test.expected || MessageService.name(in: test.message) != test.expected {
        failures += 1
        print("失败 [Service] \(test.name)。期望 \(test.expected ?? "nil")，实际 \(actual ?? "nil")。")
    }
}

for test in ServiceFixtures.selected {
    let actual = MessageService.name(in: test.message, code: test.code)
    if actual != test.expected {
        failures += 1
        print("失败 [选中验证码的服务商] \(test.name)。期望 \(test.expected ?? "nil")，实际 \(actual ?? "nil")。")
    }
}

// Repeated templates must extract the new value, never lend it to a different context.
OTPParser.clearTemplates()
for (text, expected, service) in [
    ("【青松】认证码：000000，5分钟有效", "000000", "青松"),
    ("【青松】认证码：123456，5分钟有效", "123456", "青松"),
    ("【海棠】认证码：123456，5分钟有效", "123456", "海棠"),
    ("【青松】认证码：001255，5分钟有效", "001255", "青松"),
    ("Your GitHub verification code is 002347.", "002347", "GitHub"),
    ("Your GitHub verification code is 003921.", "003921", "GitHub")
] {
    guard case let .found(code, name) = OTPParser.recognize(in: text, acceptsBareCode: false),
          code == expected && name == service else {
        failures += 1
        print("失败 [同模板新验证码]")
        continue
    }
}
for text in ["【青松】取件码：123456，5分钟有效", "【青松】认证码：123456 或 654321，5分钟有效",
             "Your GitHub verification code is 003921. OTP: 982332", "003921", "【青松】认证码：123456789，5分钟有效"] {
    if case .found = OTPParser.recognize(in: text, acceptsBareCode: false) {
        failures += 1
        print("失败 [不同模板不能复用]")
    }
}

// Exercise all supported lengths across scripts and preserve initial zeroes.
let digitSets = ["0123456789", "０１２３４５６７８９", "٠١٢٣٤٥٦٧٨٩", "۰۱۲۳۴۵۶۷۸۹", "०१२३४५६७८९",
                 "০১২৩৪৫৬৭৮৯", "๐๑๒๓๔๕๖๗๘๙", "௦௧௨௩௪௫௬௭௮௯", "𝟘𝟙𝟚𝟛𝟜𝟝𝟞𝟟𝟠𝟡"]
for digits in digitSets {
    for length in 4...8 {
        let input = String(digits.prefix(length))
        let expected = String("01234567".prefix(length))
        let message = "【青松】订单号 938612，登录认证码：\(input)。"
        let code = OTPParser.code(in: message)
        if code != expected || MessageService.name(in: message, code: code) != "青松"
            || OTPParser.code(in: input, acceptsBareCode: true) != expected || OTPParser.code(in: input) != nil {
            failures += 1
            print("失败 [数字规范化] \(message)")
        }
    }
}

// A fallback must not get the opportunity to override a hard rejection.
let refused = ["OTP: 012345 or 678901", "验证码 0001，认证码 0002", "Your pickup code: 123456",
               "订单编号 123456", "验证码 123456789", "012345", String(repeating: "a", count: 4096) + " OTP: 012345"]
for message in refused {
    if OTPParser.code(in: message, infer: { _ in "123456" }) != nil {
        failures += 1
        print("失败 [强制拒绝] \(message.prefix(48))")
    }
}

// Model offsets are UTF-16 ranges into the normalized text, even after masking.
let textChecks: [(input: String, normalized: String, masked: String, candidates: [String])] = [
    ("🧾验证码012345。", "🧾验证码012345。", "🧾验证码000000。", ["012345"]),
    (" \tCafe\u{301}  ۰۱۴‑２７５\n", "Café 014-275", "Café 000-000", ["014-275"]),
    ("1️⃣ 1\u{301} OTP 0012 3456", "1️⃣ 1\u{301} OTP 0012 3456", "1️⃣ 1\u{301} OTP 0000 0000", ["0012 3456"]),
    ("A1234  /  1234B 1٫234567", "A1234 / 1234B 1٫234567", "A0000 / 0000B 0٫000000", []),
    ("码1234，码567890", "码1234、码567890", "码0000、码000000", ["1234", "567890"])
]
for check in textChecks {
    let normalized = OTPText.normalized(check.input)
    let masked = OTPText.maskedDigits(in: normalized)
    let ranges = OTPText.candidates(in: normalized)
    let offsets = ranges.map { NSRange($0, in: normalized) }
    if !normalized.utf8.elementsEqual(check.normalized.utf8) || !masked.utf8.elementsEqual(check.masked.utf8)
        || ranges.map({ String(normalized[$0]) }) != check.candidates
        || offsets != OTPText.candidates(in: masked).map({ NSRange($0, in: masked) }) {
        failures += 1
        print("失败 [文本规范化、掩码和范围] \(check.input)")
    }
}

// Option 3 regressions: colon-clause boundary, mixed CJK+ASCII script-mask fast path,
// and direct OTPCandidateScorer.evaluate checks.
let colonClauseCases: [(name: String, message: String, expected: String?)] = [
    ("冒号前取件提醒不污染后续登录验证码", "【快递】取件提醒：您的登录验证码为 123456", "123456"),
    ("英文冒号紧邻配送确认码仍拒绝", "Your delivery confirmation code: 123456", nil),
    ("中文冒号紧邻取件码仍拒绝", "取件码：123456", nil),
]
for test in colonClauseCases {
    let actual = OTPParser.code(in: test.message)
    if actual != test.expected {
        failures += 1
        print("失败 [冒号子句边界] \(test.name)。期望 \(test.expected ?? "nil")，实际 \(actual ?? "nil")。")
    }
}

let mixedScriptCases: [(name: String, message: String, expectedCode: String, expectedService: String)] = [
    ("中英混排 Apple 登录验证码", "【Apple】您的登录验证码是 482916，请勿泄露。", "482916", "Apple"),
    ("中英混排 GitHub 安全验证码", "【GitHub】安全验证码 918273", "918273", "GitHub"),
]
for test in mixedScriptCases {
    let normalized = OTPText.normalized(test.message)
    let mask = OTPLexiconAutomaton.scriptMask(of: normalized)
    if !mask.contains(.han) || !mask.contains(.asciiLetter)
        || !mask.isDisjoint(with: [.latinExtended, .cyrillic, .otherScript]) {
        failures += 1
        print("失败 [脚本掩码快路径] \(test.name)，mask=\(mask.rawValue)")
    }
    guard case let .found(code, service) = OTPParser.recognize(in: test.message, acceptsBareCode: false),
          code == test.expectedCode, service == test.expectedService else {
        failures += 1
        print("失败 [中英混排识别] \(test.name)")
        continue
    }
}

let scorerAcceptCases: [(name: String, message: String, expectedCode: String)] = [
    ("连字符分组零分词识别", "请在登录页面填入 014-275 完成验证", "014275"),
    ("双空格分组零分词识别", "请在登录页面填入 01 42 75 完成验证", "014275"),
    ("中文无空格紧贴数字识别", "为继续登录请输入014275", "014275"),
]
for test in scorerAcceptCases {
    let decision = OTPCandidateScorer.evaluate(in: OTPText.normalized(test.message))
    if case let .accept(code, _) = decision, code == test.expectedCode {
        continue
    }
    failures += 1
    print("失败 [Scorer Accept] \(test.name)。期望 .accept(\(test.expectedCode))，实际 \(decision)。")
}

let scorerRejectCases: [(name: String, message: String)] = [
    ("词边界负样本 barcode", "barcode 123456"),
    ("词边界负样本 shipping", "shipping 482916"),
    ("词边界负样本 photoshop", "photoshop 654321"),
    ("已完成状态负样本", "Your login was successful. Please enter 014275 in the form."),
    ("多候选二选一冲突拒绝", "登录验证码：014275 或 918273，5分钟内有效。"),
    ("双有效验证码低间隔冲突拒绝", "登录验证码 014275，注册验证码 918273。"),
    ("URL 内嵌参数硬负样本拒绝", "Verify your login at https://example.com/auth?code=014275"),
    ("发送目标号码硬负样本拒绝", "请将短信发至 106900 完成身份核验。"),
]
for test in scorerRejectCases {
    let decision = OTPCandidateScorer.evaluate(in: OTPText.normalized(test.message))
    if decision != .reject {
        failures += 1
        print("失败 [Scorer Reject] \(test.name)。期望 .reject，实际 \(decision)。")
    }
}

let option3Count = colonClauseCases.count + mixedScriptCases.count + scorerAcceptCases.count + scorerRejectCases.count
if failures > 0 { exit(1) }
print("\(cases.count + CodeFixtures.cases.count + 2) 项验证码识别 + \(serviceCases.count + ServiceFixtures.cases.count + ServiceFixtures.selected.count) 项服务商识别 + \(digitSets.count * 5) 项跨文字数字组合 + \(refused.count) 项拒绝回退 + \(textChecks.count) 项掩码和范围检查 + \(option3Count) 项 Option 3 专项回归全部通过")
