# No-Float switch: measurement before any code (2026-12-01)

spinel `mcu-trim` 4e6a40b04 (worktree `~/projects/spinel-nofloat`, branch
`no-float`, no commits yet), CH32 rv32imac, `tiny`, the handoff size recipe
(`sz.sh`). Float bytes = `sp_dtoa`, libgcc soft-float, libc/libm float
objects and float-named sections (`fl.py`).

## Who pays for float today

- Programs that print or compute Floats (e1-e12, h4, containers): ~14-15 KB,
  of which `pow10_tab` is 11 KB. A no-Float switch cannot touch these.
- Small programs without Float (empty, blink, h1, ce1-4, feat_eq/join/sort,
  inspect): 0.1-1.8 KB. Nothing to gain.
- Programs without Float that pull it in anyway: 20-49 KB. Chains
  (`chain.py`, shortest kept-section path from `_start`):
  - `"%d" % [...]`: the generated format code calls `sp_str_to_f_strict`
    (a String argument to %d/%f) -> `sp_read_float` / `strtod` -> `pow10_tab`;
  - generic renderer: `sp_poly_inspect` -> `sp_float_to_s` /
    `sp_complex_inspect` -> `sp_format_float`;
  - `sp_poly_eq_slow` -> `sp_poly_to_f` -> `sp_poly_Float` -> `strtod`;
  - `exc`: JSON's hook installer names `sp_poly_inspect`.

## Upper bound: float leaves replaced by traps

`nofloat-stubs.c` (linked ahead of the runtime, `-z muldefs`) defines
`sp_float_to_s`, `sp_float_shortest`, `sp_format_float`, `sp_read_float`,
`sp_snprintf_ruby_float`, `sp_str_to_f_strict`, `sp_str_to_f`, `strtod` as
traps.

| program | before | stubbed | float left |
|---|---:|---:|---|
| feat_fmt (`"%d/%d" % [..]`) | 117.5 KB | 85.6 KB (-31.9) | 1.9 KB |
| spread_wide | 169.4 | 139.9 (-29.5) | 8.2 (soft-float arithmetic) |
| exc | 204.4 | 175.7 (-28.8) | 8.8 |
| gs | 193.4 | 164.6 (-28.9) | 8.8 |
| gc | 238.1 | 210.7 (-27.4) | 23.8 (+ 128-bit long double, *tf3) |
| procs | 293.6 | 266.2 (-27.4) | 25.3 |
| split | 136.3 | 120.0 (-16.3) | 4.6 |
| h1 / ce1-4 / feat_eq,join,sort / h3 | ~60 | unchanged | <= 1.8 |

## Reading it

- The saving is real (16-32 KB) but lands mostly on programs that are far
  over 64 KB for other reasons (the generic renderer). The one small-program
  case is `String#%` with integer arguments: 117.5 -> 85.6 KB.
- Soundness is the controversy: the compiler knows whether the program has a
  Float type (`g_tu_any_float`), but a value made at runtime (JSON.parse,
  Marshal, a String converted by `%f`/`Float()` on untyped input) can still
  be a Float; under the switch that traps. Same trade as SP_POLY_BASIC.
- Implementation sketch if wanted: the eight leaves `SP_WEAK` in the runtime
  (defaults unchanged), and under an opt-in `SP_NO_FLOAT` + the compiler's
  "no Float type" the generated TU defines trapping overrides. A cheaper
  first step that is sound: give `String#%` a path for all-Integer arguments
  that never names the float parser.

## Option (b) built: float-free String#% (spinel `no-float` ee03695c6)

A `String#%` whose format is a literal with no `%f %e %E %g %G %a %A` calls
`sp_str_format_polyarr_nf`: the same body without the float arm, in
`lib/sp_format_nf.c` (and a second static copy under SP_POLY_BASIC). A unit
that also has a full-format call sends its float-free calls back to the full
body, so nothing links both. Sound by construction: no trap, no new mode.
Not yet covered: `printf` / `format(...)` sites (same one-line change).

CH32 tiny, old = unmodified mcu-trim compiler + runtime:

| program | old | new |
|---|---:|---:|
| `"%d/%d" % [h[:t], h[:h]]` (feat_fmt) | 117.5 KB | 84.7 KB (-32.8) |
| `%05d %-4s %x` mix | 117.6 | 84.8 (-32.8) |
| typed Integer Array argument | 177.2 | 156.6 (-20.6) |
| with a program class | 203.0 | 199.3 (-3.7) |
| fm (float and non-float formats) | 127.4 | 127.4 |
| float format, e12, h1, blink | | unchanged |

Desktop checks: default-mode regression (format/hash/equality corpus) no
test worse (1606 ok both, 5 bad both; 37 more compile on the new tree,
whose threaded runtime was built); all 147 corpus tests using `String#%` on
a literal: 143 pass, the 4 failures fail on master too and do not take the
new path; new tests `str_format_literal_no_float` and
`str_format_literal_mixed_float` pass. Not yet: `make gate`, clang -O0.
