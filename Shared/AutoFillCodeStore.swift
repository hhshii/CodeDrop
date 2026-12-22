import Foundation
import Security

struct AutoFillCodeRecord: Codable, Identifiable, Equatable, Hashable, Sendable {
    let id: String
    let value: String
    let service: String?
    let displayOrigin: String
    let receivedAt: Date
    let expiresAt: Date
    let domains: [String]

    var groupedValue: String {
        guard value.count >= 6 else { return value }
        let split = value.index(value.startIndex, offsetBy: value.count / 2)
        return "\(value[..<split]) \(value[split...])"
    }

    var hasResolvedProvider: Bool {
        guard let service = service?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return !service.isEmpty
    }

    var providerLabel: String {
        if let service = service?.trimmingCharacters(in: .whitespacesAndNewlines), !service.isEmpty {
            return service
        }
        return displayOrigin
    }

    func isActive(at date: Date = .now) -> Bool {
        expiresAt > date
    }

    func matchScore(for hosts: [String]) -> Int {
        let normalizedHosts = ServiceDomainCatalog.normalizedRequestHosts(from: hosts)
        guard !normalizedHosts.isEmpty else { return 0 }

        let normalizedDomains = ServiceDomainCatalog.normalizedRequestHosts(from: domains)
        let compactService = Self.normalizedServiceStem(service)
        var best = 0

        for host in normalizedHosts {
            for domain in normalizedDomains {
                if host == domain {
                    return 3
                }
                if host.hasSuffix("." + domain) || domain.hasSuffix("." + host) {
                    best = max(best, 2)
                }
            }

            if best < 1,
               normalizedDomains.isEmpty,
               let compactService,
               let stem = ServiceDomainCatalog.registrableStem(of: host),
               stem == compactService {
                best = 1
            }
        }
        return best
    }

    private static func normalizedServiceStem(_ service: String?) -> String? {
        guard let raw = service?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        let compact = raw.lowercased().replacingOccurrences(of: " ", with: "")
        guard compact.count >= 3, compact.count <= 63 else { return nil }
        guard compact.first != "-", compact.last != "-" else { return nil }
        for scalar in compact.unicodeScalars {
            let isLower = (0x61...0x7A).contains(scalar.value)
            let isDigit = (0x30...0x39).contains(scalar.value)
            let isHyphen = scalar.value == 0x2D
            guard isLower || isDigit || isHyphen else { return nil }
        }
        return compact
    }
}

/// Curated service-name to canonical domain catalog for AutoFill credential matching.
enum ServiceDomainCatalog: Sendable {
    /// Valid RFC-1035 fallback domain owned by CodeDrop for named services without a mapped domain.
    static let fallbackDomain = "codedrop.fawen.app"

    private struct Entry: Sendable {
        let aliases: [String]
        let domains: [String]
    }

