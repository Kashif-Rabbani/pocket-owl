# Pocket Owl manual smoke checklist

Run after `scripts/check.sh` is green, on `build/Pocket Owl.app` (or the installed copy in /Applications).
Tick each item. Any failure blocks the release.

1. **Launch.** Two menu-bar items appear (Pocket Owl icon, `RAM nn%`). No Dock icon. The Accessibility
   prompt appears once only. Launching a second copy exits at once and leaves one set of items.
2. **Keep Awake.** Click the 1h chip: countdown starts, toggle turns blue, +15m extends it, the
   menu-bar icon turns the chosen color. `pmset -g assertions` lists Pocket Owl. Click the chip again:
   the assertion is released and the icon returns to idle.
3. **Lid.** Enable lid mode: exactly one admin prompt. `sudo -l` shows only the two pmset commands.
   `pmset -g | grep SleepDisabled` flips between 1 and 0. Force-quit Pocket Owl while it is on, then
   relaunch: SleepDisabled is reset to 0.
4. **Automation.** Plug and unplug power with a 10 s grace period: the session follows. Start and
   stop the selected app: the session follows.
5. **RAM.** The label updates. The popup matches Activity Monitor within 5%. Kill a test
   `sleep 600` (graceful). A script that ignores SIGTERM shows the force-quit confirmation.
6. **Storage.** Popover > Storage: the card matches Finder Get Info. Scan runs; Cancel works.
   Trash one cache folder: it appears in the Trash and can be restored. "Copy prompt" pastes text
   that contains `~` paths only.
7. **Windows.** All 16 default shortcuts work. Drag-to-edge snap works. Esc cancels a drag.
   Record a new shortcut in Settings > Shortcuts.
8. **Clipboard.** ⇧⌘Space opens the panel. Copy text, an image, a link, a file and a color: each is
   listed with the right type. Enter pastes into the previous app. A copy from the Passwords app is
   not recorded. `strings ~/Library/Application\ Support/Pocket Owl/Clipboard/index.bin` shows no copied
   text. `ls -l` on that folder shows 0600 files. Pin, edit, delete, and delete all (with confirm).
9. **Network.** After 10 minutes of use, `lsof -i -n -P | grep -i pocketowl` is empty and
   `nettop -p <pid>` shows no flows.
10. **Quit.** Popover footer > Quit: `pmset -g assertions` no longer lists Pocket Owl, lid sleep is
    restored (`SleepDisabled 0`), and clipboard history written in the last seconds is still there
    after relaunch.

Also check Settings (popover footer > Settings): tabs General, Keep Awake, Clipboard, Shortcuts,
Snap Areas, Behavior, Window Settings. The window resizes to each tab. General shows launch at
login, Accessibility status (updates within 1 s of a change), version, and license notices.
