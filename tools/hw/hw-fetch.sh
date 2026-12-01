#!/bin/bash
# hw-fetch.sh <id> -- pull a finished job back from nucbox3 and show the outcome
set -euo pipefail
id=${1:?id}; HOST=${HW_HOST:-tomek@nucbox3}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"; d="$ROOT/build/hw/$id"; mkdir -p "$d"
rsync -a "$HOST:hw-jobs/$id/" "$d/"
cat "$d/result.json" 2>/dev/null || { echo "no result.json yet"; exit 1; }
[ -f "$d/serial.clean" ] && diff "$d/expected.txt" "$d/serial.clean" && echo "console matches"
