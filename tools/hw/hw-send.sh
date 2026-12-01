#!/bin/bash
# hw-send.sh <id> <board> <image.elf> <expected.txt> -- package a job and push it to nucbox3
# Environment: HW_HOST (default tomek@nucbox3), SPINEL_SRC (for provenance),
#   SIZE_LINE (the ch32-size "==" line), RECIPE (free text: how it was built)
set -euo pipefail
id=${1:?id} board=${2:?board} elf=${3:?image.elf} exp=${4:?expected.txt}
HOST=${HW_HOST:-tomek@nucbox3}
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
case "$board" in
  bluepill) OBJCOPY=arm-none-eabi-objcopy; load=0x08002000; baud=115200; timeout=8 ;;
  *) echo "hw-send: unknown board '$board'" >&2; exit 1 ;;
esac
d="$ROOT/build/hw/$id"; rm -rf "$d"; mkdir -p "$d"
cp "$elf" "$d/image.elf"; "$OBJCOPY" -O binary "$elf" "$d/image.bin"; cp "$exp" "$d/expected.txt"
sp_rev=$( [ -n "${SPINEL_SRC:-}" ] && git -C "$SPINEL_SRC" rev-parse --short HEAD 2>/dev/null || echo unknown)
mote_rev=$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || echo unknown)
python3 - "$d/job.json" <<PY
import json,sys,os
json.dump({"id":"$id","board":"$board","image":"image.bin","load_addr":"$load",
  "console_baud":$baud,"timeout_s":$timeout,
  "spinel":"$sp_rev","spinel_src":os.environ.get("SPINEL_SRC",""),"spinel_mote":"$mote_rev",
  "recipe":os.environ.get("RECIPE",""),"size":os.environ.get("SIZE_LINE",""),
  "bin_bytes":os.path.getsize("$d/image.bin")},open(sys.argv[1],"w"),indent=2)
PY
(cd "$d" && sha256sum image.bin image.elf expected.txt job.json > SHA256SUMS)
ssh -o BatchMode=yes "$HOST" "mkdir -p ~/hw-jobs/$id"
rsync -a --delete "$d/" "$HOST:hw-jobs/$id/"
echo "hw job $id ready in ~/hw-jobs/$id ($board, $(stat -c %s "$d/image.bin") B)"
