#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Signed, notarized release: build/PocketOwl-<version>.dmg (app, LICENSE, NOTICE), the matching
# PocketOwl-<version>-source.zip (GPL-3.0 section 6), and PocketOwl-<version>.sha256 covering both.
#
#   scripts/release.sh                  full release (needs the one-time setup below)
#   scripts/release.sh --skip-notarize  build and sign the DMG only, to check the pipeline
#
# One-time setup, done by you (nothing secret is stored in this repo):
#   1. A "Developer ID Application" certificate in your login keychain
#      (Xcode > Settings > Accounts > Manage Certificates > + > Developer ID Application).
#   2. xcrun notarytool store-credentials pocketowl-notary --apple-id <apple id> --team-id <team id>
#      (prompts for an app-specific password from account.apple.com; kept in your Keychain).
#
# Env: OWL_SIGN_IDENTITY (default: first "Developer ID Application:" identity),
#      OWL_NOTARY_PROFILE (default: pocketowl-notary).
# Network: only Apple's timestamp and notary services, only here. The app itself has none.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"
die() { echo "release: $*" >&2; exit 1; }

NOTARIZE=1
for arg in "$@"; do
    case "$arg" in
        --skip-notarize) NOTARIZE=0 ;;
        *) echo "usage: $0 [--skip-notarize]" >&2; exit 2 ;;
    esac
done

IDENTITY="${OWL_SIGN_IDENTITY:-$(security find-identity -v -p codesigning 2>/dev/null \
    | sed -n 's/^ *[0-9][0-9]*) \([0-9A-F]\{40\}\) "Developer ID Application:.*$/\1/p' | head -n 1 || true)}"
[ -n "$IDENTITY" ] && [ "$IDENTITY" != "-" ] || die "no Developer ID Application identity in the keychain (see setup above)"
PROFILE="${OWL_NOTARY_PROFILE:-pocketowl-notary}"

# Releases come from committed source only, so the DMG matches a commit.
git diff --quiet && git diff --cached --quiet || die "uncommitted changes: commit or stash first"
COMMIT="$(git rev-parse --short HEAD)"

LOG="$(mktemp "${TMPDIR:-/tmp}/pocketowl-check.XXXXXX")"
scripts/check.sh >"$LOG" 2>&1 || true
grep -q '^check: OK' "$LOG" || { tail -20 "$LOG"; die "scripts/check.sh failed (full log: $LOG)"; }
rm -f "$LOG"

OWL_SIGN_IDENTITY="$IDENTITY" OWL_RELEASE=1 scripts/build.sh
scripts/verify-build.sh >/dev/null || die "verify-build failed"
# Capture first: with pipefail, `grep -q` exiting early would SIGPIPE codesign and fail the pipeline.
SIGNATURE="$(codesign -dv --verbose=2 "build/Pocket Owl.app" 2>&1)"
if ! grep -q '^Authority=Developer ID Application' <<<"$SIGNATURE"; then
    [ "$NOTARIZE" = 0 ] || die "build/Pocket Owl.app is not signed with a Developer ID Application certificate"
    echo "warning: not a Developer ID signature; this DMG cannot be notarized" >&2
fi

VERSION="$(/usr/libexec/PlistBuddy -c 'Print CFBundleShortVersionString' Resources/Info.plist)"
[[ "$VERSION" =~ ^[0-9]+(\.[0-9]+){1,2}$ ]] || die "unexpected CFBundleShortVersionString: $VERSION"
DMG="build/PocketOwl-$VERSION.dmg"

STAGE="$(mktemp -d "${TMPDIR:-/tmp}/pocketowl-dmg.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
cp -R "build/Pocket Owl.app" "$STAGE/Pocket Owl.app"
ln -s /Applications "$STAGE/Applications"
cp LICENSE "$STAGE/LICENSE.txt"
cp NOTICE "$STAGE/NOTICE.txt"
SOURCE="build/PocketOwl-$VERSION-source.zip"
SUMS="build/PocketOwl-$VERSION.sha256"
rm -f "$DMG" "$DMG.sha256" "$SOURCE" "$SUMS"
# Corresponding source: exactly the committed tree the app was built from.
git archive --format=zip --prefix="PocketOwl-$VERSION/" -o "$SOURCE" HEAD
hdiutil create -quiet -volname "Pocket Owl $VERSION" -srcfolder "$STAGE" -fs HFS+ -format UDZO "$DMG"
codesign --force --timestamp --sign "$IDENTITY" "$DMG"

if [ "$NOTARIZE" = 1 ]; then
    RESULT="$STAGE/notary.plist"
    xcrun notarytool submit "$DMG" --keychain-profile "$PROFILE" --wait --output-format plist >"$RESULT" \
        || die "notarytool submit failed (check: xcrun notarytool history --keychain-profile $PROFILE)"
    STATUS="$(/usr/libexec/PlistBuddy -c 'Print status' "$RESULT" 2>/dev/null || echo unknown)"
    ID="$(/usr/libexec/PlistBuddy -c 'Print id' "$RESULT" 2>/dev/null || echo unknown)"
    [ "$STATUS" = Accepted ] || die "notarization $STATUS; details: xcrun notarytool log $ID --keychain-profile $PROFILE"
    xcrun stapler staple -q "$DMG"
    xcrun stapler validate -q "$DMG" || die "stapled ticket does not validate"
    spctl --assess --type open --context context:primary-signature "$DMG" || die "Gatekeeper rejects $DMG"
fi

(cd build && shasum -a 256 "$(basename "$DMG")" "$(basename "$SOURCE")" >"$(basename "$SUMS")")
echo "release: $DMG + $SOURCE ($COMMIT$( [ "$NOTARIZE" = 1 ] && echo ", notarized and stapled" || echo ", NOT notarized" ))"
cat "$SUMS"
