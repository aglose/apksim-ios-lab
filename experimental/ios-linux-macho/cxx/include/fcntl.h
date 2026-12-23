#ifndef APX_CXX_FCNTL_H
#define APX_CXX_FCNTL_H
#include_next <fcntl.h>
#define O_NOFOLLOW 0x100
#define O_DIRECTORY 0x100000
#define AT_FDCWD (-2)
#define AT_SYMLINK_NOFOLLOW 0x20
#define AT_REMOVEDIR 0x80
__BEGIN_DECLS
int openat(int, const char *, int, ...), fcntl(int, int, ...);
__END_DECLS
#endif
