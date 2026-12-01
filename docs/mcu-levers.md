# Shrinking spinel for 64 KB parts: levers inspired by mruby/c

Starting point (`docs/ch32v203-size.md`): `app/ch32/blink.rb` links
bare-metal for rv32imac at **62.7 KB flash / 14.3 KB static RAM**, against
the CH32V203C8's 64 KB / 20 KB. Startup and a GPIO driver still have to fit
in the 1.3 KB that is left, and the stack and GC heap in the 5.8 KB of RAM.

## What mruby/c does differently (from its source, `~/src/mrubyc`)

mruby/c's README promises **< 40 KB of RAM** (it gives no flash figure).
It runs on 16-bit PICs. Its choices:

| mruby/c | spinel today | lever for spinel |
|---|---|---|
| Bytecode VM: fixed size, programs cost bytes of bytecode | native code per method, plus per-program tables | (not adopted: native speed is the point) trim generated tables |
| One fixed memory pool, TLSF + first fit (`alloc.c`, ~1 000 lines), optional 16-bit block headers | slab allocator built for many-core servers (`sp_slab`, 11.8 KB) | simpler allocator for MCU builds |
| Reference counting, no tracing collector | generational mark-sweep (`sp_gc`, 9.5 KB) | simple non-generational mark-sweep, or `--gc=none` for programs that allocate up front |
| Own `mrbc_printf` (`console.c`): %d %s %x %c, writes through `mrbc_hal_write` | newlib stdio: `vfprintf`, `fvwrite`, `fflush`, FILE tables (about 5 KB + RAM) | a tiny printf and write path |
| Exceptions are values the VM unwinds, no backtrace capture | setjmp stacks, a 1 KB backtrace buffer, uncaught printer (`sp_exc`, 11.5 KB) | MCU switch: no backtraces, short uncaught message |
| Feature switches in `vm_config.h` (`MRBC_USE_FLOAT`, `MRBC_USE_STRING`, `MRBC_USE_MATH`) | presets for capacities; features follow what the program uses | keep (spinel's codegen already drops unused classes' code) |
| No OS assumptions anywhere | environment tunables, clocks, `malloc_trim`, workers | done: `noenv.h`, `SP_NO_GC_PHASES` |

## The levers, in the order they are tried

Each is measured with `tools/ch32-size.sh` (empty.rb and blink.rb), one at a
time, kept if it pays and does not change behaviour the program can see.

0. **mruby/c baseline.** Link mruby/c's VM bare-metal with the same
   toolchain and flags (`baremetal/mrubyc/`) so "how big is mruby/c" is a
   measured number, not a README one. Done, see Results.
1. **Compiler flags.** `-msave-restore` (shared RISC-V prologue/epilogue
   routines) and LTO across the app and runtime. Cheap, no source changes.
2. **Tiny printf and output path.** Replace newlib's stdio for the
   runtime's few `fprintf`/`snprintf` uses with a small integer-only
   formatter writing to a board `putchar`, mruby/c-style. In this repo
   (link-time), no spinel change.
3. **RAM preset `tiny`.** A 56-byte `jmp_buf` in the board layer, then
   knobs for the fixed buffers that had none (backtrace frames,
   string-length cache, proc argument slots, signal table, two caches in
   `sp_exc`) and small values for the existing ones. Done, see Results.
4. **Allocator and collector.** First measure `--gc=none` (ceiling of what
   a simpler collector could save), then the slab: is there a malloc-backed
   path, and what does a plain mark-sweep over one pool cost. Biggest
   lever, biggest change; upstream design discussion before code.
5. **Exceptions.** An MCU switch that compiles out backtrace capture and
   the detailed uncaught printer.
6. **Generated boilerplate.** What in the 17.8 KB blink TU is fixed per
   program (class-name table, poly dispatch, `sp_poly_cold` 5 KB pulled
   through `sp_class_name_fn`), and what codegen could emit only on use.

## Results

All on `tools/ch32-size.sh`, spinel tree `~/spinel-size-floor` branch
`mcu-trim`, `small` preset, `--no-bigint`, runtime and app at `-Os`,
getenv folded (`baremetal/noenv.h`), `SP_NO_GC_PHASES`. Bytes; flash =
text+data, RAM = data+bss (static only: stack and GC heap come out of the
rest of the 20 KB).

