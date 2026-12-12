/* baremetal/ch32v203g6/slow-keep.ld -- functions that stay in fast flash
   although a pattern in slow-cold.ld or slow-warm.ld names them. Each one
   runs on the happy path; the qemu counts are in docs/slow-text.md. */

/* the allocator's real path under SP_NO_SLAB (the slab is off), caught by
   *_slow: 3500 runs in a 300-string loop, 7x slower from slow flash */
*(.text.sp_slab_alloc_slow .text.sp_slab_alloc_slow.*)
