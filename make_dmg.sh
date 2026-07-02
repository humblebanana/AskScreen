#!/bin/bash
# ============================================================
# make_dmg.sh — Create a professional DMG installer
# for ContextViewer2 with drag-to-install layout
# ============================================================
set -e

DIR="$(cd "$(dirname "$0")" && pwd)"
APP_NAME="AskScreen"
APP_PATH="$DIR/build/${APP_NAME}.app"
DMG_FINAL="$HOME/Desktop/${APP_NAME}.dmg"
VOL_NAME="${APP_NAME}"
DMG_TMP="/tmp/${APP_NAME}-tmp.dmg"
STAGING="/tmp/${APP_NAME}-staging"
BG_IMG="$DIR/dmg_background.png"

# Check that the app exists
if [ ! -d "$APP_PATH" ]; then
    echo "$APP_PATH not found. Building first..."
    INSTALL_APP=0 "$DIR/build.sh"
fi

echo "Creating DMG for ${APP_NAME}..."

# Clean up any previous staging
rm -rf "$STAGING" "$DMG_TMP"
mkdir -p "$STAGING/.background"

# Copy app to staging
echo "  Copying app..."
cp -R "$APP_PATH" "$STAGING/"

# Create symlink to Applications
ln -s /Applications "$STAGING/Applications"

# Copy background image if available
if [ -f "$BG_IMG" ]; then
    cp "$BG_IMG" "$STAGING/.background/background.png"
    echo "  Background image added"
else
    echo "  No background image found, creating without"
fi

# Calculate size (app + 20MB buffer)
APP_SIZE=$(du -sm "$STAGING" | awk '{print $1}')
DMG_SIZE=$((APP_SIZE + 20))
echo "  App size: ${APP_SIZE}MB, DMG allocation: ${DMG_SIZE}MB"

# Create writable DMG
echo "  Creating DMG..."
hdiutil create -srcfolder "$STAGING" \
    -volname "$VOL_NAME" \
    -fs HFS+ \
    -fsargs "-c c=64,a=16,e=16" \
    -format UDRW \
    -size "${DMG_SIZE}m" \
    "$DMG_TMP" \
    -quiet

# Mount the DMG
echo "  Mounting DMG for styling..."
DEVICE=$(hdiutil attach -readwrite -noverify -noautoopen "$DMG_TMP" | head -1 | awk '{print $1}')
MOUNT_POINT="/Volumes/$VOL_NAME"

# Wait for mount
sleep 2

# Style the DMG window with AppleScript
echo "  Applying window styling..."
osascript << APPLESCRIPT
tell application "Finder"
    tell disk "$VOL_NAME"
        open
        delay 1
        set current view of container window to icon view
        set toolbar visible of container window to false
        set statusbar visible of container window to false
        set bounds of container window to {100, 100, 760, 500}
        
        set theViewOptions to the icon view options of container window
        set arrangement of theViewOptions to not arranged
        set icon size of theViewOptions to 100
        set text size of theViewOptions to 13
        
        -- Try to set background
        try
            set background picture of theViewOptions to file ".background:background.png"
        end try
        
        -- Position icons: App on left, Applications on right
        set position of item "${APP_NAME}.app" of container window to {160, 180}
        set position of item "Applications" of container window to {500, 180}
        
        update without registering applications
        delay 1
        close
    end tell
end tell
APPLESCRIPT

# Make sure background folder is hidden
SetFile -a V "$MOUNT_POINT/.background" 2>/dev/null || true

# Unmount
sync
sleep 1
hdiutil detach "$DEVICE" -quiet

# Convert to compressed, read-only DMG
echo "  Compressing..."
rm -f "$DMG_FINAL"
hdiutil convert "$DMG_TMP" -format UDZO -imagekey zlib-level=9 -o "$DMG_FINAL" -quiet

# Clean up
rm -rf "$STAGING" "$DMG_TMP"

DMG_SIZE_FINAL=$(du -h "$DMG_FINAL" | awk '{print $1}')

echo ""
echo "============================================"
echo "  DMG created successfully!"
echo "  File: $DMG_FINAL"
echo "  Size: $DMG_SIZE_FINAL"
echo "============================================"
echo ""
echo "  To install on any Mac:"
echo "    1. Double-click ${APP_NAME}.dmg"
echo "    2. Drag ${APP_NAME} to Applications"
echo "    3. Right-click → Open (first time)"
echo "    4. System Settings → Accessibility → Enable"
echo ""
