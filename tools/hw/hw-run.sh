#!/bin/bash
# hw-run.sh <job-dir> -- on nucbox3: verify, flash, capture the console, write result.json
# The flash sequence comes from the table below by board name, never from the job.
set -uo pipefail
d=$(cd "${1:?job dir}" && pwd)
cd "$d"
sha256sum -c --quiet SHA256SUMS || { echo '{"ok":false,"stage":"verify"}' > result.json; exit 1; }
board=$(python3 -c 'import json;print(json.load(open("job.json"))["board"])')
baud=$(python3 -c 'import json;print(json.load(open("job.json"))["console_baud"])')
tmo=$(python3 -c 'import json;print(json.load(open("job.json"))["timeout_s"])')
port=$(awk -v b="$board" '$1==b{print $2}' ~/hw-jobs/ports.conf 2>/dev/null)
[ -n "$port" ] && [ -e "$port" ] || { echo "{\"ok\":false,\"stage\":\"port\",\"board\":\"$board\"}" > result.json; exit 1; }
stty -F "$port" "$baud" raw -echo
: > serial.log
case "$board" in
  bluepill)
    # capture from before the reset so the first line is not lost
    timeout $((tmo + 10)) cat "$port" > serial.log & cap=$!
    { uhubctl -l 1-3 -p 1 -a off; uhubctl -l 2-3 -p 1 -a off; sleep 1
      uhubctl -l 1-3 -p 1 -a on;  uhubctl -l 2-3 -p 1 -a on
      for i in $(seq 100); do lsusb -d 1eaf:0003 >/dev/null && break; sleep 0.05; done
      dfu-util -d 1eaf:0003 -a 2 -D image.bin -R; } > flash.log 2>&1
    frc=$?
    sleep "$tmo"; kill $cap 2>/dev/null; wait $cap 2>/dev/null ;;
  *) echo "{\"ok\":false,\"stage\":\"board\",\"board\":\"$board\"}" > result.json; exit 1 ;;
esac
tr -d '\r' < serial.log > serial.clean
match=false; diff -q expected.txt serial.clean >/dev/null && match=true
# a console that kept printing past the expected lines still matches on its prefix
[ $match = false ] && head -n "$(wc -l < expected.txt)" serial.clean | diff -q expected.txt - >/dev/null && match=prefix
ok=false; [ $frc -eq 0 ] && [ $match != false ] && ok=true
printf '{"ok":%s,"flash_rc":%d,"match":"%s","board":"%s","port":"%s","when":"%s"}\n' \
  $ok $frc $match "$board" "$port" "$(date -Is)" > result.json
cat result.json
