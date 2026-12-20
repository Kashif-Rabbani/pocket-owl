#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds build/Pocket Owl.app offline: swift build -> stage bundle -> actool -> codesign.
#
#   scripts/build.sh             build and sign build/Pocket Owl.app
#   scripts/build.sh --install   also copy it to /Applications
#
# Signing identity: $OWL_SIGN_IDENTITY if set ("-" = ad-hoc), else the first valid
# "Apple Development:" identity in the keychain, else ad-hoc. Hardened runtime, no entitlements.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

INSTALL=0
for arg in "$@"; do
    case "$arg" in
        --install) INSTALL=1 ;;
        *) echo "usage: $0 [--install]" >&2; exit 2 ;;
    esac
done

swift build -c release --arch arm64
BIN_DIR="$(swift build -c release --arch arm64 --show-bin-path)"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/pocketowl-build.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Pocket Owl.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/PocketOwl" "$APP/Contents/MacOS/PocketOwl"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -d Resources/Assets.xcassets ]; then
    xcrun actool Resources/Assets.xcassets --compile "$APP/Contents/Resources" \
        --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon \
        --output-partial-info-plist "$STAGE/assets-partial.plist" >/dev/null
    # The icon is served from Assets.car via CFBundleIconName; the extra .icns copy is not shipped.
    rm -f "$APP/Contents/Resources/AppIcon.icns"
fi

if [ -n "${OWL_SIGN_IDENTITY:-}" ]; then
    IDENTITY="$OWL_SIGN_IDENTITY"
else
    IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null \
        | sed -n 's/^ *[0-9][0-9]*) \([0-9A-F]\{40\}\) "Apple Development:.*$/\1/p' | head -n 1 || true)"
    IDENTITY="${IDENTITY:--}"
fi
if [ "$IDENTITY" = "-" ]; then
    echo "warning: ad-hoc signing; Accessibility and Keychain grants reset on every rebuild." >&2
fi

# Notarization needs a secure timestamp (asks Apple's timestamp server); local builds stay offline.
TIMESTAMP="--timestamp=none"
[ "${OWL_RELEASE:-0}" = 1 ] && TIMESTAMP="--timestamp"
codesign --force --options runtime "$TIMESTAMP" --identifier io.github.kashif-rabbani.PocketOwl --sign "$IDENTITY" "$APP"

mkdir -p build
rm -rf "build/Pocket Owl.app"
mv "$APP" "build/Pocket Owl.app"
echo "built build/Pocket Owl.app"

if [ "$INSTALL" -eq 1 ]; then
    rm -rf "/Applications/Pocket Owl.app"
    cp -R "build/Pocket Owl.app" "/Applications/Pocket Owl.app"
    echo "installed /Applications/Pocket Owl.app"
fi
