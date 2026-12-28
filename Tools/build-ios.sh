#!/bin/sh
# Builds the unsigned BatteryWidget.ipa (iPhone, iPad) for GBox and the like.
# Usage: Tools/build-ios.sh [out-dir] [build-number]
set -eu
cd "$(dirname "$0")/.."
OUT="${1:-$HOME/FilesMac/WorkVibecode/Result/BatteryWidget}"
NUM="${2:-}"
WORK="${BUILD_DIR:-$HOME/FilesMac/WorkVibecode/Project/BatteryWidget}/build-ios"
export DEVELOPER_DIR="${DEVELOPER_DIR:-/Applications/Xcode.app/Contents/Developer}"
xcodegen generate >/dev/null
rm -rf "$WORK/Payload"
xcodebuild -project BatteryWidget.xcodeproj -target BatteryWidget -configuration Release -sdk iphoneos \
  SYMROOT="$WORK" CODE_SIGNING_ALLOWED=NO ${NUM:+CURRENT_PROJECT_VERSION=$NUM} -quiet
mkdir -p "$WORK/Payload" "$OUT"
ditto "$WORK/Release-iphoneos/BatteryWidget.app" "$WORK/Payload/BatteryWidget.app"
test -d "$WORK/Payload/BatteryWidget.app/PlugIns/BatteryWidgets.appex"
(cd "$WORK" && rm -f BatteryWidget.ipa && zip -qry BatteryWidget.ipa Payload)
mv "$WORK/BatteryWidget.ipa" "$OUT/BatteryWidget.ipa"
echo "$OUT/BatteryWidget.ipa"
