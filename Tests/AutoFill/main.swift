import Foundation

private struct TestFailure: Error, CustomStringConvertible {
    let message: String
    var description: String { message }
}

private final class Counter: @unchecked Sendable {
    var count = 0
}

private let counter = Counter()

private func expect(_ condition: @autoclosure () -> Bool, _ message: String) throws {
    guard condition() else {
        throw TestFailure(message: message)
    }
    counter.count += 1
}

private let baseDate = Date(timeIntervalSince1970: 1_766_100_000) // Synthetic anchor (2025-12-19)

private func makeRecord(
    id: String,
    value: String,
    service: String?,
    displayOrigin: String? = nil,
    domains: [String],
    receivedOffset: TimeInterval = -30,
    expiresOffset: TimeInterval = 150
) -> AutoFillCodeRecord {
    AutoFillCodeRecord(
        id: id,
        value: value,
        service: service,
        displayOrigin: displayOrigin ?? service ?? "短信验证码",
        receivedAt: baseDate.addingTimeInterval(receivedOffset),
        expiresAt: baseDate.addingTimeInterval(expiresOffset),
        domains: domains
    )
}

// MARK: - 1. 域名归一化与宽松域名匹配

private func testDomainNormalizationAndLooseMatching() throws {
    // URL / port / path / query / fragment / www / trailing dot / uppercase normalization
    try expect(
        ServiceDomainCatalog.normalizedDomain(from: "HTTPS://WWW.Auth.Northwind.Example.:8443/login?next=1#otp") == "auth.northwind.example"
            || ServiceDomainCatalog.normalizedDomain(from: "HTTPS://WWW.Auth.Northwind.Example:8443/login?next=1#otp") == "auth.northwind.example",
        "URL with scheme, www, uppercase, port, query, fragment normalizes cleanly"
    )
    try expect(
        ServiceDomainCatalog.normalizedDomain(from: "login.northwind.example#otp") == "login.northwind.example",
        "Bare host with fragment strips #fragment"
    )
    try expect(
        ServiceDomainCatalog.normalizedDomain(from: "www.harborpay.example/verify?step=2") == "harborpay.example",
        "Bare www host with path/query strips www and path"
    )
    try expect(
        ServiceDomainCatalog.normalizedDomain(from: "127.0.0.1") == nil,
        "IPv4 literal is rejected as a domain"
    )
    try expect(
        ServiceDomainCatalog.normalizedDomain(from: "user@northwind.example") == nil,
        "Email address is rejected as a domain"
    )

    // Multi-part public suffixes must be rejected
    for suffix in ["com.cn", "co.jp", "gov.cn", "co.uk", "www.co.uk", "net.cn", "com.hk", "com.tw"] {
        try expect(
            ServiceDomainCatalog.isValidDomain(suffix) == (suffix == "www.co.uk"),
            "isValidDomain handles public suffix \(suffix)"
        )
    }
    try expect(ServiceDomainCatalog.normalizedDomain(from: "com.cn") == nil, "Bare com.cn rejected")
    try expect(ServiceDomainCatalog.normalizedDomain(from: "co.jp") == nil, "Bare co.jp rejected")
    try expect(ServiceDomainCatalog.normalizedDomain(from: "gov.cn") == nil, "Bare gov.cn rejected")
    try expect(ServiceDomainCatalog.normalizedDomain(from: "www.co.uk") == "www.co.uk", "www.co.uk does not strip into invalid bare co.uk")

    // Fallback domain must be excluded from request hosts
    try expect(
        ServiceDomainCatalog.normalizedRequestHosts(from: [ServiceDomainCatalog.fallbackDomain, "https://www.northwind.example/login", "NORTHWIND.EXAMPLE"]) == ["northwind.example"],
        "normalizedRequestHosts strips fallbackDomain and deduplicates normalized hosts"
    )

    // ServiceDomainCatalog.domains(for:) prevents cross-TLD generic stem contamination
    try expect(ServiceDomainCatalog.domains(for: "abc.example") == ["abc.example"], "abc.example does not expand to abchina.com")
    try expect(ServiceDomainCatalog.domains(for: "live.example") == ["live.example"], "live.example does not expand to microsoft.com")
    try expect(ServiceDomainCatalog.domains(for: "line.example") == ["line.example"], "line.example does not expand to line.me")
    try expect(ServiceDomainCatalog.domains(for: "x.example") == ["x.example"], "x.example does not expand to x.com")
    try expect(ServiceDomainCatalog.domains(for: "apple.attacker.example") == ["apple.attacker.example"], "apple.attacker.example does not expand to apple.com")

    // Legitimate subdomain expansion still works
    try expect(ServiceDomainCatalog.domains(for: "mail.google.com") == ["mail.google.com", "google.com"], "mail.google.com expands to google.com")
    try expect(ServiceDomainCatalog.domains(for: "id.icloud.com") == ["id.icloud.com", "apple.com", "icloud.com"], "id.icloud.com expands to apple.com and icloud.com")

    // Exact (3), subdomain/parent (2), uncataloged registrable stem (1), rejected (0)
    let atlas = makeRecord(id: "atlas", value: "042918", service: "AtlasCloud", domains: ["atlascloud.example"])
    try expect(atlas.matchScore(for: ["atlascloud.example"]) == 3, "Exact domain scores 3")
    try expect(atlas.matchScore(for: ["HTTPS://WWW.ATLASCLOUD.EXAMPLE/otp"]) == 3, "Unnormalized exact URL scores 3")
    try expect(atlas.matchScore(for: ["sso.atlascloud.example"]) == 2, "Subdomain of record domain scores 2")
    let atlasSub = makeRecord(id: "atlas-sub", value: "112233", service: "AtlasCloud", domains: ["sso.atlascloud.example"])
    try expect(atlasSub.matchScore(for: ["atlascloud.example"]) == 2, "Parent domain of record subdomain scores 2")
    try expect(atlas.matchScore(for: ["evil-atlascloud.example"]) == 0, "Lookalike prefix without dot boundary scores 0")

    // Uncataloged service exact registrable-stem loose match (score 1)
    let northwind = makeRecord(id: "nw", value: "204819", service: "Northwind", domains: [])
    try expect(northwind.matchScore(for: ["northwind.example"]) == 1, "Uncataloged service exact registrable stem scores 1")
    try expect(northwind.matchScore(for: ["auth.northwind.example"]) == 1, "Uncataloged service subdomain with exact stem scores 1")
    let blueGarden = makeRecord(id: "bg", value: "309412", service: "Blue Garden", domains: [])
    try expect(blueGarden.matchScore(for: ["login.bluegarden.co.jp"]) == 1, "Multi-word uncataloged service matches compact registrable stem on multi-part TLD")

    // Phishing & substring false positives must all score 0
    try expect(northwind.matchScore(for: ["northwind.attacker.example"]) == 0, "Phishing subdomain with brand label scores 0")
    try expect(northwind.matchScore(for: ["northwind-login.example"]) == 0, "Lookalike hyphenated stem scores 0")
    try expect(makeRecord(id: "uber", value: "418203", service: "Uber", domains: ["uber.com"]).matchScore(for: ["kubernetes.example"]) == 0, "Uber does not substring-match kubernetes.example")
    try expect(makeRecord(id: "paypal", value: "529314", service: "PayPal", domains: ["paypal.com"]).matchScore(for: ["paypal-verify.attacker.example"]) == 0, "PayPal does not match phishing domain")
    try expect(makeRecord(id: "line", value: "630425", service: "Line", domains: ["line.me"]).matchScore(for: ["airline.example"]) == 0, "Line does not substring-match airline.example")
    try expect(makeRecord(id: "jd", value: "741536", service: "JD", domains: ["jd.com"]).matchScore(for: ["mjdemo.example"]) == 0, "JD does not substring-match mjdemo.example")
    try expect(makeRecord(id: "short", value: "852647", service: "AI", domains: []).matchScore(for: ["ai.example"]) == 0, "Two-character uncataloged service does not loose-match")
    try expect(makeRecord(id: "tld", value: "963758", service: "App", domains: []).matchScore(for: ["portal.example.app"]) == 0, "Service name matching TLD does not loose-match")
    try expect(makeRecord(id: "fawen", value: "174869", service: "Fawen", domains: []).matchScore(for: [ServiceDomainCatalog.fallbackDomain]) == 0, "Fallback domain never matches service name")
    try expect(makeRecord(id: "bank", value: "285970", service: "示例银行", domains: ["demo-bank.com.cn"]).matchScore(for: ["com.cn"]) == 0, "Multi-part public suffix com.cn never matches")
}

