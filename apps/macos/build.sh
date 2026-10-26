#!/bin/bash
# Builds Exorcist.app and installs it to /Applications. Re-run after editing any Exorcist file.
set -euo pipefail
cd "$(dirname "$0")/../.."  # project root

APP=apps/macos/build/Exorcist.app
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources/platforms"

swiftc -O apps/macos/Exorcist.swift -o "$APP/Contents/MacOS/Exorcist"
# The shared core + UI, and only this OS's platform module.
cp server.py util.py "$APP/Contents/Resources/"
cp platforms/macos.py "$APP/Contents/Resources/platforms/"
cp -R ui "$APP/Contents/Resources/"

cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Exorcist</string>
  <key>CFBundleDisplayName</key><string>Exorcist</string>
  <key>CFBundleIdentifier</key><string>local.exorcist</string>
  <key>CFBundleExecutable</key><string>Exorcist</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>1.0</string>
  <key>CFBundleVersion</key><string>1</string>
  <key>LSMinimumSystemVersion</key><string>13.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.utilities</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSAppleEventsUsageDescription</key><string>Exorcist asks Finder to move uninstalled apps to the Trash.</string>
  <key>NSAppTransportSecurity</key><dict><key>NSAllowsLocalNetworking</key><true/></dict>
</dict>
</plist>
EOF

codesign --force --deep -s - "$APP"
rm -rf /Applications/Exorcist.app
cp -R "$APP" /Applications/
echo "Installed /Applications/Exorcist.app"
