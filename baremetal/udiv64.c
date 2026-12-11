/* baremetal/udiv64.c -- small 64-bit unsigned division for rv32.
 *
 * spinel's Integer is 64-bit, so printing one (sp_int_to_s, the mini
 * inspect, tinystdio) divides 64 by 64 bits. libgcc's __udivdi3 and
 * __umoddi3 are ~1.65 KB plus a 256 B count-leading-zeros table; this
 * shift-subtract loop is ~150 B. It takes up to 64 steps where the
 * operands don't fit 32 bits (both 32-bit: one hardware divide), which
 * only matters for heavy 64-bit arithmetic, not for printing. Linked ahead
 * of libgcc, so libgcc's are not pulled in. Checked against the compiler's
 * own division on ~20 million operand pairs, edge values included. */
typedef unsigned long long u64;
static u64 udivmod(u64 n, u64 d, u64 *rem) {
  if ((n >> 32) == 0 && (d >> 32) == 0) {
    unsigned a = (unsigned)n, b = (unsigned)d;
    if (rem) *rem = a % b;
    return a / b;
  }
  u64 q = 0, r = 0;
  for (int i = 63; i >= 0; i--) {
    r = (r << 1) | ((n >> i) & 1u);
    if (r >= d) { r -= d; q |= (u64)1 << i; }
  }
  if (rem) *rem = r;
  return q;
}
u64 __udivdi3(u64 n, u64 d) { return udivmod(n, d, 0); }
u64 __umoddi3(u64 n, u64 d) { u64 r; udivmod(n, d, &r); return r; }
