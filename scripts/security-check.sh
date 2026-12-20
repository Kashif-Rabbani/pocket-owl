#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Pocket Owl static security gate (PLAN.md section 4.2). Exits 1 on any finding.
#
#   scripts/security-check.sh               scan the repo
#   scripts/security-check.sh --self-test   prove the gate fails on known-bad fixtures
#
# Env: OWL_ROOT (repo to scan, default: this script's repo),
#      OWL_UPSTREAM_RECTANGLE (upstream Rectangle checkout for the origin-header check,
#      default: ../Rectangle beside the repo; skipped with a note if absent).
#
# This file and verify-build.sh hold the banned patterns themselves, so they are not
# content-scanned. Everything else under Sources/ Tests/ scripts/ Resources/ and
# Package.swift is.

set -u

SCRIPT_PATH="$(cd "$(dirname "$0")" && pwd)/$(basename "$0")"
ROOT="${OWL_ROOT:-$(cd "$(dirname "$0")/.." && pwd)}"
UPSTREAM_RECTANGLE="${OWL_UPSTREAM_RECTANGLE:-$ROOT/../Rectangle}"

# ---------------------------------------------------------------- patterns

# Banned everywhere, comments included (PLAN 4.2). `system(` excludes `.system(`
# (SwiftUI Font.system); Darwin.system is unavailable in Swift anyway.
BANNED='URLSession|NSURLConnection|NSURLDownload|CFNetwork|import Network|NWConnection|NWListener|CFSocket|CFStream|NetService|MultipeerConnectivity|WKWebView|import WebKit|CloudKit|NSUbiquitous|NSXPCConnection|xpc_connection|SMJobBless|SMAppService\.(daemon|agent)|AuthorizationExecuteWithPrivileges|dlopen|dlsym|NSAppleScript|OSAScript|NSTask|posix_spawn|popen\(|(^|[^.[:alnum:]_])system\(|/bin/(sh|bash|zsh)|ScreenCaptureKit|CGWindowListCreateImage|Sparkle|SUUpdater|MQTT|NSLog\(|imageLiteralResourceName|NSUser(Unix|AppleScript|Automator)?Task|NSUserScriptTask|(^|[^[:alnum:]_])(execv|execve|execvp|execl|execlp|execle|fork|vfork)\(|NSClassFromString|NSSelectorFromString|@_silgen_name|CFBundleLoadExecutable|[Bb]undle(\([^)]*\))?\??\.load\(\)'

URL_PATTERN='https?://'
UPSTREAM_NAMES='vorssaint|rectangleapp|knollsoft|exelban|raycast'

# Allowed-in-one-place table (PLAN 4.2). Entries ending in / are directory prefixes.
ALLOW_PROCESS="Sources/OwlCore/Proc.swift"
ALLOW_SECITEM="Sources/OwlCore/KeychainKey.swift"
# Tests/KeepAwakeKitTests/: exact sudoers rule / install command string tests (PLAN 4.1).
# Tests/OwlCoreTests/ProcTests.swift: asserts the fixed tool paths.
ALLOW_ROOT_INSTALL="Sources/KeepAwakeKit/ClamshellSudoers.swift Sources/OwlCore/Proc.swift Tests/KeepAwakeKitTests/ Tests/OwlCoreTests/ProcTests.swift"
ALLOW_KILL="Sources/MemoryKit/ProcessTerminator.swift Sources/OwlCore/Proc.swift"
# WindowKit/Config/Config.swift: Rectangle's config import deletes the imported file
# inside Pocket Owl's own support dir after load/refusal. Tests/: temp-dir cleanup.
ALLOW_REMOVE="Sources/OwlCore/PrivateFiles.swift Sources/ClipboardKit/Engine/ClipboardStore.swift Sources/WindowKit/Config/Config.swift Tests/"
ALLOW_TAP_CREATE="Sources/WindowKit/Utilities/EventMonitor.swift"
# Rectangle (minus the dropped extras) posts no CGEvents, so WindowKit has no post sites.
ALLOW_POST="Sources/ClipboardKit/Engine/Paster.swift Sources/KeepAwakeKit/KeepAwakeManager.swift"
# Rectangle calls it from Utilities/AXExtension.swift; PLAN also names General/AccessibilityElement.swift.
ALLOW_AX_PRIVATE="Sources/CAXPrivate/ Sources/WindowKit/Utilities/AXExtension.swift Sources/WindowKit/General/AccessibilityElement.swift"
# KindDetector link fixtures need literal URLs. Tests are never shipped; verify-build checks the binary.
ALLOW_URL="Tests/ClipboardKitTests/ Tests/SnapshotTests/ReadmeShots.swift"
NO_PUBLIC_LOGS="Sources/ClipboardKit/ Sources/StorageKit/ Sources/MemoryKit/"

