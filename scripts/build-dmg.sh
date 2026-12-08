#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."

./scripts/build-app.sh release
app="dist/release/生长.app"
version="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleShortVersionString' "$app/Contents/Info.plist")"
arch="$(lipo -archs "$app/Contents/MacOS/Growth")"
filename="Cultivate-${version}-macOS-${arch// /-}.dmg"
stage="$(mktemp -d "${TMPDIR:-/tmp}/cultivate-dmg.XXXXXXXX")"
mounted=false
cleanup() {
    if [[ "$mounted" == true ]]; then
        hdiutil detach "$stage/mount" || return 1
    fi
    rm -rf "$stage"
}
trap cleanup EXIT

mkdir "$stage/volume"
ditto "$app" "$stage/volume/生长.app"
ln -s /Applications "$stage/volume/Applications"
cp "$app/Contents/Resources/AppIcon.icns" "$stage/volume/.VolumeIcon.icns"
hdiutil create -volname "生长 $version" -fs HFS+ -format UDRW \
    -srcfolder "$stage/volume" "$stage/writable.dmg"
mkdir "$stage/mount"
hdiutil attach -nobrowse -mountpoint "$stage/mount" "$stage/writable.dmg"
mounted=true
xcrun SetFile -a C "$stage/mount"
hdiutil detach "$stage/mount"
mounted=false
hdiutil convert "$stage/writable.dmg" -format UDZO -o "$stage/$filename"
hdiutil verify "$stage/$filename"
mv "$stage/$filename" "dist/release/$filename"
echo "$PWD/dist/release/$filename"
