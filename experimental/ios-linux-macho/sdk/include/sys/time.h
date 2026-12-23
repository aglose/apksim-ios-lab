#ifndef APX_SYS_TIME_H
#define APX_SYS_TIME_H
#include <time.h>
struct timeval { time_t tv_sec; suseconds_t tv_usec; };
struct timezone { int tz_minuteswest, tz_dsttime; };
__BEGIN_DECLS
int gettimeofday(struct timeval *restrict, void *restrict);
__END_DECLS
#endif
