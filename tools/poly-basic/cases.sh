#!/bin/bash
# cases.sh <spinel-worktree> -- the hand-written cases in cases/: each built
# with -DSP_POLY_BASIC ("b") and without ("f"); reports b vs f, and b vs the
# CRuby 4.0 .expected where one exists (generated with
# ruby --enable-frozen-string-literal). h5's one line differs from CRuby on
# both sides: an upstream puts bug, see HANDOFF.md.
S=$(cd "${1:?spinel worktree}" && pwd); D=$(cd "$(dirname "$0")/cases" && pwd); W=${W:-/tmp/poly-basic-cases}
mkdir -p $W; cd $W
for rb in $D/*.rb; do b=$(basename $rb .rb)
  $S/bin/spinel $rb -S > $b.c 2>/dev/null || { echo "$b: compile failed"; continue; }
  f=$(grep -c '^#define SP_TU_POLY_BASIC' $b.c)
  for v in b f; do d=""; [ $v = b ] && d=-DSP_POLY_BASIC
    cc -O1 -w $d -DSP_INT_OVERFLOW_MODE_RAISE -I$S/lib -I$S/lib/regexp $b.c $S/lib/libspinel_rt.a -lm -lcrypt -o $b.$v 2>$b.$v.err || { echo "$b: cc $v failed"; continue 2; }
    ./$b.$v > $b.$v.out 2>&1; echo "rc=$?" >> $b.$v.out
  done
  s="$b flag=$f $(cmp -s $b.b.out $b.f.out && echo same || echo DIFF)"
  [ -f $rb.expected ] && s="$s cruby=$(head -n -1 $b.b.out | cmp -s $rb.expected - && echo ok || echo DIFF)"
  echo "$s"
done