    private static let entries: [Entry] = [
        // Global platforms & developer services
        Entry(aliases: ["apple", "icloud", "apple id", "apple account", "app store"], domains: ["apple.com", "icloud.com"]),
        Entry(aliases: ["google", "gmail", "google account"], domains: ["google.com"]),
        Entry(aliases: ["youtube"], domains: ["youtube.com", "google.com"]),
        Entry(aliases: ["github"], domains: ["github.com"]),
        Entry(aliases: ["gitlab"], domains: ["gitlab.com"]),
        Entry(aliases: ["openai", "chatgpt"], domains: ["openai.com", "chatgpt.com"]),
        Entry(aliases: ["claude", "anthropic"], domains: ["claude.ai", "anthropic.com"]),
        Entry(aliases: ["microsoft", "outlook", "live", "azure", "office", "xbox"], domains: ["microsoft.com", "live.com", "microsoftonline.com"]),
        Entry(aliases: ["amazon"], domains: ["amazon.com"]),
        Entry(aliases: ["aws", "amazon web services"], domains: ["aws.amazon.com", "amazon.com"]),
        Entry(aliases: ["cloudflare"], domains: ["cloudflare.com"]),
        Entry(aliases: ["vercel"], domains: ["vercel.com"]),
        Entry(aliases: ["supabase"], domains: ["supabase.com"]),
        Entry(aliases: ["figma"], domains: ["figma.com"]),
        Entry(aliases: ["notion"], domains: ["notion.so"]),
        Entry(aliases: ["linear"], domains: ["linear.app"]),
        Entry(aliases: ["paypal"], domains: ["paypal.com"]),
        Entry(aliases: ["stripe"], domains: ["stripe.com"]),
        Entry(aliases: ["wise", "transferwise"], domains: ["wise.com"]),
        Entry(aliases: ["revolut"], domains: ["revolut.com"]),
        Entry(aliases: ["coinbase"], domains: ["coinbase.com"]),
        Entry(aliases: ["binance"], domains: ["binance.com"]),
        Entry(aliases: ["discord"], domains: ["discord.com"]),
        Entry(aliases: ["telegram"], domains: ["telegram.org"]),
        Entry(aliases: ["whatsapp"], domains: ["whatsapp.com"]),
        Entry(aliases: ["slack"], domains: ["slack.com"]),
        Entry(aliases: ["signal"], domains: ["signal.org"]),
        Entry(aliases: ["line"], domains: ["line.me"]),
        Entry(aliases: ["kakao", "kakaotalk"], domains: ["kakao.com"]),
        Entry(aliases: ["x", "twitter"], domains: ["x.com", "twitter.com"]),
        Entry(aliases: ["meta", "facebook"], domains: ["facebook.com", "meta.com"]),
        Entry(aliases: ["instagram"], domains: ["instagram.com"]),
        Entry(aliases: ["threads"], domains: ["threads.net"]),
        Entry(aliases: ["linkedin"], domains: ["linkedin.com"]),
        Entry(aliases: ["tiktok"], domains: ["tiktok.com"]),
        Entry(aliases: ["reddit"], domains: ["reddit.com"]),
        Entry(aliases: ["snapchat"], domains: ["snapchat.com"]),
        Entry(aliases: ["steam"], domains: ["steampowered.com", "steamcommunity.com"]),
        Entry(aliases: ["nintendo"], domains: ["nintendo.com"]),
        Entry(aliases: ["playstation", "sony"], domains: ["playstation.com", "sony.com"]),
        Entry(aliases: ["netflix"], domains: ["netflix.com"]),
        Entry(aliases: ["spotify"], domains: ["spotify.com"]),
        Entry(aliases: ["uber"], domains: ["uber.com"]),
        Entry(aliases: ["airbnb"], domains: ["airbnb.com"]),
        Entry(aliases: ["booking", "booking.com"], domains: ["booking.com"]),
        Entry(aliases: ["expedia"], domains: ["expedia.com"]),
        Entry(aliases: ["grab"], domains: ["grab.com"]),
        Entry(aliases: ["shopify"], domains: ["shopify.com"]),
        Entry(aliases: ["yahoo"], domains: ["yahoo.com"]),
        Entry(aliases: ["rakuten"], domains: ["rakuten.co.jp", "rakuten.com"]),
        Entry(aliases: ["mercari"], domains: ["mercari.com", "mercari.jp"]),
        Entry(aliases: ["dhl"], domains: ["dhl.com"]),
        Entry(aliases: ["fedex"], domains: ["fedex.com"]),
        Entry(aliases: ["ups"], domains: ["ups.com"]),

        // Chinese consumer, cloud & internet services
        Entry(aliases: ["微信", "微信支付", "wechat", "weixin"], domains: ["weixin.qq.com", "wechat.com"]),
        Entry(aliases: ["qq", "腾讯", "tencent"], domains: ["qq.com", "tencent.com"]),
        Entry(aliases: ["腾讯云", "tencent cloud"], domains: ["cloud.tencent.com", "tencent.com"]),
        Entry(aliases: ["支付宝", "alipay"], domains: ["alipay.com"]),
        Entry(aliases: ["淘宝", "淘宝网", "taobao"], domains: ["taobao.com"]),
        Entry(aliases: ["天猫", "tmall"], domains: ["tmall.com", "taobao.com"]),
        Entry(aliases: ["闲鱼", "xianyu"], domains: ["goofish.com", "taobao.com"]),
        Entry(aliases: ["阿里云", "aliyun", "alibaba cloud", "alibabacloud"], domains: ["aliyun.com", "alibabacloud.com"]),
        Entry(aliases: ["阿里巴巴", "1688", "alibaba"], domains: ["alibaba.com", "1688.com"]),
        Entry(aliases: ["钉钉", "dingtalk"], domains: ["dingtalk.com"]),
        Entry(aliases: ["京东", "京东金融", "jd"], domains: ["jd.com"]),
        Entry(aliases: ["美团", "大众点评", "meituan"], domains: ["meituan.com"]),
        Entry(aliases: ["饿了么", "eleme"], domains: ["ele.me"]),
        Entry(aliases: ["拼多多", "pinduoduo", "pdd"], domains: ["pinduoduo.com", "yangkeduo.com"]),
        Entry(aliases: ["抖音", "字节跳动", "douyin"], domains: ["douyin.com"]),
        Entry(aliases: ["飞书", "feishu", "lark"], domains: ["feishu.cn", "larksuite.com"]),
        Entry(aliases: ["哔哩哔哩", "b站", "bilibili"], domains: ["bilibili.com"]),
        Entry(aliases: ["小红书", "xiaohongshu"], domains: ["xiaohongshu.com"]),
        Entry(aliases: ["微博", "新浪", "新浪微博", "weibo", "sina"], domains: ["weibo.com", "sina.com.cn"]),
        Entry(aliases: ["知乎", "zhihu"], domains: ["zhihu.com"]),
        Entry(aliases: ["百度", "百度网盘", "baidu"], domains: ["baidu.com"]),
        Entry(aliases: ["网易", "网易云音乐", "网易邮箱", "netease"], domains: ["163.com", "netease.com"]),
        Entry(aliases: ["小米", "xiaomi"], domains: ["mi.com", "xiaomi.com"]),
        Entry(aliases: ["华为", "huawei"], domains: ["huawei.com"]),
        Entry(aliases: ["携程", "ctrip", "trip.com"], domains: ["ctrip.com", "trip.com"]),
        Entry(aliases: ["滴滴", "滴滴出行", "didi"], domains: ["didiglobal.com", "xiaojukeji.com"]),
        Entry(aliases: ["豆瓣", "douban"], domains: ["douban.com"]),
        Entry(aliases: ["高德", "高德地图", "amap"], domains: ["amap.com"]),
        Entry(aliases: ["12306", "铁路12306", "中国铁路"], domains: ["12306.cn"]),
        Entry(aliases: ["顺丰", "顺丰速运", "sf express"], domains: ["sf-express.com"]),
        Entry(aliases: ["交管12123"], domains: ["122.gov.cn"]),

        // Chinese banks & telecoms
        Entry(aliases: ["招商银行", "招行", "cmb"], domains: ["cmbchina.com"]),
        Entry(aliases: ["工商银行", "中国工商银行", "工行", "icbc"], domains: ["icbc.com.cn"]),
        Entry(aliases: ["建设银行", "中国建设银行", "建行", "ccb"], domains: ["ccb.com"]),
        Entry(aliases: ["中国银行", "中行", "boc"], domains: ["boc.cn"]),
        Entry(aliases: ["农业银行", "中国农业银行", "农行", "abc"], domains: ["abchina.com"]),
        Entry(aliases: ["交通银行", "交行", "bankcomm"], domains: ["bankcomm.com"]),
        Entry(aliases: ["邮储银行", "中国邮政储蓄银行", "psbc"], domains: ["psbc.com"]),
        Entry(aliases: ["平安银行", "中国平安", "pingan"], domains: ["pingan.com"]),
        Entry(aliases: ["浦发银行", "spdb"], domains: ["spdb.com.cn"]),
        Entry(aliases: ["中信银行", "citic"], domains: ["citicbank.com"]),
        Entry(aliases: ["光大银行", "中国光大银行", "cebbank"], domains: ["cebbank.com"]),
        Entry(aliases: ["民生银行", "中国民生银行", "cmbc"], domains: ["cmbc.com.cn"]),
        Entry(aliases: ["兴业银行", "cib"], domains: ["cib.com.cn"]),
        Entry(aliases: ["广发银行", "cgb"], domains: ["cgbchina.com.cn"]),
        Entry(aliases: ["中国移动", "china mobile"], domains: ["10086.cn"]),
        Entry(aliases: ["中国联通", "china unicom"], domains: ["10010.com"]),
        Entry(aliases: ["中国电信", "china telecom"], domains: ["189.cn"]),
    ]

