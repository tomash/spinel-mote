#!/bin/bash
# regress-default.sh <new-spinel> <old-spinel> [jobs] -- default-mode (no
# SP_POLY_BASIC) regression for the library changes: tests touching hashes,
# format, equality, structs, ranges, built by both compilers and compared with
# their .expected. Prints SAME(ok|bad|cc) or CHANGED new=.. old=.. per test.
N=$(cd "${1:?new}" && pwd); O=$(cd "${2:?old}" && pwd); J=${3:-$(nproc)}; W=${W:-/tmp/poly-basic-regress}
export N O W; rm -rf "$W"; cd "$N/test"
one() {
  t=$1; b=$(basename $t .rb); d=$W/$b; mkdir -p $d
  [ -f $t.expected ] || { rm -rf $d; return; }
  args=""; [ -f $t.args ] && args=$(cat $t.args); in=/dev/null; [ -f $t.stdin ] && in=$PWD/$t.stdin
  r=""
  for v in new old; do S=$([ $v = new ] && echo $N || echo $O)
    if timeout 120 $S/bin/spinel $t -o $d/$v >/dev/null 2>&1; then (cd $d && timeout 20 ./$v $args < $in > $v.out 2>&1); cmp -s $d/$v.out $t.expected && r="$r ok" || r="$r bad"; else r="$r cc"; fi
  done
  set -- $r; if [ "$1" = "$2" ]; then echo "SAME($1) $b"; rm -rf $d; else echo "CHANGED new=$1 old=$2 $b"; fi
}
export -f one
ls *.rb | grep -iE 'hash|format|sprintf|printf|eql|uniq|tally|group|key|fmt|equal|struct|range' | xargs -P$J -I{} bash -c 'one {}'
echo DONE
