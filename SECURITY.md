# Security

## Reporting

Report a vulnerability privately through GitHub's "Report a vulnerability"
(Security tab) on this repository. Please do not open a public issue for it.

## Design

- No networking code, updater, telemetry, URL scheme, XPC service or helper.
  `scripts/security-check.sh` (source) and `scripts/verify-build.sh` (bundle) enforce this.
- Hardened runtime, no entitlements, not sandboxed. Releases are signed with a
  Developer ID and notarized by Apple.
- Child processes run only through `Sources/OwlCore/Proc.swift`: four fixed tools at
  absolute paths, array arguments, no shell.
- Clipboard history is encrypted at rest with AES-GCM; the key is a generic password in
  the login Keychain. Files are 0600 in a 0700 folder.
- Permission needed: Accessibility (window management, paste, pointer nudge).

## Known limitations

**A pre-planted Keychain item.** The history key is found by its Keychain service and
account name. A process running as you *before the first launch* could create that item
with a key it knows. Pocket Owl replaces the key whenever no existing history proves it
(first launch, a key that cannot open the history, Clear History), but a process that
plants both the key and a history file sealed with it is not detected. Fixing this needs
the data-protection keychain with a team-signed access group, which means an entitlement
and a provisioning profile; Pocket Owl deliberately ships with neither. The gain would be
small: such a process can already read the clipboard directly, as you copy.

**"Keep going with the lid closed".** Enabling it installs
`/etc/sudoers.d/pocketowl-clamshell`, which lets your user run exactly
`/usr/bin/pmset disablesleep 1` and `... 0` without a password. It stays if the app is deleted; remove it
with `sudo rm /etc/sudoers.d/pocketowl-clamshell`.

**Same-user processes.** Like any app, Pocket Owl cannot protect against other software
running as your user: it can read the same files, defaults and pasteboard.
