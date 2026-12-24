#!/bin/bash
# Builds dist/ChristmasSnow.app with an ad-hoc signature.
# With --release, builds for Apple and Intel Macs and also makes dist/ChristmasSnow.zip.
set -euo pipefail
cd "$(dirname "$0")/.."

app=dist/ChristmasSnow.app
if [[ "${1:-}" == "--release" ]]; then
    # One app for Apple and Intel Macs: build each in its own folder at the same time, then join them.
    build() { swift build -c release --product ChristmasSnow --triple "$1-apple-macosx14.0" --scratch-path ".build/$1"; }
    build arm64 & arm=$!
    build x86_64 & intel=$!
    wait $arm
    wait $intel
    binary=.build/ChristmasSnow-universal
    lipo -create -output "$binary" \
        "$(swift build -c release --triple arm64-apple-macosx14.0 --scratch-path .build/arm64 --show-bin-path)/ChristmasSnow" \
        "$(swift build -c release --triple x86_64-apple-macosx14.0 --scratch-path .build/x86_64 --show-bin-path)/ChristmasSnow"
    # Drops debug details, which include paths on the build machine.
    strip -S -x "$binary"
else
    swift build -c release --product ChristmasSnow
    binary="$(swift build -c release --show-bin-path)/ChristmasSnow"
fi
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$binary" "$app/Contents/MacOS/ChristmasSnow"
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

if [[ "${1:-}" == "--release" ]]; then
    rm -f dist/ChristmasSnow.zip
    ditto -c -k --keepParent "$app" dist/ChristmasSnow.zip
    echo "Built dist/ChristmasSnow.zip"
fi
