import Foundation
import Darwin

// Data preparation stays outside the measured region. No system permissions,
// network, history I/O, or optional language model in this benchmark.
struct Sample {
    let text: String
    let expected: String?
    let service: String?
}

func sample(_ index: Int) -> Sample {
    let code = String(format: "%06d", (index * 7919) % 1_000_000)
    switch index % 8 {
    case 0: return Sample(text: "【青松银行】您的登录验证码为\(code)，5分钟内有效，请勿泄露。", expected: code, service: "青松银行")
    case 1: return Sample(text: "Your GitHub verification code is \(code). Do not share it.", expected: code, service: "GitHub")
    case 2: return Sample(text: "【支付宝】验证码：\(code)，请勿转发。", expected: code, service: "支付宝")
    case 3: return Sample(text: "Your Google security code is \(code).", expected: code, service: "Google")
    case 4: return Sample(text: "【海棠】认证码 \(code)，10分钟内有效。", expected: code, service: "海棠")
    case 5: return Sample(text: "Your Apple ID code is: \(code).", expected: code, service: "Apple")
    case 6: return Sample(text: "【星河云】短信校验码为\(code)，请勿泄露。", expected: code, service: "星河云")
    default: return Sample(text: "Your Stripe login code is \(code).", expected: code, service: "Stripe")
    }
}

@inline(never)
func parse(_ text: String) -> (String?, String?) {
    guard case let .found(match) = OTPParser.recognize(in: text, acceptsBareCode: false) else {
        return (nil, nil)
    }
    return (match.code, match.service)
}

func measure(_ group: String, count: Int, _ body: () -> Int) {
    let wall = DispatchTime.now().uptimeNanoseconds
    let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
    let errors = body()
    let used = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu
    let elapsed = DispatchTime.now().uptimeNanoseconds - wall
    precondition(errors == 0, "\(errors) incorrect results in \(group)")
    print(group, count, Double(used) / Double(count) / 1000, Double(elapsed) / Double(count) / 1000)
}

func parseBatch(_ input: [Sample], repeats: Int) -> Int {
    var errors = 0
    for _ in 0..<repeats {
        for s in input {
            let actual = parse(s.text)
            if actual.0 != s.expected || actual.1 != s.service { errors += 1 }
        }
    }
    return errors
}

let common = (0..<1600).map(sample)
let changedCodes = (1600..<3200).map(sample)
let args = CommandLine.arguments
let reference = URL(fileURLWithPath: args[1])
if args.contains("--reference") {
    let names = CodeFixtures.cases.map { parse($0.message).1 }
    try JSONEncoder().encode(names).write(to: reference)
    exit(0)
}
let names = try JSONDecoder().decode([String?].self, from: Data(contentsOf: reference))
precondition(names.count == CodeFixtures.cases.count)
let mixed = zip(CodeFixtures.cases, names).map { Sample(text: $0.message, expected: $0.expected, service: $1) }
let repeats = Int(args[2])!
precondition(repeats > 0)
measure("first", count: 1) { parseBatch([common[0]], repeats: 1) }
precondition(parseBatch(Array(common.prefix(8)), repeats: 1) == 0)
measure("fresh", count: common.count * repeats) {
    parseBatch(common, repeats: repeats)
}
measure("repeat", count: changedCodes.count * repeats) {
    parseBatch(changedCodes, repeats: repeats)
}
measure("mixed", count: mixed.count * repeats * 10) {
    parseBatch(mixed, repeats: repeats * 10)
}
