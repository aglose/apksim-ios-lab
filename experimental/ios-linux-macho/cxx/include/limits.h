#ifndef APX_CXX_LIMITS_H
#define APX_CXX_LIMITS_H
#include_next <limits.h>
#undef MB_LEN_MAX
#define MB_LEN_MAX 6
#define PATH_MAX 1024
#define SSIZE_MAX __LONG_MAX__
#endif
