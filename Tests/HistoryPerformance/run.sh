#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/../.."
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# Compile the app's value types and search logic without the iOS-only screens.
{
    echo 'import Foundation'
    sed -n '/^struct CapturedCode:/,/^}/p' CodeDrop/CodeHistory.swift
    sed -n '/^private struct HistoryDay:/,/^}/p' CodeDrop/HistoryView.swift
    cat Tests/HistoryPerformance/main.swift
} > "$work/main.swift"
swiftc -O -whole-module-optimization -swift-version 6 -module-cache-path "$work/cache" \
    "$work/main.swift" -o "$work/check"
"$work/check"
