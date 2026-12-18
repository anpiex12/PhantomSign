#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-2.0-or-later
#
# Packages a compiled PhantomStockMarket.app into an unsigned IPA.
# An IPA is a ZIP file containing Payload/PhantomStockMarket.app.
#
# Usage: bash Tools/package_ipa.sh <path/to/PhantomStockMarket.app> <output-directory>

set -euo pipefail

APP_PATH="${1:?usage: package_ipa.sh <app-path> <output-dir>}"
OUT_DIR="${2:?usage: package_ipa.sh <app-path> <output-dir>}"
IPA_NAME="PhantomStockMarket-unsigned.ipa"

if [[ ! -d "$APP_PATH" ]]; then
  echo "error: app bundle not found at $APP_PATH" >&2
  exit 1
fi
if [[ ! -f "$APP_PATH/Info.plist" ]]; then
  echo "error: $APP_PATH has no Info.plist; build output looks incomplete" >&2
  exit 1
fi

# Show what is being packaged and make sure it is really unsigned
# (ESign signs it with the user's own certificate).
PLIST="$APP_PATH/Info.plist"
for KEY in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion MinimumOSVersion; do
  echo "$KEY: $(/usr/libexec/PlistBuddy -c "Print :$KEY" "$PLIST" 2>/dev/null || echo '?')"
done
if [[ -f "$APP_PATH/embedded.mobileprovision" ]]; then
  echo "error: the app contains a provisioning profile; the IPA must be unsigned" >&2
  exit 1
fi
if [[ -d "$APP_PATH/Frameworks" ]]; then
  echo "note: embedded frameworks: $(ls "$APP_PATH/Frameworks" | tr '\n' ' ')"
fi

WORK_DIR="$(mktemp -d)"
trap 'rm -rf "$WORK_DIR"' EXIT

mkdir -p "$WORK_DIR/Payload" "$OUT_DIR"
cp -R "$APP_PATH" "$WORK_DIR/Payload/"

OUT_ABS="$(cd "$OUT_DIR" && pwd)"
rm -f "$OUT_ABS/$IPA_NAME" "$OUT_ABS/$IPA_NAME.sha256"

# -y keeps symbolic links, -X leaves out extra file attributes.
(cd "$WORK_DIR" && zip -qry -X "$OUT_ABS/$IPA_NAME" Payload)
(cd "$OUT_ABS" && shasum -a 256 "$IPA_NAME" > "$IPA_NAME.sha256")

echo "Created $OUT_ABS/$IPA_NAME ($(du -h "$OUT_ABS/$IPA_NAME" | cut -f1))"
echo "SHA-256: $(cut -d ' ' -f1 "$OUT_ABS/$IPA_NAME.sha256")"

# Self-check: the IPA must contain exactly one app with the expected bundle ID.
LISTING="$(unzip -l "$OUT_ABS/$IPA_NAME")"
echo "$LISTING" | grep -q "Payload/PhantomStockMarket.app/Info.plist" || { echo "error: IPA has no Payload/PhantomStockMarket.app/Info.plist" >&2; exit 1; }
echo "$LISTING" | grep -q "Payload/PhantomStockMarket.app/PhantomStockMarket$" || { echo "error: IPA has no app executable" >&2; exit 1; }
CHECK_DIR="$(mktemp -d)"
unzip -q "$OUT_ABS/$IPA_NAME" "Payload/PhantomStockMarket.app/Info.plist" -d "$CHECK_DIR"
BUNDLE_ID="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$CHECK_DIR/Payload/PhantomStockMarket.app/Info.plist")"
rm -rf "$CHECK_DIR"
if [[ "$BUNDLE_ID" != "app.phantomstockmarket.ios" ]]; then
  echo "error: unexpected bundle ID $BUNDLE_ID" >&2
  exit 1
fi
echo "IPA check passed: Payload/PhantomStockMarket.app, bundle ID $BUNDLE_ID"
