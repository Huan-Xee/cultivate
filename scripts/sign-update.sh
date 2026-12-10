#!/bin/bash
set -euo pipefail

if [[ $# -lt 1 || $# -gt 2 || ! -f "$1" ]]; then
    echo "用法：scripts/sign-update.sh <正式版 DMG> [更新说明.md]" >&2
    exit 2
fi
repo="$(cd "$(dirname "$0")/.." && pwd)"
bin="${SPARKLE_BIN:-$repo/.build/artifacts/sparkle/Sparkle/bin}"
account="local.shengzhang.Growth"
base="https://github.com/Huan-Xee/cultivate/releases"
plist="$repo/Info.plist"
version="$(plutil -extract CFBundleShortVersionString raw "$plist")"
build="$(plutil -extract CFBundleVersion raw "$plist")"
out="$(cd "$(dirname "$1")" && pwd)"
asset="$(basename "$1")"
if [[ "$asset" != "Cultivate-$version-macOS-arm64.dmg" ]]; then
    echo "安装包名应为 Cultivate-$version-macOS-arm64.dmg，请检查正式版版本及架构。" >&2
    exit 1
fi
if [[ ! -x "$bin/generate_appcast" ]]; then
    echo "找不到 Sparkle 发布工具。请先构建应用，或将 SPARKLE_BIN 指向所用版本的 bin 目录。" >&2
    exit 1
fi
if [[ "$(plutil -extract SUPublicEDKey raw "$plist")" != "$("$bin/generate_keys" --account "$account" -p)" ]]; then
    echo "本机钥匙串中的发布密钥与应用公钥不匹配。" >&2
    exit 1
fi

# Give the tool one version and publish the feed only once it has been verified.
stage="$(mktemp -d "$out/.cultivate-feed.XXXXXXXX")"
trap 'rm -rf "$stage"' EXIT
ln "$out/$asset" "$stage/$asset"
if [[ $# -eq 2 ]]; then
    cp "$2" "$stage/${asset%.dmg}.md"
fi
prefix="$base/download/v$version/"
"$bin/generate_appcast" --account "$account" --download-url-prefix "$prefix" \
    --link "$base/tag/v$version" --maximum-deltas 0 --embed-release-notes "$stage"
feed="$stage/appcast.xml"
"$bin/sign_update" --account "$account" --verify "$feed"
xml() { /usr/bin/xmllint --nonet --xpath "$1" "$feed"; }
item="/rss/channel/item"
signature="$(xml "string($item/enclosure/@*[local-name()='edSignature'])")"
if [[ "$(xml "count($item)")" != 1 ||
      "$(xml "string($item/*[local-name()='version'])")" != "$build" ||
      "$(xml "string($item/*[local-name()='shortVersionString'])")" != "$version" ||
      "$(xml "string($item/enclosure/@url)")" != "$prefix$asset" ||
      "$(xml "string($item/enclosure/@length)")" != "$(stat -f %z "$out/$asset")" ||
      -z "$signature" ]]; then
    echo "订阅中的版本、下载地址、长度或签名与安装包不一致。" >&2
    exit 1
fi
"$bin/sign_update" --account "$account" --verify "$out/$asset" "$signature"
mv -f "$feed" "$out/appcast.xml"
echo "已验证更新包 $out/$asset 和订阅 $out/appcast.xml"
