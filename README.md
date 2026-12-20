# Pocket Owl

A personal macOS menu-bar app: Keep Awake, RAM monitor with process quit,
disk card and storage analyzer, window management, and clipboard history.
macOS 14+, Apple silicon. GPL-3.0 (see `LICENSE` and `NOTICE`).

## Build

    scripts/build.sh              # -> build/Pocket Owl.app (offline, no dependencies)
    scripts/build.sh --install    # also copies to /Applications
    scripts/check.sh              # security gate + build + all tests + bundle gate

Signing: `OWL_SIGN_IDENTITY` if set (`-` = ad-hoc), else the first valid
"Apple Development:" identity in your keychain, else ad-hoc. Ad-hoc builds lose
their Accessibility and Keychain grants on every rebuild. The app is signed with
the hardened runtime and no entitlements.

## Release

    scripts/release.sh                  # -> build/PocketOwl-<version>.dmg, -source.zip and .sha256, notarized
    scripts/release.sh --skip-notarize  # sign only, to check the pipeline

Runs from a clean tree only, after `scripts/check.sh` passes. One-time setup
(nothing secret goes in the repo):

1. Create a "Developer ID Application" certificate (Xcode > Settings > Accounts >
   Manage Certificates > + > Developer ID Application). Only the account holder can.
2. `xcrun notarytool store-credentials pocketowl-notary --apple-id <apple id> --team-id <team id>`
   with an app-specific password from account.apple.com. It is kept in your Keychain.

The release is signed with a secure timestamp and uploaded to Apple's notary
service; those are the only network calls, and only at release time. Publish the
DMG, the source zip and the `.sha256` together: the GPL requires the source to go
wherever the app goes. Bump `CFBundleShortVersionString` and
`CFBundleVersion` in `Resources/Info.plist` first.

Switching an installed copy from the Apple Development build to the Developer ID
build changes its signature: macOS asks again for Accessibility, and the Keychain
asks once whether Pocket Owl may read its clipboard key (choose Always Allow).

## Security

- No networking code, updater, telemetry, URL scheme, XPC, or helper. Enforced by
  `scripts/security-check.sh` (source) and `scripts/verify-build.sh` (bundle).
- Child processes only through `Sources/OwlCore/Proc.swift`: four fixed tools
  (`top`, `pmset`, `sudo`, `osascript`) at absolute paths, array argv, no shell.
- Clipboard history is encrypted at rest (AES-GCM, key in the login Keychain,
  this device only); files are 0600 in a 0700 folder.
- Permissions: Accessibility (window management, paste, pointer nudge). Nothing else.

### "Keep going with the lid closed"

This is the one root action. Enabling it asks once for an administrator password
and installs `/etc/sudoers.d/pocketowl-clamshell` (mode 0440, checked with `visudo -c`):

    #<your uid> ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0

Risk accepted: any process running as your user can toggle lid sleep without a
password. Nothing else is granted. Pocket Owl resets `disablesleep` to 0 on quit and on
the next launch after a crash. Disabling the option removes the file (one more
admin prompt).