| lever | empty.rb flash | blink.rb flash | blink.rb RAM |
|---|---:|---:|---:|
| start (`docs/ch32v203-size.md`) | 47 244 | 64 240 | 14 632 |
| 1a `-msave-restore` | 45 372 | 61 912 | 14 632 |
| 1b LTO (on top of 1a) | 53 392 | 64 400 | 12 584 |
| 2 tiny stdio + no file system (on 1a) | 40 352 | 56 896 | 14 080 |
| 1b LTO again (on 2) | 48 256 | 59 328 | 12 008 |
| 4a `SP_NO_SLAB` (on 2) | 27 452 | 43 840 | 11 276 |
| pin move to upstream `0e124f742` (same flags) | 34 268 | 48 376 | 12 692 |
| packed builtin class table, id caches sized to the ids | 30 068 | 44 180 | 12 116 |
| 3 `tiny` preset + 56-byte `jmp_buf` (image without constructors, see below) | 28 576 | 41 636 | 3 580 |
| constructors kept and run (correct image), GC stats out under `SP_NO_GC_PHASES` | 32 864 | 44 224 | 4 336 |
| rebase onto master `862f66d19` (2026-11-29; see below) | **32 964** | **44 528** | **4 260** |

### Pin move to `0e124f742` (2026-11-14)

Same flags, `mcu-trim` rebased: empty grew 6.8 KB, blink 4.5 KB, RAM
1.4 KB, all in `sp_exc`. Upstream `ff6d831c2` and `4219e18e7` gave
exceptions a builtin class id and moved the class table by name into
`sp_exc.c`: the table stored each name in a fixed 48-byte row (122 rows,
6.3 KB of rodata for 1.6 KB of names), and three id-indexed caches came
with it (1.4 KB of RAM, over half of it for ids no class has). Blink
partly offset the flash growth: `sp_poly_cold` fell from 5.0 KB to 1.6 KB.

`mcu-trim` `0e4218b13` packs the names into one struct of exact-size char
arrays with a 4-byte `{offset, id}` row (still no load-time relocation),
and indexes the caches by `-id - 100` over the 96 ids in use. 4.2 KB of
flash and 576 B of RAM; 157 exception and class tests pass on the host.
Not MCU-specific, so it is a candidate upstream PR.

### 3. RAM: the `tiny` preset (2026-11-14)

blink.rb's static RAM goes from 12 116 B to 3 580 B, which leaves 16.5 KB of
the 20 KB for stack and GC heap (empty.rb: 2 612 B). Flash drops by 2.5 KB
too, mostly the code that served the removed tables.

```
SPINEL_SRC=~/spinel-size-floor   # branch mcu-trim
RT_OPT="-Os -msave-restore" \
RT_DEFS="-I$PWD/baremetal/include -include $PWD/baremetal/noenv.h -DSP_NO_GC_PHASES -DSP_NO_SLAB" \
  SPINEL_PRESET=tiny RT_SUFFIX=-tiny tools/build-rt.sh riscv32imac
SPINEL_PRESET=tiny SPINEL_FLAGS="--no-bigint --proc-arg-slots=16" RT_DIR=build/rt-riscv32imac-tiny \
APP_OPT="-Os -msave-restore" APP_DEFS="-I$PWD/baremetal/include -DSP_NO_SLAB -DSP_NO_GC_PHASES" \
EXTRA_SRCS="baremetal/tinystdio.c baremetal/setjmp.S" LINK_FLAGS="-Wl,-z,muldefs" tools/ch32-size.sh
```

| what | where | blink RAM saved |
|---|---|---:|
| `jmp_buf` 304 → 56 B (newlib reserves 12 doubles on any riscv core; 8 kept in `sp_exc_stack`) | `baremetal/include/setjmp.h`, `setjmp.S` | 1 984 |
| String#length cache 128 → 8 entries (`SP_STR_LCACHE_BITS/WAYS`) | mcu-trim knob | 1 440 |
| GC root stack 512 → 128 (spills to the heap past it) | existing knob | 1 536 |
| backtrace frames 256 → 4 (`SP_BT_MAX`; no `backtrace()` on bare metal) | mcu-trim knob | 1 008 |
| proc side channel 64 → 16 slots (`--proc-arg-slots`, wider calls use the heap store) | mcu-trim compiler switch + knob | 768 |
| runtime symbol pool 64 → 16 and its index 64 → 8 slots (`SP_DSYM_IX_SLOTS`) | existing knob + mcu-trim | ~640 |
| `Signal.trap` tables 65 → 1 (`SP_SIG_MAX`; only the EXIT trap) | mcu-trim knob | 520 |
| builtin exception class-name cache off (`SP_EXC_NAME_CACHE=0`) | mcu-trim knob | 384 |
| class lookup by name scans instead of hashing (`SP_CLASS_NAME_HASH=0`) | mcu-trim knob | 256 |

