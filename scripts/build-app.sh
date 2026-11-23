#!/usr/bin/env bash
# Builds ferry.app into ./build. Usage: scripts/build-app.sh [--open]
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release

APP="build/ferry.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
# The SwiftPM product is called Ferry; the app and its process are lowercase.
cp "$(swift build -c release --show-bin-path)/Ferry" "$APP/Contents/MacOS/ferry"
cp Resources/Info.plist "$APP/Contents/Info.plist"
cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
codesign --force --sign - "$APP" >/dev/null

echo "Built $APP"

if [[ "${1:-}" == "--open" ]]; then
    pkill -x ferry 2>/dev/null && sleep 1 || true
    open "$APP"
fi
