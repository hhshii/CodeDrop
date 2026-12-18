#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
src=$1
out=$2
shift 2
extra=()
for f in OTPLexiconAutomaton OTPGBDTModel OTPCandidateScorer; do
  [[ -f "$src/CodeDrop/$f.swift" ]] && extra+=("$src/CodeDrop/$f.swift")
done
swiftc -O -whole-module-optimization -swift-version 6 -module-cache-path "$(dirname "$out")/cache" "$@" \
  "$src"/Shared/OTPText.swift "$src"/CodeDrop/{OTPParser,OTPContextRanker,OTPEntityTagger,CodeHistory}.swift \
  "${extra[@]}" \
  Tests/OTPParser/CodeFixtures.swift Tests/Performance/main.swift -o "$out"
