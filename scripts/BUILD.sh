#!/bin/bash
# Builds Exorcist.app into ./build without needing Xcode, then installs it: it replaces the
# installed copy (in ~/Documents/App if that folder exists, else /Applications) and opens it.
# UNIVERSAL=1 builds for Intel Macs too (releases do). INSTALL=0 only builds; CI never installs.
set -euo pipefail
cd "$(dirname "$0")/.."

ARCHS=()
[ "${UNIVERSAL:-0}" = 1 ] && ARCHS=(--arch arm64 --arch x86_64)
# ${ARCHS[@]+…}: macOS's bash 3.2 calls an empty array unbound under `set -u`.
swift build -c release ${ARCHS[@]+"${ARCHS[@]}"}
BIN="$(swift build -c release ${ARCHS[@]+"${ARCHS[@]}"} --show-bin-path)/Exorcist"

APP="build/Exorcist.app"
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN" "$APP/Contents/MacOS/Exorcist"
cp Resources/Info.plist "$APP/Contents/Info.plist"
[ -f Resources/AppIcon.icns ] && cp Resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

codesign --force --options runtime --entitlements Resources/Exorcist.entitlements --sign - "$APP" >/dev/null
echo "Built $(pwd)/$APP"

# Install. The old copy stays until the new one is in place, so a failed copy loses nothing.
[ "${INSTALL:-1}" = 1 ] && [ -z "${CI:-}" ] || exit 0
# The author keeps the apps they run in ~/Documents/App; everyone else gets /Applications.
if [ -d "$HOME/Documents/App" ]; then
    DEST="$HOME/Documents/App/Exorcist.app"
else
    DEST="/Applications/Exorcist.app"
fi
if pgrep -x Exorcist >/dev/null; then
    pkill -x Exorcist || true
    for _ in $(seq 50); do pgrep -x Exorcist >/dev/null || break; sleep 0.1; done
fi
NEW="$DEST.new"
rm -rf "$NEW"
ditto "$APP" "$NEW"
rm -rf "$DEST"
mv "$NEW" "$DEST"

# The old WebKit build installed itself to /Applications as local.exorcist; remove only that one.
OLD="/Applications/Exorcist.app"
if [ "$DEST" != "$OLD" ] && [ -d "$OLD" ] &&
   [ "$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$OLD/Contents/Info.plist" 2>/dev/null)" = "local.exorcist" ]; then
    rm -rf "$OLD" && echo "Removed the old $OLD (local.exorcist)"
fi

open "$DEST"
echo "Installed $DEST"