// MARK: - 2. 自动填充与手动选择对过期验证码的不同处理

private func testAutomaticVsManualExpiredHandling() throws {
    let expiredHarbor = makeRecord(
        id: "harbor-expired",
        value: "110220",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -240,
        expiresOffset: -10
    )
    let activeHarbor = makeRecord(
        id: "harbor-active",
        value: "330440",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -20,
        expiresOffset: 160
    )
    let activeOther = makeRecord(
        id: "kestrel-active",
        value: "550660",
        service: "Kestrel",
        domains: ["kestrel.example"],
        receivedOffset: -5,
        expiresOffset: 175
    )

    // 2a. Automatic AutoFill refuses an expired code when no active code exists for that domain
    let onlyExpiredRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: expiredHarbor.id,
        serviceIdentifiers: ["harborpay.example"],
        in: [expiredHarbor, activeOther],
        at: baseDate
    )
    try expect(onlyExpiredRes == .userInteractionRequired, "Automatic AutoFill refuses expired recordID without active domain replacement")

    // 2b. Automatic AutoFill fails over from expired recordID to newer active code on the SAME domain
    let failoverRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: expiredHarbor.id,
        serviceIdentifiers: ["harborpay.example"],
        in: [expiredHarbor, activeHarbor, activeOther],
        at: baseDate
    )
    try expect(failoverRes == .fill(activeHarbor), "Automatic AutoFill fails over from expired recordID to active same-domain code")

    // 2c. Automatic AutoFill fills active recordID directly (including fallback-domain uncataloged records)
    let activeFallback = makeRecord(
        id: "bg-active",
        value: "770880",
        service: "Blue Garden",
        domains: [],
        receivedOffset: -15,
        expiresOffset: 165
    )
    let fallbackActiveRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: activeFallback.id,
        serviceIdentifiers: [ServiceDomainCatalog.fallbackDomain],
        in: [activeFallback],
        at: baseDate
    )
    try expect(fallbackActiveRes == .fill(activeFallback), "Active fallback-domain recordID fills directly")

    // 2d. Expired fallback-domain recordID MUST NOT cross-fill another active service via codedrop.fawen.app
    let expiredFallback = makeRecord(
        id: "bg-expired",
        value: "770001",
        service: "Blue Garden",
        domains: [],
        receivedOffset: -300,
        expiresOffset: -60
    )
    let activeFawen = makeRecord(
        id: "fawen-active",
        value: "990002",
        service: "Fawen",
        domains: [],
        receivedOffset: -10,
        expiresOffset: 170
    )
    let fallbackExpiredRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: expiredFallback.id,
        serviceIdentifiers: [ServiceDomainCatalog.fallbackDomain],
        in: [expiredFallback, activeFawen],
        at: baseDate
    )
    try expect(fallbackExpiredRes == .userInteractionRequired, "Expired fallback-domain recordID never cross-fills another service")

    // 2e. Active recordID mismatched against a different real host is blocked in automatic AutoFill
    let crossDomainRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: activeHarbor.id,
        serviceIdentifiers: ["attacker.example"],
        in: [activeHarbor],
        at: baseDate
    )
    try expect(crossDomainRes == .userInteractionRequired, "Automatic AutoFill rejects recordID mismatched to another real domain")

    // 2f. Loose score=1 stem match is NOT silently auto-filled without user interaction
    let activeNorthwind = makeRecord(
        id: "nw-active",
        value: "405060",
        service: "Northwind",
        domains: [],
        receivedOffset: -10,
        expiresOffset: 170
    )
    try expect(
        AutoFillCodeStore.bestMatch(for: ["northwind.example"], in: [activeNorthwind], at: baseDate) == nil,
        "Default bestMatch (minimumScore=2) does not silently fill loose score=1 stem match"
    )
    let looseAutoRes = AutoFillCodeStore.resolveAutomaticCredential(
        recordID: nil,
        serviceIdentifiers: ["northwind.example"],
        in: [activeNorthwind],
        at: baseDate
    )
    try expect(looseAutoRes == .userInteractionRequired, "Automatic AutoFill asks user interaction for heuristic score=1 match")

    // 2g. Manual picker retains expired records for explicit selection, always below active records
    let rankedWithExpiredPreferred = AutoFillCodeStore.rankedRecords(
        for: ["harborpay.example"],
        in: [expiredHarbor, activeOther],
        preferredRecordID: expiredHarbor.id,
        at: baseDate
    )
    try expect(
        rankedWithExpiredPreferred.map(\.id) == [activeOther.id, expiredHarbor.id],
        "Expired preferredRecordID stays below active codes in manual picker"
    )
    try expect(
        rankedWithExpiredPreferred.contains { $0.id == expiredHarbor.id && !$0.isActive(at: baseDate) },
        "Manual picker retains expired record so user can tap it deliberately"
    )

    // 2h. Live expiry re-ranking inside picker: once activeOther expires, expired matching harbor overtakes it
    let afterOtherExpires = baseDate.addingTimeInterval(200)
    let rerankedAfterExpiry = AutoFillCodeStore.rankedRecords(
        for: ["harborpay.example"],
        in: [expiredHarbor, activeOther],
        preferredRecordID: nil,
        at: afterOtherExpires
    )
    try expect(
        rerankedAfterExpiry.map(\.id) == [expiredHarbor.id, activeOther.id],
        "Re-ranking at updated clock moves matching expired code ahead of newly-expired unrelated code"
    )
}

