#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
mode="${1:-release}"
case "$mode" in debug|release) ;; *) echo '用法: scripts/build-app.sh [debug|release]' >&2; exit 2;; esac
swift build -c "$mode" --product Growth
bin="$(swift build -c "$mode" --show-bin-path)"
app="dist/$mode/生长.app"
mkdir -p "$app/Contents/MacOS"
cp Info.plist "$app/Contents/Info.plist"
if [ "$mode" = debug ]; then
    plutil -replace CFBundleIdentifier -string local.shengzhang.Growth.debug "$app/Contents/Info.plist"
fi
cp "$bin/Growth" "$app/Contents/MacOS/Growth"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
echo "$PWD/$app"
