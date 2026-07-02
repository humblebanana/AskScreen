#!/bin/bash
set -euo pipefail

DIR="$(cd "$(dirname "$0")" && pwd)"
APP="AskScreen"
BUILD="$DIR/build"
BUNDLE="$BUILD/$APP.app"
INSTALL_DIR="${INSTALL_DIR:-/Applications}"
INSTALLED_BUNDLE="$INSTALL_DIR/$APP.app"
INSTALL_APP="${INSTALL_APP:-1}"
LAUNCH_APP="${LAUNCH_APP:-0}"

echo "Building $APP..."
rm -rf "$BUILD"
swift build --package-path "$DIR" -c release --product "$APP"

BIN_PATH="$(swift build --package-path "$DIR" -c release --show-bin-path)"
EXECUTABLE="$BIN_PATH/$APP"

mkdir -p "$BUNDLE/Contents/MacOS" "$BUNDLE/Contents/Resources"
cp "$EXECUTABLE" "$BUNDLE/Contents/MacOS/$APP"

find "$BIN_PATH" -maxdepth 1 -name '*.bundle' -exec cp -R {} "$BUNDLE/Contents/Resources/" \;

cat > "$BUNDLE/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDisplayName</key><string>AskScreen</string>
    <key>CFBundleExecutable</key><string>AskScreen</string>
    <key>CFBundleIdentifier</key><string>com.local.AskScreen</string>
    <key>CFBundleName</key><string>AskScreen</string>
    <key>CFBundleVersion</key><string>2.0</string>
    <key>CFBundleShortVersionString</key><string>2.0</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>LSMinimumSystemVersion</key><string>14.0</string>
    <key>LSUIElement</key><true/>
    <key>NSPrincipalClass</key><string>NSApplication</string>
    <key>NSHighResolutionCapable</key><true/>
    <key>NSAccessibilityUsageDescription</key>
    <string>AskScreen needs Accessibility permission to capture window text.</string>
    <key>NSAppTransportSecurity</key>
    <dict>
        <key>NSAllowsArbitraryLoads</key>
        <true/>
    </dict>
    <key>NSScreenCaptureUsageDescription</key>
    <string>AskScreen needs Screen Recording permission to capture screenshots for AI analysis.</string>
    <key>NSUserNotificationUsageDescription</key>
    <string>AskScreen sends notifications when it detects actionable content on screen.</string>
</dict>
</plist>
PLIST

codesign --force --deep --sign - "$BUNDLE"

test -x "$BUNDLE/Contents/MacOS/$APP"
test -f "$BUNDLE/Contents/Info.plist"

if [ "$INSTALL_APP" = "1" ]; then
    echo "Installing to $INSTALLED_BUNDLE..."
    osascript -e "tell application \"$APP\" to quit" >/dev/null 2>&1 || true
    rm -rf "$INSTALLED_BUNDLE"
    ditto "$BUNDLE" "$INSTALLED_BUNDLE"
    test -x "$INSTALLED_BUNDLE/Contents/MacOS/$APP"
fi

if [ "$LAUNCH_APP" = "1" ]; then
    open "$INSTALLED_BUNDLE"
fi

echo ""
echo "Done!"
if [ "$INSTALL_APP" = "1" ]; then
    echo "Installed app:"
    echo "  $INSTALLED_BUNDLE"
else
    echo "Packaged app:"
    echo "  $BUNDLE"
fi
echo ""
echo "Grant Accessibility and Screen Recording in System Settings if prompted."
