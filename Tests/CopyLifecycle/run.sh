#!/bin/bash
set -euo pipefail
device=${1:?Pass a booted iPhone simulator UDID}
shift
if [[ $# -gt 0 ]]; then
  phases=("$@")
else
  phases=(seed restart deadline autofill shortcutVersion)
fi
root=$(cd "$(dirname "$0")/../.." && pwd)
otpx_dir=$(bash "$root/Tests/build-otpxtract.sh" iphonesimulator)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
app="$work/CopyScenario.app"
mkdir -p "$app"
cd "$root"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
bundle=app.fawen.codedrop.CopyScenario
cat > "$work/entitlements.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
	<key>application-identifier</key>
	<string>TESTTEAM.$bundle</string>
	<key>keychain-access-groups</key>
	<array>
		<string>TESTTEAM.$bundle</string>
	</array>
</dict>
</plist>
EOF
xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 6 -sdk "$sdk" -target arm64-apple-ios26.0-simulator \
  -I "$otpx_dir" -L "$otpx_dir" -lOtpXtract \
  -Xlinker -sectcreate -Xlinker __TEXT -Xlinker __entitlements -Xlinker "$work/entitlements.plist" \
  -module-cache-path "$work/cache" Shared/CodeActivityAttributes.swift Shared/WidgetCodeStore.swift Shared/AutoFillCodeStore.swift \
  CodeDrop/{AppleIntelligenceOTP,AutoFillBridge,CodeComposer,CodeHistory,CodeInbox,OTPParser,ReceiveCodeIntent,ShortcutVersion}.swift \
  Tests/CopyLifecycle/ScenarioApp.swift -o "$app/CopyScenario"
plutil -create xml1 "$app/Info.plist"
for pair in "CFBundleIdentifier:$bundle" CFBundleExecutable:CopyScenario CFBundleName:CopyScenario CFBundleVersion:1 CFBundleShortVersionString:1.0 CFBundlePackageType:APPL MinimumOSVersion:26.0; do
  plutil -insert "${pair%%:*}" -string "${pair#*:}" "$app/Info.plist"
done
codesign --force --sign - "$app"
xcrun simctl install "$device" "$app"
container=$(xcrun simctl get_app_container "$device" "$bundle" data)
for phase in "${phases[@]}"; do
  rm -f "$container/Documents/$phase.result"
  xcrun simctl launch --terminate-running-process "$device" "$bundle" "$phase"
  for i in {1..240}; do
    [[ -f "$container/Documents/$phase.result" ]] && break
    sleep 0.25
  done
  if [[ ! -f "$container/Documents/$phase.result" ]]; then
    echo "$phase: simulator did not report a result within 60 seconds" >&2
    exit 1
  fi
  result=$(cat "$container/Documents/$phase.result")
  echo "$phase: $result"
  if [[ "$result" != PASS ]]; then exit 1; fi
done
xcrun simctl terminate "$device" "$bundle"
