#!/bin/bash
# Builds dist/MiniTray.app and dist/MiniTray-<version>.zip without Xcode.
# Usage: scripts/bundle.sh [version]    ARCHS="arm64" for a faster local build.
set -euo pipefail
cd "$(dirname "$0")/.."

VERSION="${1:-0.2.2}"
ARCHS="${ARCHS:-arm64 x86_64}"
BUILD="$(git rev-list --count HEAD 2>/dev/null || echo 1)"
APP=dist/MiniTray.app

rm -rf dist
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

binaries=()
for arch in $ARCHS; do
  swift build -c release --triple "$arch-apple-macosx13.0"
  bin_dir="$(swift build -c release --triple "$arch-apple-macosx13.0" --show-bin-path)"
  staged="dist/.MiniTray-$arch"
  cp "$bin_dir/MiniTray" "$staged"
  binaries+=("$staged")
done
lipo -create "${binaries[@]}" -output "$APP/Contents/MacOS/MiniTray"
rm -f "${binaries[@]}"

sed -e "s/__VERSION__/$VERSION/" -e "s/__BUILD__/$BUILD/" Resources/Info.plist > "$APP/Contents/Info.plist"
cp -R Resources/*.lproj "$APP/Contents/Resources/"
if [[ -f Resources/AppIcon.icns ]]; then
  cp Resources/AppIcon.icns "$APP/Contents/Resources/"
fi

codesign --force --deep -s - "$APP"
ditto -c -k --keepParent "$APP" "dist/MiniTray-$VERSION.zip"
echo "Built $APP ($ARCHS) and dist/MiniTray-$VERSION.zip"
