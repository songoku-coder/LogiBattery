#!/bin/bash
# 用相同替身运行指定源码树，测试产物与应用隔离。
set -euo pipefail
cd "$(dirname "$0")/../.."
source_dir="${1:-.}"
mkdir -p dist/1.2.2/tests .build/ModuleCache
out="$(mktemp -d "$PWD/dist/1.2.2/tests/stability.XXXXXX")"
echo "$out"
app="$out/Stability.app"
bin="$app/Contents/MacOS/Stability"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources" "$out/generated"
cp "$source_dir/Resources/Info.plist" "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.sun.logibattery.stability "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string Stability "$app/Contents/Info.plist"
cp -R "$source_dir"/Resources/*.lproj "$app/Contents/Resources/"
python3 Tests/Stability/prepare.py "$source_dir" "$out/generated"
files=()
for file in "$source_dir"/Sources/*.swift; do
    case "$file" in */Battery.swift|*/BatteryMenu.swift|*/Main.swift) continue ;; esac
    files+=("$file")
done
flags=(-O)
if [[ "${TSAN:-0}" == 1 ]]; then
    flags=(-g -sanitize=thread)
    export TSAN_OPTIONS=halt_on_error=1
fi
xcrun --sdk macosx swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/.build/ModuleCache" "${flags[@]}" -D WINDOW_TESTS "${files[@]}" "$source_dir"/Tests/{RenderTests,SelfTests}.swift "$out"/generated/*.swift -o "$bin"
codesign --force --sign - "$app"
export TEST_DIR="$out"
"$bin" --test-login > "$out/result.log" 2>&1 &
pid=$!
last=''
while kill -0 "$pid" 2>/dev/null; do
    if [[ -f "$out/phase" ]]; then
        phase="$(cat "$out/phase")"
        if [[ "$last" != "$phase" ]]; then
            last="$phase"
            rss="$(ps -p "$pid" -o rss=)"
            threads="$(ps -M -p "$pid" -o pid= | awk 'NF{n++} END{print n}')"
            fds="$(lsof -nP -a -p "$pid" -Ff | awk '/^f[0-9]/{n++} END{print n}')"
            echo "$phase rssKiB=$rss threads=$threads fd=$fds" | tee -a "$out/resources.log"
            if [[ "$phase" == leaks ]]; then
                /usr/bin/leaks "$pid" > "$out/leaks.log" 2>&1 || echo "leaks status=$?" >> "$out/leaks.log"
            fi
        fi
    fi
    sleep 0.1
done
rc=0
wait "$pid" || rc=$?
cat "$out/result.log"
[[ "$rc" == 0 ]]
grep -q "PASS: regression" "$out/result.log"
