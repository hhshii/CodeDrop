import SwiftUI

struct PressFeedbackStyle: ButtonStyle {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.72 : 1)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.98 : 1)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }
}

struct FlowButtonStyle: ButtonStyle {
    var tint: Color = DesignTokens.Colors.action
    var foreground: Color = .white
    var border: Color = .clear
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline)
            .multilineTextAlignment(.center)
            .foregroundStyle(enabled ? foreground : DesignTokens.Colors.secondaryText)
            .padding(.horizontal, 21)
            .padding(.vertical, 8)
            .frame(minHeight: DesignTokens.Layout.primaryHeight)
            .background {
                Capsule().fill(enabled ? tint : DesignTokens.Colors.ink.opacity(0.08))
                    .overlay { Capsule().fill(.black.opacity(configuration.isPressed ? 0.12 : 0)) }
                    .overlay { Capsule().strokeBorder(border, lineWidth: 0.85) }
            }
            .contentShape(.capsule)
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }
}

struct CompactPillLabel: View {
    let title: LocalizedStringKey
    var prominence: CompactPillButtonStyle.Prominence = .secondary

    init(_ title: LocalizedStringKey, prominence: CompactPillButtonStyle.Prominence = .secondary) {
        self.title = title
        self.prominence = prominence
    }

    var body: some View {
        Text(title)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(prominence == .prominent ? Color.white : DesignTokens.Colors.brandAccent)
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(
                prominence == .prominent ? DesignTokens.Colors.action : DesignTokens.Colors.accentSoft,
                in: Capsule()
            )
            .contentShape(.capsule)
    }
}

struct CompactPillButtonStyle: ButtonStyle {
    enum Prominence {
        case prominent
        case secondary
    }

    var prominence: Prominence = .secondary
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .fixedSize(horizontal: true, vertical: false)
            .foregroundStyle(foregroundColor)
            .padding(.horizontal, 14)
            .frame(minHeight: 32)
            .background(backgroundColor, in: Capsule())
            .opacity(configuration.isPressed ? 0.78 : (isEnabled ? 1 : 0.45))
            .scaleEffect(configuration.isPressed && !reduceMotion ? 0.96 : 1)
            .contentShape(.capsule)
            .animation(reduceMotion ? nil : DesignTokens.Motion.press, value: configuration.isPressed)
    }

    private var foregroundColor: Color {
        switch prominence {
        case .prominent:
            return .white
        case .secondary:
            return DesignTokens.Colors.brandAccent
        }
    }

    private var backgroundColor: Color {
        switch prominence {
        case .prominent:
            return DesignTokens.Colors.action
        case .secondary:
            return DesignTokens.Colors.accentSoft
        }
    }
}

/// The mark is a visual cue only. Service names in a message are self-reported.
struct ServiceGlyph: View {
    let entry: CapturedCode
    var size: CGFloat = 40
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        let identity = ServiceVisualIdentity.resolve(for: entry)
        let corner = size * 0.30
        let shape = RoundedRectangle(cornerRadius: corner, style: .continuous)

