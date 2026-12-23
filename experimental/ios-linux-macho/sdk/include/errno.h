#ifndef APX_ERRNO_H
#define APX_ERRNO_H
#include <sys/cdefs.h>
__BEGIN_DECLS
int *__error(void);
__END_DECLS
#define errno (*__error())
#define EPERM 1
#define ENOENT 2
#define EINTR 4
#define EIO 5
#define EBADF 9
#define ENOMEM 12
#define EACCES 13
#define EEXIST 17
#define ENOTDIR 20
#define EISDIR 21
#define EINVAL 22
#define ENOSPC 28
#define EPIPE 32
#define ERANGE 34
#define EAGAIN 35
#define ETIMEDOUT 60
#define ENOTEMPTY 66
#endif
