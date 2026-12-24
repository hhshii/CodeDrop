#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

python3 - <<'PY' > "$work/harness.swift"
import re
from pathlib import Path

src = Path("CodeDrop/FlowControls.swift").read_text(encoding="utf-8")

rules_m = re.search(
    r"private static let semanticRules: \[\(keywords: \[String\], symbol: String, palette: Palette\)\] = \[(.*?)\n    \]",
    src,
    re.S,
)
assert rules_m, "Could not locate semanticRules in CodeDrop/FlowControls.swift"

matches_m = re.search(
    r"private static func matches\(_ keyword: String, in name: String\) -> Bool \{.*?\n    \}",
    src,
    re.S,
)
assert matches_m, "Could not locate matches(_:in:) in CodeDrop/FlowControls.swift"

rules_body = re.sub(r",\s*(?:azure|cyan|mint|coral|amber|indigo|violet|rose)\)", ")", rules_m.group(1))
matches_fn = matches_m.group(0).replace("private static func", "func", 1)

print("import Foundation")
print("let semanticRules: [(keywords: [String], symbol: String)] = [" + rules_body + "\n]")
print(matches_fn)
print("""
func matchedSymbol(for rawService: String) -> String? {
    let lowered = rawService.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    guard !lowered.isEmpty else { return nil }
    for rule in semanticRules where rule.keywords.contains(where: { matches($0, in: lowered) }) {
        return rule.symbol
    }
    return nil
}
""")
PY

SWIFTC_BIN=${SWIFTC:-swiftc}
"$SWIFTC_BIN" -swift-version 6 -module-cache-path "$work/cache" \
  "$work/harness.swift" Tests/ServiceGlyph/main.swift -o "$work/service-glyph-check"
"$work/service-glyph-check"
