#!/bin/bash
# bench/sweep.sh -- flash cost vs program size, spinel vs mruby/c (sizes only,
# no board). For each mix (ints, mixed) and N methods, generate a program with
# bench/sweep/gen.rb, build both firmwares, and append the runtime + app flash
# to build/bench/sweep.tsv. Takes ~1 min per point on 2 cores.
#   SWEEP_N="0 10 25 50 100 200 400"  SWEEP_MIX="ints mixed"
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; B="$ROOT/bench"
DIR="$ROOT/build/bench/sweep"; RES="$ROOT/build/bench/sweep.tsv"
mkdir -p "$DIR"; rm -f "$DIR"/*.rb
names=()
for mix in ${SWEEP_MIX:-ints mixed}; do
  for n in ${SWEEP_N:-0 10 25 50 100 200 400}; do
    ruby "$B/sweep/gen.rb" "$mix" "$n" > "$DIR/${mix}_$(printf %03d "$n").rb"
    names+=("${mix}_$(printf %03d "$n")")
  done
done
NOFLASH=1 BENCH_RB_DIR="$DIR" BENCH_RESULTS="$RES" "$B/run.sh" "${names[@]}"
# Summary: runtime + app flash (KB) per runtime, side by side.
python3 - "$RES" <<'PY'
import sys, re, collections
rows = collections.defaultdict(dict)
for line in open(sys.argv[1]):
    f = line.rstrip("\n").split("\t")
    if len(f) < 5: continue
    kv = dict(re.findall(r"(\w+)=(\d+)", f[4]))
    if "rt_flash" not in kv: continue
    rows[f[2]][f[1]] = (int(kv["rt_flash"]) + int(kv["rt_data"]) + int(kv["app_flash"]) + int(kv["app_data"])) / 1024
print(f"{'program':12} {'spinel KB':>10} {'mrubyc KB':>10}")
for name in sorted(rows):
    r = rows[name]
    print(f"{name:12} {r.get('spinel', 0):10.1f} {r.get('mrubyc', 0):10.1f}")
PY