All defaults are unchanged; only `presets/tiny.defs` turns them on. What is
left (about 3.5 KB) is real state: the GC root stack (512), exception
frames (448), the root fiber (320), the proc side channel (256), the
exception parent table (192), the GC remembered and pinned sets (256),
the main-stack contexts (144).

Behaviour that changes under `tiny`: `Signal.trap` of anything but EXIT
raises ArgumentError; `--debug` backtraces are empty (they are on bare
metal anyway).

Verification (host, 2026-11-14): `tools/preset-stress.sh tiny` with
`EXTRA_DEFS="-DSP_NO_SLAB -DSP_NO_GC_PHASES"`, `SPINEL_FLAGS=--proc-arg-slots=16`
and 258 extra tests run plain (procs with many or splatted arguments,
`to_sym`, exception classes and backtraces, `Signal.trap`): **1 005 pass,
9 fail, 75 skip**. The whole GC torture corpus passes in all three modes.
The 9 failures are the tests that trap a signal other than EXIT
(`signal_*`, `trap_*`, `bundle_io_sys`, `io_buffer_loop_cache`), which
`SP_SIG_MAX=1` refuses by design. Two link failures in the first run were
the script's missing `-lcrypt` (fixed; both pass).

### Running the image: qemu-riscv32 (2026-11-14)

`tools/ch32-qemu.sh` builds `app/qemu/*.rb` exactly as the size check does
(same archive, preset, flags, tiny stdio, the 56-byte setjmp), links it for
qemu's Linux user mode (`baremetal/qemu/`: kernel stack, write/exit
syscalls, malloc's break over a fixed 16 KB array, the heap a CH32V203 has
left), runs it and compares with CRuby's output. A test can ask for a bigger
heap with `# qemu-heap-kb: N`.

| test | heap | result |
|---|---:|---|
| `exc.rb`: rescue by superclass, retry, nested rescue/re-raise/ensure, catch/throw, cause, builtin class names | 16 KB | pass |
| `procs.rb`: 3- to 40-argument calls, 20-parameter lambda (heap store), splat, `&:sym`, `Method#to_proc`, keywords | 16 KB | pass |
| `inspect.rb`: Array/Hash inspect through the runtime hooks | 16 KB | pass |
| `gc.rb`: 400 rounds of churn, a 60-deep recursion past the 128-entry root stack, 40 runtime symbols, String#length | 48 KB | pass |
| `spread_wide.rb`: auto-splat of an 18-element Array | 16 KB | fails: upstream bug, below |

What the first runs found, all of which the board would have hit:

- **No constructors ran.** `--gc-sections` dropped `.init_array` (no
  `KEEP`) and `crt0` called `main` directly. The generated program and the
  runtime install hooks from constructors (inspect, JSON, the GC's retune
  hooks), so every `inspect` printed `{}` and the collector never retuned.
  Both linker scripts now keep the table, and both `crt0`s run it. The chip
  `crt0` also gained the `.data` copy from flash and the `.bss` clear it
  never had. **The size rows before this one were measured on images
  without the constructors**; the correct image costs 2.6 KB of flash and
  0.75 KB of RAM more.
- **`errno` wrote address 0.** The ESP toolchain's newlib leaves
  `__getreent` to ESP-IDF; its weak default returns NULL, and the first
  failed `fstat` (in `isatty`, at startup) stored through it. The board
  layer (`tinystdio.c`) returns newlib's static reent.
- **No collection before 256 KB.** The first trigger was 256 KB of
  allocation, so a 16 KB heap ran out first. `mcu-trim` adds
  `SP_GC_THRESHOLD_KB` (first trigger) and build-time defaults for
  upstream's headroom (`SP_GC_HEADROOM_KB`: the trigger is the survivors
  plus at most that) and for the old generation's slack before a forced
  full collection (`SP_GC_OLD_GROWTH_SLACK_KB`, 4 MB upstream); `tiny`
  sets 2, 4 and 4. (Before the rebase: a threshold cap and a string-heap
  major knob, which upstream's headroom and the removed string heap
  replaced.)
