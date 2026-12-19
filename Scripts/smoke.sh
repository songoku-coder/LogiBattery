#!/bin/bash
# Run from a logged-in GUI session, with other LogiBattery copies closed.
set -euo pipefail
cd "$(dirname "$0")/.."
if [[ "${1:-}" == --isolated ]]; then
  logs="$2"
  app="$(cat "$logs/test-app")"
  [[ "$app" == "$PWD"/.build/window.*/WindowTests.app ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
  [[ "$(plutil -extract CFBundleIdentifier raw "$app/Contents/Info.plist")" == local.sun.logibattery.windowTests ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
  bin="$app/Contents/MacOS/WindowTests"
  description="独立测试程序，模拟读数及设置"
else
  [[ $# == 0 || ( $# == 1 && "$1" == --check-only ) ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
  app="$(./Scripts/latest-build.sh)"
  bin="$app/Contents/MacOS/LogiBattery"
  logs="$(dirname "$app")/tests"
  description="正式版本短时运行"
  echo "检查最新构建 $app"
  shasum -a 256 "$bin"
  python3 Scripts/check-localizations.py "$app"
  if [[ "${1:-}" == --check-only ]]; then exit 0; fi
fi
processes() {
  ps -axo pid=,command= | awk -v app="$bin" '{p=$1; sub(/^[[:blank:]]*[0-9]+[[:blank:]]+/, ""); if (index($0, app" --smoke-test")==1) print p}'
}
"$bin" --lock-check >/dev/null
mkdir -p "$logs"
stamp="$(date '+%Y%m%d-%H%M%S')"
log="$logs/smoke-$stamp.log"
printf '# %s\napp=%s\n' "$description" "$app" > "$log"
open -g "$app" --args --smoke-test
pid=''
for i in 1 2 3 4 5; do
  pid="$(processes)"
  [[ -z "$pid" ]] || break
  sleep 1
done
[[ "$pid" =~ ^[0-9]+$ ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
printf 'pid=%s; app launched via LaunchServices\n' "$pid" >> "$log"
set +e
"$bin" --lock-check >> "$log" 2>&1
result=$?
set -e
printf 'second instance lock-check exit=%s; expected=75\n' "$result" >> "$log"
[[ "$result" == 75 ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
open -gn "$app" --args --smoke-test
sleep 2
[[ "$(processes)" == "$pid" ]] || { echo "检查失败，停止执行（$0 第 $LINENO 行）" >&2; exit 1; }
printf 'duplicate LaunchServices launch: original instance only\n' >> "$log"
for index in 1 2 3 4 5 6 7; do
  date '+%H:%M:%S %z'
  ps -p "$pid" -o '%cpu=,rss=,etime='
  printf 'thread rows: '
  ps -M -p "$pid" -o pid= | awk 'NF{n++}END{print n}'
  if [[ "$index" == 2 ]]; then
    /usr/bin/leaks "$pid" > "$logs/leaks-$stamp.log" 2>&1 || true
  fi
  [[ "$index" == 7 ]] || sleep 9
done >> "$log"
for index in $(seq 1 30); do
  if ! ps -p "$pid" -o pid= | grep -q '[0-9]'; then
    printf 'NSApp timed termination: verified\n' >> "$log"
    cat "$log"
    exit 0
  fi
  sleep 1
done
echo 'App did not exit before observation limit'; exit 1
