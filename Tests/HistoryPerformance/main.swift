
// Prior search and grouping, retained as an oracle for ordering and localized matching.
private func reference(_ history: [CapturedCode], calendar: Calendar, query text: String) -> [HistoryDay] {
    let query = text.trimmingCharacters(in: .whitespacesAndNewlines)
    let digits = query.filter { !$0.isWhitespace }
    let entries = history.filter { entry in
        query.isEmpty || entry.displayOrigin.localizedStandardContains(query)
            || entry.value.localizedStandardContains(digits)
    }
    let grouped = Dictionary(grouping: entries) { calendar.startOfDay(for: $0.receivedAt) }
    return grouped.map { HistoryDay(id: $0.key, entries: $0.value) }.sorted { $0.id > $1.id }
}

private func sample(_ count: Int, distinct: Bool = false) -> [CapturedCode] {
    let origins: [String?] = ["Apple", "CodeDrop", "支付宝", "Microsoft", "京东", nil, "星海银行", "étoile", "1Password", "Яндекс", "ಕನ್ನಡ", "GitHub"]
    let now = Date(timeIntervalSince1970: 1793611332) // Includes the Pacific fall-back transition.
    return (0..<count).map { i in
        let date = now.addingTimeInterval(-Double(10_500 * i))
        let value = String(format: "%06d", (i * 37489 + 16346) % 1000000)
        return CapturedCode(id: "entry-\(i)", value: value, receivedAt: date,
                            expiresAt: date.addingTimeInterval(123), source: i.isMultiple(of: 3) ? .manual : .shortcut,
                            service: distinct ? "Vendor \(i)" : origins[i % origins.count])
    }
}

private let queries = ["", "0", "01", "016", "016 34", "", "g", "gi", "git", "GitHub", "", "京", "京东", "", "02", "1789", "  "]
private let edgeCases = ["验证码", "验证", "１２", "١", "1\u{00ad}6", "é", "e\u{301}", "я", "⛳️", " 0 1 6346 ", "1Password", "12ab", "123\u{2007}4", "क"]

private func verify(_ history: [CapturedCode], calendar: Calendar) {
    let grouped = HistoryDay.group(history, calendar: calendar)
    for query in queries + edgeCases {
        let before = reference(history, calendar: calendar, query: query)
        let after = HistoryDay.filtered(grouped, searchText: query)
        precondition(before.map(\.id) == after.map(\.id) && before.map(\.entries) == after.map(\.entries),
                     "Mismatch for query \(query), \(history.count) entries, \(calendar.timeZone.identifier)")
    }
}

// Include the initial grouping and the identifiers SwiftUI compares for its list animation.
// These timings cover data preparation only. They do not include rendering or disk access.
@inline(never)
private func measure(_ history: [CapturedCode], calendar: Calendar, searches: [String], optimized: Bool) -> Double {
    let loops = searches.count == 1 ? 96 : 8
    var checksum = 0
    let elapsed = ContinuousClock().measure {
        for _ in 0..<loops {
            let days = optimized ? HistoryDay.group(history, calendar: calendar) : []
            for query in searches {
                let sections = optimized ? HistoryDay.filtered(days, searchText: query)
                    : reference(history, calendar: calendar, query: query)
                let ids = sections.flatMap { $0.entries.map(\.id) }
                checksum += ids.count + sections.count + (ids.first?.utf8.count ?? 0)
            }
        }
    }
    precondition(checksum > 0)
    return (Double(elapsed.components.seconds) + Double(elapsed.components.attoseconds) * 1e-18) * 1e3 / Double(loops)
}

private let full = sample(200)
private let small = sample(20)
private let distinct = sample(200, distinct: true)
private var calendar = Calendar(identifier: .gregorian)
for zone in ["Asia/Shanghai", "Pacific/Apia", "America/Los_Angeles"] {
    calendar.timeZone = TimeZone(identifier: zone)!
    for history in [full, small, distinct, Array(full.dropFirst()), []] {
        verify(history, calendar: calendar)
    }
}
print("Search results, sections and order match. Times in ms per workload, median [min, max] of 7 runs.")
for (name, entries, searches) in [("open 200", full, [""]), ("search 200", full, queries),
                                  ("search 20", small, queries), ("search 200 unique", distinct, queries)] {
    var timings: [Bool: [Double]] = [:]
    for i in 0...7 {
        for optimized in (i.isMultiple(of: 2) ? [false, true] : [true, false]) {
            let time = measure(entries, calendar: calendar, searches: searches, optimized: optimized)
            if i > 0 { timings[optimized, default: []].append(time) }
        }
    }
    for optimized in [false, true] {
        let values = timings[optimized]!.sorted()
        print(name, optimized ? "current" : "reference", String(format: "%.3f [%.3f, %.3f]", values[3], values[0], values[6]))
    }
}
