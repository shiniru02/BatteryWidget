#!/bin/sh
# Builds BatteryWidget.dmg: the menu bar app and a link to /Applications.
# Usage: Tools/build-mac.sh [out-dir] [build-number]
set -eu
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/FilesMac/WorkVibecode/Result/BatteryWidget}"
NUM="${2:-}"
WORK="${BUILD_DIR:-$HOME/FilesMac/WorkVibecode/Project/BatteryWidget}/build-macrel"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcodegen generate >/dev/null
xcodebuild -project BatteryWidget.xcodeproj -target BatteryWidgetMac -configuration Release \
  SYMROOT="$WORK" ARCHS="arm64 x86_64" ONLY_ACTIVE_ARCH=NO ${NUM:+CURRENT_PROJECT_VERSION=$NUM} -quiet
APP="$WORK/Release/BatteryWidget.app"
codesign --force --deep --sign - "$APP"
codesign --verify --deep --strict "$APP"
STAGE="$WORK/dmg"
rm -rf "$STAGE"; mkdir -p "$STAGE" "$OUT"
ditto "$APP" "$STAGE/BatteryWidget.app"
ln -s /Applications "$STAGE/Applications"
rm -f "$OUT/BatteryWidget.dmg"
hdiutil create -volname BatteryWidget -srcfolder "$STAGE" -ov -format UDZO "$OUT/BatteryWidget.dmg" >/dev/null
echo "$OUT/BatteryWidget.dmg"
