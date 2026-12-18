<p align="center">
  <img src="site/public/favicon.svg" width="112" height="112" alt="CodeDrop app icon">
</p>

<h1 align="center">CodeDrop</h1>

<p align="center">
  <strong>On-device verification code catcher for iPhone and iPad.</strong><br>
  One Shortcuts automation · Dynamic Island · Zero-clipboard System AutoFill · Microsecond Swift engine
</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md" lang="zh-CN">简体中文</a>
</p>

<p align="center">
  <a href="https://codedrop-app.pages.dev"><strong>Website</strong></a> ·
  <a href="https://codedrop-app.pages.dev/support/"><strong>Setup Guide & FAQ</strong></a> ·
  <a href="https://codedrop-app.pages.dev/privacy/"><strong>Privacy Policy</strong></a>
</p>

<p align="center">
  <code>iOS 26+ &amp; iPadOS 26+</code> · <code>Swift 6</code> · <code>100% On-Device</code> · <code>Zero Network</code> · <code>No Apple Intelligence Required</code>
</p>

---

## Overview

CodeDrop extracts one-time verification codes strictly on your device from SMS, email (Apple Mail, Gmail, Outlook), banking, and social app notifications passed through **a single Apple Shortcuts automation**. Codes appear in Dynamic Island, Lock Screen Live Activities, and Home Screen widgets—and can auto-copy on arrival, copy on tap without switching apps, or insert straight from the keyboard bar via System AutoFill without touching the clipboard.

## Three Zero-Friction Ways to Fill Codes

| Mode | How It Works | Clipboard | Default |
|---|---|---|---|
| **Auto-Copy on Receive** | Copies newly recognized codes automatically with a 45-second local-only expiry | Local-only (45s TTL) | On (toggle in Settings) |
| **Dynamic Island & Widgets** | Tap **Copy** right on Dynamic Island or a Home Screen widget without leaving your current app | Local-only (45s TTL) | Ready via the 1 automation |
| **System AutoFill** | Built-in `CodeDropAutoFill` extension fills standard OTP fields from the iOS keyboard bar alongside Apple Passwords & 1Password | **Zero clipboard** | Enable in iOS Settings |

> **Universal Clipboard (cross-device paste)** is **off by default** (`localOnly`). Turn on **Allow Cross-Device Paste** under `Settings → Clipboard` whenever you want to paste onto your Mac or iPad.

## Highlights

- **Unified 1-shortcut automation.** One Notification automation handles auto-capture, 45-second auto-copy on arrival, zero-jump tap-to-copy from Dynamic Island or Home Screen widgets, and automatic dismissal on expiry. Reads Title + Subtitle + Body together (built for Gmail & Mail) and also supports 12-language SMS keyword templates and manual paste.
- **Zero-clipboard System AutoFill.** Enable `CodeDrop` under `Settings → General → AutoFill & Passwords` to insert codes straight from the keyboard suggestion bar—with domain matching, expiry validation, and a searchable picker—backed by an explicit hardware-encrypted, device-only shared Keychain access group.
- **Glanceable surfaces with Lock Screen privacy.** 4–8 digit codes are grouped in Dynamic Island while Lock Screen Live Activities mask digits until unlocked. Flip through recent codes in a wallet card stack, search up to 200 local history entries, and customize Live Activity duration (30s–60m).

## Three-Stage On-Device Recognition Engine

Designed for iOS background `AppIntent` constraints: **zero Core ML cold-start overhead**, strict $O(n)$ UTF-8 scanning, zero false accepts on holdout splits, and full parity on devices without Apple Intelligence.

```text
Incoming Notification / SMS
  ├─ Stage 1: Deterministic Rule Parser (OTPParser.swift)
  │           Script-mask fast paths · WebOTP (@domain #code) · smart colon clause
  │           boundary · leading-zero preservation · strict conflict/reference rejection
  ├─ Stage 2: UTF-8 Aho-Corasick Automaton + Pure-Swift GBDT (OTPCandidateScorer.swift)
  │           1,470 cues across 28+ languages · 34 UTF-8 span features (no word-token drift)
  │           48 boosted trees (24.5 KB) -> calibrated .accept / .grayZone / .reject
  └─ Stage 3: Optional Apple Intelligence Fallback (AppleIntelligenceOTP.swift)
              Opt-in only for .grayZone messages · replaces codes with [C1]/[C2] placeholders
              constrained FoundationModels schema · 5s timeout · safely skipped when unavailable
```

### Measured Benchmarks (`swiftc -O -whole-module-optimization`, Swift 6)

