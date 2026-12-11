#!/bin/bash
# Builds LyricDreams.app and LyricDreams.saver into ./build
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

echo "▸ Building app…"
swift build -c release --product LyricDreams
BIN="$(swift build -c release --show-bin-path)"

APP="$ROOT/build/LyricDreams.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN/LyricDreams" "$APP/Contents/MacOS/LyricDreams"
cp "$ROOT/Scripts/Info.plist" "$APP/Contents/Info.plist"
codesign --force --sign - "$APP" >/dev/null 2>&1 || true

echo "▸ Building screen saver…"
SAVER="$ROOT/build/LyricDreams.saver"
rm -rf "$SAVER"
mkdir -p "$SAVER/Contents/MacOS" "$SAVER/Contents/Resources"
tmpdir="$(mktemp -d)"
swiftc -O -emit-library -module-name LyricDreamsSaver \
    -o "$SAVER/Contents/MacOS/LyricDreamsSaver" \
    -framework AppKit -framework SwiftUI -framework ScreenSaver -framework CoreText \
    "$ROOT"/Sources/LyricCore/*.swift "$ROOT"/Sources/LyricDreamsSaver/*.swift
cp "$ROOT/Scripts/SaverInfo.plist" "$SAVER/Contents/Info.plist"
codesign --force --sign - "$SAVER" >/dev/null 2>&1 || true
rm -rf "$tmpdir"

echo "▸ Done"
echo "  app:   $APP"
echo "  saver: $SAVER"
