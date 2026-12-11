/* baremetal/ch32v203g6/ch32v203g6.ld -- CH32V203G6 (Adafruit QT Py
   CH32V203): 32 KB zero-wait flash, aliased at 0x00000000 where the core
   starts after reset, and 10 KB SRAM. No bootloader lives in this flash (the
   USB ISP loader is in the chip's system memory), so the image starts at 0.
   The heap grows from the end of .bss up to __heap_end, which leaves
   __stack_size bytes under the top of SRAM for the stack. */
MEMORY { FLASH (rx) : ORIGIN = 0x00000000, LENGTH = 32K
         RAM (rwx)  : ORIGIN = 0x20000000, LENGTH = 10K }
ENTRY(_start)
__stack_size = DEFINED(__stack_size) ? __stack_size : 2048;
SECTIONS {
  .text : { KEEP(*(.init)) *(.text .text.*) *(.rodata .rodata.* .srodata .srodata.*) } > FLASH
  /* constructors: the generated program registers its runtime hooks from
     them (inspect, GC roots); crt0 runs the table before main */
  .init_array : { __init_array_start = .; KEEP(*(SORT_BY_INIT_PRIORITY(.init_array.*))) KEEP(*(.init_array .ctors)) __init_array_end = .; } > FLASH
  .data : { . = ALIGN(4); __data_start = .; *(.data .data.* .sdata .sdata.*) . = ALIGN(4); __data_end = .; } > RAM AT > FLASH
  __data_load = LOADADDR(.data);
  .bss (NOLOAD) : { . = ALIGN(4); __bss_start = .; *(.bss .bss.* .sbss .sbss.* COMMON) . = ALIGN(4); __bss_end = .; } > RAM
  . = ALIGN(8);
  end = .; _end = .;
  __stack_top = ORIGIN(RAM) + LENGTH(RAM);
  __heap_end = __stack_top - __stack_size;
  __global_pointer$ = __data_start + 0x800;
  ASSERT(_end <= __heap_end, "CH32V203G6: .data + .bss leave no room for the stack")
}
