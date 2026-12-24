import Foundation

// Compiled together with the extracted ServiceVisualIdentity keyword rules and matcher
// from CodeDrop/FlowControls.swift so tests cover the exact production implementation.

var failures = 0

@MainActor
func expectSymbol(_ service: String, _ expected: String?, file: StaticString = #file, line: UInt = #line) {
    let actual = matchedSymbol(for: service)
    if actual != expected {
        failures += 1
        print("FAIL [\(service)] expected \(expected ?? "nil (procedural)"), got \(actual ?? "nil (procedural)") (line \(line))")
    }
}

// False-positive word-boundary regressions
expectSymbol("groups", nil)
expectSymbol("Work Groups", nil)
expectSymbol("Google Groups", "key.fill") // matches "google", not "ups"
expectSymbol("purchase", nil)
expectSymbol("Purchase Order", nil)
expectSymbol("emsisoft", nil)
expectSymbol("parameter", nil)
expectSymbol("workshop", nil)
expectSymbol("strip", nil)
expectSymbol("bookstore", nil)
expectSymbol("restore", nil)
expectSymbol("gamestop", "gamecontroller.fill") // "game" has count > 3 and starts a word

// True-positive matches across categories
expectSymbol("UPS", "shippingbox.fill")
expectSymbol("UPS Delivery", "shippingbox.fill")
expectSymbol("EMS", "shippingbox.fill")
expectSymbol("FedEx", "shippingbox.fill")
expectSymbol("顺丰速运", "shippingbox.fill")

expectSymbol("Chase", "building.columns.fill")
expectSymbol("Chase Bank", "building.columns.fill")
expectSymbol("Commerzbank", "building.columns.fill")
expectSymbol("招商银行", "building.columns.fill")

expectSymbol("PayPal", "creditcard.fill")
expectSymbol("Stripe", "creditcard.fill")
expectSymbol("支付宝", "creditcard.fill")

expectSymbol("Amazon", "bag.fill")
expectSymbol("Shopify", "bag.fill")
expectSymbol("淘宝", "bag.fill")

expectSymbol("GitHub", "terminal.fill")
expectSymbol("Cloudflare", "terminal.fill")
expectSymbol("阿里云", "terminal.fill")

expectSymbol("Apple", "key.fill")
expectSymbol("Hotmail", "key.fill")
expectSymbol("Proton Mail", "key.fill")

expectSymbol("Steam", "gamecontroller.fill")
expectSymbol("Discord", "bubble.left.and.bubble.right.fill")
expectSymbol("Meta", "bubble.left.and.bubble.right.fill")
expectSymbol("中国移动", "antenna.radiowaves.left.and.right")
expectSymbol("12306", "airplane")
expectSymbol("Uber", "car.fill")
expectSymbol("交管12123", "shield.lefthalf.filled")

// Unknown service falls back to deterministic procedural emblem
expectSymbol("Acme Widgets", nil)
expectSymbol("青松咖啡", nil)

if failures > 0 {
    print("ServiceGlyph matching test failed: \(failures) failure(s)")
    exit(1)
}
print("ServiceGlyph matching test passed.")
