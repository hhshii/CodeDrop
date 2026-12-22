#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 6 -parse-as-library -module-cache-path "$work/cache" \
  Shared/OTPText.swift \
  CodeDrop/{OTPParser,OTPContextRanker,OTPLexiconAutomaton,OTPGBDTModel,OTPCandidateScorer,OTPEntityTagger,CodeHistory,AppleIntelligenceOTP}.swift \
  Tests/OTPBenchmark/main.swift -o "$work/otp_benchmark_tests"
"$work/otp_benchmark_tests" Benchmark/corpus.jsonl
