/* baremetal/ch32v203g6/slow-warm.ld -- SLOW_TIER=b, on top of slow-cold.ld:
   code that a program may run often, or not at all, depending on how it is
   written. Measured cold in a keyboard-shaped loop (docs/slow-text.md):
   - the collector: runs only under allocation pressure; a loop that
     allocates nothing never collects, one that does runs 3-5x slower
     overall (app/qtpy/slow_bench.rb);
   - type dispatch over boxed values (is_a?, case/when on classes, poly
     comparison): never in a program whose values have one type each. */
*(.text.sp_gc_collect .text.sp_gc_mark .text.sp_gc_mark_* .text.sp_mark_* .text.sp_fin_* .text.sp_re_mark_globals)
*(.text.sp_ivt_* .text.sp_gc_retune_* .text.sp_gc_mkl_* .text.sp_gc_wb_slow .text.sp_slab_note .text._free_r)
*(.text.sp_poly_is_a .text.sp_class_* .text.sp_exc_is_a .text.sp_builtin_class_* .text.sp_poly_cmp* .text.sp_poly_eq*)