    private static let exactLookup: [String: [String]] = {
        var map: [String: [String]] = [:]
        for entry in entries {
            for alias in entry.aliases {
                map[alias] = entry.domains
            }
        }
        return map
    }()

    /// Resolves canonical domains for a recognized service name or host string.
    static func domains(for service: String?) -> [String] {
        guard let raw = service?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return []
        }

        var resolved: [String] = []
        let lowered = raw.lowercased()

        // 1. Exact alias match
        if let matched = exactLookup[lowered] {
            appendUnique(matched, to: &resolved)
        }

        // 2. Direct host/URL normalization if service already looks like a domain
        if let normalizedHost = normalizedDomain(from: raw) {
            appendUnique([normalizedHost], to: &resolved)
            // Expand to the single most-specific brand entry whose canonical domain matches
            // normalizedHost (e.g. mail.google.com -> google.com, console.aws.amazon.com -> aws.amazon.com + amazon.com),
            // avoiding cross-TLD collisions on short stems and sibling brand bleed (e.g. google.com -> youtube.com).
            var bestEntryDomains: [String]?
            var bestMatchLength = 0
            for entry in entries {
                for domain in entry.domains where normalizedHost == domain || normalizedHost.hasSuffix("." + domain) {
                    if domain.count > bestMatchLength {
                        bestMatchLength = domain.count
                        bestEntryDomains = entry.domains
                    }
                }
            }
            if let bestEntryDomains {
                appendUnique(bestEntryDomains, to: &resolved)
            }
        }