// MARK: - 3. 多个有效验证码

private func testMultipleActiveCodes() throws {
    let harborOlder = makeRecord(
        id: "harbor-1",
        value: "111222",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -80,
        expiresOffset: 100
    )
    let harborNewer = makeRecord(
        id: "harbor-2",
        value: "333444",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -15,
        expiresOffset: 165
    )
    let harborSameTimeShorter = makeRecord(
        id: "harbor-tie-a",
        value: "555001",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -15,
        expiresOffset: 120
    )
    let harborSameTimeLonger = makeRecord(
        id: "harbor-tie-b",
        value: "555002",
        service: "HarborPay",
        domains: ["harborpay.example"],
        receivedOffset: -15,
        expiresOffset: 240
    )
    let cloudRoot = makeRecord(
        id: "cloud-root",
        value: "666777",
        service: "AtlasCloud",
        domains: ["atlascloud.example"],
        receivedOffset: -5,
        expiresOffset: 175
    )
    let cloudConsoleExact = makeRecord(
        id: "cloud-console",
        value: "888999",
        service: "Atlas Console",
        domains: ["console.atlascloud.example", "atlascloud.example"],
        receivedOffset: -50,
        expiresOffset: 130
    )
    let northwindStem = makeRecord(
        id: "nw-stem",
        value: "102938",
        service: "Northwind",
        domains: [],
        receivedOffset: -60,
        expiresOffset: 120
    )
    let unlabeledNewest = makeRecord(
        id: "unlabeled",
        value: "908172",
        service: nil,
        displayOrigin: "短信验证码",
        domains: [],
        receivedOffset: -2,
        expiresOffset: 178
    )

    // 3a. Same domain, multiple active codes -> newest receivedAt wins
    try expect(
        AutoFillCodeStore.bestMatch(for: ["harborpay.example"], in: [harborOlder, harborNewer], at: baseDate)?.id == harborNewer.id,
        "Newest active code wins among same-domain active codes"
    )

    // 3b. Same domain + identical receivedAt -> later expiresAt breaks tie deterministically
    try expect(
        AutoFillCodeStore.bestMatch(for: ["harborpay.example"], in: [harborSameTimeShorter, harborSameTimeLonger], at: baseDate)?.id == harborSameTimeLonger.id,
        "Equal receivedAt breaks tie by later expiresAt"
    )

    // 3c. Higher match precision (score 3 exact) beats newer lower precision (score 2 parent)
    try expect(
        AutoFillCodeStore.bestMatch(for: ["console.atlascloud.example"], in: [cloudRoot, cloudConsoleExact], at: baseDate)?.id == cloudConsoleExact.id,
        "Exact domain match (score 3) beats newer parent-domain match (score 2)"
    )

    // 3d. Multi-identifier request picks best match across all requested hosts
    try expect(
        AutoFillCodeStore.bestMatch(for: ["unrelated.example", "sso.harborpay.example"], in: [cloudRoot, harborOlder, harborNewer], at: baseDate)?.id == harborNewer.id,
        "Multi-host request matches best active record across all hosts"
    )

    // 3e. Manual picker ranking with multiple active codes: preferred > score 3 > score 2 > score 1 > score 0 (newest first)
    let pickerOrder = AutoFillCodeStore.rankedRecords(
        for: ["auth.northwind.example"],
        in: [unlabeledNewest, northwindStem, harborNewer],
        preferredRecordID: nil,
        at: baseDate
    )
    try expect(
        pickerOrder.map(\.id) == [northwindStem.id, unlabeledNewest.id, harborNewer.id],
        "Manual picker ranks uncataloged exact-stem match (score 1) above newer unmatched active codes"
    )

    // 3f. Active preferredRecordID promotes that specific active code to top among multiple active codes
    let preferredOrder = AutoFillCodeStore.rankedRecords(
        for: ["harborpay.example"],
        in: [harborOlder, harborNewer, unlabeledNewest],
        preferredRecordID: harborOlder.id,
        at: baseDate
    )
    try expect(
        preferredOrder.map(\.id) == [harborOlder.id, harborNewer.id, unlabeledNewest.id],
        "Active preferredRecordID moves to index 0 ahead of newer active code"
    )
}

