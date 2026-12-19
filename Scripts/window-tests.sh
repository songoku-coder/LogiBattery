#!/bin/bash
# 独立标识的 UI 测试进程。替身构建使用独立锁及内存设置，绝不查询硬件。
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p .build/ModuleCache dist/1.2.2/tests
out="$(mktemp -d "$PWD/dist/1.2.2/tests/run.XXXXXX")"
echo "$out"
stage="$(mktemp -d "$PWD/.build/window.XXXXXX")"
app="$stage/WindowTests.app"
bin="$app/Contents/MacOS/WindowTests"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp Resources/Info.plist "$app/Contents/Info.plist"
plutil -replace CFBundleIdentifier -string local.sun.logibattery.windowTests "$app/Contents/Info.plist"
plutil -replace CFBundleExecutable -string WindowTests "$app/Contents/Info.plist"
cp Resources/LogiBattery.icns "$app/Contents/Resources/"
for locale in Resources/*.lproj; do
    plutil -lint "$locale/Localizable.strings"
    cp -R "$locale" "$app/Contents/Resources/"
done
xcrun --sdk macosx swiftc -target arm64-apple-macos15.0 -module-cache-path "$PWD/.build/ModuleCache" -O -D WINDOW_TESTS Sources/*.swift Tests/*.swift -o "$bin"
codesign --force --sign - "$app"
export WINDOW_OUTPUT="$out"
echo "$app" > "$out/test-app"
if [[ "${1:-}" == "--screenshots" ]]; then
    "$bin" --screenshots | tee "$out/screenshots.log"
    exit
fi
for phase in write read restore; do
    "$bin" --persistence "$phase" | tee -a "$out/persistence.log"
done
"$bin" --self-test | tee "$out/self-test.log"
"$bin" > "$out/visual.log" 2>&1
cat "$out/visual.log"
grep -q 'PASS: visual tests' "$out/visual.log"
"$bin" --test-login > "$out/window.log" 2>&1 &
pid=$!
for i in {1..50}; do
    [[ ! -f "$out/ready" ]] || break
    sleep 0.2
done
[[ -f "$out/ready" ]] || { cat "$out/window.log"; exit 1; }
result=0
"$bin" || result=$?
[[ "$result" == 75 ]]
echo 'PASS: duplicate launch rejected (75)' | tee "$out/duplicate.log"
last=''
while kill -0 "$pid" 2>/dev/null; do
    if [[ -f "$out/phase" ]]; then
        phase="$(cat "$out/phase")"
        if [[ "$phase" != "$last" ]]; then
            last="$phase"
            if [[ "$phase" == leaks ]]; then
                /usr/bin/leaks "$pid" > "$out/leaks.log" 2>&1 || echo "leaks status=$?" >> "$out/leaks.log"
            fi
            rss="$(ps -p "$pid" -o rss=)"
            threads="$(ps -M -p "$pid" -o pid= | awk 'NF{n++}END{print n}')"
            fds="$(lsof -nP -a -p "$pid" -Ff | awk '/^f[0-9]/{n++}END{print n}')"
            echo "$phase rss_KiB=$rss threads=$threads fd=$fds" | tee -a "$out/resources.log"
        fi
    fi
    sleep 0.2
done
wait "$pid"
cat "$out/window.log"
grep -q 'PASS: finished' "$out/window.log"
if [[ "${1:-}" == "--all" ]]; then
    ./Scripts/smoke.sh --isolated "$out"
fi