- **After the rebase onto `862f66d19`** four things broke and are fixed:
  the new startup code calls `pipe`/`dup2` and `WCOREDUMP`, and fiber ids
  are a 64-bit atomic (board stubs in `tinystdio.c`/`noenv.h`); the
  `SPINEL_GC_HEADROOM_KB` reader zeroed the build default when the
  variable was unset; garbage promoted during a deep recursion waited for
  the 4 MB slack, while hash-table mallocs (which never collect) failed
  (`app/qemu/gc.rb`); and two new tables escaped the knobs: the sized
  allocation fronts kept the slab's 2 KB per-worker table under
  `SP_NO_SLAB`, and a 256 B exception-hierarchy index ignored
  `SP_EXC_NAME_CACHE=0`.
- **Out of memory crashed.** The `SP_NO_SLAB` stubs had dropped the
  allocator's NULL check (a `memset` through NULL); fixed in `mcu-trim`.
- **Soft-float came back** with the retune hook: the `[gc]` stats line's
  double formatting, which never prints with no environment. It is out
  under `SP_NO_GC_PHASES`.
- Two more no-filesystem stubs: `flockfile`/`funlockfile`, `lstat`.

Upstream bug, also on the host: a proc auto-splatting one Array keeps only
its first 16 elements (`if (_sp_as_n > 16) _sp_as_n = 16` in codegen.c),
so `proc { |a, b, *rest| }.call((1..18).to_a)` sees 14 in `rest`, not 16.

### Next lever: container footprint on the heap

The heap, not static RAM, is now the limit. Measured under qemu: a
two-element Array costs ~150 B with its header and malloc overhead; an
empty Hash allocates 16 slots in five tables (keys, values, hashes, order,
occupancy), ~800 B before its first key, so 20 small hashes fill the 16 KB
heap. An initial-capacity knob per container (4 slots instead of 16) is
the next RAM lever. What is left of static RAM (4.3 KB) is mostly real
state, plus newlib's reent and std FILEs (550 B).

### 0. mruby/c baseline (measured)

mruby/c at `5bb8ae6`, all of `src/*.c` with its generated tables, linked
bare-metal with the same toolchain, flags (`-Os -msave-restore`,
gc-sections) and newlib-nano, driven by `baremetal/mrubyc/main.c` (no
scheduler, one C method, a 512-byte bytecode buffer, an 8 KB memory pool):

| build | flash | static RAM | of which the pool |
|---|---:|---:|---:|
| default (`MRBC_USE_FLOAT=2`: doubles) | 93 296 | 11 688 | 8 192 |
| `MRBC_USE_FLOAT=0` | 72 544 | 11 636 | 8 192 |

Largest pieces (no float): VM 14.5 KB, allocator 8.9 KB, Array 5.6 KB,
String 5.5 KB, symbols 4.9 KB, the Ruby-written builtins (`mrblib`) 4.9 KB,
Object 4.8 KB, the scheduler 4.2 KB, console 3.8 KB, class 3.3 KB, Hash
2.8 KB, task queue 1.7 KB.

What this says:

- mruby/c's footprint is fixed: it links every builtin class and method,
  because the bytecode can call any of them. The 40 KB on its README is
  RAM. Its flash is ~72 KB before trimming classes out by hand.
- spinel links only what the program uses: blink.rb is 42.8 KB with
  `SP_NO_SLAB`, and grows with the program, where mruby/c grows by bytes
  of bytecode.
- mruby/c's own static RAM is about 3.6 KB (the pool is the heap, sized by
  the application). spinel's is 11 KB before its heap: that is lever 3.

### 1. Compiler flags

- `-msave-restore`: kept, about 2.3 KB (shared prologue and epilogue
  routines; slightly slower calls).
- LTO: not kept for now. It saves about 2 KB of RAM (merged and removed
  statics), but costs 2–3 KB of flash: whole-program inlining puts a
  double-precision helper into `sp_gc_retune_object` that the non-LTO link
  drops. Worth a second look once the collector is simpler.

### 2. Tiny stdio (`baremetal/tinystdio.c`)

