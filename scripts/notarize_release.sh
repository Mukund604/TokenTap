#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   DEVELOPER_ID="Developer ID Application: Your Name (TEAMID)" \
#   TEAM_ID="YZZYY2ZLPY" \
#   NOTARY_PROFILE="AC_PASSWORD" \
#   ./scripts/notarize_release.sh

DEVELOPER_ID="${DEVELOPER_ID:-}"
TEAM_ID="${TEAM_ID:-YZZYY2ZLPY}"
NOTARY_PROFILE="${NOTARY_PROFILE:-AC_PASSWORD}"

if [[ -z "$DEVELOPER_ID" ]]; then
  echo "Error: Set DEVELOPER_ID (e.g. 'Developer ID Application: Mukund Ojha (YZZYY2ZLPY)')."
  echo "Installed signing identities:"
  security find-identity -v -p codesigning
  exit 1
fi

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT_DIR"

echo "==> Building Release signed with $DEVELOPER_ID..."
xcodebuild -project boringNotch.xcodeproj \
  -scheme boringNotch \
  -configuration Release \
  -derivedDataPath build \
  -destination platform=macOS,arch=arm64 \
  CODE_SIGN_IDENTITY="$DEVELOPER_ID" \
  CODE_SIGN_STYLE=Manual \
  DEVELOPMENT_TEAM="$TEAM_ID" \
  PROVISIONING_PROFILE_SPECIFIER= \
  ENABLE_HARDENED_RUNTIME=YES \
  OTHER_CODE_SIGN_FLAGS="--timestamp" \
  build

APP_PATH="$ROOT_DIR/build/Build/Products/Release/boringNotch.app"
ZIP_PATH="$ROOT_DIR/build/boringNotch-release.zip"
DMG_PATH="$ROOT_DIR/build/boringNotch.dmg"

echo "==> Zipping for Apple Notarization..."
rm -f "$ZIP_PATH" "$DMG_PATH"
ditto -c -k --keepParent "$APP_PATH" "$ZIP_PATH"

echo "==> Submitting to Apple Notary Service (profile: $NOTARY_PROFILE)..."
xcrun notarytool submit "$ZIP_PATH" --keychain-profile "$NOTARY_PROFILE" --wait

echo "==> Stapling notarization ticket..."
xcrun stapler staple "$APP_PATH"
spctl -a -t exec -vv "$APP_PATH"

echo "==> Creating distributable DMG..."
hdiutil create -volname "boringNotch" -srcfolder "$APP_PATH" -ov -format UDZO "$DMG_PATH"
codesign --force --sign "$DEVELOPER_ID" --timestamp "$DMG_PATH"
xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
xcrun stapler staple "$DMG_PATH"

echo "Done! Distributable DMG ready at: $DMG_PATH"
