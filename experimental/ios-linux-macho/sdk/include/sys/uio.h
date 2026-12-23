#ifndef APX_SYS_UIO_H
#define APX_SYS_UIO_H
#include <sys/cdefs.h>
#include <sys/types.h>
struct iovec { void *iov_base; size_t iov_len; };
__BEGIN_DECLS
ssize_t readv(int, const struct iovec *, int), writev(int, const struct iovec *, int);
__END_DECLS
#endif