        // 3. Controlled substring / token matching for compound service labels (e.g. "招商银行信用卡", "Apple ID")
        if resolved.isEmpty {
            let tokens = Set(lowered.split { !$0.isLetter && !$0.isNumber }.map(String.init))
            for entry in entries {
                for alias in entry.aliases {
                    let isASCII = alias.allSatisfy(\.isASCII)
                    if isASCII {
                        // Require exact token match for ASCII aliases to avoid false positives like "x" in "example".
                        if alias.count >= 2 && tokens.contains(alias) {
                            appendUnique(entry.domains, to: &resolved)
                            break
                        }
                    } else if alias.count >= 2 && lowered.contains(alias) {
                        appendUnique(entry.domains, to: &resolved)
                        break
                    }
                }
            }
        }

        return resolved
    }

    private static let twoPartPublicSuffixes: Set<String> = [
        "com.cn", "net.cn", "org.cn", "gov.cn", "edu.cn", "ac.cn",
        "co.jp", "ne.jp", "or.jp", "go.jp", "ac.jp",
        "co.uk", "org.uk", "gov.uk", "ac.uk",
        "com.hk", "org.hk", "gov.hk", "edu.hk",
        "com.tw", "org.tw", "gov.tw", "edu.tw",
        "com.au", "net.au", "org.au", "gov.au",
        "com.sg", "co.kr", "com.br", "com.mx",
    ]

    /// Normalizes incoming service identifiers into unique real request hosts,
    /// dropping CodeDrop's internal fallback domain.
    static func normalizedRequestHosts(from serviceIdentifiers: [String]) -> [String] {
        var hosts: [String] = []
        for raw in serviceIdentifiers {
            guard let host = normalizedDomain(from: raw),
                  host != fallbackDomain else {
                continue
            }
            if !hosts.contains(host) {
                hosts.append(host)
            }
        }
        return hosts
    }

    /// Normalizes a raw host or URL string into a lowercase RFC-1035 domain name, or `nil` if invalid.
    static func normalizedDomain(from raw: String) -> String? {
        var candidate = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !candidate.isEmpty else { return nil }

        if candidate.contains("://") {
            guard let host = URL(string: candidate)?.host?.lowercased() else { return nil }
            candidate = host
        } else {
            if let hash = candidate.firstIndex(of: "#") {
                candidate = String(candidate[..<hash])
            }
            if let slash = candidate.firstIndex(of: "/") {
                candidate = String(candidate[..<slash])
            }
            if let query = candidate.firstIndex(of: "?") {
                candidate = String(candidate[..<query])
            }
            if let colon = candidate.firstIndex(of: ":") {
                candidate = String(candidate[..<colon])
            }
        }

        while candidate.hasSuffix(".") {
            candidate.removeLast()
        }
        if candidate.hasPrefix("www.") {
            let stripped = String(candidate.dropFirst(4))
            if isValidDomain(stripped) {
                candidate = stripped
            }
        }

        guard isValidDomain(candidate) else { return nil }
        return candidate
    }

    static func isValidDomain(_ host: String) -> Bool {
        guard !host.isEmpty, host.count <= 253, host.contains(".") else { return false }
        guard !twoPartPublicSuffixes.contains(host) else { return false }
        let labels = host.split(separator: ".", omittingEmptySubsequences: false)
        guard labels.count >= 2 else { return false }

        for label in labels {
            guard !label.isEmpty, label.count <= 63 else { return false }
            guard label.first != "-", label.last != "-" else { return false }
            for scalar in label.unicodeScalars {
                let isLower = (0x61...0x7A).contains(scalar.value)
                let isDigit = (0x30...0x39).contains(scalar.value)
                let isHyphen = scalar.value == 0x2D
                guard isLower || isDigit || isHyphen else { return false }
            }
        }

        guard let tld = labels.last, tld.count >= 2 else { return false }
        let tldAllLetters = tld.unicodeScalars.allSatisfy { (0x61...0x7A).contains($0.value) }
        let isPunycodeTLD = tld.hasPrefix("xn--") && tld.count > 4
        return tldAllLetters || isPunycodeTLD
    }

    static func registrableStem(of host: String) -> String? {
        guard isValidDomain(host) else { return nil }
        let labels = host.split(separator: ".").map(String.init)
        guard labels.count >= 2 else { return nil }
        if labels.count >= 3 {
            let tail = "\(labels[labels.count - 2]).\(labels[labels.count - 1])"
            if twoPartPublicSuffixes.contains(tail) {
                return labels[labels.count - 3]
            }
        }
        return labels[labels.count - 2]
    }

    private static func appendUnique(_ domains: [String], to result: inout [String]) {
        for domain in domains where !result.contains(domain) {
            result.append(domain)
        }
    }
}

