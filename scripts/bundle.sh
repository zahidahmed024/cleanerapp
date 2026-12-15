#!/usr/bin/env bash
# Builds a release binary and wraps it in build/CleanerApp.app (ad-hoc signed).
set -euo pipefail

cd "$(dirname "$0")/.."

# Every build gets a new build number. The version itself changes with ./scripts/version.sh patch|minor|major.
./scripts/version.sh build >/dev/null
VERSION="$(tr -d '[:space:]' < VERSION)"
BUILD="$(tr -d '[:space:]' < BUILD_NUMBER)"

swift build -c release --product CleanerApp
BIN_DIR="$(swift build -c release --show-bin-path)"
APP="build/CleanerApp.app"

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp "$BIN_DIR/CleanerApp" "$APP/Contents/MacOS/CleanerApp"
cp Assets/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

cat > "$APP/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleName</key>
    <string>Cleaner</string>
    <key>CFBundleDisplayName</key>
    <string>Cleaner</string>
    <key>CFBundleIdentifier</key>
    <string>local.cleanerapp</string>
    <key>CFBundleExecutable</key>
    <string>CleanerApp</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>$VERSION</string>
    <key>CFBundleVersion</key>
    <string>$BUILD</string>
    <key>LSMinimumSystemVersion</key>
    <string>14.0</string>
    <key>NSPrincipalClass</key>
    <string>NSApplication</string>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
PLIST

codesign --force --sign - "$APP"
touch "$APP" # make Finder and the Dock pick up a changed icon
echo "Built $APP — version $VERSION (build $BUILD)"
