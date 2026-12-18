#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache dist
stage="$(mktemp -d "$PWD/.build/stage.XXXXXX")"
trap 'rm -rf -- "$stage"' EXIT
app="$stage/LogiBattery.app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
cp Resources/LogiBattery.icns "$app/Contents/Resources/LogiBattery.icns"
plutil -lint "$app/Contents/Info.plist"
xcrun --sdk macosx swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/.build/ModuleCache" -O Sources/*.swift Tests/*.swift -o "$app/Contents/MacOS/LogiBattery"
codesign --force --sign - "$app"
codesign --verify --strict "$app"
if [[ -e dist/LogiBattery.app ]]; then mv dist/LogiBattery.app "$stage/previous.app"; fi
if ! mv "$app" dist/LogiBattery.app; then
  [[ ! -e "$stage/previous.app" ]] || mv "$stage/previous.app" dist/LogiBattery.app
  exit 1
fi
printf '%s\n' "$PWD/dist/LogiBattery.app"