/// Hardware-encrypted shared Keychain store for recent one-time codes shared between
/// `CodeDrop` and `CodeDropAutoFill` via `$(AppIdentifierPrefix)app.fawen.codedrop.shared`.
enum AutoFillCodeStore: Sendable {
    private static let service = "app.fawen.codedrop.autofill-codes"
    private static let account = "records"

    private static var accessGroup: String? {
        guard let raw = Bundle.main.object(forInfoDictionaryKey: "CodeDropKeychainAccessGroup") as? String else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              !trimmed.contains("$("),
              !trimmed.hasPrefix("."),
              trimmed != "app.fawen.codedrop.shared" else {
            return nil
        }
        return trimmed
    }

    private static func baseQuery(includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        if includeAccessGroup, let group = accessGroup {
            query[kSecAttrAccessGroup as String] = group
        }
        return query
    }

    static func load() -> [AutoFillCodeRecord] {
        var query = baseQuery(includeAccessGroup: true)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne

        var result: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &result)
        if status == errSecSuccess,
           let data = result as? Data,
           let records = try? JSONDecoder().decode([AutoFillCodeRecord].self, from: data) {
            return records
        }

        if status == errSecItemNotFound, accessGroup != nil {
            var legacyQuery = baseQuery(includeAccessGroup: false)
            legacyQuery[kSecReturnData as String] = true
            legacyQuery[kSecMatchLimit as String] = kSecMatchLimitOne

            var legacyResult: CFTypeRef?
            let legacyStatus = SecItemCopyMatching(legacyQuery as CFDictionary, &legacyResult)
            if legacyStatus == errSecSuccess,
               let data = legacyResult as? Data,
               let records = try? JSONDecoder().decode([AutoFillCodeRecord].self, from: data) {
                save(records)
                return records
            }
        }

