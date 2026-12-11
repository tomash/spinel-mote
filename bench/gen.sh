#!/bin/bash
# bench/gen.sh <runtime> <name> -- print the full program for one benchmark.
# runtime: spinel (FFI timer prelude) or mrubyc (now_us is a C method).
set -euo pipefail
D="$(cd "$(dirname "$0")" && pwd)"
rt=$1 name=$2
cat "$D/prelude_$rt.rb"
echo "BENCH_NAME = \"$name\""
cat "${BENCH_RB_DIR:-$D/rb}/$name.rb" "$D/footer.rb"
