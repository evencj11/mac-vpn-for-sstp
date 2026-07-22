#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacVPN-SSTP-universal"
VOLUME_NAME="Mac VPN for SSTP"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DIST_DIR="$ROOT_DIR/dist"
APP_BUNDLE="$DIST_DIR/$APP_NAME.app"
DMG_ROOT="$DIST_DIR/dmg-root"
TEMP_DMG="$DIST_DIR/$APP_NAME.tmp.dmg"
FINAL_DMG="$DIST_DIR/$APP_NAME.dmg"

"$ROOT_DIR/script/package_universal.sh"

rm -rf "$DMG_ROOT" "$TEMP_DMG" "$FINAL_DMG"
mkdir -p "$DMG_ROOT"

cp -R "$APP_BUNDLE" "$DMG_ROOT/"
ln -s /Applications "$DMG_ROOT/Applications"

cat > "$DMG_ROOT/README.txt" <<'README'
Mac VPN for SSTP

This build is unsigned and not notarized by Apple.

To install:
1. Drag MacVPN-SSTP-universal.app to Applications.
2. Right-click the app and choose Open.
3. Confirm Open when macOS warns that the app is from an unidentified developer.

If macOS still blocks the app, run:

  xattr -dr com.apple.quarantine /Applications/MacVPN-SSTP-universal.app
  open /Applications/MacVPN-SSTP-universal.app

Dependencies:
- Homebrew
- sstp-client

Install manually if needed:

  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
  brew install sstp-client

First launch:
- Click "启用免密码连接" after dependencies are installed.
- macOS asks for the local administrator password once to install a restricted helper.
- Later VPN connections and disconnections do not ask for the Mac password.
- The app never stores the Mac login password.
README

hdiutil create \
  -volname "$VOLUME_NAME" \
  -srcfolder "$DMG_ROOT" \
  -ov \
  -format UDRW \
  "$TEMP_DMG"

hdiutil convert "$TEMP_DMG" \
  -format UDZO \
  -imagekey zlib-level=9 \
  -ov \
  -o "$FINAL_DMG"

rm -rf "$DMG_ROOT" "$TEMP_DMG"

echo "Created DMG:"
echo "  $FINAL_DMG"
