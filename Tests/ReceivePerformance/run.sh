#!/bin/bash
# Usage: run.sh <booted-simulator-UDID> <baseline-checkout> [candidate-checkout | --smoke]
set -euo pipefail
device=${1:?Supply a booted simulator UDID}
baseline=${2:?Supply the baseline checkout directory}
here=$(cd "$(dirname "$0")" && pwd)
candidate=${3:-"$here/../.."}
work=$(mktemp -d)
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
bundle="app.fawen.codedrop.ReceiveBenchmark.$(uuidgen)"
echo "Receive benchmark raw results: $work"
uptime
getconf _NPROCESSORS_ONLN
xcrun swiftc --version
cleanup() {
    [[ ${#installed[@]} -gt 0 ]] || return 0
    for id in "${installed[@]}"; do xcrun simctl uninstall "$device" "$id" || true; done
}
installed=()
trap cleanup EXIT
build() {
    local side=$1 root=$2 app="$work/$1.app" id="$bundle.$1"
    mkdir -p "$app" "$work/$side-src/CodeDrop" "$work/$side-src/Shared"
    local otpx_flags=()
    if [[ -f "$root/Tests/build-otpxtract.sh" ]]; then
        local otpx_dir
        otpx_dir=$(bash "$root/Tests/build-otpxtract.sh" iphonesimulator)
        otpx_flags=(-I "$otpx_dir" -L "$otpx_dir" -lOtpXtract)
    fi
    (
        cd "$root"
        cp Shared/CodeActivityAttributes.swift "$work/$side-src/Shared/"
        for optional_shared in Shared/OTP*.swift Shared/WidgetCodeStore.swift Shared/AutoFillCodeStore.swift; do
            [[ -f "$optional_shared" ]] && cp "$optional_shared" "$work/$side-src/Shared/"
        done
        cp CodeDrop/{AppleIntelligenceOTP,CodeHistory,CodeInbox,ReceiveCodeIntent}.swift CodeDrop/OTP*.swift "$work/$side-src/CodeDrop/"
        # Baselines before the GBDT engine still bundle the entity model.
        [[ -f CodeDrop/OTPEntities.mlmodel ]] && cp CodeDrop/OTPEntities.mlmodel "$work/$side-src/CodeDrop/"
        [[ -f CodeDrop/AutoFillBridge.swift ]] && cp CodeDrop/AutoFillBridge.swift "$work/$side-src/CodeDrop/"
        [[ -f CodeDrop/ShortcutVersion.swift ]] && cp CodeDrop/ShortcutVersion.swift "$work/$side-src/CodeDrop/"
        cd "$work/$side-src"
        xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 6 -O -whole-module-optimization \
            -sdk "$sdk" -target arm64-apple-ios26.0-simulator -module-cache-path "$work/cache" \
            "${otpx_flags[@]}" \
            Shared/*.swift \
            CodeDrop/*.swift \
            "$here/ReceiveBenchmark.swift" -o "$app/ReceiveBenchmark"
        [[ ! -f CodeDrop/OTPEntities.mlmodel ]] || xcrun coremlcompiler compile CodeDrop/OTPEntities.mlmodel "$app" > /dev/null
    )
    plutil -create xml1 "$app/Info.plist"
    for pair in "CFBundleIdentifier:$id" CFBundleExecutable:ReceiveBenchmark CFBundleName:ReceiveBenchmark \
        CFBundleVersion:1 CFBundleShortVersionString:1.0 CFBundlePackageType:APPL MinimumOSVersion:26.0; do
        plutil -insert "${pair%%:*}" -string "${pair#*:}" "$app/Info.plist"
    done
    codesign --force --sign - "$app"
    xcrun simctl install "$device" "$app"
    installed+=("$id")
    xcrun simctl get_app_container "$device" "$id" data > "$work/$side.container"
}
measure() {
    local side=$1 round=$2 id="$bundle.$1" result
    result="$(cat "$work/$side.container")/Documents/round-$round.json"
    uptime
    xcrun simctl launch --terminate-running-process "$device" "$id" "$round"
    for _ in {1..240}; do
        [[ -s "$result" ]] && break
        sleep 0.25
    done
    if [[ ! -s "$result" ]]; then echo "$side $round timed out" >&2; exit 1; fi
    if grep -q '^FAIL ' "$result"; then cat "$result" >&2; exit 1; fi
    cp "$result" "$work/$side-$round.json"
}
build base "$baseline"
if [[ "$candidate" == --smoke ]]; then
    measure base 1
else
    build new "$candidate"
    for round in {1..5}; do
        measure base "$round"
        measure new "$round"
    done
fi
python3 "$here/summarize.py" "$work"
