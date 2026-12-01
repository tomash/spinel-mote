# Handoff: SP_POLY_BASIC tower work, QT Py combination (2026-12-01)

Written for an agent picking this up on another machine. The previous host
ran everything on two cores under a thermal limiter, so the corpus checks
took 1-2 hours each. Hardware (BluePill, Raspberry Pi Debug Probe, the
uhubctl hub) stays on the original machine: build images here, flash there.

## Repositories and branches

| repo | branch | what it is |
|---|---|---|
| tomash/spinel | `mcu-trim` (654de44a8) | integration branch: upstream master + MCU commits. Fast-forward only. |
| tomash/spinel | `poly-tower` (4e6a40b04) | `mcu-trim` + 3 commits: the SP_POLY_BASIC tower work (below). Not yet in `mcu-trim`. |
| tomash/spinel | `combo-qtpy` (d99fb92b0) | the 32 KB session's `mcu-32k-m2` + the same 3 commits cherry-picked (one conflict in the format body, resolved by keeping m2's body and moving it into `lib/sp_format_polyarr.inc`). Local measurement branch; not yet built or measured. |
| tomash/spinel | `mcu-32k-m2` | the 32 KB / QT Py session's line (belongs to that session: do not push to it). |
| tomash/spinel-mote | `target/stm32f103`, `target/ch32v203` | board branches; docs in `docs/mcu-levers.md`, `docs/stm32f103.md`. |
| tomash/spinel-mote | `target/ch32v203g6` | the QT Py session's board branch (do not push to it). |
| tomash/spinel-mote | `handoff/poly-basic` | this note, the scripts and cases in `tools/poly-basic/`. |

Worktree rule (from the shared memory note): one worktree per line of work,
`git worktree add ~/spinel-<topic> -b <branch> fork/mcu-trim`; never build,
commit or switch branches in a worktree another session owns. Remotes:
`fork` = tomash/spinel (push), `origin` = matz/spinel (no push access).

## What the three `poly-tower` commits do

Under `SP_POLY_BASIC` (opt-in, set by the `tiny` preset) a program whose
values are only nil, booleans, numbers, Strings, Symbols, class values,
Arrays and Hashes, with no class of its own, already got a small
inspect/to_s/puts (earlier commits, in `mcu-trim`). These add:

1. 02c7c3706: arithmetic (`+ - * / %`), `to_f`, `<=>` and Array `<=>`
   without the numeric tower; the generic header definitions keep their
   names parenthesized so the redirect macros leave them alone.
2. 446d291db: `join`, `sort!`, `min/max`, `==`/`eql?`, `v[:sym]` basic
   versions; `String#%`'s body moved to `lib/sp_format_polyarr.inc`
   (compiled in the library and, under SP_POLY_BASIC, as a static copy with
   Bignum/Rational/object arms stubbed); the Hash-key hash/eql arms past the
   basic values moved to `sp_rbval_hash_key_x` / `sp_rbval_eql_key_x`, reached
   through pointers the generic render constructor installs (same behaviour
   for every program that can hold such values); a String key hashes its
   bytes straight from the handle.
3. 4e6a40b04: fixes from the corpus differential: Symbol `<=>` by name,
   class-value `==` by name, recursion guards, storage-less typed Arrays,
   join's encoding tracking, Array difference (#3475).

CH32 (rv32imac, `tiny`), flash: Symbol-keyed Hash with `+=` 162.2 -> 63.5 KB;
mixed Hash with `sort_by` 198.5 -> 91.0 KB; `join` 142.4 -> 60.1 KB; `==`
167.5 -> 58.8 KB; `sort`/`max` 182.7 -> 63.6 KB; `"%d/%d" % [..]` 197.3 ->
117.2 KB (the rest is float formatting for %f/%e/%g). qemu suite 7/7.

## Verification status

- `cases.sh` (hand cases vs CRuby 4.0.7 and basic vs full): all pass; h5's
  differing line is the upstream bug below (same on both sides).
- `corpus-diff.sh` on `poly-tower`: 1075 SAME, 5 DIFF (exactly the expected
  list in the script header), 0 CC failures.
- `regress-default.sh poly-tower mcu-trim` (old = a build of 654de44a8):
  finished on the 8845HS, 1647 tests, **0 CHANGED** (1604 ok, 5 bad and
  38 cc on both builds).

## Progress on the 8845HS (2026-12-01)

- Step 1 done: `mcu-trim` fast-forwarded to 4e6a40b04; the numbers are in
  `docs/mcu-levers.md` on `target/stm32f103` (7a7fb40) and
  `target/ch32v203` (3306977).
