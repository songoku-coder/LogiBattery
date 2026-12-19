#!/bin/bash
# Run from a logged-in GUI session, with other LogiBattery copies closed.
set -euo pipefail
cd "$(dirname "$0")/.."
app="$PWD/dist/1.1.0/LogiBattery.app"
bin="$app/Contents/MacOS/LogiBattery"
processes() {
  ps -axo pid=,command= | awk -v app="$bin" '{p=$1; sub(/^[[:blank:]]*[0-9]+[[:blank:]]+/, ""); if (index($0, app" --smoke-test")==1) print p}'
}
"$bin" --lock-check >/dev/null
mkdir -p reports
stamp="$(date '+%Y%m%d-%H%M%S')"
log="reports/smoke-$stamp.log"
printf '# 实机短时运行原始记录\n' > "$log"
open -g "$app" --args --smoke-test
pid=''
for i in 1 2 3 4 5; do
  pid="$(processes)"
  [[ -z "$pid" ]] || break
  sleep 1
done
[[ "$pid" =~ ^[0-9]+$ ]]
printf 'pid=%s; app launched via LaunchServices\n' "$pid" >> "$log"
set +e
"$bin" --lock-check >> "$log" 2>&1
result=$?
set -e
printf 'second instance lock-check exit=%s; expected=75\n' "$result" >> "$log"
[[ "$result" == 75 ]]
open -gn "$app" --args --smoke-test
sleep 2
[[ "$(processes)" == "$pid" ]]
printf 'duplicate LaunchServices launch: original instance only\n' >> "$log"
for index in 1 2 3 4 5 6 7; do
  date '+%H:%M:%S %z'
  ps -p "$pid" -o '%cpu=,rss=,etime='
  printf 'thread rows: '
  ps -M -p "$pid" -o pid= | awk 'NF{n++}END{print n}'
  if [[ "$index" == 2 ]]; then
    /usr/bin/leaks "$pid" > "reports/leaks-$stamp.log" 2>&1 || true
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
