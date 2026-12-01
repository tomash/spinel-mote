# QT Py (32 KB) measurement: the tower commits on top of mcu-32k-m2 (2026-12-01)

Three configs, rv32imac, the `target/ch32v203g6` recipe (`--exceptions=abort`,
`-DSP_EXC_ABORT`, FLASH_KB=32 RAM_KB=10) with `-DSP_NO_NONBLOCK_STDOUT` (now
in that branch's `tiny.defs`, b5caf23):

- **m2**: spinel `mcu-32k-m2` (35004d5ce), that branch's `tiny.defs`;
- **m2 + 4 defs**: the same compiler with `SP_HASH_INIT_CAP=4`,
  `SP_ARRAY_INIT_CAP=4`, `SP_STR_CHAR_CACHE=0`, `SP_POLY_BASIC=1` added
  to `tiny.defs` (local only);
- **combo + 4 defs**: spinel `combo-qtpy-2` (fe03d49c7: 35004d5ce + the
  three tower commits, cherry-picked cleanly), same defs.

`combo-qtpy` (d99fb92b0) is stale: it was cut before m2's 6d313bc80
(FrozenError through the inspect hook), so `h2` linked the full render
bank there (131 KB). Use `combo-qtpy-2`.

Flash in KB (✓ = fits 32 KB). `*`: links only with `measure-stubs.c`
(poll/socket/uid stubs, for the number; these programs reach the I/O and
thread paths). `gs` (rescue) and `hk2` (a Bignum literal) don't compile
under `--exceptions=abort --no-bigint`.

| program | m2 | m2 + 4 defs | combo + 4 defs | combo vs m2 | static RAM m2 -> combo |
|---|---:|---:|---:|---:|---:|
| puts_int | 18.0 | 18.0 | 18.0 ✓ | +0.0 | 3.4 -> 3.4 |
| blink | 18.2 | 18.2 | 18.2 ✓ | +0.0 | 3.4 -> 3.4 |
| ffi_ns | 19.9 | 19.9 | 19.9 ✓ | +0.0 | 3.4 -> 3.4 |
| arr_index | 21.2 | 21.2 | 21.2 ✓ | +0.0 | 3.4 -> 3.4 |
| arr_each | 21.2 | 21.2 | 21.2 ✓ | +0.0 | 3.4 -> 3.4 |
| arr_sum | 21.5 | 21.5 | 21.5 ✓ | +0.0 | 3.4 -> 3.4 |
| strarr_p | 21.9 | 21.9 | 21.9 ✓ | +0.0 | 3.5 -> 3.5 |
| arr_p | 22.0 | 22.0 | 22.0 ✓ | +0.0 | 3.4 -> 3.4 |
| hello | 23.3 | 23.3 | 23.3 ✓ | +0.0 | 3.6 -> 3.6 |
| raise_abort | 23.5 | 23.5 | 23.5 ✓ | +0.0 | 3.5 -> 3.5 |
| inspect_mini | 28.4 | 28.4 | 28.4 ✓ | +0.0 | 4.2 -> 4.2 |
| exit_hook | 28.9 | 28.9 | 28.9 ✓ | +0.0 | 4.7 -> 4.7 |
| arrays | 29.5 | 29.5 | 29.5 ✓ | -0.0 | 3.6 -> 3.6 |
| feat_interp | 123.3 | 51.3 | 52.6 | -70.7 | 4.5 -> 4.0 |
| h2 | 130.9 | 59.3 | 60.6 | -70.3 | 21.5 -> 4.2 |
| h1* | 138.5 | 50.9 | 52.2 | -86.3 | 5.8 -> 4.1 |
| feat_join* | 138.5 | 137.9 | 53.6 | -84.9 | 5.9 -> 4.0 |
| e11 | 156.0 | 155.4 | 68.4 | -87.6 | 4.6 -> 4.0 |
| e5 | 156.1 | 155.4 | 68.4 | -87.7 | 4.6 -> 4.0 |
| e4 | 156.1 | 155.4 | 68.4 | -87.7 | 4.6 -> 4.0 |
| e3 | 156.1 | 155.4 | 68.4 | -87.7 | 4.6 -> 4.0 |
| e2 | 156.1 | 155.4 | 68.4 | -87.7 | 4.6 -> 4.0 |
| e10* | 160.5 | 159.7 | 68.2 | -92.2 | 4.6 -> 4.0 |
| feat_eq | 163.1 | 163.4 | 52.1 | -111.0 | 4.5 -> 3.9 |
| h3* | 168.9 | 168.3 | 56.3 | -112.6 | 5.7 -> 4.0 |
| e6 | 170.9 | 170.3 | 66.5 | -104.4 | 4.6 -> 4.0 |
| e9* | 173.2 | 172.7 | 66.9 | -106.3 | 6.0 -> 4.0 |
| e1 | 173.7 | 173.1 | 69.9 | -103.8 | 4.6 -> 4.1 |
| e7 | 173.7 | 173.1 | 69.9 | -103.8 | 4.6 -> 4.1 |
| hk | 174.4 | 174.6 | 140.2 | -34.1 | 4.7 -> 4.2 |
| e12 | 174.7 | 174.1 | 111.0 | -63.7 | 4.6 -> 4.0 |
| ce3 | 175.3 | 175.6 | 54.8 | -120.5 | 4.6 -> 4.0 |
| ce1 | 175.3 | 175.6 | 54.8 | -120.5 | 4.6 -> 4.0 |
| ce4 | 178.0 | 178.2 | 54.3 | -123.6 | 4.6 -> 4.0 |
| ce2 | 178.0 | 178.2 | 54.4 | -123.6 | 4.6 -> 4.0 |
| gs3 | 178.6 | 178.8 | 66.9 | -111.6 | 4.6 -> 4.0 |
| gs2 | 179.3 | 179.6 | 67.9 | -111.4 | 4.6 -> 4.0 |
| e8 | 179.7 | 179.9 | 69.6 | -110.0 | 4.6 -> 4.0 |
| h5* | 181.1 | 168.6 | 63.4 | -117.6 | 5.8 -> 4.1 |
| feat_sort* | 192.7 | 180.2 | 56.4 | -136.3 | 5.7 -> 4.0 |
| feat_fmt | 193.2 | 193.5 | 111.2 | -82.0 | 4.6 -> 4.0 |
| h4* | 205.1 | 205.0 | 85.7 | -119.4 | 23.0 -> 4.5 |
| fm* | 210.9 | 211.2 | 119.9 | -91.0 | 6.4 -> 4.7 |
| jse* | 223.6 | 223.9 | 167.0 | -56.6 | 6.5 -> 4.7 |
| ar1* | 304.7 | 305.0 | 212.0 | -92.7 | 6.5 -> 5.7 |

Reading it:

- The QT Py's own programs (size32, qemu-terse, blink, hello) are byte for
  byte the same size in all three configs: the commits cost nothing where
  they don't apply.
- The 4 defs alone take the simple Hash programs (h1, h2, feat_interp) to
  ~51-59 KB; the tower commits do that for everything that does arithmetic,
  comparison, join, sort or `==` on untyped values (−70 to −136 KB), and
  cost ~1.3 KB on the programs the defs had already shrunk.
- Nothing with a Hash fits 32 KB yet: the smallest is 52 KB. What is left
  in them is the next work, starting with Float (see HANDOFF.md, step 4).
- qemu-terse suite on combo-qtpy-2 (qemu 11.1.3, 4 KB heap): arrays, exit_hook, ffi_ns, inspect_mini pass; raise_abort traps with the right output but fails on qemu's own "uncaught target signal 5 ... core dumped" line, which tools/ch32-qemu.sh does not filter (it filters only timeout's). m2 fails the same way: a harness/qemu-version issue on the g6 branch, not the commits.
