import Foundation
import Darwin

// Data preparation stays outside the measured region. No system permissions,
// network, history I/O, or optional language model in this rules benchmark.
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
@MainActor
func parse(_ text: String) -> (String?, String?) {
    #if BASELINE
    guard case let .found(code) = OTPParser.match(in: text, acceptsBareCode: false) else { return (nil, nil) }
    return (code, MessageService.name(in: text, code: code))
    #else
    guard case let .found(code, service) = OTPParser.recognize(in: text, acceptsBareCode: false) else { return (nil, nil) }
    return (code, service)
    #endif
}

@MainActor
func resetTemplates() {
    #if !BASELINE
    OTPParser.clearTemplates()
    #endif
}

@MainActor
func measure(_ group: String, count: Int, _ body: () -> Int) {
    let wall = DispatchTime.now().uptimeNanoseconds
    let cpu = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID)
    let errors = body()
    let used = clock_gettime_nsec_np(CLOCK_PROCESS_CPUTIME_ID) - cpu
    let elapsed = DispatchTime.now().uptimeNanoseconds - wall
    precondition(errors == 0, "\(errors) incorrect results in \(group)")
    print(group, count, Double(used) / Double(count) / 1000, Double(elapsed) / Double(count) / 1000)
}

@MainActor
func parseBatch(_ input: [Sample], repeats: Int, resetEvery: Int) -> Int {
    var errors = 0
    for _ in 0..<repeats {
        for (index, s) in input.enumerated() {
            if resetEvery > 0 && index.isMultiple(of: resetEvery) { resetTemplates() }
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
    // Use the original parser for provider equivalence, the labelled fixtures for OTP correctness.
    let names = CodeFixtures.cases.map { parse($0.message).1 }
    try JSONEncoder().encode(names).write(to: reference)
    exit(0)
}
let names = try JSONDecoder().decode([String?].self, from: Data(contentsOf: reference))
precondition(names.count == CodeFixtures.cases.count)
let mixed = zip(CodeFixtures.cases, names).map { Sample(text: $0.message, expected: $0.expected, service: $1) }
let masks = common.map { $0.text.replacing(/[0-9]/, with: "0") }
let repeats = Int(args[2])!
precondition(repeats > 0)
resetTemplates()
measure("first", count: 1) { parseBatch([common[0]], repeats: 1, resetEvery: 0) }
precondition(parseBatch(Array(common.prefix(8)) + mixed, repeats: 1, resetEvery: 0) == 0)
measure("fresh", count: common.count * repeats) {
    parseBatch(common, repeats: repeats, resetEvery: 8)
}
// Eight template hits per cycle, with different codes than the fresh batch.
measure("repeat", count: changedCodes.count * repeats) {
    parseBatch(changedCodes, repeats: repeats, resetEvery: 0)
}
measure("mixed", count: mixed.count * repeats * 10) {
    parseBatch(mixed, repeats: repeats * 10, resetEvery: mixed.count)
}
measure("mask", count: common.count * repeats * 2) {
    var errors = 0
    for _ in 0..<(repeats * 2) {
        for (i, s) in common.enumerated() {
            if OTPText.maskedDigits(in: s.text) != masks[i] { errors += 1 }
        }
    }
    return errors
}