# ---------------------------------------------------------------- self-test

self_test() {
    local tmp fixture status=0 n=0
    tmp="$(mktemp -d "${TMPDIR:-/tmp}/pocketowl-gate-selftest.XXXXXX")" || return 1

    make_fixture() { # $1 = dir
        local d="$1"
        mkdir -p "$d/Sources/OwlCore" "$d/Sources/WindowKit/Foo" "$d/Sources/ClipboardKit/Engine" \
                 "$d/Sources/StorageKit" "$d/Sources/MemoryKit" "$d/Sources/KeepAwakeKit" "$d/Resources" \
                 "$d/upstream/Rectangle/Foo" "$d/Tests/ClipboardKitTests"
        printf '// swift-tools-version: 6.0\nimport PackageDescription\nlet package = Package(name: "Pocket Owl")\n' > "$d/Package.swift"
        cp "$ROOT/Resources/Info.plist" "$d/Resources/Info.plist"
        printf 'import Foundation\nlet p = Process()\n// /usr/bin/osascript tool path\n' > "$d/Sources/OwlCore/Proc.swift"
        # Comment-only URL / Process( / upstream name, and .system( must all pass.
        printf '// See https://example.com and Process( and vorssaint in a comment.\n/* http://example.org */\nimport SwiftUI\nlet f = Font.system(size: 12)\nlet i = ProcessInfo.processInfo\nlet t = ProcessTerminator()\nlet l = \"Top Processes\"\n' > "$d/Sources/OwlCore/Clean.swift"
        printf '// Ported from Rectangle (MIT, (c) Ryan Hanson). Modified for Pocket Owl.\nstruct Bar {}\n' > "$d/Sources/WindowKit/Foo/Bar.swift"
        printf 'struct Bar {}\n' > "$d/upstream/Rectangle/Foo/Bar.swift"
        printf 'let link = "https://example.com"\n' > "$d/Tests/ClipboardKitTests/KindFixtures.swift"
        printf '// SPDX-License-Identifier: GPL-3.0-or-later\n// Copyright (C) 2026 Vorssaint\n// Modified for Pocket Owl, 2026\nfinal class KeepAwakeManager {}\n' > "$d/Sources/KeepAwakeKit/KeepAwakeManager.swift"
    }

    run_gate() { # $1 = dir
        OWL_ROOT="$1" OWL_UPSTREAM_RECTANGLE="$1/upstream" /bin/bash "$SCRIPT_PATH" >"$1.log" 2>&1
    }

    expect() { # $1 = expected exit (0/1), $2 = name, $3 = mutation command run inside the fixture
        n=$((n + 1))
        fixture="$tmp/case$n"
        make_fixture "$fixture"
        (cd "$fixture" && eval "$3")
        run_gate "$fixture"
        local got=$?
        [ "$got" -ne 0 ] && got=1
        if [ "$got" -eq "$1" ]; then
            echo "ok   $2"
        else
            echo "BAD  $2 (expected exit $1, got $got)"
            sed 's/^/       /' "$fixture.log"
            status=1
        fi
    }

    expect 0 "clean fixture passes (comment URL, comment Process(, .system(, test URL allow-list)" ":"
    expect 1 "URLSession in a feature module" "printf 'let s = URLSession.shared\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "URLSession inside a comment" "printf '// URLSession\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "Process( outside Proc.swift" "printf 'let p = Process()\n' > Sources/StorageKit/Bad.swift"
    expect 1 "Foundation.Process( outside Proc.swift" "printf 'let p = Foundation.Process()\n' > Sources/StorageKit/Bad.swift"
    expect 1 "Process.run outside Proc.swift" "printf 'let p = try Process.run(u, arguments: [])\n' > Sources/StorageKit/Bad.swift"
    expect 1 "Process.init() outside Proc.swift" "printf 'let p = Process.init()\n' > Sources/StorageKit/Bad.swift"
    expect 1 "let p: Process = .init() outside Proc.swift" "printf 'let p: Process = .init()\n' > Sources/StorageKit/Bad.swift"
    expect 1 "Process () with a space outside Proc.swift" "printf 'let p = Foundation.Process ()\n' > Sources/StorageKit/Bad.swift"
    expect 1 "NSUserUnixTask" "printf 'let t = try NSUserUnixTask(url: u)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "execv( call" "printf 'execv(path, argv)\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "https:// literal in code" "printf 'let u = \"https://example.com\"\n' > Sources/ClipboardKit/Engine/Bad.swift"
    expect 1 "http:// literal in a plist" "plutil -insert Foo -string 'http://example.com' Resources/Info.plist"
    expect 1 "upstream name in code" "printf 'let id = \"com.knollsoft.Rectangle\"\n' > Sources/OwlCore/Bad.swift"
    expect 1 ".package( in Package.swift" "printf 'let d = [.package(url: \"x\", from: \"1.0.0\")]\n' >> Package.swift"
    expect 1 "Package.resolved present" "printf '{}' > Package.resolved"
    expect 1 "privacy: .public in ClipboardKit" "printf 'log.info(x, privacy: .public)\n' > Sources/ClipboardKit/Engine/Bad.swift"
    expect 1 "kill( outside ProcessTerminator" "printf 'kill(pid, SIGKILL)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "killpg( outside ProcessTerminator" "printf 'killpg(1, 9)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "removeItem( in StorageKit" "printf 'try FileManager.default.removeItem(at: u)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "unlink( in StorageKit" "printf 'unlink(path)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "Darwin.rmdir( in StorageKit" "printf '_ = Darwin.rmdir(path)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "unlinkat( in MemoryKit" "printf 'unlinkat(fd, p, 0)\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "removefile( in StorageKit" "printf 'removefile(p, nil, 0)\n' > Sources/StorageKit/Bad.swift"
    expect 1 "osascript outside ClamshellSudoers" "printf 'let t = \"osascript\"\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "SecItem outside KeychainKey" "printf 'SecItemDelete(q)\n' > Sources/ClipboardKit/Engine/Bad.swift"
    expect 1 "tapCreate outside EventMonitor" "printf 'CGEvent.tapCreate()\n' > Sources/WindowKit/Foo/Tap.swift"
    expect 1 "postToPid outside allowed sites" "printf 'e.postToPid(1)\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "_AXUIElementGetWindow outside allowed sites" "printf '_AXUIElementGetWindow(e, &id)\n' > Sources/MemoryKit/Bad.swift"
    expect 1 "NSClassFromString" "printf 'let c = NSClassFromString(n)\n' > Sources/OwlCore/Bad.swift"
    expect 1 "NSSelectorFromString" "printf 'let s = NSSelectorFromString(n)\n' > Sources/OwlCore/Bad.swift"
    expect 1 "@_silgen_name" "printf '@_silgen_name(\"f\") func f()\n' > Sources/OwlCore/Bad.swift"
    expect 1 "CFBundleLoadExecutable" "printf '_ = CFBundleLoadExecutable(b)\n' > Sources/OwlCore/Bad.swift"
    expect 1 "Bundle(path:).load()" "printf '_ = Bundle(path: p)?.load()\n' > Sources/OwlCore/Bad.swift"
    expect 1 "bundle.load() on a Bundle variable" "printf '_ = bundle.load()\n' > Sources/OwlCore/Bad.swift"
    expect 0 "unrelated .load() calls pass" "printf 'try store.load()\nview.loadView()\nlet b = Bundle.main.bundleURL\n' > Sources/OwlCore/Load.swift"
    expect 1 "dlopen" "printf 'dlopen(nil, 0)\n' > Sources/OwlCore/Bad.swift"
    expect 1 "/bin/sh" "printf 'let sh = \"/bin/sh\"\n' > Sources/OwlCore/Bad.swift"
    expect 1 "system( call" "printf 'system(\"ls\")\n' > Sources/OwlCore/Bad.swift"
    expect 1 "entitlements file" "printf '<plist/>' > Resources/PocketOwl.entitlements"
    expect 1 "xib file" "printf '<xib/>' > Sources/WindowKit/Foo/View.xib"
    expect 1 "CFBundleURLTypes in Info.plist" "plutil -insert CFBundleURLTypes -array Resources/Info.plist"
    expect 1 "NSAppleEventsUsageDescription in Info.plist" "plutil -insert NSAppleEventsUsageDescription -string x Resources/Info.plist"
    expect 1 "LSUIElement false" "plutil -replace LSUIElement -bool NO Resources/Info.plist"
    expect 1 "ported Rectangle file without origin line" "printf 'struct Bar {}\n' > Sources/WindowKit/Foo/Bar.swift"
    expect 1 "no upstream tree: WindowKit file without origin line" "rm -rf upstream; printf 'struct Bar {}\n' > Sources/WindowKit/Foo/Bar.swift"
    expect 0 "no upstream tree: new WindowFeature.swift without origin line" "rm -rf upstream; printf 'struct W {}\n' > Sources/WindowKit/WindowFeature.swift"
    expect 1 "ported vorssaint file without SPDX header" "printf 'final class KeepAwakeManager {}\n' > Sources/KeepAwakeKit/KeepAwakeManager.swift"

    rm -rf "$tmp"
    echo "self-test: $n cases, $([ $status -eq 0 ] && echo 'all as expected' || echo 'UNEXPECTED RESULTS')"
    return $status
}

if [ "${1:-}" = "--self-test" ]; then
    self_test
    exit $?
fi

# ---------------------------------------------------------------- scan

cd "$ROOT" || { echo "FAIL: cannot cd to $ROOT"; exit 1; }
fail=0
LIST="$(mktemp "${TMPDIR:-/tmp}/pocketowl-gate.XXXXXX")"
trap 'rm -f "$LIST"' EXIT

# NUL-separated list of text files to scan.
{
    for p in Sources Tests scripts Resources; do
        [ -d "$p" ] && find "$p" -type f ! -path 'scripts/security-check.sh' ! -path 'scripts/verify-build.sh' -print0
    done
    [ -f Package.swift ] && printf 'Package.swift\0'
} | xargs -0 grep -Il --null '' > "$LIST" 2>/dev/null

report() { # $1 = title, $2 = hits
    if [ -n "$2" ]; then
        echo "FAIL: $1"
        printf '%s\n' "$2" | sed 's/^/    /'
        fail=1
    fi
}

# scan PATTERN CASE_INSENSITIVE(0/1) SKIP_COMMENTS(0/1) -> "file:line: text"
scan() {
    [ -s "$LIST" ] || return 0
    PAT="$1" CI="$2" SKIP="$3" xargs -0 awk '
        BEGIN { pat = ENVIRON["PAT"]; ci = ENVIRON["CI"] + 0; skip = ENVIRON["SKIP"] + 0
                dtd = "<!DOCTYPE plist PUBLIC \"-//Apple//DTD PLIST 1.0//EN\" \"http://www.apple.com/DTDs/PropertyList-1.0.dtd\">" }
        {
            line = $0
            if (skip) {
                t = line; sub(/^[ \t]+/, "", t)
                if (FILENAME ~ /\.sh$/ && substr(t, 1, 1) == "#") next
                if (FILENAME ~ /\.(swift|h|c|m|mm|modulemap)$/ && t ~ /^(\/\/|\/\*|\*)/) next
                if (FILENAME ~ /\.plist$/ && (t ~ /^<!--/ || t == dtd)) next
            }
            s = ci ? tolower(line) : line
            if (s ~ pat) print FILENAME ":" FNR ": " line
        }' < "$LIST"
}

# Drops hits whose file is in the allow list (exact file, or prefix for entries ending in /).
drop_allowed() {
    ALLOW="$*" awk '
        BEGIN { n = split(ENVIRON["ALLOW"], a, " ") }
        {
            for (i = 1; i <= n; i++) {
                if (substr(a[i], length(a[i])) == "/") { if (index($0, a[i]) == 1) next }
                else if (index($0, a[i] ":") == 1) next
            }
            print
        }'
}

keep_only() { # keep hits under the given prefixes
    ONLY="$*" awk 'BEGIN { n = split(ENVIRON["ONLY"], a, " ") } { for (i = 1; i <= n; i++) if (index($0, a[i]) == 1) { print; next } }'
}

report "banned API or pattern" "$(scan "$BANNED" 0 0)"
report "http(s) URL on a non-comment line" "$(scan "$URL_PATTERN" 0 1 | drop_allowed $ALLOW_URL)"
report "upstream project name on a non-comment line" "$(scan "$UPSTREAM_NAMES" 1 1)"
# Any construction or type use of Foundation.Process: Process(, Process (, Process.init,
# Process.self, and type positions (: Process, = Process, <Process, as/is Process).
PROCESS_PATTERN='(^|[^[:alnum:]_])Process[[:space:]]*(\(|\.init|\.self|\.run|\.launchedProcess)|([:=<,]|[^[:alnum:]_](as[?!]?|is))[[:space:]]*(Foundation\.)?Process([^[:alnum:]_]|$)'
report "Process use outside $ALLOW_PROCESS" "$(scan "$PROCESS_PATTERN" 0 1 | drop_allowed $ALLOW_PROCESS)"
report "SecItem outside $ALLOW_SECITEM" "$(scan 'SecItem' 0 0 | drop_allowed $ALLOW_SECITEM)"
report "osascript/sudoers/visudo/administrator privileges outside ClamshellSudoers" \
    "$(scan 'osascript|sudoers|visudo|administrator privileges' 0 0 | drop_allowed $ALLOW_ROOT_INSTALL)"
report "kill(/killpg( outside $ALLOW_KILL" "$(scan '(^|[^[:alnum:]_])kill(pg)?\(' 0 0 | drop_allowed $ALLOW_KILL)"
report "removeItem( outside allowed files" "$(scan 'removeItem\(' 0 0 | drop_allowed $ALLOW_REMOVE)"
# Raw POSIX/libc deletion calls get the same gate as removeItem( (threat #10).
report "unlink/unlinkat/rmdir/removefile outside allowed files" \
    "$(scan '(^|[^[:alnum:]_])(unlink|unlinkat|rmdir|removefile)\(' 0 0 | drop_allowed $ALLOW_REMOVE)"
report "tapCreate outside $ALLOW_TAP_CREATE" "$(scan 'tapCreate' 0 0 | drop_allowed $ALLOW_TAP_CREATE)"
report "CGEvent post outside allowed sites" "$(scan 'postToPid|\.post\(tap:' 0 0 | drop_allowed $ALLOW_POST)"
report "_AXUIElementGetWindow outside allowed sites" "$(scan '_AXUIElementGetWindow' 0 0 | drop_allowed $ALLOW_AX_PRIVATE)"
report "privacy: .public in ClipboardKit/StorageKit/MemoryKit" "$(scan 'privacy: *\.public' 0 0 | keep_only $NO_PUBLIC_LOGS)"

# ---------------------------------------------------------------- structure

[ -f Package.swift ] && report ".package( in Package.swift (no dependencies allowed)" "$(grep -n '\.package(' Package.swift)"

prune=( -path ./.build -prune -o -path ./build -prune -o -path ./.git -prune -o )
report "Package.resolved present" "$(find . "${prune[@]}" -name Package.resolved -print)"
report "forbidden file type (entitlements, binaries, frameworks, xib/storyboard, localization)" \
    "$(find . "${prune[@]}" \( -name '*.entitlements' -o -name '*.a' -o -name '*.dylib' -o -name '*.framework' \
        -o -name '*.xcframework' -o -name '*.xib' -o -name '*.storyboard' -o -name '*.xcstrings' -o -name '*.lproj' \) -print)"

PLIST=Resources/Info.plist
if [ ! -f "$PLIST" ]; then
    report "Info.plist" "missing $PLIST"
else
    for key in CFBundleURLTypes NSAppTransportSecurity SMPrivilegedExecutables NSAppleEventsUsageDescription \
               NSAppleScriptEnabled OSAScriptingDefinition NSCameraUsageDescription NSMicrophoneUsageDescription \
               NSScreenCaptureUsageDescription NSServices; do
        plutil -extract "$key" raw -o - "$PLIST" >/dev/null 2>&1 && report "forbidden Info.plist key" "$key"
    done
    [ "$(plutil -extract LSUIElement raw -o - "$PLIST" 2>/dev/null)" = "true" ] || report "Info.plist" "LSUIElement must be true"
    [ "$(plutil -extract CFBundleIdentifier raw -o - "$PLIST" 2>/dev/null)" = "io.github.kashif-rabbani.PocketOwl" ] || report "Info.plist" "CFBundleIdentifier must be io.github.kashif-rabbani.PocketOwl"
fi

# ---------------------------------------------------------------- origin / license headers

missing=""
need() { # file, required fixed strings...
    local f="$1"; shift
    [ -f "$f" ] || return 0
    for s in "$@"; do
        grep -qF -- "$s" "$f" || missing="$missing$f: missing \"$s\""$'\n'
    done
}

for f in KeepAwakeManager KeepAwakeAutomation ClamshellSudoers LidState Battery; do
    need "Sources/KeepAwakeKit/$f.swift" "SPDX-License-Identifier: GPL-3.0-or-later" "Copyright (C) 2026 Vorssaint" "Modified for Pocket Owl"
done
need Sources/StorageKit/DiskCapacity.swift "Derived from vorssaint-utils (GPL-3.0-or-later)"
need Sources/MemoryKit/MemoryMath.swift "Derived from Stats (MIT, (c) Serhiy Mytrovtsiy)"

RECT_ORIGIN="Ported from Rectangle (MIT, (c) Ryan Hanson)"
if [ -d "$UPSTREAM_RECTANGLE/Rectangle" ]; then
    while IFS= read -r -d '' f; do
        rel="${f#Sources/WindowKit/}"
        [ -f "$UPSTREAM_RECTANGLE/Rectangle/$rel" ] && need "$f" "$RECT_ORIGIN"
    done < <([ -d Sources/WindowKit ] && find Sources/WindowKit -type f -name '*.swift' -print0)
    while IFS= read -r -d '' f; do
        [ -f "$UPSTREAM_RECTANGLE/RectangleTests/$(basename "$f")" ] && need "$f" "$RECT_ORIGIN"
    done < <([ -d Tests/WindowKitTests ] && find Tests/WindowKitTests -type f -name '*.swift' -print0)
else
    # Fail closed without the upstream tree: every WindowKit source needs the origin line
    # except the files PLAN section 2 lists as new for Pocket Owl.
    echo "note: $UPSTREAM_RECTANGLE not found; requiring the Rectangle origin line on all WindowKit sources except new files"
    while IFS= read -r -d '' f; do
        case "${f#Sources/WindowKit/}" in
            WindowFeature.swift|MASCompat.swift|WKLog.swift|NSImage+WK.swift) ;;
            *) need "$f" "$RECT_ORIGIN" ;;
        esac
    done < <([ -d Sources/WindowKit ] && find Sources/WindowKit -type f -name '*.swift' -print0)
fi
report "origin/SPDX header missing on ported file" "${missing%$'\n'}"

if [ "$fail" -ne 0 ]; then
    echo "security-check: FAILED"
    exit 1
fi
echo "security-check: OK"
