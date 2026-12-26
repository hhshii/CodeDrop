#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
otpx_dir=$(bash Tests/build-otpxtract.sh macos)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 6 -parse-as-library -module-cache-path "$work/cache" \
  -I "$otpx_dir" -L "$otpx_dir" -lOtpXtract \
  CodeDrop/{OTPParser,CodeHistory,AppleIntelligenceOTP}.swift \
  Tests/OTPBenchmark/main.swift -o "$work/otp_benchmark_tests"
"$work/otp_benchmark_tests" Benchmark/corpus.jsonl
