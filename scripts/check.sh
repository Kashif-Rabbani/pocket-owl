#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Full local gate: static checks, build, all tests, app bundle, bundle checks. Offline.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== security-check"
scripts/security-check.sh
scripts/security-check.sh --self-test >/dev/null
echo "== swift build"
swift build
echo "== swift test"
swift test
echo "== build app"
scripts/build.sh
echo "== verify-build"
scripts/verify-build.sh
echo "check: OK"
