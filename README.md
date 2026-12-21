<p align="center">
  <img src="docs/assets/icon.png" width="128" alt="Pocket Owl app icon: an amber owl on a dark rounded square">
</p>

<h1 align="center">Pocket Owl</h1>

<p align="center">
  The five Mac menu-bar utilities I use every day, in one small, private app.<br>
  No network code, no telemetry, no updater, no account.
</p>

<p align="center">
  <a href="#install">Install</a> ·
  <a href="#features">Features</a> ·
  <a href="#private-by-design">Privacy</a> ·
  <a href="#build-from-source">Build</a> ·
  <a href="#credits">Credits</a>
</p>

<p align="center">
  <a href="https://github.com/Kashif-Rabbani/pocket-owl/releases"><img src="https://img.shields.io/badge/release-v0.2.0-f5a623" alt="Release v0.2.0"></a>
  <img src="https://img.shields.io/badge/macOS-14%2B%20Apple%20silicon-black" alt="macOS 14 and newer, Apple silicon">
  <img src="https://img.shields.io/badge/Swift%206-zero%20dependencies-orange" alt="Swift 6, zero dependencies">
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-GPL--3.0--or--later-blue" alt="License GPL 3.0 or later"></a>
</p>

<p align="center">
  <img src="docs/assets/popover-light.png" width="300" alt="The Pocket Owl popover in light mode with Keep Awake running: timers, window layouts, clipboard, memory and storage cards">
  &nbsp;
  <img src="docs/assets/popover-dark.png" width="300" alt="The Pocket Owl popover in dark mode, idle">
</p>
<p align="center"><sub>Clipboard rows are blurred in these screenshots.</sub></p>

Keep Awake, a RAM monitor, a disk card with a storage analyzer, window snapping and clipboard history usually take five apps.
Pocket Owl keeps only those features, behind one owl in the menu bar, and leaves out everything that talks to the internet.

## Features

### Keep Awake

- **Timers or forever.** Click 15m, 30m, 1h, 2h, 4h, 8h, ∞, or pick an end time. Click the chip again to stop.
- **Keep going with the lid closed.** For long jobs on a closed MacBook. Turned off again on quit and after a crash.
- **Battery protection.** Stops a forgotten session at a battery level you choose.
- **Optional extras.** A global shortcut, a start-on-launch switch, letting the display sleep, and a small pointer nudge for apps that watch for idle time.
- **Owl status icon.** Six owl styles (plus coffee, eye, moon and bulb) in your choice of color. The owl changes when Keep Awake is on.
- **Automation.** Start when an external display or power is connected, or while chosen apps run; pause while the Mac is locked.

<p align="center">
  <img src="docs/assets/keep-awake.png" width="340" alt="Keep Awake options: timers, owl icon styles and colors, automation and the closed-lid switch">
</p>

### Memory

- **RAM % in the menu bar,** always visible, one click from the details.
- **RAM popup.** Memory pressure, a history graph, and the apps using the most memory.
- **Quit from the list.** Asks the app to quit first; force quit only after you confirm. Never touches system processes or other users' processes.

### Storage

- **Disk card.** Used, available and purgeable space at a glance.
- **Storage Analyzer.** Scans your home folder on this Mac and shows what takes up space.
- **Safe cleanup.** Nothing is deleted unless you select it and confirm, and it goes to the Trash.
- **Copy prompt for Claude.** Copies a summary of the scan (with `~` paths, never your user name) to ask an assistant what is safe to remove. Nothing is sent anywhere.

<p align="center">
  <img src="docs/assets/memory-storage.png" width="420" alt="Memory and storage cards: RAM pressure, the menu-bar RAM switch, disk usage and the Analyze storage button">
</p>

### Windows

- **Snap with shortcuts.** Halves, thirds, quarters, maximize, center, next display, and more, with 16 shortcuts you can change.
- **Layout grid in the popover.** One click moves the window you were using.
- **Drag to the edges** to snap, with the usual size and gap settings.

<p align="center">
  <img src="docs/assets/settings-windows.png" width="640" alt="Windows settings listing layout shortcuts such as Left, Right, Top, Bottom and the corners">
</p>

### Clipboard history

- **⇧⌘Space opens the history.** Search, filter by type (text, links, images, files, colors), and preview each entry with where it came from.
- **Paste straight into the app you were in,** or copy, pin, edit, share, or open links in your browser. ⌘K shows every action.
- **Select several entries.** ⌘-click, ⇧-click or ⇧↑↓, then paste, copy, pin or delete them together.
- **Used entries move to the top,** like Raycast.
- **Encrypted on disk** with a key kept in your Keychain. Copies from password managers are never saved. You choose how many entries to keep and for how long.

<p align="center">
  <img src="docs/assets/clipboard-panel.png" width="640" alt="Clipboard history panel with a search field, entries grouped by day, a preview and source information">
</p>

