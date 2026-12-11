#!/bin/bash
# Copies the app to /Applications and the screen saver to ~/Library/Screen Savers.
set -euo pipefail

ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if [ ! -d "$ROOT/build/LyricDreams.app" ]; then
    echo "Build first: ./Scripts/build.sh"
    exit 1
fi

rm -rf "/Applications/LyricDreams.app"
cp -R "$ROOT/build/LyricDreams.app" /Applications/
mkdir -p "$HOME/Library/Screen Savers"
rm -rf "$HOME/Library/Screen Savers/LyricDreams.saver"
cp -R "$ROOT/build/LyricDreams.saver" "$HOME/Library/Screen Savers/"

echo "Installed:"
echo "  /Applications/LyricDreams.app"
echo "  ~/Library/Screen Savers/LyricDreams.saver"
echo "Open the app, then pick LyricDreams in System Settings > Screen Saver."
