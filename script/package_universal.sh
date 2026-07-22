#!/usr/bin/env bash
set -euo pipefail

APP_NAME="MacVPN-SSTP"
PROJECT_FILE="MacVPN-SSTP.xcodeproj"
SCHEME="MacVPN-SSTP"

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DERIVED_DATA="$ROOT_DIR/build/UniversalDerivedData"
BUILD_APP="$DERIVED_DATA/Build/Products/Release/$APP_NAME.app"
DIST_DIR="$ROOT_DIR/dist"
DIST_APP="$DIST_DIR/$APP_NAME-universal.app"
DIST_ZIP="$DIST_DIR/$APP_NAME-universal.zip"
XCODE_DEVELOPER_DIR="/Applications/Xcode.app/Contents/Developer"

cd "$ROOT_DIR"

if [[ -z "${DEVELOPER_DIR:-}" && -d "$XCODE_DEVELOPER_DIR" ]]; then
  export DEVELOPER_DIR="$XCODE_DEVELOPER_DIR"
fi

rm -rf "$DERIVED_DATA" "$DIST_APP" "$DIST_ZIP"
mkdir -p "$DIST_DIR"

xcodebuild \
  -project "$PROJECT_FILE" \
  -scheme "$SCHEME" \
  -configuration Release \
  -derivedDataPath "$DERIVED_DATA" \
  -destination "generic/platform=macOS" \
  ARCHS="arm64 x86_64" \
  ONLY_ACTIVE_ARCH=NO \
  CODE_SIGNING_ALLOWED=NO \
  build

cp -R "$BUILD_APP" "$DIST_APP"

echo "Built universal app:"
echo "  $DIST_APP"
echo
echo "Executable architectures:"
lipo -archs "$DIST_APP/Contents/MacOS/$APP_NAME"

ditto -c -k --keepParent "$DIST_APP" "$DIST_ZIP"
echo
echo "Packaged zip:"
echo "  $DIST_ZIP"
