#!/bin/bash
set -euo pipefail
device=${1:?Pass a booted iPhone simulator UDID}
root=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
app="$work/CopyScenario.app"
mkdir -p "$app"
cd "$root"
sdk=$(xcrun --sdk iphonesimulator --show-sdk-path)
xcrun --sdk iphonesimulator swiftc -parse-as-library -swift-version 6 -sdk "$sdk" -target arm64-apple-ios26.0-simulator \
  -module-cache-path "$work/cache" Shared/OTPText.swift Shared/CodeActivityAttributes.swift Shared/WidgetCodeStore.swift Shared/AutoFillCodeStore.swift \
  CodeDrop/{AppleIntelligenceOTP,AutoFillBridge,CodeComposer,CodeHistory,CodeInbox,OTPParser,OTPContextRanker,OTPLexiconAutomaton,OTPGBDTModel,OTPCandidateScorer,OTPEntityTagger,ReceiveCodeIntent}.swift \
  Tests/CopyLifecycle/ScenarioApp.swift -o "$app/CopyScenario"
bundle=app.fawen.codedrop.CopyScenario
plutil -create xml1 "$app/Info.plist"
for pair in "CFBundleIdentifier:$bundle" CFBundleExecutable:CopyScenario CFBundleName:CopyScenario CFBundleVersion:1 CFBundleShortVersionString:1.0 CFBundlePackageType:APPL MinimumOSVersion:26.0; do
  plutil -insert "${pair%%:*}" -string "${pair#*:}" "$app/Info.plist"
done
codesign --force --sign - "$app"
xcrun simctl install "$device" "$app"
container=$(xcrun simctl get_app_container "$device" "$bundle" data)
for phase in seed restart deadline; do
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
