#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$ROOT/Resources/Info.plist")
APP="$ROOT/dist/DrunkDeer Control.app"
if [ ! -d "$APP" ]; then
    echo "error: $APP not found — run scripts/build-app.sh first" >&2
    exit 1
fi

OUT="$ROOT/dist"
ZIP="$OUT/DrunkDeerControl-forMacOS-v${VERSION}.zip"
DMG="$OUT/DrunkDeerControl-forMacOS-v${VERSION}.dmg"
STAGE="$OUT/dmg-stage"

rm -rf "$STAGE" "$ZIP" "$DMG"
mkdir -p "$STAGE"
ditto "$APP" "$STAGE/DrunkDeer Control.app"
ln -s /Applications "$STAGE/Applications"
hdiutil create -volname "DrunkDeer Control v${VERSION}" -srcfolder "$STAGE" -ov -format UDZO "$DMG" >/dev/null
rm -rf "$STAGE"
ditto -c -k --keepParent "$APP" "$ZIP"

echo "$DMG"
echo "$ZIP"
