#ifndef APX_CXX_SYS_TIME_H
#define APX_CXX_SYS_TIME_H
#include_next <sys/time.h>
__BEGIN_DECLS
int utimes(const char *, const struct timeval *);
__END_DECLS
#endif
