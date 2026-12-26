#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
otpx_dir=$(bash Tests/build-otpxtract.sh macos)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
swiftc -swift-version 6 -module-cache-path "$work/cache" \
  -I "$otpx_dir" -L "$otpx_dir" -lOtpXtract \
  CodeDrop/{OTPParser,CodeHistory}.swift \
  Tests/OTPParser/{CodeFixtures,ServiceFixtures,main}.swift -o "$work/check"
"$work/check"
