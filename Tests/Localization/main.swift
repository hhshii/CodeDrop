import Foundation

// Verifies that every localized receive-test notification message in Shared/Localizable.xcstrings
// is accurately parsed by OTPParser (without accepting bare codes).

struct Catalog: Decodable {
    struct Entry: Decodable {
        struct Localization: Decodable {
            struct Unit: Decodable {
                let value: String
            }
            let stringUnit: Unit?
        }
        let localizations: [String: Localization]
    }
    let strings: [String: Entry]
}

let catalogPath = CommandLine.arguments.dropFirst().first ?? "Shared/Localizable.xcstrings"
let data = try Data(contentsOf: URL(fileURLWithPath: catalogPath))
let catalog = try JSONDecoder().decode(Catalog.self, from: data)

let testKey = "【CodeDrop 测试】您的验证码是 %@，用于验证自动识别快捷指令。"
guard let entry = catalog.strings[testKey] else {
    print("Missing receive test message key in \(catalogPath)")
    exit(1)
}

let sampleCodes = ["048291", "739104"]
var failures = 0
var checked = 0

for (lang, loc) in entry.localizations.sorted(by: { $0.key < $1.key }) {
    guard let template = loc.stringUnit?.value else {
        print("Missing stringUnit for \(lang)")
        failures += 1
        continue
    }
    for code in sampleCodes {
        let message = template.replacingOccurrences(of: "%@", with: code)
        checked += 1
        let parsed = OTPParser.code(in: message, acceptsBareCode: false)
        if parsed != code {
            failures += 1
            print("FAIL [\(lang)] expected \(code), got \(parsed ?? "nil") for: \(message)")
        }
    }
}

if failures > 0 {
    print("Localized receive-test parser check failed: \(failures)/\(checked)")
    exit(1)
}
print("Localized receive-test parser check passed: \(checked) cases across \(entry.localizations.count) languages.")