- Step 2 measured: `QTPY-RESULTS.md`. `combo-qtpy` was cut before m2's
  6d313bc80 and is stale; `combo-qtpy-2` (fe03d49c7) is the re-cut. Its
  qemu-terse suite is not run yet (no qemu-user on the 8845HS).
- The scripts were committed without exec bits; fixed.

## Next steps, in order

1. Finish the default-mode regression (`regress-default.sh`). If no CHANGED:
   fast-forward `mcu-trim` to `poly-tower` and add the numbers above to
   spinel-mote `docs/mcu-levers.md` on both board branches.
2. Combined QT Py measurement on `combo-qtpy`, using the recipe in spinel-mote
   `target/ch32v203g6:docs/ch32v203g6.md` (`--exceptions=abort`,
   `-DSP_EXC_ABORT`, FLASH_KB=32 RAM_KB=10, `QEMU_HEAP_KB=4` for
   `app/qemu-terse/`). That branch's `tiny.defs` predates four settings; add
   them locally for the measurement (don't push to its branch):
   `SP_HASH_INIT_CAP=4`, `SP_ARRAY_INIT_CAP=4`, `SP_STR_CHAR_CACHE=0`,
   `SP_POLY_BASIC=1`. Measure its programs (arrays, hello, raise_abort, ...)
   and the `cases/` Hash/feature programs against 32 KB. Hand the results to
   the user; the QT Py session decides whether to pick the commits.
3. Upstream PRs proposed to the user (each from its own worktree on
   origin/master, PR template in `.github/PULL_REQUEST_TEMPLATE.md`, `make
   gate` result in the body):
   - `puts` of a self-containing Array prints an element twice (`b = [1];
     b << b; puts b` prints 1, 1, [...]; CRuby 1, [...]);
   - `SPINEL_GC_HEADROOM_KB` should bound the threshold even when a sweep
     frees little (it doubles the bytes before it);
   - `sp_rbval_hash_key`: a String key's bytes from the handle, not through
     `sp_poly_to_s` (identical output);
   - one "minimal-footprint knobs" PR: `SP_HASH_INIT_CAP`/`SP_ARRAY_INIT_CAP`,
     `SP_STR_CHAR_CACHE`, `SP_STR_INSPECT_UNICODE` (defaults unchanged).
   Not upstream: SP_POLY_BASIC and its support (unsound by design for
   runtime-made tower values), SP_NO_SLAB.
4. Possible next lever: a no-Float switch dropping float parsing/formatting
   (pow10_tab 11 KB + soft-float) when the program has no Float.

## Toolchain and commands

- `riscv32-esp-elf` GCC 14.2 (ESP-IDF tools), `arm-none-eabi-gcc` 13.2,
  `qemu-riscv32-static`, Ruby 4.0.x (`--enable-frozen-string-literal` for
  expected files), spinel `make deps` for `vendor/`.
- Build a spinel worktree: `make -j$(nproc) bin/spinel lib/libspinel_rt.a`.
- RISC-V runtime for the board scripts (from spinel-mote):
  `RT_OPT="-Os -msave-restore" RT_DEFS="-I$PWD/baremetal/include -include $PWD/baremetal/noenv.h -DSP_NO_GC_PHASES -DSP_NO_SLAB" SPINEL_SRC=<spinel> SPINEL_PRESET=tiny RT_SUFFIX=-tiny tools/build-rt.sh riscv32imac`
- Sizes: `SPINEL_SRC=<spinel> SPINEL_PRESET=tiny SPINEL_FLAGS="--no-bigint --proc-arg-slots=16" RT_DIR=build/rt-riscv32imac-tiny APP_OPT="-Os -msave-restore" APP_DEFS="-I$PWD/baremetal/include -DSP_NO_SLAB -DSP_NO_GC_PHASES" EXTRA_SRCS="baremetal/tinystdio.c baremetal/setjmp.S" LINK_FLAGS="-Wl,-z,muldefs" TOP=0 FLASH_KB=512 tools/ch32-size.sh <app.rb>...`
- qemu suite: same env, `tools/ch32-qemu.sh` (`spread_wide` passes now that
  matz/spinel#12914 is upstream).
- Corpus checks: `tools/poly-basic/corpus-diff.sh <spinel>`,
  `tools/poly-basic/regress-default.sh <new-spinel> <old-spinel>`,
  `tools/poly-basic/cases.sh <spinel>`.

Pitfalls seen: a thermal guard that SIGSTOPs a job and then exits leaves it
stopped forever (send CONT before TERM); `tools/ch32-size.sh` uses
`$SPINEL_SRC/bin/spinel` unless `SPINEL_BIN` is set, so point it at a built
compiler; a fresh spinel worktree needs `vendor/` (symlink or `make deps`)
and `lib/spinel_rt_responds_generated.h` (built by make).
