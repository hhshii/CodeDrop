#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."

python3 Tests/Localization/check.py

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

SWIFTC_BIN=${SWIFTC:-swiftc}
"$SWIFTC_BIN" -swift-version 6 -module-cache-path "$work/cache" \
  Shared/OTPText.swift \
  CodeDrop/{OTPParser,OTPContextRanker,OTPLexiconAutomaton,OTPGBDTModel,OTPCandidateScorer,CodeHistory}.swift \
  Tests/Localization/main.swift -o "$work/loc-receive-check"
"$work/loc-receive-check" Shared/Localizable.xcstrings
