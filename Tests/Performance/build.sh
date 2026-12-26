#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
src=$1
out=$2
shift 2
otpx_dir=$(bash Tests/build-otpxtract.sh macos)
swiftc -O -whole-module-optimization -swift-version 6 -module-cache-path "$(dirname "$out")/cache" "$@" \
  -I "$otpx_dir" -L "$otpx_dir" -lOtpXtract \
  "$src"/CodeDrop/{OTPParser,CodeHistory}.swift \
  Tests/OTPParser/CodeFixtures.swift Tests/Performance/main.swift -o "$out"
