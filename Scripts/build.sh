#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
version="$(plutil -extract CFBundleShortVersionString raw Resources/Info.plist)"
base="$PWD/dist/$version"
mkdir -p .build/ModuleCache "$base"
stage="$(mktemp -d "$PWD/.build/stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
app="$stage/LogiBattery.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/LogiBattery.icns "$app/Contents/Resources/LogiBattery.icns"
plutil -lint "$app/Contents/Info.plist"
for locale in Resources/*.lproj; do
    plutil -lint "$locale/Localizable.strings"
    cp -R "$locale" "$app/Contents/Resources/"
done
xcrun --sdk macosx swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/.build/ModuleCache" -O Sources/*.swift Tests/*.swift -o "$app/Contents/MacOS/LogiBattery"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
dest="$base"
if [[ -e "$dest/LogiBattery.app" ]]; then
    dest="$(mktemp -d "$dest/rebuild.XXXXXX")"
fi
mv "$app" "$dest/LogiBattery.app"
output="$dest/LogiBattery.app"
printf '%s\n' "${output#"$base"/}" > "$stage/latest-app.txt"
mv "$stage/latest-app.txt" "$base/latest-app.txt"
printf '%s\n' "$dest/LogiBattery.app"
