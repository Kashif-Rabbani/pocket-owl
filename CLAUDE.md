# Pocket Owl: notes for Claude

Personal macOS menu-bar app (Swift 6, zero dependencies, macOS 14+, Apple silicon), built by cutting four
open-source apps down to the features the owner uses: Keep Awake (with closed-lid mode), RAM % in the menu
bar and a RAM popup with quit, disk card and Storage Analyzer, Rectangle-style window layouts (16
shortcuts), and clipboard history on ⇧⌘Space. Hidden Bar was dropped on purpose (on macOS 27 it only
works through a private exam-mode API that breaks the clock, Notification Center and the mic/camera
indicator). Repo: github.com/Kashif-Rabbani/pocket-owl (private).

## Hard rules

- No networking, telemetry, updater, URL scheme, XPC or helper. Nothing leaves the Mac.
  `scripts/security-check.sh` enforces this and also bans upstream names in sources.
- Child processes only through `Sources/OwlCore/Proc.swift` (fixed tools, absolute paths, no shell).
- Hardened runtime, no entitlements. Never hardcode the signing identity or team ID.
- Never commit secrets, certificates or `.p12` files. Credentials stay in the Keychain. Never ask for or
  type the owner's passwords; the owner runs credential prompts.
- Clipboard data is personal: never put real history in screenshots, logs (`privacy: .private`) or the repo.
  README images of the clipboard come from demo data (`Tests/SnapshotTests/ReadmeShots.swift`).
- Deletions go to the Trash. Ask before anything irreversible or outward-facing (making the repo public,
  publishing).
- Models: Opus only. Do not use Fable unless the owner asks.
- Commits end with `Co-Authored-By: Claude Opus 5.5 <noreply@anthropic.com>`.

## Commands

```sh
scripts/check.sh                 # must print "check: OK": security scan, build, all tests, bundle check
swift test --filter testName     # one test by name (the Class.method form runs nothing)
scripts/build.sh --install       # build and copy to /Applications/Pocket Owl.app
osascript -e 'tell application id "io.github.kashif-rabbani.PocketOwl" to quit'   # before reinstalling
open "/Applications/Pocket Owl.app"
SNAP_DIR=<dir> swift test --filter ReadmeShots   # demo-data clipboard images for the README
OWL_NOTARY_PROFILE=nook-notary scripts/release.sh  # clean tree only; notarized DMG, source zip, .sha256
```

Release: bump `CFBundleShortVersionString` and `CFBundleVersion` in `Resources/Info.plist`, update the
version in README (badge, install steps), commit, run the release script, tag `vX.Y.Z`, push, then
`gh release create` with the DMG, source zip and `.sha256` (the GPL requires the source alongside).
The notary profile name is `nook-notary` (kept from the app's old name).

## Layout

Targets: `OwlCore` (settings store, permissions, logging, Keychain, private files), `KeepAwakeKit`,
`MemoryKit`, `StorageKit`, `WindowKit` (from Rectangle), `ClipboardKit`, executable `PocketOwl`
(app delegate, status item, popover, Settings window). Bundle ID `io.github.kashif-rabbani.PocketOwl`.

- Settings UI uses shared cards in `Sources/OwlCore/SettingsUI.swift` (`SettingsPage`, `SettingsCard`,
  `SettingsRow`, `SettingsToggle`, `SettingsMenu`). Panes are listed in `SettingsPaneID` (group, keywords
  for the sidebar search).
- Clipboard panel: `PanelModel` (selection, multi-select via `marked`, `perform(ClipAction)`, `handleKey`),
  `PanelView`, actions in `ActionsMenu.swift`. `Paster` writes a self-write marker so the monitor skips
  its own writes, and moves used entries to the top.
- Offscreen snapshot renders draw the Settings sidebar and popover wrongly; use real screenshots for those.

## Owner preferences

- Short, plain answers. Professional, Vorssaint-like UI; don't make rows big.
- Run `/code-review` then fix when asked; mention only important findings.
