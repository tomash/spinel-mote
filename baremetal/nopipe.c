/* baremetal/nopipe.c -- pipe() and dup2() for a board with no file system.
 * spinel's runtime reaches them from sp_main_stack_run (lib/sp_fiber.c),
 * newlib-nano has neither, and libnosys stubs only some. Both fail with
 * ENOSYS, as the other unsupported calls do. */
#include <errno.h>
int pipe(int fds[2]) { (void)fds; errno = ENOSYS; return -1; }
int dup2(int a, int b) { (void)a; (void)b; errno = ENOSYS; return -1; }
