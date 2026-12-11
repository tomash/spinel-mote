# spinel vs mruby/c on ESP32-C3

The same Ruby programs, run under both runtimes on one board. Harness:
`bench/` (`bench/run.sh`, see the header there).

**Setup (2026-11-29).** M5Stamp C3 (ESP32-C3 rev 0.3, 160 MHz, no FPU),
ESP-IDF 5.5, both firmwares built at -O2 (`bench/sdkconfig.bench`). spinel's
prebuilt runtime is -O2. mruby/c is at 0e9c894, with bytecode from mruby
8b37a7f (RITE 0400), its default config (32-bit ints, double floats) and a
160 KB pool. Each time is the best of 3 runs inside one boot. Every result
is checked against CRuby.

Benchmark sizes go through `opaque()`, an identity function the compiler
can't see through. Without it, gcc constant-folded spinel's fib(24) away.

## Speed

| bench | what it exercises | spinel | mruby/c | spinel faster by |
|---|---|---:|---:|---:|
| fib | recursive calls, fib(24) | 0.43 ms | 1963 ms | ~4500x * |
| loop | while loop, int `%` `*` | 75 ms | 4531 ms | 60x |
| sieve_int | Array index/write, int flags | 13 ms | 1047 ms | 80x |
| sieve | same with true/false flags | **out of memory** | 996 ms | - |
| blocks | map / select / each with blocks | 10 ms | 1441 ms | 142x |
| hash | Hash insert + lookup, int keys | 7.8 ms | 3148 ms | 400x ** |
| objects | allocation, ivars, method calls | 23 ms | 1227 ms | 54x |
| str | `String#<<`, interpolation | 28 ms | 234 ms | 8x |
| mandel | double-precision float math | 155 ms | 587 ms | 3.8x |

\* gcc unrolls the double recursion into itself (one `call` left in 323
instructions). That's a real benefit of compiling to C, but this row
measures gcc, not call overhead.
\** mruby/c's Hash looks keys up linearly, so this row mostly shows an
algorithm difference.

How to read it:
- **Typed integer and array code** runs 50-150x faster, the expected
  result for native code against bytecode dispatch.
- **Strings (8x)** are bounded by allocation and copying, which both
  runtimes have to do.
- **Floats (3.8x)**: the C3 has no FPU, so both runtimes spend their time
  in libgcc's soft-float routines.

## Flash

