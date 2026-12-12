# Slow code: the runtime's rarely run code in the QT Py's slow flash

The CH32V203G6 runs its first 32 KB of flash from a zero-wait copy. The rest
of the 224 KB die runs in place, 17 to 38 times slower ([xflash.md](xflash.md)
has the measurements). With `SLOW_TIER` set, `tools/qtpy-build.sh` links
code that a program rarely runs into the next 32 KB (0x08008000-0x0800FFFF).
That frees room in the fast 32 KB, and a program that didn't fit at all now
does.

```sh
SLOW_TIER=a tools/qtpy-build.sh app/qtpy/hello.rb   # cold code to slow flash
SLOW_TIER=b tools/qtpy-build.sh app/qtpy/hello.rb   # and the collector, type dispatch
tools/qtpy-run.py build/qtpy/hello.bin              # one image, flashed as before
```

Use tier A: it costs nothing measurable. Tier B frees about 5.5 KB more,
but makes any code that allocates 3 to 5 times slower.

## What it buys (KB, fast + slow)

| program | no slow code | tier A | tier B |
|---|---:|---:|---:|
| hello | 25.1 | 16.8 + 7.3 | |
| arrays | 29.5 | 19.9 + 15.2 | |
| slow_bench | 28.0 | 18.6 + 10.2 | 13.0 + 15.6 |
| kbloop (a keyboard-shaped scan loop) | 41.9, doesn't fit | 20.7 + 26.1 | slow part over 32 KB |

The slow part counts code plus the load copy of `.data` (also kept in slow
flash; crt0 copies it to RAM at reset).

## What it costs (microseconds, measured on the board)

`app/qtpy/slow_bench.rb` times each phase with SysTick. All three builds
print the same results, and two runs of each gave the same times to within
0.1%.

| phase | no slow code | tier A | tier B |
|---|---:|---:|---:|
| integer loop, 20 000 turns | 10 000 | 10 000 | 10 417 |
| 300 interpolated strings | 11 967 | 11 953 | 41 395 (3.5x) |
| 400 small Arrays dropped (the collector runs) | 10 640 | 10 616 | 50 436 (4.7x) |
| 50 `Array#inspect` | 3 577 | 3 568 | 16 957 (4.7x) |
| key scan, 30 keys x 100 passes | 1 718 | 1 719 | 1 719 |
| 20 `puts` over USB | 14 634 | 14 639 | 16 683 |
| reset to the first Ruby line | ~480 000 | same | same |

Reset to the first Ruby line is mostly the wait for the host to open the USB
console, so slow code doesn't change it.

The first version of tier A made the string phase 7x slower: interpolation
runs Integer-to-String formatting, and its functions matched the inspect and
`*_slow` patterns. They are now kept fast, which costs about 1 KB of fast
flash.

## How the split was chosen

From execution counts, not by guessing:

1. Build a program for qemu with the QT Py's flags (`tools/ch32-qemu.sh`'s
   build).
2. Run it under `qemu-riscv32 -d exec,nochain -D log`, which logs every
   translated block it executes.
3. Map the block addresses to functions with `nm -S`.

In a keyboard-shaped loop, 83% of the linked code never ran. The classes it
falls into became name patterns, so a new program gets the same split
without being profiled:

- **`slow-cold.ld` (tier A):**
  - what GCC already marks cold (`.text.unlikely`, `.text.startup`);
  - raising and reporting exceptions; under `--exceptions=abort`, a raise
    runs once, on the way out;
  - class names and the built-in class hierarchy, which error messages use;
  - inspect and printf;
  - Spinel's own start-up and exit code;
  - growth and miss paths (`*_grow`, `*_slow`, `*_set_cap`, nil bitmaps,
    realloc);
  - string constants, error tables, and the USB descriptors.
- **`slow-warm.ld` (tier B, on top of A):**
  - the garbage collector and `free`;
  - type dispatch over boxed values (`is_a?`, poly comparison).

  Either may never run in a given program, or may run constantly.
- **`slow-keep.ld`:** functions that a pattern names but that run on the
  happy path. They stay fast because ld places a section with the first
  statement that matches it, and `.text` (with this list) comes before
  `.slow`. Today it holds only `sp_slab_alloc_slow`: with `SP_NO_SLAB` set,
  that is the normal allocation path.

## Rules the layout keeps

- **The board's start-up and USB stay fast.** Until USB is up, a fault can
  neither be reported nor reflashed over: only the BOOT button gets the
  board back.
- **`.data`'s load copy is word-aligned.** crt0 copies it with `lw`, and a
  misaligned copy faulted before USB came up. That bricked the board twice
  while this was being built. `ch32v203g6-slow.ld` aligns `.slow`'s end to 8
  and asserts the alignment.
- **Code that runs while the flash is busy, or that times itself, stays
  fast.** That means `xflash.c`, `selfflash.c`, `pixel_calibrate`, the
  per-byte console path, and the trap printers.
- **Self-flash writes up to 64 KB.** It erases the second 32 KB block only
  for an image longer than 32 KB. The data store (`xflash.c`) starts after
  the slow region, at 0x08010000.

## Checked on the board

- All ten board programs (`hello`, `pixel`, `raise`, `arrays`,
  `exit_hook`, `ffi_ns`, `inspect_mini`, `raise_abort`, `xflash_demo`,
  `xflash_text`) give their expected output under tier A and under tier B.
- kbloop, under tier A, prints the same output as under qemu.

## Not done yet

- **A bigger slow region.** kbloop's tier-B slow part overflows 32 KB by
  about 1 KB. Growing the region shrinks the store, and needs a third erase
  block in self-flash.
- **More happy-path checks.** The patterns are tested against these programs
  and the benchmark. A program with a hot path they don't cover would show
  up as an unexpected slowdown; time it with `slow_bench.rb`'s `t_lap`.