        return []
    }

    static func save(_ records: [AutoFillCodeRecord]) {
        guard let data = try? JSONEncoder().encode(records) else { return }
        let query = baseQuery(includeAccessGroup: true)
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly,
        ]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        if status == errSecItemNotFound {
            var addQuery = query
            for (key, value) in attributes {
                addQuery[key] = value
            }
            SecItemAdd(addQuery as CFDictionary, nil)
        }
    }

    static func clear() {
        SecItemDelete(baseQuery(includeAccessGroup: true) as CFDictionary)
        if accessGroup != nil {
            SecItemDelete(baseQuery(includeAccessGroup: false) as CFDictionary)
        }
    }

    static func record(id: String) -> AutoFillCodeRecord? {
        load().first { $0.id == id }
    }

    enum AutomaticCredentialResolution: Equatable, Sendable {
        case fill(AutoFillCodeRecord)
        case userInteractionRequired
    }

    /// Resolves a zero-interaction AutoFill request against a single snapshot of records and time.
    /// Expired records are never filled automatically; domain fallback requires a verified domain/subdomain match (`score >= 2`).
    static func resolveAutomaticCredential(
        recordID: String?,
        serviceIdentifiers: [String],
        in records: [AutoFillCodeRecord],
        at date: Date = .now
    ) -> AutomaticCredentialResolution {
        let hosts = ServiceDomainCatalog.normalizedRequestHosts(from: serviceIdentifiers)

        if let recordID,
           !recordID.isEmpty,
           let record = records.first(where: { $0.id == recordID }),
           record.isActive(at: date) {
            let recordDomains = ServiceDomainCatalog.normalizedRequestHosts(from: record.domains)
            if hosts.isEmpty || recordDomains.isEmpty || record.matchScore(for: hosts) >= 2 {
                return .fill(record)
            }
        }

        if let match = bestMatch(for: hosts, in: records, at: date, minimumScore: 2) {
            return .fill(match)
        }

        return .userInteractionRequired
    }

    static func resolveAutomaticCredential(
        recordID: String?,
        serviceIdentifiers: [String],
        at date: Date = .now
    ) -> AutomaticCredentialResolution {
        resolveAutomaticCredential(
            recordID: recordID,
            serviceIdentifiers: serviceIdentifiers,
            in: load(),
            at: date
        )
    }

    /// Returns the best active code matching any of the given normalized hosts or service identifiers.
    /// Defaults to `minimumScore = 2` (exact or subdomain/parent domain match) so silent AutoFill never relies on heuristic service-name guesses.
    static func bestMatch(
        for serviceIdentifiers: [String],
        in records: [AutoFillCodeRecord],
        at date: Date = .now,
        minimumScore: Int = 2
    ) -> AutoFillCodeRecord? {
        let hosts = ServiceDomainCatalog.normalizedRequestHosts(from: serviceIdentifiers)
        guard !hosts.isEmpty else { return nil }
        let active = records.filter { $0.isActive(at: date) }
        return active
            .compactMap { record -> (AutoFillCodeRecord, Int)? in
                let score = record.matchScore(for: hosts)
                return score >= minimumScore ? (record, score) : nil
            }
            .sorted { lhs, rhs in
                if lhs.1 != rhs.1 { return lhs.1 > rhs.1 }
                if lhs.0.receivedAt != rhs.0.receivedAt { return lhs.0.receivedAt > rhs.0.receivedAt }
                if lhs.0.expiresAt != rhs.0.expiresAt { return lhs.0.expiresAt > rhs.0.expiresAt }
                return lhs.0.id < rhs.0.id
            }
            .first?.0
    }

    static func bestMatch(
        for serviceIdentifiers: [String],
        at date: Date = .now,
        minimumScore: Int = 2
    ) -> AutoFillCodeRecord? {
        bestMatch(for: serviceIdentifiers, in: load(), at: date, minimumScore: minimumScore)
    }

    /// Ranks all records for the picker UI: active before expired, preferred record first within its
    /// active/expired bucket, then highest domain/stem match score, then most recent.
    static func rankedRecords(
        for serviceIdentifiers: [String],
        in records: [AutoFillCodeRecord],
        preferredRecordID: String? = nil,
        at date: Date = .now
    ) -> [AutoFillCodeRecord] {
        let hosts = ServiceDomainCatalog.normalizedRequestHosts(from: serviceIdentifiers)
        let preferredID = preferredRecordID?.isEmpty == false ? preferredRecordID : nil

        return records.sorted { lhs, rhs in
            let lhsActive = lhs.isActive(at: date)
            let rhsActive = rhs.isActive(at: date)
            if lhsActive != rhsActive { return lhsActive }

            if let preferredID {
                let lhsPreferred = lhs.id == preferredID
                let rhsPreferred = rhs.id == preferredID
                if lhsPreferred != rhsPreferred { return lhsPreferred }
            }

            let lhsScore = lhs.matchScore(for: hosts)
            let rhsScore = rhs.matchScore(for: hosts)
            if lhsScore != rhsScore { return lhsScore > rhsScore }

            if lhs.receivedAt != rhs.receivedAt { return lhs.receivedAt > rhs.receivedAt }
            if lhs.expiresAt != rhs.expiresAt { return lhs.expiresAt > rhs.expiresAt }
            return lhs.id < rhs.id
        }
    }

    static func rankedRecords(
        for serviceIdentifiers: [String],
        preferredRecordID: String? = nil,
        at date: Date = .now
    ) -> [AutoFillCodeRecord] {
        rankedRecords(
            for: serviceIdentifiers,
            in: load(),
            preferredRecordID: preferredRecordID,
            at: date
        )
    }
}