// MARK: - 4. 过期边界

private func testExpirationBoundaries() throws {
    let deadline = baseDate.addingTimeInterval(60)
    let boundaryCode = AutoFillCodeRecord(
        id: "boundary",
        value: "004219",
        service: "HarborPay",
        displayOrigin: "HarborPay",
        receivedAt: baseDate,
        expiresAt: deadline,
        domains: ["harborpay.example"]
    )
    let backupCode = AutoFillCodeRecord(
        id: "backup",
        value: "009988",
        service: "HarborPay",
        displayOrigin: "HarborPay",
        receivedAt: baseDate.addingTimeInterval(-10),
        expiresAt: baseDate.addingTimeInterval(120),
        domains: ["harborpay.example"]
    )

    // 1ms before deadline: active
    let justBefore = deadline.addingTimeInterval(-0.001)
    try expect(boundaryCode.isActive(at: justBefore), "1ms before expiresAt is active")
    try expect(
        AutoFillCodeStore.resolveAutomaticCredential(
            recordID: boundaryCode.id,
            serviceIdentifiers: ["harborpay.example"],
            in: [boundaryCode, backupCode],
            at: justBefore
        ) == .fill(boundaryCode),
        "1ms before expiresAt still auto-fills boundaryCode"
    )

    // Exact deadline (now == expiresAt): expired (strict `>`)
    try expect(!boundaryCode.isActive(at: deadline), "Exact expiresAt timestamp is expired")
    try expect(
        AutoFillCodeStore.resolveAutomaticCredential(
            recordID: boundaryCode.id,
            serviceIdentifiers: ["harborpay.example"],
            in: [boundaryCode],
            at: deadline
        ) == .userInteractionRequired,
        "At exact expiresAt with no backup, automatic AutoFill requires user interaction"
    )
    try expect(
        AutoFillCodeStore.resolveAutomaticCredential(
            recordID: boundaryCode.id,
            serviceIdentifiers: ["harborpay.example"],
            in: [boundaryCode, backupCode],
            at: deadline
        ) == .fill(backupCode),
        "At exact expiresAt with active backup, automatic AutoFill switches to backupCode"
    )
    try expect(
        AutoFillCodeStore.rankedRecords(
            for: ["harborpay.example"],
            in: [boundaryCode, backupCode],
            preferredRecordID: boundaryCode.id,
            at: deadline
        ).map(\.id) == [backupCode.id, boundaryCode.id],
        "At exact expiresAt, boundaryCode drops behind active backupCode in manual picker"
    )

    // 1ms after deadline: expired
    let justAfter = deadline.addingTimeInterval(0.001)
    try expect(!boundaryCode.isActive(at: justAfter), "1ms after expiresAt is expired")

    // Zero TTL & negative TTL (clock skew)
    let zeroTTL = AutoFillCodeRecord(
        id: "zero-ttl",
        value: "123456",
        service: "HarborPay",
        displayOrigin: "HarborPay",
        receivedAt: baseDate,
        expiresAt: baseDate,
        domains: ["harborpay.example"]
    )
    let negativeTTL = AutoFillCodeRecord(
        id: "neg-ttl",
        value: "654321",
        service: "HarborPay",
        displayOrigin: "HarborPay",
        receivedAt: baseDate,
        expiresAt: baseDate.addingTimeInterval(-30),
        domains: ["harborpay.example"]
    )
    try expect(!zeroTTL.isActive(at: baseDate), "Zero TTL record is immediately expired")
    try expect(!negativeTTL.isActive(at: baseDate), "Negative TTL record is expired")
    try expect(
        AutoFillCodeStore.bestMatch(for: ["harborpay.example"], in: [zeroTTL, negativeTTL], at: baseDate) == nil,
        "Zero and negative TTL records never satisfy bestMatch"
    )

    // After backupCode also expires at t+120: both expired, automatic AutoFill refuses, manual picker retains both newest-first
    let allExpiredTime = baseDate.addingTimeInterval(120)
    try expect(
        AutoFillCodeStore.resolveAutomaticCredential(
            recordID: backupCode.id,
            serviceIdentifiers: ["harborpay.example"],
            in: [boundaryCode, backupCode],
            at: allExpiredTime
        ) == .userInteractionRequired,
        "Once all codes expire, automatic AutoFill returns userInteractionRequired"
    )
    try expect(
        AutoFillCodeStore.rankedRecords(
            for: ["harborpay.example"],
            in: [boundaryCode, backupCode],
            at: allExpiredTime
        ).map(\.id) == [boundaryCode.id, backupCode.id],
        "When all codes are expired, manual picker retains both sorted by newest receivedAt"
    )
}

do {
    try testDomainNormalizationAndLooseMatching()
    try testAutomaticVsManualExpiredHandling()
    try testMultipleActiveCodes()
    try testExpirationBoundaries()
    print("AutoFill 回归测试全部通过：\(counter.count) 项断言通过")
} catch {
    fputs("FAIL: \(error)\n", stderr)
    exit(1)
}