        ZStack {
            shape.fill(
                LinearGradient(
                    colors: [identity.palette.top, identity.palette.bottom],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )

            switch identity.emblem {
            case .symbol(let name):
                Image(systemName: name)
                    .font(.system(size: size * 0.44, weight: .semibold))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.white)
            case .geometric(let pattern):
                GeometricServiceEmblem(pattern: pattern, size: size)
            }
        }
        .overlay {
            shape.strokeBorder(
                LinearGradient(
                    colors: [
                        .white.opacity(colorScheme == .dark ? 0.28 : 0.48),
                        .white.opacity(0.06)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                ),
                lineWidth: 0.75
            )
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

private struct ServiceVisualIdentity {
    struct Palette {
        let top: Color
        let bottom: Color
    }

    enum GeometricPattern: Int, CaseIterable {
        case overlappingCards
        case keyMatrix
        case interlockingCircles
        case layeredDiamonds
        case signalPulse
        case otpCapsule
    }

    enum Emblem {
        case symbol(String)
        case geometric(GeometricPattern)
    }

    let palette: Palette
    let emblem: Emblem

    // Curated Apple-aligned gradient palettes (vibrant, balanced in Light & Dark)
    private static let azure = Palette(top: Color(red: 0.24, green: 0.65, blue: 1.00), bottom: Color(red: 0.00, green: 0.42, blue: 0.92))
    private static let cyan = Palette(top: Color(red: 0.18, green: 0.84, blue: 0.92), bottom: Color(red: 0.04, green: 0.56, blue: 0.90))
    private static let mint = Palette(top: Color(red: 0.19, green: 0.83, blue: 0.59), bottom: Color(red: 0.06, green: 0.60, blue: 0.46))
    private static let coral = Palette(top: Color(red: 1.00, green: 0.47, blue: 0.36), bottom: Color(red: 0.89, green: 0.24, blue: 0.28))
    private static let amber = Palette(top: Color(red: 1.00, green: 0.70, blue: 0.22), bottom: Color(red: 0.90, green: 0.46, blue: 0.08))
    private static let indigo = Palette(top: Color(red: 0.45, green: 0.47, blue: 1.00), bottom: Color(red: 0.26, green: 0.25, blue: 0.84))
    private static let violet = Palette(top: Color(red: 0.74, green: 0.42, blue: 1.00), bottom: Color(red: 0.48, green: 0.20, blue: 0.86))
    private static let rose = Palette(top: Color(red: 1.00, green: 0.38, blue: 0.58), bottom: Color(red: 0.82, green: 0.18, blue: 0.42))

    private static let proceduralPalettes: [Palette] = [
        azure, cyan, mint, indigo, violet, coral, amber, rose
    ]

    private static let semanticRules: [(keywords: [String], symbol: String, palette: Palette)] = [
        // Banking & payments
        (["银行", "招行", "工行", "建行", "农行", "中行", "交行", "邮储", "平安", "中信", "浦发", "兴业", "光大", "民生", "广发", "华夏", "证券", "基金", "理财", "银联", "bank", "visa", "mastercard", "chase", "hsbc", "citi", "amex"],
         "building.columns.fill", mint),
        (["支付宝", "alipay", "微信支付", "财付通", "paypal", "stripe", "wise", "钱包", "支付", "wallet", "venmo", "revolut", "apple pay", "google pay"],
         "creditcard.fill", azure),
        // Shopping & delivery food
        (["淘宝", "天猫", "京东", "拼多多", "美团", "饿了么", "小红书", "得物", "闲鱼", "山姆", "盒马", "叮咚", "唯品会", "苏宁", "amazon", "ebay", "shopee", "shopify", "store", "shop", "mall"],
         "bag.fill", coral),
        // Express & parcel
        (["顺丰", "中通", "圆通", "韵达", "申通", "极兔", "邮政", "ems", "菜鸟", "丰巢", "快递", "驿站", "fedex", "ups", "dhl", "express", "parcel", "delivery"],
         "shippingbox.fill", amber),
        // Travel & transport
        (["12306", "铁路", "国航", "东航", "南航", "海航", "春秋", "航空", "携程", "飞猪", "去哪儿", "同程", "airbnb", "booking", "trip", "flight", "airline", "酒店"],
         "airplane", cyan),
        (["滴滴", "高德", "曹操", "享道", "t3出行", "哈啰", "uber", "lyft", "grab", "打车", "出行", "租车", "停车"],
         "car.fill", cyan),
        // Developer, cloud & AI
        (["github", "gitlab", "bitbucket", "vercel", "cloudflare", "aws", "azure", "docker", "npm", "openai", "claude", "anthropic", "cursor", "linear", "figma", "notion", "slack", "阿里云", "腾讯云", "华为云", "百度云", "火山引擎", "飞书", "钉钉", "cloud"],
         "terminal.fill", indigo),
        // Apple / account security / mail
        (["apple", "icloud", "google", "gmail", "microsoft", "outlook", "yahoo", "proton", "qq邮箱", "网易邮箱", "163", "126", "邮箱", "mail"],
         "key.fill", azure),
        // Carriers & telecom
        (["中国移动", "中国联通", "中国电信", "中国广电", "移动", "联通", "电信", "10086", "10010", "10000", "verizon", "t-mobile", "telecom"],
         "antenna.radiowaves.left.and.right", cyan),
        // Social & video
        (["微信", "wechat", "qq", "telegram", "whatsapp", "discord", "twitter", "instagram", "facebook", "meta", "tiktok", "抖音", "微博", "知乎", "快手", "b站", "哔哩哔哩", "bilibili", "douyin"],
         "bubble.left.and.bubble.right.fill", violet),
        // Gaming & entertainment
        (["steam", "playstation", "nintendo", "xbox", "epic", "米哈游", "hoyoverse", "网易游戏", "腾讯游戏", "riot", "blizzard", "spotify", "netflix", "爱奇艺", "优酷", "芒果", "游戏", "game"],
         "gamecontroller.fill", rose),
        // Gov, medical & campus
        (["医院", "医保", "交管", "12123", "政务", "税务", "社保", "公积金", "公安", "大学", "学院", "校园", "教务"],
         "shield.lefthalf.filled", indigo),
    ]

    static func resolve(for entry: CapturedCode) -> ServiceVisualIdentity {
        if let rawService = entry.service?.trimmingCharacters(in: .whitespacesAndNewlines), !rawService.isEmpty {
            let lowered = rawService.lowercased()
            for rule in semanticRules where rule.keywords.contains(where: { matches($0, in: lowered) }) {
                return ServiceVisualIdentity(palette: rule.palette, emblem: .symbol(rule.symbol))
            }
            // Deterministic geometric emblem keyed to service name so the same sender always shares one signature mark.
            let hash = stableHash(lowered)
            let palette = proceduralPalettes[Int(hash % UInt64(proceduralPalettes.count))]
            let patterns = GeometricPattern.allCases
            let pattern = patterns[Int((hash / 11) % UInt64(patterns.count))]
            return ServiceVisualIdentity(palette: palette, emblem: .geometric(pattern))
        }

        if entry.source == .manual {
            return ServiceVisualIdentity(palette: indigo, emblem: .symbol("key.horizontal.fill"))
        }
        return ServiceVisualIdentity(palette: azure, emblem: .geometric(.overlappingCards))
    }

    /// Latin keywords must start a word ("ups" is not in "groups", "chase" is not in "purchase"),
    /// and short ones must also end it ("ems" is not in "emsisoft"). "bank" and "mail" are common
    /// suffixes ("Commerzbank", "Hotmail"), and Chinese has no word boundaries.
    private static func matches(_ keyword: String, in name: String) -> Bool {
        guard keyword.utf8.allSatisfy({ $0 < 128 }), keyword != "bank", keyword != "mail" else {
            return name.contains(keyword)
        }
        func isWordCharacter(_ character: Character) -> Bool {
            character.isASCII && (character.isLetter || character.isNumber)
        }
        var search = name.startIndex..<name.endIndex
        while let match = name.range(of: keyword, range: search) {
            let startsWord = match.lowerBound == name.startIndex
                || !isWordCharacter(name[name.index(before: match.lowerBound)])
            let endsWord = match.upperBound == name.endIndex || !isWordCharacter(name[match.upperBound])
            if startsWord && (endsWord || keyword.count > 3) { return true }
            search = match.upperBound..<name.endIndex
        }
        return false
    }

    private static func stableHash(_ text: String) -> UInt64 {
        // FNV-1a 64-bit hash: stable across launches (unlike Swift's randomized Hasher).
        var hash: UInt64 = 14_695_981_039_346_656_037
        for byte in text.utf8 {
            hash ^= UInt64(byte)
            hash &*= 1_099_511_628_211
        }
        return hash
    }
}

private struct GeometricServiceEmblem: View {
    let pattern: ServiceVisualIdentity.GeometricPattern
    let size: CGFloat

    var body: some View {
        switch pattern {
        case .overlappingCards:
            ZStack {
                RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
                    .fill(.white.opacity(0.42))
                    .frame(width: size * 0.50, height: size * 0.34)
                    .rotationEffect(.degrees(-10))
                    .offset(x: -size * 0.03, y: -size * 0.07)

                RoundedRectangle(cornerRadius: size * 0.11, style: .continuous)
                    .fill(.white.opacity(0.94))
                    .frame(width: size * 0.52, height: size * 0.36)
                    .offset(x: size * 0.02, y: size * 0.06)
            }

        case .keyMatrix:
            let dot = size * 0.165
            let gap = size * 0.11
            VStack(spacing: gap) {
                HStack(spacing: gap) {
                    Circle().fill(.white.opacity(0.96)).frame(width: dot, height: dot)
                    Circle().fill(.white.opacity(0.48)).frame(width: dot, height: dot)
                }
                HStack(spacing: gap) {
                    Circle().fill(.white.opacity(0.48)).frame(width: dot, height: dot)
                    Circle().fill(.white.opacity(0.96)).frame(width: dot, height: dot)
                }
            }

        case .interlockingCircles:
            let d = size * 0.36
            ZStack {
                Circle()
                    .fill(.white.opacity(0.46))
                    .frame(width: d, height: d)
                    .offset(x: -size * 0.11)
                Circle()
                    .fill(.white.opacity(0.92))
                    .frame(width: d, height: d)
                    .offset(x: size * 0.11)
            }

        case .layeredDiamonds:
            let side = size * 0.34
            let corner = size * 0.08
            ZStack {
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(.white.opacity(0.44))
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(45))
                    .offset(y: -size * 0.085)
                RoundedRectangle(cornerRadius: corner, style: .continuous)
                    .fill(.white.opacity(0.95))
                    .frame(width: side, height: side)
                    .rotationEffect(.degrees(45))
                    .offset(y: size * 0.085)
            }

        case .signalPulse:
            ZStack {
                Circle()
                    .stroke(.white.opacity(0.28), lineWidth: max(1.2, size * 0.045))
                    .frame(width: size * 0.62, height: size * 0.62)
                Circle()
                    .stroke(.white.opacity(0.55), lineWidth: max(1.2, size * 0.045))
                    .frame(width: size * 0.40, height: size * 0.40)
                Circle()
                    .fill(.white)
                    .frame(width: size * 0.19, height: size * 0.19)
            }

        case .otpCapsule:
            let dot = size * 0.105
            HStack(spacing: size * 0.065) {
                Circle().fill(.white).frame(width: dot, height: dot)
                Circle().fill(.white.opacity(0.85)).frame(width: dot, height: dot)
                Circle().fill(.white).frame(width: dot, height: dot)
            }
            .padding(.horizontal, size * 0.11)
            .padding(.vertical, size * 0.11)
            .background(.white.opacity(0.22), in: Capsule())
            .overlay {
                Capsule().strokeBorder(.white.opacity(0.55), lineWidth: max(0.9, size * 0.028))
            }
        }
    }
}

struct PrivateDigits: View {
    let value: String
    let size: CGFloat

    var body: some View {
        Text(verbatim: value)
            .font(.system(size: size, weight: .semibold, design: .rounded))
            .monospacedDigit()
            .tracking(-size * 0.022)
            .lineLimit(1)
            .minimumScaleFactor(0.32)
            .foregroundStyle(DesignTokens.Colors.ink)
            .environment(\.layoutDirection, .leftToRight)
            .speechSpellsOutCharacters()
            .privacySensitive()
    }
}

/// Displays when a code was synced: relative wording ("几秒钟前" / "N 分钟前") within the past hour,
/// transitioning cleanly to exact sync time once older.
struct SyncedTimeText: View {
    let date: Date
    var includeDate = true

    @Environment(\.calendar) private var calendar

    var body: some View {
        if Date.now.timeIntervalSince(date) < 3600 {
            TimelineView(.periodic(from: .now, by: 15)) { context in
                Text(label(relativeTo: context.date))
            }
        } else {
            Text(label(relativeTo: .now))
        }
    }

    private func label(relativeTo now: Date) -> String {
        let elapsed = now.timeIntervalSince(date)
        if elapsed >= -5 && elapsed < 60 {
            return String(localized: "几秒钟前")
        }
        if elapsed >= 60 && elapsed < 3600 {
            let minutes = Int(elapsed / 60)
            return String(localized: "\(minutes) 分钟前")
        }
        let timeString = date.formatted(date: .omitted, time: .shortened)
        guard includeDate else { return timeString }
        if calendar.isDateInToday(date) {
            return timeString
        }
        if calendar.isDateInYesterday(date) {
            return String(localized: "昨天 \(timeString)")
        }
        return date.formatted(.dateTime.month().day().hour().minute())
    }
}
