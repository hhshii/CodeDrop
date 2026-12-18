#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 6 -module-cache-path "$work/cache" \
  Shared/OTPText.swift CodeDrop/{OTPParser,OTPContextRanker,OTPLexiconAutomaton,OTPGBDTModel,OTPCandidateScorer,OTPEntityTagger,CodeHistory}.swift \
  Tests/OTPParser/{CodeFixtures,ServiceFixtures,main}.swift -o "$work/check"
"$work/check"
