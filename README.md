<p align="center">
  <img src="Resources/LogiBattery.png" width="96" height="96" alt="LogiBattery">
</p>
<h1 align="center">LogiBattery</h1>
<p align="center">See your Logitech keyboard and mouse battery levels in the Mac menu bar, with or without device icons.</p>
<p align="center"><a href="./README.ja.md">🇯🇵 日本語</a> ｜ <a href="./README.md"><strong>🇺🇸 English</strong></a> ｜ <a href="./README.zh-CN.md">🇨🇳 简体中文</a></p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3"><img src="docs/images/version.svg" alt="v1.2.3"></a>
  <img src="docs/images/macos.svg" alt="macOS 15+">
  <img src="docs/images/chip.svg" alt="Apple Silicon">
  <img src="docs/images/swift.svg" alt="Swift 6.2.3">
</p>
<p align="center">
  <a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/LogiBattery-1.2.3-macOS-arm64.zip"><img src="docs/images/en/download.svg" width="300" height="44" alt="Download for Mac · v1.2.3"></a><br>
  <sub><a href="https://github.com/songoku-coder/LogiBattery/releases/download/v1.2.3/SHA256SUMS.txt">SHA-256</a>　·　<a href="https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3">Release notes</a>　·　macOS 15+ / arm64</sub>
</p>
<p align="center">
  <img src="docs/images/en/overview-light.png" width="816" alt="Keyboard and mouse battery levels in Light Mode"><br>
  <sub>Actual app windows with sample device, battery, and permission data.</sub>
</p>

## Choose how much space to use

In **General** or the menu bar menu, turn off **Show Device Icons** to keep just the two percentages. The keyboard stays on top and the mouse below. Both controls update immediately, and LogiBattery remembers your choice. Icons are on by default, with less space between each icon and its reading.

| 1.2.2 | 1.2.3 · With icons | 1.2.3 · Percentages only |
| :---: | :---: | :---: |
| <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-before-dark.png"><img src="docs/images/bar-before-light.png" width="108" height="44" alt="1.2.2 · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-icons-dark.png"><img src="docs/images/bar-icons-light.png" width="78" height="44" alt="1.2.3 · With icons · 86% / 72%"></picture> | <picture><source media="(prefers-color-scheme: dark)" srcset="docs/images/bar-plain-dark.png"><img src="docs/images/bar-plain-light.png" width="54" height="44" alt="1.2.3 · Percentages only · 86% / 72%"></picture> |
| 54 pt | 39 pt | 27 pt |

On a 22 pt menu bar button with neither device charging, the percentages-only view uses **50% less width** than 1.2.2 (27 pt instead of 54 pt). These are enlarged screenshots with sample readings. The measurements exclude spacing added by macOS. Charging adds 7 pt for the green bolt in either new layout. Low battery colors and the `--` indicator still work.

## Two batteries, one menu bar icon

- **Keyboard on top, mouse below.** Each row shows its own percentage. Orange means 11–20%, red means 10% or less, and a green bolt means charging. No Dock icon.
- **A closer look.** Open the native device window for illustrated device cards, charging status, connection type, last update, and diagnostics. All four pages support Light and Dark Mode.
- **Separate alerts.** Opt in to notifications at 20% or less for each device. Charging or missing readings won’t trigger an alert.
- **Refresh on your terms.** Refresh now or choose 1, 5, 10, 30, or 60 minutes. The default is 5 minutes.
- **Switch languages instantly.** Follow macOS or choose English, Japanese, or Simplified Chinese. Changes in the menu and the window stay in sync.

## Inside the app

| Overview · Dark Mode | General |
| :---: | :---: |
| ![Overview · Dark Mode](docs/images/en/overview-dark.png) | ![General](docs/images/en/general-light.png) |
| **Notifications** | **About** |
| ![Notifications](docs/images/en/notices-light.png) | ![About](docs/images/en/about-dark.png) |

## Requirements and compatibility

**macOS 15 or later · Apple silicon (arm64).** No Intel build. Available readings depend on the device and how it connects.

