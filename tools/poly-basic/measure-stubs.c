/* local measurement only: lets programs that reach the I/O/thread paths link */
#include <errno.h>
#define STUB(n) int n() { errno = ENOSYS; return -1; }
STUB(poll) STUB(getsockopt) STUB(ioctl) STUB(send) STUB(recv) STUB(getuid) STUB(geteuid)
STUB(getgid) STUB(getegid) STUB(getgroups) STUB(getpgrp) STUB(getppid) STUB(setsockopt) STUB(select) STUB(tcgetattr) STUB(tcgetpgrp) STUB(tcsetattr)
void __atomic_store_8(volatile void *p, unsigned long long v, int o) { (void)o; *(volatile unsigned long long *)p = v; }
unsigned long long __atomic_load_8(const volatile void *p, int o) { (void)o; return *(const volatile unsigned long long *)p; }
