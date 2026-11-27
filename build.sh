#!/bin/bash
# Builds the two Swift helpers into OUT (default ./build):
#   OUT/lid-dim         screen brightness follows the lid angle
#   OUT/WiFiScan.app    lists nearby Wi-Fi names (needs Location permission)
# Needs swiftc (Xcode Command Line Tools: xcode-select --install).
set -euo pipefail
cd "$(dirname "$0")"
OUT=${1:-build}
mkdir -p "$OUT"

swiftc -O -o "$OUT/lid-dim" src/lid-dim/main.swift -framework IOKit -framework CoreGraphics
codesign --force --sign - "$OUT/lid-dim"

APP="$OUT/WiFiScan.app"
mkdir -p "$APP/Contents/MacOS"
cp src/wifi-scan/Info.plist "$APP/Contents/Info.plist"
swiftc -O -o "$APP/Contents/MacOS/WiFiScan" src/wifi-scan/main.swift \
  -framework Cocoa -framework CoreLocation -framework CoreWLAN
codesign --force --sign - "$APP"
# Register the app with LaunchServices so `open` finds it right away.
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$APP" 2>/dev/null || true

echo "built $OUT/lid-dim and $APP"
