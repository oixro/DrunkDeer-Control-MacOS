#!/bin/bash
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

swift build -c release --product DrunkDeerControl
BIN="$ROOT/.build/release/DrunkDeerControl"
if [ ! -x "$BIN" ]; then
    echo "error: release binary not found at $BIN" >&2
    exit 1
fi

APP="$ROOT/dist/DrunkDeer Control.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/DrunkDeerControl"
chmod +x "$APP/Contents/MacOS/DrunkDeerControl"
cp "$ROOT/Resources/Info.plist" "$APP/Contents/Info.plist"
if [ -f "$ROOT/Resources/AppIcon.icns" ]; then
    cp "$ROOT/Resources/AppIcon.icns" "$APP/Contents/Resources/AppIcon.icns"
fi
for icon in StatusBarIcon.png StatusBarIcon@2x.png StatusBarIcon@3x.png StatusBarIconFill.png StatusBarIconFill@2x.png StatusBarIconFill@3x.png; do
    if [ -f "$ROOT/Resources/$icon" ]; then
        cp "$ROOT/Resources/$icon" "$APP/Contents/Resources/$icon"
    fi
done
printf 'APPL????' > "$APP/Contents/PkgInfo"
codesign --force --deep --sign - "$APP" >/dev/null
plutil -lint "$APP/Contents/Info.plist" >/dev/null
echo "$APP"
