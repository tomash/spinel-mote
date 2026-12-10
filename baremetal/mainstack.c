/* baremetal/mainstack.c -- run the program on the stack crt0 set up.
 *
 * Generated main hands its body to spinel's sp_main_stack_run
 * (lib/sp_fiber.c), which mmaps a big stack and switches to it with
 * makecontext/swapcontext. A bare-metal board has no mmap, so that call
 * always fails and the body runs where it is anyway, but the context code,
 * the root fiber's 328 B box and the stdio/pipe start-up checks around it
 * stay linked: ~2.4 KB of flash and ~260 B of RAM on rv32imac. This version
 * is linked ahead of the runtime archive (-z muldefs), so the archive's is
 * never used. */
void sp_main_stack_run(void (*body)(void)) { body(); }
