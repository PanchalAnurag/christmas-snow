#!/bin/bash
# Builds dist/ChristmasSnow.app, signed for use on this Mac only.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release --product ChristmasSnow
app=dist/ChristmasSnow.app
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$(swift build -c release --show-bin-path)/ChristmasSnow" "$app/Contents/MacOS/"
cp -R Resources/Themes "$app/Contents/Resources/Themes"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
    <key>CFBundleExecutable</key><string>ChristmasSnow</string>
    <key>CFBundleIdentifier</key><string>local.christmas-snow</string>
    <key>CFBundleName</key><string>Christmas Snow</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
</dict></plist>
PLIST
codesign --force --sign - "$app"
echo "Built $app"
