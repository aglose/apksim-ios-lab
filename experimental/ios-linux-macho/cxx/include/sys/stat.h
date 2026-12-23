#ifndef APX_CXX_SYS_STAT_H
#define APX_CXX_SYS_STAT_H
#include_next <sys/stat.h>
#define S_IFIFO 0010000
#define S_IFCHR 0020000
#define S_IFBLK 0060000
#define S_IFSOCK 0140000
#define S_ISFIFO(m) (((m) & S_IFMT) == S_IFIFO)
#define S_ISCHR(m) (((m) & S_IFMT) == S_IFCHR)
#define S_ISBLK(m) (((m) & S_IFMT) == S_IFBLK)
#define S_ISSOCK(m) (((m) & S_IFMT) == S_IFSOCK)
#define UTIME_NOW -1
#define UTIME_OMIT -2
__BEGIN_DECLS
int fchmod(int, mode_t), fchmodat(int, const char *, mode_t, int), utimensat(int, const char *, const struct timespec[2], int);
__END_DECLS
#endif