Runtime plus app code, in KB, from the link map. The rest of each firmware
image (ESP-IDF, newlib, and spinel-mote's net/OTA adapters) is left out
because the two firmware shells differ.

| bench | spinel runtime | spinel app (C) | spinel total | mruby/c VM | bytecode | mruby/c total |
|---|---:|---:|---:|---:|---:|---:|
| fib / loop / mandel | 66 | 19-21 | 86-87 | 119 | 1.1-1.3 | 120 |
| objects / str | 87 | 22-23 | 109-110 | 119 | 1.2-1.4 | 120 |
| blocks / hash / sieve | 173-175 | 26-28 | 200-203 | 119 | 1.2-1.3 | 120 |

- **mruby/c** is a flat cost: the VM is ~119 KB, and each program adds about
  1 KB of bytecode.
- **spinel** pays for what the program uses. Integer and float programs come
  in under mruby/c. As soon as a program uses Array or Hash, the runtime
  jumps from 66 KB to about 175 KB, which is the obvious next thing to trim.
- Generated C costs ~20 KB per program here, where bytecode costs ~1 KB. On
  large programs mruby/c pulls ahead on flash. See the sweep below.

### Flash vs program size

`bench/sweep.sh` generates programs with N distinct small methods
(`bench/sweep/gen.rb`), each called once through `opaque()`, and builds both
firmwares (sizes only, no board). There are two mixes:
- **ints**: integer math and branches.
- **mixed**: each method also uses string interpolation, an array literal
  and a one-entry hash.

The table shows runtime + app flash in KB (code plus `.data`). Spinel is at
pin 0e124f7. mruby/c is built with `MAX_SYMBOLS_COUNT=1024` and
`MRBC_SUPPORT_OP_EXT`, which programs this size need.

| N methods | ints: spinel | ints: mruby/c | mixed: spinel | mixed: mruby/c |
|---:|---:|---:|---:|---:|
| 0 | 93 | 125 | 93 | 125 |
| 10 | 95 | 127 | 228 | 127 |
| 25 | 98 | 129 | 235 | 130 |
| 50 | 103 | 132 | 272 | 136 |
| 100 | 118 | 139 | 335 | 146 |
| 200 | 144 | 153 | 466 | 167 |
| 400 | 197 | 185 | 735 | 212 |

Cost per extra method (slope between N=50 and 400):

| | spinel | mruby/c |
|---|---:|---:|
| ints method | 0.27 KB | 0.16 KB |
| mixed method | 1.35 KB | 0.22 KB |

- **ints:** spinel starts ~32 KB smaller and grows ~1.7x faster per method.
  The two meet at **about 290 methods** (interpolated between 200 and 400).
  Integer-only code stays smaller in spinel up to a fairly large program.
- **mixed:** there's no crossover. As soon as a program uses strings, arrays
  and hashes (N=10), spinel pulls in ~109 KB more runtime and ~29 KB of
  fixed app code, and is already ~100 KB bigger than mruby/c. From there it
  grows ~6x faster per method, because each array literal, hash literal and
  interpolation is emitted as inline C, where mruby/c needs a few bytes of
  bytecode.

What this means for spinel on small chips: the runtime's Array/Hash/String
share is a one-time cost, but the per-method cost of collection and string
code is the bigger lever for real apps. Emitting those operations as calls
into shared runtime helpers, rather than inline code, would cut the slope.
That's a speed/size tradeoff, and it could go behind a `-Os`-style flag.

## RAM

| bench | spinel heap peak | mruby/c pool peak |
|---|---:|---:|
| fib / loop / mandel | 0.2 KB | 5.3-6.4 KB |
| objects | 72 KB | 5.7 KB |
| str | 155 KB | 7.5 KB |
| hash | 91 KB | 37 KB |
| blocks | 120 KB | 84 KB |
| sieve_int | 97 KB | 131 KB |

Static RAM: spinel's runtime plus app `.bss`/`.data` is ~17 KB. mruby/c's
VM is ~3 KB plus its fixed pool (160 KB here).

Caveats:
- spinel's figure is the IDF heap's low-water mark, measured from when the
  Ruby body starts. It leaves out what the runtime allocated during init.
  mruby/c's pool peak (from the separate `MEMPROF=1` build) includes VM
  setup.
- spinel's peak follows its GC policy more than its live data: it lets
  garbage pile up to the threshold before it collects (see below). On
  allocation-heavy code (objects, str) that makes it use 10-20x the RAM of
  mruby/c's eagerly freeing allocator. A lower threshold trades speed for
  RAM.
- mruby/c needs one contiguous pool, reserved up front. spinel shares the
  IDF heap, which is split into regions (largest block ~120 KB on the C3).

## Findings for spinel / spinel-mote

1. **The GC never ran on the C3** (fixed in e5ed0f8). spinel's first
   collection triggers at 256 KB, which is more than the heap the C3 has
   free, so str, objects, blocks and sieve all aborted with
   `out of memory`. The firmware now seeds `SPINEL_GC_THRESHOLD_KB` from
   the free heap. The runtime reads that variable in a constructor, so the
   adapter re-runs `sp_alloc_floors_from_env()` after setting it.
2. **`[true, false]` arrays are boxed.** `Array.new(n, true)` followed by
   `a[i] = false` infers a `PolyArray`, because TrueClass and FalseClass
   are different classes. 8001 boxed elements need a 128 KB contiguous
   block, more than the C3 can provide. A bool-array specialization, or
   treating true/false as one type for arrays, would fix both the memory
   and the speed.
3. **Array/Hash pull in ~110 KB of runtime.** It's the largest single flash
   lever.

## Reproduce

    git submodule update --init bench/vendor/mrubyc bench/vendor/mruby
    (cd bench/vendor/mruby && rake MRUBY_CONFIG=<config with mruby-bin-mrbc>)
    BENCH_BOARD=m5stamp_c3 MEMPROF=1 bench/run.sh      # rows -> build/bench/results.tsv
    NOFLASH=1 bench/run.sh                              # sizes only, no board

Not done yet: the T-OI Plus (it doesn't respond to esptool right now), a
flash sweep over growing program sizes to find the crossover, and the
other targets (C6, S3, classic ESP32).
