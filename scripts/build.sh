#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Builds build/Nook.app offline: swift build -> stage bundle -> actool -> codesign.
#
#   scripts/build.sh             build and sign build/Nook.app
#   scripts/build.sh --install   also copy it to /Applications
#
# Signing identity: $NOOK_SIGN_IDENTITY if set ("-" = ad-hoc), else the first valid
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

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/nook-build.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
APP="$STAGE/Nook.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/Nook" "$APP/Contents/MacOS/Nook"
cp Resources/Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"

if [ -d Resources/Assets.xcassets ]; then
    xcrun actool Resources/Assets.xcassets --compile "$APP/Contents/Resources" \
        --platform macosx --minimum-deployment-target 14.0 --app-icon AppIcon \
        --output-partial-info-plist "$STAGE/assets-partial.plist" >/dev/null
    # The icon is served from Assets.car via CFBundleIconName; the extra .icns copy is not shipped.
    rm -f "$APP/Contents/Resources/AppIcon.icns"
fi

if [ -n "${NOOK_SIGN_IDENTITY:-}" ]; then
    IDENTITY="$NOOK_SIGN_IDENTITY"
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
[ "${NOOK_RELEASE:-0}" = 1 ] && TIMESTAMP="--timestamp"
codesign --force --options runtime "$TIMESTAMP" --identifier app.nook.Nook --sign "$IDENTITY" "$APP"

mkdir -p build
rm -rf build/Nook.app
mv "$APP" build/Nook.app
echo "built build/Nook.app"

if [ "$INSTALL" -eq 1 ]; then
    rm -rf /Applications/Nook.app
    cp -R build/Nook.app /Applications/Nook.app
    echo "installed /Applications/Nook.app"
fi