An integer-only `printf` family (%d %u %x %p %c %s, widths, l/ll/z) writing
to a weak `board_putchar`, the console `fputs`/`fwrite`/`putchar`, `exit`
with its own atexit table, and failing stubs for the file API (`fopen`
answers ENOSYS, `sscanf` matches nothing: Time-string parsing raises). The
runtime references the file API from code that is dead in an MCU program,
but resolution would still pull newlib's stdio objects, so the stubs keep
them out. Linked with `-z muldefs` so the first definition (ours) wins.
About 5 KB of flash and 0.5 KB of RAM. After it, newlib contributes only
malloc, string functions and qsort.

### 4a. `SP_NO_SLAB` (spinel `mcu-trim`)

The slab needs a 4 MB-aligned reservation, so on ESP32-class and smaller
parts it already switches itself off at run time and every block is a
malloc. The switch says so at compile time: `sp_slab_on` and
`sp_slab_owns()` are constant 0 outside `sp_slab.c`, the entry points the
collector calls unconditionally become inline stubs with their slab-off
behaviour, and the allocation front skips its slab fast path. About 13 KB
of flash and 2.5 KB of RAM.

**Verified on the host GC torture corpus** (2026-11-13):
`tools/preset-stress.sh small` with
`EXTRA_DEFS="-DSP_NO_SLAB -DSP_NO_GC_PHASES"`, the `mcu-trim` tree (which
also carries the fixed-point minor cadence), compiler and base archive from
the vendored build at the same commit: **721 pass, 1 fail, 61 skip** (783
runs). The one failure, `gc_ivar_set_receiver_root` in gc-minor mode, is an
upstream bug, not the switch: it fails the same way on the untouched
vendored tree with nothing but `SPINEL_GC_SLAB=0`, and passes with the slab
on. Cause: with the slab off, allocations come from per-class header pools,
and `sp_gc_pool_relink` kept a dead object's `frozen` bit, so the next
object of a class that reused a frozen object's header came out frozen.
That affects every board running spinel today (the slab is off on ESP32
too). Fix on spinel branch `fix-pool-frozen` (`39c155f8a`, clears `frozen`
and `aged` on relink), cherry-picked into `mcu-trim`; with it the test
passes in all three modes, and a targeted re-run (pools, finalizers, frozen
objects, ObjectSpace, fibers, exceptions, Struct, Proc: 126 runs) is 111
pass, 0 fail, 15 skip.

### What is left in blink.rb (42.8 KB)

Generated app TU 16.1 KB, `sp_exc` 10.9 KB, `sp_gc` 7.3 KB, `sp_poly_cold`
5.0 KB, `sp_cold` 1.6 KB, tiny stdio 1.2 KB, `sp_io` 1.1 KB, `qsort` 0.9 KB
(the mark), 64-bit divide 1.6 KB (`sp_gc_collect`, the formatter's 64-bit
path).

### `String#split`: 114 KB → 13 KB (2026-11-29, spinel `mcu-trim` ff3aaf96c)

`"a b c".split(" ")` on the CH32 build took 147.6 KB of flash and 7.3 KB of
static RAM, against 33.0 KB / 4.1 KB without it. Three causes:

| cause | fix | flash |
|---|---|---:|
| any Array type installed the generic `inspect`/`to_s` hooks, which name every builtin class (Complex, Time, JSON, bignum, float formatting) | the compiler marks programs whose only containers are Integer/Float/String Arrays (`SP_TU_FLAT_ARRAYS_ONLY`); their header installs small hooks for those three | −85 KB |
| `String#inspect` looks up a 16 KB Unicode general-category table to pick `\u` escapes | `SP_STR_INSPECT_UNICODE=0` in `tiny`: stable classes stay escaped, unassigned codepoints print as themselves | −16.7 KB |
| Array growth (`sp_pl_realloc`) took the slab's free path under `SP_NO_SLAB`, keeping its 2 KB per-worker table in RAM | plain `realloc` | (RAM −2.8 KB with the above) |

Now 45.9 KB / 4.5 KB. Still full-size: `p a, b` with several arguments
(the values can be of any type the program has) and any program with a
Hash or a mixed-type value. Checked: the 597 corpus tests that get the new
flag behave as with the full hooks; `app/qemu/split.rb` passes.

### Empty containers (2026-11-29, spinel `mcu-trim` ad17b5fdf)

