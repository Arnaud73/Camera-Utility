#!/bin/bash
# Builds "build/Camera Utility.app". Options are passed on to swift build.
set -euo pipefail
cd "$(dirname "$0")/.."

swift build -c release "$@"
bin=$(swift build -c release --show-bin-path "$@")

app="build/Camera Utility.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Helpers" "$app/Contents/Resources"
cp Resources/AppIcon.icns "$app/Contents/Resources/AppIcon.icns"
cp "$bin/CameraUtility" "$app/Contents/MacOS/CameraUtility"
cp "$bin/camera-clock" "$app/Contents/Helpers/camera-clock"
cat > "$app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key><string>Camera Utility</string>
    <key>CFBundleIdentifier</key><string>local.camera-utility</string>
    <key>CFBundleExecutable</key><string>CameraUtility</string>
    <key>CFBundleIconFile</key><string>AppIcon</string>
    <key>LSApplicationCategoryType</key><string>public.app-category.photography</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1.0</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>CFBundleDevelopmentRegion</key><string>fr</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>NSHighResolutionCapable</key><true/>
</dict>
</plist>
PLIST
codesign --force --sign - "$app/Contents/Helpers/camera-clock"
codesign --force --sign - "$app"
echo "App construite : $PWD/$app"
