#!/bin/bash
# Regenerates Resources/AppIcon.icns and Resources/icon-1024.png from scripts/MAKE-ICON.swift,
# which draws the priest with the app's own code (Sources/Exorcist/Priest/*.swift).
set -euo pipefail
cd "$(dirname "$0")/.."

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT

# Top-level code must live in main.swift when compiled with other files.
cp scripts/MAKE-ICON.swift "$WORK/main.swift"
swiftc -O -swift-version 5 -target "$(uname -m)-apple-macos14.0" \
    -o "$WORK/make-icon" "$WORK/main.swift" Sources/Exorcist/Priest/*.swift
"$WORK/make-icon" "$WORK/icon-1024.png" >/dev/null

ICONSET="$WORK/AppIcon.iconset"
mkdir -p "$ICONSET" Resources
for size in 16 32 128 256 512; do
    sips -z $size $size "$WORK/icon-1024.png" --out "$ICONSET/icon_${size}x${size}.png" >/dev/null
    sips -z $((size * 2)) $((size * 2)) "$WORK/icon-1024.png" --out "$ICONSET/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$ICONSET" -o Resources/AppIcon.icns
cp "$WORK/icon-1024.png" Resources/icon-1024.png
echo "Wrote Resources/AppIcon.icns and Resources/icon-1024.png"
