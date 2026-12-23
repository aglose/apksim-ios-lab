#ifndef APX_CXX_UNISTD_H
#define APX_CXX_UNISTD_H
#include_next <unistd.h>
#define _PC_PATH_MAX 5
#define _SC_PAGESIZE 29
#define _SC_NPROCESSORS_ONLN 58
__BEGIN_DECLS
int link(const char *, const char *), symlink(const char *, const char *), truncate(const char *, off_t), unlinkat(int, const char *, int);
ssize_t readlink(const char *, char *, size_t);
long pathconf(const char *, int), sysconf(int);
__END_DECLS
#endif
