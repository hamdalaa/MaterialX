#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-$HOME/Applications/Pixel Flight Deck.app}"
bundle="$out/Contents"
res="$bundle/Resources"
if [[ -e "$out" ]]; then
  existing=$(plutil -extract CFBundleIdentifier raw -o - "$bundle/Info.plist" 2>/dev/null || true)
  if [[ "$existing" != "local.avo.desk" && "$existing" != "local.avo.testdesk" ]]; then
    echo "Destination already exists and is not Pixel Flight Deck." >&2
    exit 1
  fi
fi
mkdir -p "$bundle/MacOS" "$res/native" reports
swiftc ${BUILD_OPTIONS:-} -target arm64-apple-macos15 -swift-version 5 ${OPTIMIZE:--O} -whole-module-optimization native/*.swift -o reports/PixelFlightDeck
python3 native/assets.py "$res"
cp native/GoogleSansFlex.ttf web/assets/google-sans-flex-OFL.txt device.mjs live.mjs "$res/"
cp native/bridge.mjs "$res/native/"
cp native/Info.plist "$bundle/"
if [[ "${BUILD_OPTIONS:-}" == "-DVERIFY" ]]; then
  plutil -replace CFBundleIdentifier -string local.avo.testdesk "$bundle/Info.plist"
fi
install -m 755 reports/PixelFlightDeck "$bundle/MacOS/PixelFlightDeck"
codesign --force --sign - "$out"
codesign --verify --strict "$out"