<p align="center">
  <img src="docs/assets/clipboard-multiselect.png" width="640" alt="Clipboard history with three entries selected and the actions for all of them">
</p>

### Settings

Light, dark or match the system; a solid or translucent popover; launch at login; an optional Dock icon; and a search field to find any setting.

<p align="center">
  <img src="docs/assets/settings-general.png" width="640" alt="Pocket Owl Settings in dark mode: grouped sidebar, launch at login, Dock icon, appearance, menu bar and permissions">
</p>

## Install

1. Download `PocketOwl-0.2.0.dmg` from the [releases page](https://github.com/Kashif-Rabbani/pocket-owl/releases).
2. Check it if you like: `shasum -a 256 PocketOwl-0.2.0.dmg` must match the `.sha256` file next to it.
3. Open the disk image and drag **Pocket Owl** into Applications.
4. Allow **Accessibility** when asked (System Settings > Privacy & Security). Window snapping and pasting into other apps need it. Nothing else does.

The app is signed with a Developer ID and notarized by Apple, so it opens without warnings.

To uninstall, quit Pocket Owl and move it to the Trash. If you turned on "Keep going with the lid closed", turn it off first so the app removes its sudoers rule, or delete `/etc/sudoers.d/pocketowl-clamshell` yourself.

> **Disclaimer:** Pocket Owl is a personal project, provided as is, without warranty of any kind, under the GPL-3.0 (see sections 15 and 16 of [`LICENSE`](LICENSE)). You install and use it at your own risk.

## Private by design

- **No network code at all.** No updater, telemetry, crash reporter, URL scheme, XPC service or helper. A script fails the build if any appears (`scripts/security-check.sh`, `scripts/verify-build.sh`).
- **Clipboard history stays encrypted** (AES-GCM, key in the login Keychain, this Mac only). Files are readable only by you.
- **One permission:** Accessibility. No Full Disk Access, screen recording or contacts.
- **Few child processes:** four fixed system tools (`top`, `pmset`, `sudo`, `osascript`) at absolute paths, never through a shell.
- **One admin action, only if you turn it on:** "Keep going with the lid closed" installs `/etc/sudoers.d/pocketowl-clamshell`, allowing only `pmset disablesleep 1` and `0` for your user. Turning the option off removes it. Details below.

## Build from source

Needs Xcode 16 or newer (Swift 6). No dependencies are downloaded.

```sh
scripts/build.sh              # build/Pocket Owl.app
scripts/build.sh --install    # also copies it to /Applications
scripts/check.sh              # security scan, build, all tests, bundle check
```

Signing: `OWL_SIGN_IDENTITY` if set (`-` means ad-hoc), else the first valid "Apple Development" identity in your keychain, else ad-hoc. Ad-hoc builds lose their Accessibility and Keychain grants on every rebuild. Builds use the hardened runtime and no entitlements.

<details>
<summary><strong>Releasing</strong></summary>

```sh
scripts/release.sh                  # build/PocketOwl-<version>.dmg, -source.zip and .sha256, notarized
scripts/release.sh --skip-notarize  # sign only, to check the pipeline
```

Runs from a clean tree only, after `scripts/check.sh` passes. One-time setup (nothing secret goes in the repo):

1. Create a "Developer ID Application" certificate (Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application). Only the account holder can.
2. `xcrun notarytool store-credentials pocketowl-notary --apple-id <apple id> --team-id <team id>` with an app-specific password from account.apple.com. It is kept in your Keychain.

The release is signed with a secure timestamp and uploaded to Apple's notary service; those are the only network calls, and only at release time. Publish the DMG, the source zip and the `.sha256` together: the GPL requires the source to go wherever the app goes. Bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist` first.

Switching an installed copy from the Apple Development build to the Developer ID build changes its signature: macOS asks again for Accessibility, and the Keychain asks once whether Pocket Owl may read its clipboard key (choose Always Allow).

</details>

<details>
<summary><strong>What "Keep going with the lid closed" installs</strong></summary>

Enabling it asks once for an administrator password and installs `/etc/sudoers.d/pocketowl-clamshell` (mode 0440, checked with `visudo -c`):

```
#<your uid> ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0
```

Risk accepted: any process running as your user can toggle lid sleep without a password. Nothing else is granted. Pocket Owl resets `disablesleep` to 0 on quit and on the next launch after a crash. Turning the option off removes the file (one more admin prompt).

</details>

## Credits

Pocket Owl started from four open-source Mac apps, cut down to the parts I use and reworked: window management from [Rectangle](https://github.com/rxhanson/Rectangle) (MIT), the memory monitor from [Stats](https://github.com/exelban/stats) (MIT), and Keep Awake, the disk card and clipboard history from [Vorssaint](https://github.com/vorssaint/vorssaint-utils) (GPL-3.0-or-later). Their licenses and notices are in [`NOTICE`](NOTICE).

## License

GPL-3.0-or-later. See [`LICENSE`](LICENSE). Provided as is, without warranty of any kind; use at your own risk.
