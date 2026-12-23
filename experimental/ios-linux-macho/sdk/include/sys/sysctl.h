#ifndef APX_SYS_SYSCTL_H
#define APX_SYS_SYSCTL_H
#include <sys/cdefs.h>
#include <sys/types.h>
#define CTL_HW 6
#define HW_MACHINE 1
__BEGIN_DECLS
int sysctl(int *, unsigned, void *, size_t *, void *, size_t), sysctlbyname(const char *, void *, size_t *, void *, size_t);
__END_DECLS
#endif
