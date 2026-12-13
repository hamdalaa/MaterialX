#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
BUILD_OPTIONS=-DVERIFY OPTIMIZE=-Onone native/build.sh "$PWD/reports/Verify.app"
exec reports/Verify.app/Contents/MacOS/PixelFlightDeck
