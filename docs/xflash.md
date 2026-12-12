# The QT Py's extra flash: a 160 KB store that outlives a reflash

The CH32V203G6 on the Adafruit QT Py is sold as a 32 KB part, but the die
carries 224 KB of flash. The first 32 KB is the zero-wait region the
program runs from. The next 32 KB holds the program's rarely run code when
it is linked for that ([slow-text.md](slow-text.md)). The other 160 KB is
ordinary flash that a program can read, erase and write. Self-flash
(`tools/qtpy-run.py`) rewrites at most the first 64 KB, so whatever a program
stores in the other 160 KB is still there after the next image. That makes it a place for settings, keymaps, tables
and logs.

```ruby
require_relative "lib/xflash"

XFlash.write_ints(0, [1, 2, 3])   # three 32-bit words at offset 0
XFlash.ints(0, 3)                 # => [1, 2, 3], after any number of reflashes
```

## What is there (measured on the board, 2026-12-11)

`app/qtpy/xflash_probe.rb` takes these numbers. The clock is 48 MHz.

| | |
|---|---|
| flash on the die | 224 KB: 0x08000000-0x08037FFF; a read at 0x08038000 traps (load access fault) |
| slow code | 32 KB: 0x08008000-0x0800FFFF ([slow-text.md](slow-text.md)) |
| the store | 160 KB: 0x08010000-0x08037FFF, store offsets 0 to 163 839 |
| flash-size register (ESIG FLACAP) | still says 32 |
| erased flash reads | 0xE339E339 (not 0xFFFFFFFF) |
| erase or write granule | a 256-byte page (WCH fast mode) |
| erase one page | about 9.4 ms |
| write into a page | about 11 ms (read, erase, program); 54 us when the bytes already match |
| survives self-flash | yes (a keymap and boot count kept counting across a reflash with another program) |

Reading and running from the store is slower than from the first 32 KB,
which the chip runs from a zero-wait copy:

| SysTick cycles | first 32 KB | store | slower |
|---|---:|---:|---:|
| 64 straight-line instructions, 100 times | 6 713 | 113 920 | about 17x |
| a 2-instruction loop, 1000 turns | 3 012 | 114 118 | about 38x (about 114 cycles a taken branch) |
| sum 4 KB of words | 6 152 | 37 946 | about 6x |

So the store is for data. Reading 4 KB from it takes about 0.8 ms. Code can
run from it, but only code that runs rarely should: a scan loop or an
interrupt handler would be 17 to 38 times slower. The runtime's cold code
(start-up, exception reports, inspect) does run from the 32 KB before the
store, to free room in the fast 32 KB: [slow-text.md](slow-text.md).

## The Ruby API

`app/qtpy/lib/xflash.rb`, over `baremetal/ch32v203g6/xflash.c`.
`tools/qtpy-build.sh` links the C file into every image. A program that
doesn't use it pays nothing, because `--gc-sections` drops it. Offsets count
from the start of the store.

| call | does |
|---|---|
| `XFlash.size`, `XFlash.page_size` | 163 840 and 256 |
| `XFlash.byte(off)` | one byte; -1 past the end |
| `XFlash.int(off)` | a signed 32-bit little-endian word |
| `XFlash.ints(off, n)` | n words as an Array |
| `XFlash.str(off)` | a String written by `write_str` (255 bytes at most) |
| `XFlash.blank?(off)` | nothing written at off (a multiple of 4) since its page was erased |
| `XFlash.write_int(off, v)` | one word |
| `XFlash.write_ints(off, array)` | an Array of Integers as words, one erase per page it covers |
| `XFlash.write_str(off, s)` | a String and its terminating NUL |
| `XFlash.erase(off)` | erases the page that holds off |

The write calls answer 0, -1 for an offset out of range, or -2 when the
flash reports an error. A write keeps the rest of its page: it reads the
page, changes the bytes, erases the page and programs it back. If the bytes
already match, it leaves the page alone.

## How to use it

**Group what you store.** Every page a write touches is one erase, and a
page is rated for about 10 000 erases. Write a record with one
`write_ints`, not word by word. Write it when something changes (a key is
remapped), not in a loop. A boot counter costs one erase per boot, which is
fine. A value written every second would wear its page out in about three
hours.

**Mark your records.** Start a record with a magic word and a format
version. Check them before trusting the rest. Erased flash and a record
from an older program both look like data. `app/qtpy/xflash_keymap.rb`
shows the pattern: no valid record means write the defaults, then always
load from flash.

**Lay out by page.** Give each kind of record its own page or pages, so
rewriting one doesn't erase another. The examples use page 0 (the keymap)
and the last two pages (the demos).

**Writes stall for about 10 ms.** Nothing else runs during an erase. A
keyboard should save a remapped layer between scans and not in the middle
of one.

**Don't overwrite your own source.** `xflash_str` returns a copy in a
256-byte RAM buffer that the next write reuses. Pass it on, or turn it into
a Ruby String, before you write again.

**Spinel shapes, at 32 KB.** The examples sit close to the limit (28.5 to
31.9 KB), so the way the Ruby is written matters. Measured while writing
them:

- Any Array use costs about 4.5 KB the first time. A keyboard pays that
  anyway.
- `each_with_index` with string interpolation in the block cost about
  13.6 KB more. `n.times { |i| ... keys[i] ... }` did the same job.
- Assigning an Array variable from two places (a literal in one branch,
  `XFlash.ints` in another) cost about 14 KB. Have one path build the Array:
  write the defaults to flash, then always load from flash.
- `Array.new(n) { ... }` in place of `[]` plus `<<` cost about 16 KB.
- `concat` cost about 2.2 KB. `true` and `false` in an interpolation cost a
  few hundred bytes.
- Inside the module, `ffi_func` functions are called as `XFlash.xflash_word`
  and not `xflash_word`: spinel refuses the call without a receiver ("unsupported call").

## The examples

| program | flash | shows | checked by |
|---|---:|---|---|
| `app/qtpy/xflash_demo.rb` | 31.9 KB | erase, `blank?`, words and Arrays, a write keeps the rest of its page | `xflash_demo.rb.expected` |
| `app/qtpy/xflash_text.rb` | 28.5 KB | Strings next to a number, a String rewritten | `xflash_text.rb.expected` |
| `app/qtpy/xflash_keymap.rb` | 31.1 KB | a keymap and boot count that survive reflashing | by hand: the boot count goes up on each run |
| `app/qtpy/xflash_probe.rb` | 18.5 KB | the measurements above | by hand |

```sh
tools/qtpy-build.sh app/qtpy/xflash_keymap.rb
tools/qtpy-run.py build/qtpy/xflash_keymap.bin       # boot 1, then 2, 3, ...
```

`xflash_probe.rb` has its own flash code, so it measures the bare hardware.
It overwrites two pages of the slow-code region (32 and 33 KB from
0x08000000) and the pages at store offsets 64 KB and 159 KB. Build it
without `SLOW_TIER`, and run it only on a board whose store holds nothing you
need.

## Not done yet

- Wear levelling: rotating a record through the pages so a frequently
  written value spreads its erases.
- A check that it is safe to write while USB traffic is going on. Every
  write so far ran with the console open and idle.
