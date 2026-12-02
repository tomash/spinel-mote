#!/bin/bash
# corpus-diff.sh <spinel-worktree> [jobs] -- every test/*.rb whose generated C
# gets SP_TU_POLY_BASIC, built with -DSP_POLY_BASIC and without the flag;
# prints SAME/DIFF/CC-<side> per test. Expected DIFFs (documented SP_POLY_BASIC
# limit, runtime-made Rational/Complex/Bignum/Symbol-Range values print
# "#<Object>"): int_min_min_sum_compact_pack math_sqrt_complex_from_pow_method
# numeric_convert_exception_false symbol_inspect_control_byte symbol_range_enum
# integer_round_negative_digits_bignum int_round_large_precision (since the
# 2026-12-02 rebase: Integer#round to a Bignum)
S=$(cd "${1:?spinel worktree}" && pwd); J=${2:-$(nproc)}; W=${W:-/tmp/poly-basic-diff}
export S L=$S/lib W; rm -rf "$W"; cd "$S/test"
one() {
  t=$1; b=$(basename $t .rb); d=$W/$b; mkdir -p $d
  timeout 60 ../bin/spinel $t -S > $d/f.c 2>/dev/null || { rm -rf $d; return; }
  grep -q '^#define SP_TU_POLY_BASIC' $d/f.c || { rm -rf $d; return; }
  grep -v '^#define SP_TU_POLY_BASIC\|^#define SP_TU_BASIC_NO_FLOAT' $d/f.c > $d/n.c
  args=""; [ -f $t.args ] && args=$(cat $t.args); in=/dev/null; [ -f $t.stdin ] && in=$PWD/$t.stdin
  for v in f n; do
    cc -O1 -w -I$L -I$L/regexp -DSP_INT_OVERFLOW_MODE_RAISE $([ $v = f ] && echo -DSP_POLY_BASIC) $d/$v.c $L/libspinel_rt.a -lm -lcrypt -o $d/$v 2>$d/$v.err || { echo "CC-$v $b"; return; }
    (cd $d && timeout 20 ./$v $args < $in > $v.out 2>&1; echo "rc=$?" >> $v.out)
  done
  if cmp -s $d/f.out $d/n.out; then echo "SAME $b"; rm -rf $d; else echo "DIFF $b"; fi
}
export -f one
ls *.rb | xargs -P$J -I{} bash -c 'one {}'
echo DONE
