#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mode="${1:-release}"
case "$mode" in debug|release) ;; *) echo '用法: scripts/build-app.sh [debug|release]' >&2; exit 2;; esac
swift build -c "$mode" --product Growth
bin="$(swift build -c "$mode" --show-bin-path)"
app="dist/$mode/生长.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Info.plist "$app/Contents/Info.plist"
if [ "$mode" = debug ]; then
    plutil -replace CFBundleIdentifier -string local.shengzhang.Growth.debug "$app/Contents/Info.plist"
fi
cp "$bin/Growth" "$app/Contents/MacOS/Growth"
stage="$(mktemp -d "${TMPDIR:-/tmp}/cultivate-icon.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
iconset="$stage/AppIcon.iconset"
art="Resources/AppIcon.icon/Assets/Sprout.png"
mkdir "$iconset"
for size in 16 32 128 256 512; do
    sips -z "$size" "$size" "$art" --out "$iconset/icon_${size}x${size}.png" >/dev/null
    retina=$((size * 2))
    sips -z "$retina" "$retina" "$art" --out "$iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$iconset" -o "$app/Contents/Resources/AppIcon.icns"
if xcrun --find ictool >/dev/null 2>&1; then
    xcrun actool Resources/AppIcon.icon --compile "$stage" --platform macosx --target-device mac \
        --minimum-deployment-target 14.0 --app-icon AppIcon --output-partial-info-plist "$stage/icon.plist"
    cp "$stage/Assets.car" "$app/Contents/Resources/Assets.car"
    plutil -replace CFBundleIconName -string AppIcon "$app/Contents/Info.plist"
else
    rm -f "$app/Contents/Resources/Assets.car"
fi
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
