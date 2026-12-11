#!/bin/bash
# bench/run.sh [bench...] -- build, flash and time each benchmark under both
# spinel and mruby/c on one ESP32-C3 board; append rows to build/bench/results.tsv.
#
# Env: BENCH_BOARD (boards.local name, default t_oi_plus), RUNTIMES ("spinel mrubyc"),
#      NOFLASH=1 builds only (sizes, no timing),
#      BENCH_RB_DIR=dir reads the programs from dir instead of bench/rb,
#      BENCH_RESULTS=file appends there instead of build/bench/results.tsv,
#      MEMPROF=1 adds a second mruby/c pass with pool profiling (peak bytes).
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/.." && pwd)"; B="$ROOT/bench"; OUT="$ROOT/build/bench"
BOARD="${BENCH_BOARD:-t_oi_plus}"
PORT="$(awk -v b="$BOARD" '$1==b {print $3}' "$ROOT/boards.local")"
[[ -n "$PORT" ]] || { echo "no board $BOARD in boards.local" >&2; exit 2; }
steps="build flash"
if [[ "${NOFLASH:-0}" == 1 ]]; then steps=build
elif [[ ! -e "$PORT" ]]; then echo "board $BOARD not present at $PORT (NOFLASH=1 for sizes only)" >&2; exit 2; fi
XGCC="$HOME/.espressif/tools/riscv32-esp-elf/esp-14.2.0_20260121/riscv32-esp-elf/bin/riscv32-esp-elf-gcc"
MRBC="$B/vendor/mruby/build/host/bin/mrbc"
benches=("$@"); [[ ${#benches[@]} -gt 0 ]] || benches=($(cd "${BENCH_RB_DIR:-$B/rb}" && ls *.rb | sed 's/\.rb$//'))
mkdir -p "$OUT"
source "$HOME/esp/esp-idf-v5.5/export.sh" >/dev/null 2>&1
# mruby/c generates its builtin symbol tables with ruby (src/Makefile autogen).
[[ -f "$B/vendor/mrubyc/src/_autogen_builtin_symbol.h" ]] || make -C "$B/vendor/mrubyc/src" autogen >/dev/null
idf() { taskset -c 0-1 idf.py "$@"; }

APP_C="$ROOT/firmware/main/app.c"
[[ -f "$APP_C" ]] && cp "$APP_C" "$OUT/.app.c.keep"
trap '[[ -f "$OUT/.app.c.keep" ]] && mv "$OUT/.app.c.keep" "$APP_C"' EXIT

run_one() {  # rt name pass
  local rt=$1 name=$2 pass=$3 dir bdir log
  "$B/gen.sh" "$rt" "$name" > "$OUT/$name.$rt.rb"
  if [[ $rt == spinel ]]; then
    "$ROOT/vendor/spinel/spinel" "$OUT/$name.$rt.rb" -S --cc="$XGCC" > "$APP_C"
    dir="$ROOT/firmware"; bdir=build-bench
    defs="sdkconfig.defaults;$B/sdkconfig.bench"; elf=spinel_mote_app
  else
    "$MRBC" -B app_mrb -o "$B/mrubyc-fw/main/app_mrb.c" "$OUT/$name.$rt.rb"
    dir="$B/mrubyc-fw"; bdir=build${pass:+-$pass}
    defs="sdkconfig.defaults;$B/sdkconfig.bench"; elf=mrubyc_bench
  fi
  log="$OUT/$name.$rt${pass:+.$pass}"
  ( cd "$dir" && IDF_TARGET=esp32c3 idf -B "$bdir" -D SDKCONFIG="$bdir/sdkconfig" \
      -D SDKCONFIG_DEFAULTS="$defs" -D IDF_TARGET=esp32c3 -p "$PORT" $steps ) \
      > "$log.build.log" 2>&1 || { echo "!! $rt $name build/flash failed: $log.build.log"; return 0; }
  if [[ $steps == build ]]; then : > "$log.serial.log"
  else python3 "$B/capture.py" "$PORT" 120 > "$log.serial.log" || true; fi
  local line mem sz bin
  line="$(grep -a '^BENCH ' "$log.serial.log" | tail -1 || true)"
  mem="$(grep -a '^BENCHMEM' "$log.serial.log" | tail -1 | cut -d' ' -f2- || true)"
  sz="$(python3 "$B/sizes.py" "$dir/$bdir/$elf.map")"
  bin="$(stat -c %s "$dir/$bdir/$elf.bin")"
  if [[ -z "$line" && $steps == build ]]; then line="BENCH $name us=- result=-"
  elif [[ -z "$line" ]]; then
    echo "!! $rt $name: no result, tail of $log.serial.log:"; tail -5 "$log.serial.log"
    line="BENCH $name us=FAIL result=-"
  fi
  printf '%s\t%s\t%s\t%s\tbin=%s %s %s\n' "$(date -Is)" "$rt${pass:+-$pass}" "$name" \
    "$(echo "$line" | cut -d' ' -f3-)" "$bin" "$mem" "$sz" | tee -a "${BENCH_RESULTS:-$OUT/results.tsv}"
}

WANT_MEMPROF="${MEMPROF:-0}"; unset MEMPROF
for name in "${benches[@]}"; do
  for rt in ${RUNTIMES:-spinel mrubyc}; do
    run_one "$rt" "$name" ""
    if [[ $rt == mrubyc && "$WANT_MEMPROF" == 1 ]]; then
      MEMPROF=1 run_one mrubyc "$name" memprof
    fi
  done
done
