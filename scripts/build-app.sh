#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mode="${1:-release}"
case "$mode" in debug|release) ;; *) echo '用法: scripts/build-app.sh [debug|release]' >&2; exit 2;; esac
swift build -c "$mode" --product Growth
bin="$(swift build -c "$mode" --show-bin-path)"
app="dist/$mode/生长.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$app/Contents/Frameworks"
cp Info.plist "$app/Contents/Info.plist"
if [ "$mode" = debug ]; then
    plutil -replace CFBundleIdentifier -string local.shengzhang.Growth.debug "$app/Contents/Info.plist"
fi
cp "$bin/Growth" "$app/Contents/MacOS/Growth"
artifact=".build/artifacts/sparkle/Sparkle"
framework="$artifact/Sparkle.xcframework/macos-arm64_x86_64/Sparkle.framework"
codesign --verify --deep --strict "$framework"
# Copy the original versioned bundle, including signed installer helpers and symlinks.
rm -rf "$app/Contents/Frameworks/Sparkle.framework"
ditto "$framework" "$app/Contents/Frameworks/Sparkle.framework"
cp "$artifact/LICENSE" "$app/Contents/Resources/Sparkle-LICENSE.txt"

# SwiftPM's command-line product searches its build directory. The packaged
# executable must load Sparkle from this installation, even on the build Mac.
binary="$app/Contents/MacOS/Growth"
changes=()
embedded=false
while IFS= read -r path; do
    case "$path" in
        @executable_path/../Frameworks) embedded=true ;;
        /usr/lib/*) ;;
        *) changes+=(-delete_rpath "$path") ;;
    esac
done < <(otool -l "$binary" | awk '/cmd LC_RPATH/ { getline; getline; sub(/^ *path /, ""); sub(/ \(offset [0-9]+\)$/, ""); print }' | sort -u)
if [ "$embedded" = false ]; then changes+=(-add_rpath @executable_path/../Frameworks); fi
if (( ${#changes[@]} )); then install_name_tool "${changes[@]}" "$binary"; fi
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
codesign --verify --deep --strict "$app"
echo "$PWD/$app"
