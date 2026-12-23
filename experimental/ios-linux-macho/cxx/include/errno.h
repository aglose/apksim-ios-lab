#ifndef APX_CXX_ERRNO_H
#define APX_CXX_ERRNO_H
#include_next <errno.h>
#undef EPERM
#define EPERM 1
#undef ENOENT
#define ENOENT 2
#undef ESRCH
#define ESRCH 3
#undef EINTR
#define EINTR 4
#undef EIO
#define EIO 5
#undef ENXIO
#define ENXIO 6
#undef E2BIG
#define E2BIG 7
#undef ENOEXEC
#define ENOEXEC 8
#undef EBADF
#define EBADF 9
#undef ECHILD
#define ECHILD 10
#undef EDEADLK
#define EDEADLK 11
#undef ENOMEM
#define ENOMEM 12
#undef EACCES
#define EACCES 13
#undef EFAULT
#define EFAULT 14
#undef ENOTBLK
#define ENOTBLK 15
#undef EBUSY
#define EBUSY 16
#undef EEXIST
#define EEXIST 17
#undef EXDEV
#define EXDEV 18
#undef ENODEV
#define ENODEV 19
#undef ENOTDIR
#define ENOTDIR 20
#undef EISDIR
#define EISDIR 21
#undef EINVAL
#define EINVAL 22
#undef ENFILE
#define ENFILE 23
#undef EMFILE
#define EMFILE 24
#undef ENOTTY
#define ENOTTY 25
#undef ETXTBSY
#define ETXTBSY 26
#undef EFBIG
#define EFBIG 27
#undef ENOSPC
#define ENOSPC 28
#undef ESPIPE
#define ESPIPE 29
#undef EROFS
#define EROFS 30
#undef EMLINK
#define EMLINK 31
#undef EPIPE
#define EPIPE 32
#undef EDOM
#define EDOM 33
#undef ERANGE
#define ERANGE 34
#undef EAGAIN
#define EAGAIN 35
#undef EINPROGRESS
#define EINPROGRESS 36
#undef EALREADY
#define EALREADY 37
#undef ENOTSOCK
#define ENOTSOCK 38
#undef EDESTADDRREQ
#define EDESTADDRREQ 39
#undef EMSGSIZE
#define EMSGSIZE 40
#undef EPROTOTYPE
#define EPROTOTYPE 41
#undef ENOPROTOOPT
#define ENOPROTOOPT 42
#undef EPROTONOSUPPORT
#define EPROTONOSUPPORT 43
#undef ENOTSUP
#define ENOTSUP 45
#undef EAFNOSUPPORT
#define EAFNOSUPPORT 47
#undef EADDRINUSE
#define EADDRINUSE 48
#undef EADDRNOTAVAIL
#define EADDRNOTAVAIL 49
#undef ENETDOWN
#define ENETDOWN 50
#undef ENETUNREACH
#define ENETUNREACH 51
#undef ENETRESET
#define ENETRESET 52
#undef ECONNABORTED
#define ECONNABORTED 53
#undef ECONNRESET
#define ECONNRESET 54
#undef ENOBUFS
#define ENOBUFS 55
#undef EISCONN
#define EISCONN 56
#undef ENOTCONN
#define ENOTCONN 57
#undef ETIMEDOUT
#define ETIMEDOUT 60
#undef ECONNREFUSED
#define ECONNREFUSED 61
#undef ELOOP
#define ELOOP 62
#undef ENAMETOOLONG
#define ENAMETOOLONG 63
#undef EHOSTDOWN
#define EHOSTDOWN 64
#undef EHOSTUNREACH
#define EHOSTUNREACH 65
#undef ENOTEMPTY
#define ENOTEMPTY 66
#undef EDQUOT
#define EDQUOT 69
#undef ESTALE
#define ESTALE 70
#undef ENOLCK
#define ENOLCK 77
#undef ENOSYS
#define ENOSYS 78
#undef EOVERFLOW
#define EOVERFLOW 84
#undef ECANCELED
#define ECANCELED 89
#undef EIDRM
#define EIDRM 90
#undef ENOMSG
#define ENOMSG 91
#undef EILSEQ
#define EILSEQ 92
#undef EBADMSG
#define EBADMSG 94
#undef EMULTIHOP
#define EMULTIHOP 95
#undef ENODATA
#define ENODATA 96
#undef ENOLINK
#define ENOLINK 97
#undef ENOSR
#define ENOSR 98
#undef ENOSTR
#define ENOSTR 99
#undef EPROTO
#define EPROTO 100
#undef ETIME
#define ETIME 101
#undef EOPNOTSUPP
#define EOPNOTSUPP 102
#undef ENOTRECOVERABLE
#define ENOTRECOVERABLE 104
#undef EOWNERDEAD
#define EOWNERDEAD 105
#define EWOULDBLOCK EAGAIN
#endif
