# Nook

A personal macOS menu-bar app: Keep Awake, RAM monitor with process quit,
disk card and storage analyzer, window management, and clipboard history.
macOS 14+, Apple silicon. GPL-3.0 (see `LICENSE` and `NOTICE`).

## Build

    scripts/build.sh              # -> build/Nook.app (offline, no dependencies)
    scripts/build.sh --install    # also copies to /Applications
    scripts/check.sh              # security gate + build + all tests + bundle gate

Signing: `NOOK_SIGN_IDENTITY` if set (`-` = ad-hoc), else the first valid
"Apple Development:" identity in your keychain, else ad-hoc. Ad-hoc builds lose
their Accessibility and Keychain grants on every rebuild. The app is signed with
the hardened runtime and no entitlements.

## Security

- No networking code, updater, telemetry, URL scheme, XPC, or helper. Enforced by
  `scripts/security-check.sh` (source) and `scripts/verify-build.sh` (bundle).
- Child processes only through `Sources/NookCore/Proc.swift`: four fixed tools
  (`top`, `pmset`, `sudo`, `osascript`) at absolute paths, array argv, no shell.
- Clipboard history is encrypted at rest (AES-GCM, key in the login Keychain,
  this device only); files are 0600 in a 0700 folder.
- Permissions: Accessibility (window management, paste, pointer nudge). Nothing else.

### "Keep going with the lid closed"

This is the one root action. Enabling it asks once for an administrator password
and installs `/etc/sudoers.d/nook-clamshell` (mode 0440, checked with `visudo -c`):

    #<your uid> ALL=(root) NOPASSWD: /usr/bin/pmset disablesleep 1, /usr/bin/pmset disablesleep 0

Risk accepted: any process running as your user can toggle lid sleep without a
password. Nothing else is granted. Nook resets `disablesleep` to 0 on quit and on
the next launch after a crash. Disabling the option removes the file (one more
admin prompt).
