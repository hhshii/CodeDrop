#!/bin/bash
# Use the newest installed Xcode: the app calls iOS 27 APIs behind availability checks.
set -euo pipefail
ls -d /Applications/Xcode*.app
xcode=$(ls -d /Applications/Xcode_[0-9]*.app | sort -V | tail -1)
sudo xcode-select -s "$xcode"
xcodebuild -version
xcrun --sdk iphonesimulator --show-sdk-version
xcrun simctl list runtimes
