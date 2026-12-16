<p align="center">
  <img src="site/public/favicon.svg" width="112" height="112" alt="CodeDrop app icon">
</p>

<h1 align="center">CodeDrop</h1>

<p align="center">On-device verification code catcher for iPhone and iPad.</p>

<p align="center">
  <strong>English</strong> · <a href="README.zh-CN.md" lang="zh-CN">简体中文</a>
</p>

<p align="center">
  <a href="https://codedrop-app.pages.dev"><strong>Website & Setup Guide</strong></a><br>
  iOS 26+ and iPadOS 26+
</p>

## About

CodeDrop extracts verification codes on your device from SMS, email, and app notifications passed through Apple Shortcuts, then surfaces them in Dynamic Island, Live Activities, and Home Screen widgets so you can copy without switching apps.

## Features

- **Notification and SMS automations.** Use a single Notification automation to cover Messages, Apple Mail, Gmail, Outlook, banking, and social apps, or switch to 12-language SMS keyword templates and manual paste.
- **Dynamic Island and Lock Screen.** See grouped 4–8 digit codes in Dynamic Island and copy with one tap without leaving your current app. Lock Screen banners hide digits until you unlock.
- **Card stack, widgets, and history.** Browse recent codes in a swipeable card stack or Home Screen widgets, search and filter up to 200 local records, and configure how long Live Activities stay visible.
- **On-device parsing and clipboard safety.** Combines heuristic rules, Core ML, and optional on-device Apple Intelligence while preserving leading zeros and declining ambiguous matches. Copied codes expire within 45 seconds, with Universal Clipboard off by default.

## Privacy

CodeDrop never scans your Messages or Mail inbox and never writes full message text to history. All parsing runs locally on your device with zero network requests, no accounts, and no third-party analytics. See the [privacy policy](https://codedrop-app.pages.dev/privacy/).

## Development

Open `CodeDrop.xcodeproj` in Xcode, choose the `CodeDrop` scheme, and select an iPhone or iPad simulator. On a physical device, assign the same signing team to both `CodeDrop` and `CodeDropActivity`. Run the parser regression suite from the repository root.

```sh
./Tests/OTPParser/run.sh
```

Additional checks and tooling live in the repository:

- `./Tests/CopyLifecycle/run.sh <UDID>` runs simulator lifecycle checks against a booted iPhone simulator.
- `python3 Tests/Design/contrast.py` verifies light and dark mode contrast against [DESIGN.md](DESIGN.md).
- `python3 Shortcuts/build_shortcuts.py` regenerates and signs the bundled Shortcuts templates on macOS.
- See [Training/README.md](Training/README.md) for Core ML model evaluation and [site/README.md](site/README.md) for the website in `site/`.

## Support

For setup help, see the [support guide](https://codedrop-app.pages.dev/support/). For questions or feedback, open a [GitHub issue](https://github.com/hhshii/CodeDrop/issues) or [email CodeDrop support](mailto:sngfw123@gmail.com).
