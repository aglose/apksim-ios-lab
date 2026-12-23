#ifndef APX_CXX_TIME_H
#define APX_CXX_TIME_H
#include_next <time.h>
#define CLOCK_REALTIME CLOCK_REALTIME  // libc++ asks with #ifdef
#define CLOCK_MONOTONIC CLOCK_MONOTONIC
#define CLOCK_MONOTONIC_RAW CLOCK_MONOTONIC_RAW
#define CLOCK_UPTIME_RAW CLOCK_UPTIME_RAW
__BEGIN_DECLS
char *asctime(const struct tm *), *ctime(const time_t *);
__END_DECLS
#endif
