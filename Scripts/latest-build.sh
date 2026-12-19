#!/bin/bash
# 只接受 build.sh 在成功签名后原子发布的项目内路径。
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
base="$PWD/dist/$version"
relative="$(cat "$base/latest-app.txt")"
[[ "$relative" =~ ^(rebuild\.[a-zA-Z0-9]+/)?LogiBattery\.app$ ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
app="$base/$relative"
[[ -d "$app" && ! -L "$app" && ! -L "$(dirname "$app")" ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
    [[ "$(plutil -extract "$key" raw "$app/Contents/Info.plist")" == "$(plutil -extract "$key" raw Resources/Info.plist)" ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
done
codesign --verify --strict "$app"
printf '%s\n' "$app"
