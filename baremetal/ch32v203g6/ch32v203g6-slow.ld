/* baremetal/ch32v203g6/ch32v203g6-slow.ld -- ch32v203g6.ld with a second,
   slow code region: the first 32 KB of the flash past the zero-wait region.
   It runs at 0x08008000. The mirror at 0x00008000 reads the same bytes but
   is not for code (an image linked to run there never came up), so it serves
   only as the load address: the image stays one contiguous binary and
   self-flash writes it as before. Code there runs 17-38x slower and data
   reads 6x slower (docs/xflash.md), so only code that runs rarely goes
   there: start-up, error and exit reporting, descriptors, constant strings,
   and the load copy of .data. baremetal/ch32v203g6/slow-cold.ld lists it;
   SLOW_TIER=b (tools/qtpy-build.sh) adds the GC and printf formatting
   (slow-warm.ld), for programs that neither allocate nor print in their
   main loop. docs/slow-text.md has the measurements. */
MEMORY { FLASH (rx) : ORIGIN = 0x00000000, LENGTH = 32K
         SLOW (rx)  : ORIGIN = 0x08008000, LENGTH = 32K
         SLOWLD (r) : ORIGIN = 0x00008000, LENGTH = 32K
         RAM (rwx)  : ORIGIN = 0x20000000, LENGTH = 10K }
ENTRY(_start)
__stack_size = DEFINED(__stack_size) ? __stack_size : 2048;
SECTIONS {
  /* first, so its patterns claim their sections before .text's catch-all */
  /* first, and in fast flash: the vectors, and the functions the slow
     patterns would catch by name but that run on the happy path
     (slow-keep.ld). ld places a section by the first statement it matches */
  .text : { KEEP(*(.init)) INCLUDE slow-keep.ld } > FLASH
  .slow : {
    INCLUDE slow-cold.ld
    INCLUDE slow-tier.ld
    . = ALIGN(8);     /* .data's load copy follows: crt0 copies it a word at a time */
  } > SLOW AT > SLOWLD
  .text.rest : { *(.text .text.*) *(.rodata .rodata.* .srodata .srodata.*) } > FLASH
  .init_array : { __init_array_start = .; KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*))) KEEP(*(.init_array .ctors)) __init_array_end = .; } > FLASH
  /* .data's load copy (with the self-flash writer, ~1 KB) is read once, at reset */
  .data : { . = ALIGN(4); __data_start = .; *(.data .data.* .sdata .sdata.*) . = ALIGN(4); __data_end = .; } > RAM AT > SLOWLD
  __data_load = LOADADDR(.data);
  .bss (NOLOAD) : { . = ALIGN(4); __bss_start = .; *(.bss .bss.* .sbss .sbss.* COMMON) . = ALIGN(4); __bss_end = .; } > RAM
  . = ALIGN(8);
  end = .; _end = .;
  __stack_top = ORIGIN(RAM) + LENGTH(RAM);
  __heap_end = __stack_top - __stack_size;
  __global_pointer$ = __data_start + 0x800;
  __slow_end = LOADADDR(.data) + SIZEOF(.data);
  /* a misaligned copy faults in crt0, before USB is up: the board goes
     dark and needs BOOT (it happened three times before this check) */
  ASSERT(__data_load % 4 == 0, "CH32V203G6: .data's load copy must be word-aligned for crt0")
  ASSERT(_end <= __heap_end, "CH32V203G6: .data + .bss leave no room for the stack")
}
