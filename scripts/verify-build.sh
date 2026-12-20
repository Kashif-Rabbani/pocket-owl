#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Bundle gate (PLAN.md section 4.3) for build/Pocket Owl.app (or the path given). Exits 1 on any finding.
set -u

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
APP="${1:-$ROOT/build/Pocket Owl.app}"
BIN="$APP/Contents/MacOS/PocketOwl"
fail=0
bad() { echo "FAIL: $*"; fail=1; }

[ -d "$APP" ] || { echo "FAIL: $APP not found (run scripts/build.sh)"; exit 1; }
[ -f "$BIN" ] || { echo "FAIL: $BIN missing"; exit 1; }

codesign --verify --strict --deep "$APP" 2>&1 || bad "codesign --verify --strict --deep"

info="$(codesign -dv --verbose=4 "$APP" 2>&1)"
grep -q '^Identifier=io\.github\.kashif-rabbani\.PocketOwl$' <<<"$info" || bad "signing identifier is not io.github.kashif-rabbani.PocketOwl"
grep -Eq '^CodeDirectory .*flags=0x[0-9a-f]+\([^)]*runtime[^)]*\)' <<<"$info" || bad "hardened runtime flag missing"

ents="$(codesign -d --entitlements - --xml "$APP" 2>/dev/null)"
grep -q '<key>' <<<"$ents" && bad "entitlements present: $ents"

echo "--- otool -L"
libs="$(otool -L "$BIN")"
echo "$libs"
grep -Eq 'Network|CFNetwork|WebKit|JavaScriptCore|MultipeerConnectivity|CloudKit|ScreenCaptureKit|Sparkle' <<<"$(tail -n +2 <<<"$libs")" \
    && bad "links a forbidden framework"

undef="$(nm -u "$BIN" 2>/dev/null)"
hits="$(grep -E '^(_OBJC_CLASS_\$_NSURLSession|_nw_|_CFSocket|_getaddrinfo$|_socket$|_connect$)' <<<"$undef")"
[ -n "$hits" ] && bad "networking symbols imported: $hits"

hits="$(strings -a "$BIN" | grep -E 'https?://')"
[ -n "$hits" ] && bad "URL strings in binary: $hits"

# Bundle contents: only these paths.
extra="$(cd "$APP/Contents" && find . -mindepth 1 \
    ! -path ./Info.plist ! -path ./PkgInfo ! -path ./MacOS ! -path ./MacOS/PocketOwl \
    ! -path ./Resources ! -path ./Resources/Assets.car \
    ! -path ./_CodeSignature ! -path './_CodeSignature/*')"
[ -n "$extra" ] && bad "unexpected bundle contents: $extra"
[ -e "$APP/Contents/MacOS/PocketOwl" ] || bad "missing executable"

if [ "$fail" -ne 0 ]; then
    echo "verify-build: FAILED"
    exit 1
fi
echo "verify-build: OK"