| Metric | Value | Notes |
|---|---:|---|
| Script-mask detection (`OTPLexiconAutomaton.scriptMask`) | **0.04 µs / SMS** | Single-pass UTF-8 bitmask |
| Multi-pattern scan (`OTPLexiconAutomaton.scan`) | **0.27 µs / SMS** | 1,470 patterns across 28+ languages, $O(n)$ |
| Full GBDT candidate scorer (`OTPCandidateScorer.evaluate`) | **1.86 µs / SMS** | 34 features + 48 trees, zero Core ML init |
| Rule parser cold recognition (`mixed` / `fresh`) | **67.6 – 93.6 µs** | Template cache hit: **0.75 µs** |
| Bundled GBDT model size (`OTPGBDTModel.swift`) | **24.5 KB** | 18× smaller than legacy 442 KB `.mlmodel` |
| Holdout evaluation (`test` + `audit` + `challenge` + `formatHoldout`) | **0 FA · 97.6% recall** | `160/164` codes recovered, `0/250` negative gray-zone |
| Automated regression suite (`./Tests/OTPParser/run.sh`) | **323 / 323 passing** | OTP, service names, cross-script, hard negatives |

## Privacy by Architecture

CodeDrop never scans your Messages or Mail inbox and never writes full message text to history or disk. All recognition, hardware-encrypted device-only Keychain storage, and System AutoFill run strictly on your device with **zero network requests**, **no accounts**, and **no third-party SDKs**. See the [Privacy Policy](https://codedrop-app.pages.dev/privacy/).

## Project Layout

| Path | Purpose |
|---|---|
| `CodeDrop/` | Main SwiftUI app, 3-stage OTP engine (`OTPParser.swift`, `OTPLexiconAutomaton.swift`, `OTPCandidateScorer.swift`, `OTPGBDTModel.swift`, `AppleIntelligenceOTP.swift`), Shortcuts intents, onboarding & settings |
| `CodeDropActivity/` | Live Activity, Dynamic Island, and Home Screen widgets |
| `CodeDropAutoFill/` | Zero-clipboard `ASCredentialProviderExtension` ([CredentialProviderViewController.swift](CodeDropAutoFill/CredentialProviderViewController.swift)) |
| `Shared/` | UTF-8 text normalization, domain catalog, and explicit-group shared Keychain stores |
| `Shortcuts/` | Unified & 12-language Shortcuts templates plus macOS signing script (`build_shortcuts.py`) |
| `Training/` | Single-source lexicon (`lexicon.json`), automaton generator (`generate_automaton.py`), pure-Python GBDT trainer (`train_gbdt.py`), and synthetic templates (`templates.json`) |
| `Tests/` | 323-check parser regressions, simulator lifecycle suite, contrast verifier, and microbenchmarks |
| `site/` | Bilingual product website, interactive showcase, setup guide, and legal pages |

## Development

Open `CodeDrop.xcodeproj` in Xcode, choose the `CodeDrop` scheme, and select an iPhone or iPad simulator. For physical device builds, assign the same signing team to `CodeDrop`, `CodeDropActivity`, and `CodeDropAutoFill`.

```sh
# Build all 3 targets for iOS Simulator (swap xcodebuild-cached for xcodebuild if needed)
xcodebuild-cached -project CodeDrop.xcodeproj -scheme CodeDrop \
  -destination 'generic/platform=iOS Simulator' CODE_SIGNING_ALLOWED=NO build

# Run all 323 parser & Option 3 regression checks
./Tests/OTPParser/run.sh

# Regenerate the UTF-8 Aho-Corasick tables and pure-Swift GBDT model (Python 3.9+ stdlib only)
python3 Training/generate_automaton.py
python3 Training/train_gbdt.py
```

Additional tooling & docs:

- `./Tests/CopyLifecycle/run.sh <UDID>` — Simulator receive & copy lifecycle suite against a booted iPhone simulator.
- `python3 Tests/Design/contrast.py` — Light & dark mode contrast audit against [DESIGN.md](DESIGN.md).
- `python3 Shortcuts/build_shortcuts.py` — Regenerate and sign bundled `.shortcut` templates on macOS.
- [Training/README.md](Training/README.md) — Lexicon automaton and pure-Python GBDT training guide.
- [site/README.md](site/README.md) — Website development, checks, and Cloudflare Pages deployment.

## Support

See the [Support Guide & FAQ](https://codedrop-app.pages.dev/support/), open a [GitHub Issue](https://github.com/hhshii/CodeDrop/issues), or [email CodeDrop support](mailto:sngfw123@gmail.com).