Every Hash constructor and the Integer/Float Array ones started with 16
slots. `SP_HASH_INIT_CAP` / `SP_ARRAY_INIT_CAP` make that a knob; `tiny`
sets 4 (the smallest table spinel already sizes for literals). Heap, qemu
rv32: `{}` 488 → 200 B. Literals (`{"a" => 1}` 140 B, `[1, 2]` 84 B) were
already sized to their contents and don't change. `app/qemu/containers.rb`
grows a Hash, a counting `Hash.new(0)` and both Array kinds past their
first tables.

### Programs with a Hash (2026-11-30, spinel `mcu-trim` 0d1e92aae)

Any Hash type, or any value of no single type, installed the generic
`inspect`/`to_s`, which names every builtin class (~90 KB of flash on rv32).
`tiny` now sets `SP_POLY_BASIC`: a program whose values are only nil,
booleans, numbers, Strings, Symbols, class values, Arrays and Hashes, with
no class of its own, gets small `inspect`/`to_s`/`puts` instead. The
compiler decides from the program's types, so a value the runtime makes on
its own (a Rational from `2 ** -2`, a Complex from `Math.sqrt`, a Bignum, a
Range of Symbols kept only boxed) prints `#<Object>`; that is why it is
opt-in. Corpus check, each qualifying test built with and without it: 1057
the same, 5 different, all of that kind.

`SP_STR_CHAR_CACHE=0` drops two static tables of one-character Strings
(16.8 KB of RAM) used by `each_char` and `s[i]`; those now allocate.

| program (CH32, tiny) | before | after |
|---|---|---|
| Hash literal + `puts` | 128.8 KB | 59.1 KB |
| `Hash.new(0)` counter, `each_char`, `p` | 133.0 KB, 22.4 KB RAM | 64.0 KB, 4.7 KB RAM |
| Symbol-keyed Hash, `+=`, `inspect` | 153.6 KB | 120.0 KB |
| mixed Hash, `map`, `sort_by` | 184.2 KB | 151.6 KB |

The last two still reach the numeric tower (Complex, Rational, bignum)
through arithmetic and comparison on untyped values.

### Rebase onto upstream master (2026-11-30, spinel `mcu-trim` 654de44a8)

669 upstream commits; the nine MCU commits applied cleanly. Upstream's
FrozenError message for a Hash had started naming `sp_poly_inspect` directly,
which put the render bank back into every Hash program; it now goes through
the program's hook. qemu suite 7/7 (`spread_wide` passes: the 16-element
auto-splat fix, matz/spinel#12914, is upstream). CH32 tiny: empty 28.6 KB
(was 33.0), Hash literal + puts 58.6 KB, counter 64.5 KB; the two programs
with arithmetic on untyped values grew with upstream (162.2 and 198.5 KB).
STM32 blink 45.8 KB, hello 44.8 KB.

### Arithmetic, sort, join and `String#%` without the tower (2026-12-01, spinel `mcu-trim` 4e6a40b04)

Three more commits under `SP_POLY_BASIC` give the basic programs their own
`+ - * / %`, `to_f`, `<=>` (Array `<=>` too), `join`, `sort!`, `min`/`max`,
`==`/`eql?` and `v[:sym]`, so arithmetic and comparison on untyped values
no longer reach Complex, Rational and bignum. `String#%` keeps its body in
`lib/sp_format_polyarr.inc`, compiled once in the library and once, with
the Bignum/Rational/object arms stubbed, for basic programs. Hash keys past
the basic values (Hashes, Ranges, objects) hash and compare through
pointers the generic renderer installs, so every program keeps its
behaviour.

| program (CH32, tiny) | before | after |
|---|---:|---:|
| Symbol-keyed Hash, `+=`, `inspect` | 162.2 KB | 63.5 KB |
| mixed Hash, `map`, `sort_by` | 198.5 KB | 91.0 KB |
| `join` | 142.4 KB | 60.1 KB |
| `==` | 167.5 KB | 58.8 KB |
| `sort` / `max` | 182.7 KB | 63.6 KB |
| `"%d/%d" % [..]` | 197.3 KB | 117.2 KB |

Most of what is left in the `String#%` program is float formatting for
`%f`/`%e`/`%g` (`pow10_tab` and soft-float). Checked: every qualifying
corpus test built with and without `SP_POLY_BASIC`, 1075 the same and the
5 known differences; the default build (no `SP_POLY_BASIC`) against the
previous `mcu-trim` on the 1647 Hash/format/equality/Struct/Range corpus
tests, no change; qemu suite 7/7.
