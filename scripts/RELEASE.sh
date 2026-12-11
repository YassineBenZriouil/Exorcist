#!/bin/bash
# Builds dist/Exorcist.zip for a GitHub release: universal (Apple silicon and Intel), plus its
# SHA-256. The asset names are fixed (download links point at them): never change them.
# With a Developer ID it's signed for distribution and notarized:
#
#   EXORCIST_IDENTITY="Developer ID Application: Your Name (TEAMID)"
#   EXORCIST_NOTARY_PROFILE=exorcist   # once: xcrun notarytool store-credentials exorcist
#
# Without them the app is signed ad hoc; a browser download then needs "Open Anyway" once.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" Resources/Info.plist)
UNIVERSAL=1 INSTALL=0 ./scripts/BUILD.sh
APP="build/Exorcist.app"
IDENTITY="${EXORCIST_IDENTITY:-}"

if [ -n "$IDENTITY" ]; then
    codesign --force --timestamp --options runtime --entitlements Resources/Exorcist.entitlements \
        --sign "$IDENTITY" "$APP"
fi
codesign --verify --strict --deep "$APP"
BINARY="$APP/Contents/MacOS/Exorcist"
echo "Exorcist: $(lipo -archs "$BINARY"), macOS $(vtool -show-build "$BINARY" | awk '/minos/ {print $2; exit}')+"

mkdir -p dist
ZIP="dist/Exorcist.zip"
rm -f "$ZIP"
ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"

if [ -n "$IDENTITY" ] && [ -n "${EXORCIST_NOTARY_PROFILE:-}" ]; then
    xcrun notarytool submit "$ZIP" --keychain-profile "$EXORCIST_NOTARY_PROFILE" --wait
    xcrun stapler staple "$APP"
    rm -f "$ZIP"
    ditto -c -k --norsrc --noextattr --keepParent "$APP" "$ZIP"
    spctl --assess --type execute --verbose "$APP"
fi

(cd dist && shasum -a 256 Exorcist.zip > Exorcist.zip.sha256)
echo "Exorcist $VERSION → $ZIP ($(du -h "$ZIP" | cut -f1)), $(cut -c1-16 dist/Exorcist.zip.sha256)…"
