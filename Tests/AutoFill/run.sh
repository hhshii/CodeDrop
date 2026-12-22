#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

swiftc -swift-version 6 -module-cache-path "$work/cache" \
  Shared/AutoFillCodeStore.swift Tests/AutoFill/main.swift -o "$work/autofill-check"
"$work/autofill-check"

if sdk=$(xcrun --sdk iphonesimulator --show-sdk-path 2>/dev/null); then
  xcrun --sdk iphonesimulator swiftc -typecheck -parse-as-library -swift-version 6 \
    -sdk "$sdk" -target arm64-apple-ios26.0-simulator \
    -module-cache-path "$work/ios-cache" \
    Shared/AutoFillCodeStore.swift CodeDropAutoFill/CredentialProviderViewController.swift
  echo "CodeDropAutoFill iOS Simulator Swift 6 类型检查通过"
fi
