#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."

python3 Tests/Localization/check.py

otpx_dir=$(bash Tests/build-otpxtract.sh macos)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

SWIFTC_BIN=${SWIFTC:-swiftc}
"$SWIFTC_BIN" -swift-version 6 -module-cache-path "$work/cache" \
  -I "$otpx_dir" -L "$otpx_dir" -lOtpXtract \
  CodeDrop/{OTPParser,CodeHistory}.swift \
  Tests/Localization/main.swift -o "$work/loc-receive-check"
"$work/loc-receive-check" Shared/Localizable.xcstrings