| Connection | What to expect |
| --- | --- |
| macOS battery data | By default, LogiBattery uses exact percentages exposed by macOS for Logitech keyboards and mice. |
| Logi Bolt | Optional direct readings for the USB-A receiver `046D:C548`. Earlier testing with this receiver returned battery levels for MX Keys S and MX Master 3S. |
| Bluetooth | Direct readings work on some devices that expose a compatible Logitech HID++ interface. |

Direct readings through Unifying or other Bolt receiver IDs aren’t supported. Version 1.2.3 was tested with simulated devices. Hardware coverage hasn’t been revalidated for this release.

## Install or upgrade

1. Download the app ZIP and SHA-256 file above into the same folder. In Terminal, run `shasum -a 256 -c SHA256SUMS.txt` there and check for `OK`.
2. Quit the previous version from the menu bar. Unzip the download, move `LogiBattery.app` to Applications, replace the previous copy if needed, and open the app. Existing preferences carry over.
3. This build is **ad hoc signed**, without a Developer ID signature or Apple notarization. macOS may block it. Verify the source and checksum first. Don’t run it if verification fails or macOS reports malware. You can also build from source below.

## Permissions and privacy

- **Input Monitoring** is needed only for direct Bolt or Bluetooth readings. In System Settings → Privacy & Security → Input Monitoring, allow LogiBattery. Quit and reopen it, then enable direct readings in General. You may need to grant access again after upgrading.
- **Notifications** and **Open at Login** are off by default. macOS asks for permission when you first enable alerts.
- Battery data stays on your Mac. LogiBattery doesn’t record keystrokes, pointer activity, serial numbers, or Bluetooth addresses, or change device pairings. Bolt diagnostics log counters and error status locally. There’s no background network access. Links in About open in your browser when clicked.

## Using LogiBattery

Click the menu bar icon to refresh or choose **Open LogiBattery**. Press ⌘, to open General or ⌘W to close the window. The menu bar icon stays active. Opening the app manually shows the window. Launching at login keeps it hidden.

Choose **General → Language** or **Language** in the menu bar. **System Default** uses the first supported language in your macOS list. All Chinese variants use Simplified Chinese. If none match, the app uses English. A manual choice persists across launches.

## FAQ

**Why do I see `--`?** The device may be asleep, out of reach, or reporting only a rough level. A full-charge status alone doesn’t count as an exact percentage. Check Diagnostics in Overview.

**Does changing the language reconnect my devices?** No. The current page stays open, and switching languages doesn’t request a new battery reading. System permission dialogs follow macOS.

**How do I uninstall or roll back?** Turn off Open at Login if enabled, quit the app, and remove it from Applications. Revoke permissions if desired. Previous builds are available in [Releases](https://github.com/songoku-coder/LogiBattery/releases).

## Build from source

On an Apple silicon Mac with Xcode installed, run these commands from a fresh clone. The app uses SwiftUI and AppKit with no third-party packages.

```sh
./Scripts/build.sh
open dist/1.2.3/LogiBattery.app
```

Quit any running copy before opening the new build. For isolated tests with simulated readings, run `./Scripts/window-tests.sh` in a graphical session.

## Release history

- [1.2.3 · Build 9](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.3) — Optional device icons, tighter spacing, and a percentages-only view that saves half the usual width.
- [1.2.2 · Build 8](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.2) — Reliability fixes for direct readings, stale results, low battery alerts, and wake handling.
- [1.2.0 · Build 6](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.2.0) — English and Japanese join Simplified Chinese, with automatic language selection and live switching.
- [1.1.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.1.0) — Native four-page window, original keyboard and mouse artwork, and settings shared with the menu bar.
- [1.0.0](https://github.com/songoku-coder/LogiBattery/releases/tag/v1.0.0) — Two-row menu bar display and Logi Bolt direct readings.

---

Independent project, unaffiliated with Logitech. The implementation draws on protocol information from the Linux HID++ driver and Solaar. No code from those projects is bundled. Trademarks belong to their respective owners. This repository has no specified open-source license.
