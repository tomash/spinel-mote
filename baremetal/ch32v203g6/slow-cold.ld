/* baremetal/ch32v203g6/slow-cold.ld -- input sections for the slow region
   (ch32v203g6-slow.ld): code and constants off the happy path. Section names
   come from -ffunction-sections and -fdata-sections (.text.<function>,
   .rodata.<name>). The classes, and the qemu execution counts they came
   from, are in docs/slow-text.md. Two rules hold every line:
   - nothing here may run while the flash is busy: xflash.c and selfflash.c
     stay fast, and so does anything that times itself (pixel_calibrate)
     or sits on the per-byte console path (usb_cdc_*, board_putchar);
   - a pattern names a class of function, not one program's list, so a new
     program gets the same split. */

/* the compiler's own split: paths GCC proved cold, and main's start-up */
*(.text.unlikely .text.unlikely.* .text.startup .text.startup.*)

/* errors: building, raising and reporting an exception. Under
   --exceptions=abort a raise ends the program, so all of it runs at most
   once, on the way out */
*(.text.sp_raise_* .text.sp_exc_* .text.sp_bt_* .text.sp_frozen_* .text.sp_cmsg_* .text.sp_msg_*)
*(.text.sp_handler_stacks_* .text.sp_stack_too_deep .text.sp_errno_* .text.sp_syserr_* .text.sp_load_file)
/* (board_trap and its printers stay fast: a fault in slow code must still be reported) */
/* ... and the class identity that error messages and rescue matching use:
   names, superclasses, is_a over the built-in hierarchy */
*(.text.sp_class_to_s .text.sp_class_kind_of_name .text.sp_class_is_module_val .text.sp_class_le_mod .text.sp_class_is_ancestor)
*(.text.sp_poly_class_name_id .text.sp_poly_kind_of_builtin .text.sp_builtin_superclass .text.sp_io_super_of .text.sp_io_kind_name .text.sp_io_is_a)

/* inspect and formatting: what p, inspect, to_s and printf render. The
   console takes about 15 us a byte, so rendering 17x slower still keeps up */
*(.text.sp_*inspect* .text.sp_mini_* .text.sp_flat_render .text.sp_utf8_valid_len)
*(.text.tiny_vformat .text.vsnprintf .text.printf .text.sp_sprintf)
/* (Integer to String stays fast: string interpolation runs it, 7x slower
   from here -- sp_w_*, sp_str_measure, sp_int_to_s and the d2 table) */

/* start-up and exit: runs once */
/* (the board's own start-up stays fast: it switches the clock to 48 MHz and
   brings up USB, and until USB is up a fault can be neither reported nor
   reflashed over -- an image with it here never came up) */
*(.text.board_halt .text.main)
*(.text.sp_proctitle_init .text.sp_stack_guard_init .text.sp_main_stack_run .text.sp_fiber_fault_arm .text.sp_gc_debug_env)
*(.text.sp_*_install_* .text.sp_at_exit_* .text.sp_fin_run_exit .text.sp_fin_at_exit .text.sp_exc_depths_agree)
*(.text.exit .text._exit .text.fstat .text._fstat .text._fstat_r .text.isatty .text._isatty .text._isatty_r)

/* growth and miss paths: a container growing, a nil stored in an Integer
   Array, an index past the end. Amortised away in a steady loop */
*(.text.*_slow .text.*_slow.* .text.*_cold .text.*_cold.* .text.*_grow .text.*_grow.* .text.*_set_cap)
*(.text.sp_nilbits_* .text.sp_IntArray_clr_nil .text.sp_nil_lo_up .text._realloc_r .text.realloc)

/* constants: error and message strings, class-name and errno tables,
   the USB descriptors (read while
   the host enumerates), function names for assert */
*(.rodata.*.str1.* .rodata.str1.* .rodata.sp_class_to_s* .rodata.__func__*)
*(.rodata.sp_bcls_* .rodata.SP_ERRNO_TAB .rodata.SP_EXC_HIER)
*(.rodata.cfg_desc .rodata.dev_desc .rodata.str_ascii .srodata.cfg_desc .srodata.dev_desc)
