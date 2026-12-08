#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release
app="dist/release/生长.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
arch="$(lipo -archs "$app/Contents/MacOS/Growth")"
filename="Cultivate-${version}-macOS-${arch// /-}.dmg"
stage="$(mktemp -d "${TMPDIR:-/tmp}/cultivate-dmg.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT

mkdir "$stage/volume"
ditto "$app" "$stage/volume/生长.app"
ln -s /Applications "$stage/volume/Applications"
hdiutil create -volname "生长 $version" -fs HFS+ -format UDZO \
    -srcfolder "$stage/volume" "$stage/$filename"
hdiutil verify "$stage/$filename"
mv "$stage/$filename" "dist/release/$filename"
echo "$PWD/dist/release/$filename"
