#!/bin/sh
# Tests the package, builds it in release mode and installs ~/Applications/Lanyard.app.
set -e
cd "$(dirname "$0")/.."

swift test --quiet
swift build -c release --arch arm64
BIN="$(swift build -c release --arch arm64 --show-bin-path)/Lanyard"

APP="$HOME/Applications/Lanyard.app"
pkill -x Lanyard 2>/dev/null || true
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Lanyard"
cp Support/Info.plist "$APP/Contents/Info.plist"
cp -R Support/Fonts "$APP/Contents/Resources/"
cp Support/AppIcon.icns "$APP/Contents/Resources/"
cp scripts/commit-guard.sh "$APP/Contents/Resources/"  # the guard Settings turns on when none is configured
codesign --force -s - "$APP"

# Renders once from the bundle; fails when the bundled fonts don't register.
"$APP/Contents/MacOS/Lanyard" --snapshot "${TMPDIR:-/tmp}/lanyard-snapshot"
echo "Built $APP"
