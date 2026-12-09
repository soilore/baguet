#!/bin/sh
set -e

echo "[Baguet] Downloading official Baguet 1.0.18 installer for macOS..."
DMG_URL="https://github.com/soilore/baguet/releases/download/v1.0.18/baguet-studio-1.0.18-macos-installer.dmg"
FALLBACK_DMG_URL="https://baguet.soilore.com/releases/baguet-studio-1.0.18-macos-installer.dmg"
TEMP_DMG="/tmp/baguet-1.0.18-$$.dmg"

trap 'rm -f "$TEMP_DMG"' EXIT INT TERM

curl -fsSL "$DMG_URL" -o "$TEMP_DMG" || curl -fsSL "$FALLBACK_DMG_URL" -o "$TEMP_DMG"
xattr -cr "$TEMP_DMG" 2>/dev/null || true

echo "[Baguet] Mounting disk image..."
MOUNT_DIR=$(mktemp -d /tmp/baguet_mount_XXXXXX)
hdiutil attach "$TEMP_DMG" -nobrowse -quiet -mountpoint "$MOUNT_DIR"

echo "[Baguet] Installing Baguet.app to /Applications/Baguet.app..."
TARGET_DIR="/Applications"
if [ ! -w "$TARGET_DIR" ]; then
  TARGET_DIR="$HOME/Applications"
  mkdir -p "$TARGET_DIR"
fi

killall Baguet 2>/dev/null || true
killall BaguetArchiveHelper 2>/dev/null || true
pkill -f "Baguet.app" 2>/dev/null || true

STAGING="$TARGET_DIR/.Baguet.app.staging"
rm -rf "$STAGING"
cp -R "$MOUNT_DIR/Baguet.app" "$STAGING"
xattr -cr "$STAGING" 2>/dev/null || true
codesign --force --deep --sign - "$STAGING" 2>/dev/null || true

rm -rf "$TARGET_DIR/Baguet.app" "$TARGET_DIR/BAGUET Studio.app"
if [ "$TARGET_DIR" = "/Applications" ] && [ -e "$HOME/Applications/Baguet.app" ]; then
  /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -u "$HOME/Applications/Baguet.app" 2>/dev/null || true
  rm -rf "$HOME/Applications/Baguet.app" "$HOME/Applications/BAGUET Studio.app" 2>/dev/null || true
fi
mv "$STAGING" "$TARGET_DIR/Baguet.app"

# Clean workflow bundles so Finder shows only clean native NSServices from BaguetArchiveHelper.app
for old_wf in \
  "Compress using Baguet.workflow" \
  "Extract using Baguet.workflow" \
  "Baguet Compress.workflow" \
  "Baguet Decompress.workflow" \
  "BAGUET Compress.workflow" \
  "BAGUET Decompress.workflow"; do
  rm -rf "$HOME/Library/Services/$old_wf" 2>/dev/null || true
done
rm -rf "$TARGET_DIR/Baguet.app/Contents/Resources/Services" 2>/dev/null || true

# Mirror BaguetArchiveHelper.app into ~/Library/Services for reboot persistence (pbs auto-scan)
mkdir -p "$HOME/Library/Services" "$HOME/Library/LaunchAgents"
rm -rf "$HOME/Library/Services/BaguetArchiveHelper.app" 2>/dev/null || true
if [ -d "$TARGET_DIR/Baguet.app/Contents/Helpers/BaguetArchiveHelper.app" ]; then
  cp -R "$TARGET_DIR/Baguet.app/Contents/Helpers/BaguetArchiveHelper.app" "$HOME/Library/Services/BaguetArchiveHelper.app"
  xattr -cr "$HOME/Library/Services/BaguetArchiveHelper.app" 2>/dev/null || true
  codesign --force --deep --sign - "$HOME/Library/Services/BaguetArchiveHelper.app" 2>/dev/null || true
fi

LAUNCH_PLIST="$HOME/Library/LaunchAgents/com.soilore.baguet.services.plist"
cat << EOF > "$LAUNCH_PLIST"
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>Label</key>
  <string>com.soilore.baguet.services</string>
  <key>ProgramArguments</key>
  <array>
    <string>/bin/sh</string>
    <string>-c</string>
    <string>/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_DIR/Baguet.app" 2>/dev/null || true; /System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$HOME/Library/Services/BaguetArchiveHelper.app" 2>/dev/null || true; /System/Library/CoreServices/pbs -update 2>/dev/null || true</string>
  </array>
  <key>RunAtLoad</key>
  <true/>
</dict>
</plist>
EOF
/bin/launchctl unload "$LAUNCH_PLIST" 2>/dev/null || true
/bin/launchctl load -w "$LAUNCH_PLIST" 2>/dev/null || true

/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$HOME/Library/Services/BaguetArchiveHelper.app" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_DIR/Baguet.app/Contents/Helpers/BaguetArchiveHelper.app" 2>/dev/null || true
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f "$TARGET_DIR/Baguet.app" 2>/dev/null || true
/System/Library/CoreServices/pbs -flush 2>/dev/null || true
/System/Library/CoreServices/pbs -update 2>/dev/null || true

mkdir -p "$HOME/.baguet"
printf "1.0.18" > "$HOME/.baguet/.macos_service_registered_v1_r8"

echo "[Baguet] Unmounting disk image..."
hdiutil detach "$MOUNT_DIR" -quiet || true
rm -rf "$MOUNT_DIR"

echo "[Baguet] Launching Baguet..."
open -n "$TARGET_DIR/Baguet.app"
echo "[Baguet] Installation complete! Baguet is running."
