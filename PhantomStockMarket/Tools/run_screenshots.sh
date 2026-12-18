#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Runs the PhantomStockMarket UI tests in an iPhone simulator and exports every
# screenshot as a PNG file. Used by GitHub Actions (needs macOS + Xcode).
#
# Usage (inside PhantomStockMarket/): bash Tools/run_screenshots.sh [output-directory]
#
# Code signing is switched off: the iOS Simulator does not require signed apps,
# and the GitHub runner has no Apple developer team to sign with.

set -euo pipefail

OUT_DIR="${1:-screenshots}"
RESULT_BUNDLE="build/Screenshots.xcresult"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Simulator picking and screenshot renaming are shared with PhantomSign (unchanged).
SHARED_TOOLS="$SCRIPT_DIR/../../Tools"

rm -rf "$RESULT_BUNDLE" "$OUT_DIR"
mkdir -p "$OUT_DIR" build

UDID="$(xcrun simctl list devices available --json | python3 "$SHARED_TOOLS/pick_simulator.py")"
echo "Using simulator: $UDID"

xcrun simctl boot "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" -b
# Clean status bar (fixed time, full battery) for tidy screenshots.
xcrun simctl status_bar "$UDID" override \
  --time "9:41" --dataNetwork wifi --wifiMode active --wifiBars 3 \
  --cellularMode active --cellularBars 4 --batteryState charged --batteryLevel 100 || true

set +e
xcodebuild test \
  -project PhantomStockMarket.xcodeproj \
  -scheme PhantomStockMarket \
  -destination "id=$UDID" \
  -derivedDataPath build/sim \
  -resultBundlePath "$RESULT_BUNDLE" \
  CODE_SIGNING_ALLOWED=NO \
  CODE_SIGNING_REQUIRED=NO \
  CODE_SIGN_IDENTITY=""
TEST_STATUS=$?
set -e

if [[ -d "$RESULT_BUNDLE" ]]; then
  xcrun xcresulttool export attachments --path "$RESULT_BUNDLE" --output-path "$OUT_DIR/raw"
  python3 "$SHARED_TOOLS/rename_screenshots.py" "$OUT_DIR/raw" "$OUT_DIR"
else
  echo "warning: no result bundle was produced" >&2
fi

echo "UI tests finished with status $TEST_STATUS"
exit "$TEST_STATUS"
