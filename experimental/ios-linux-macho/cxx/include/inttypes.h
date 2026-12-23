#ifndef APX_CXX_INTTYPES_H
#define APX_CXX_INTTYPES_H
#include <stdint.h>
#include <sys/types.h>
#include <sys/cdefs.h>
#define PRId32 "d"
#define PRIu32 "u"
#define PRIx32 "x"
#define PRId64 "lld"
#define PRIu64 "llu"
#define PRIx64 "llx"
typedef struct { intmax_t quot, rem; } imaxdiv_t;
__BEGIN_DECLS
intmax_t imaxabs(intmax_t), strtoimax(const char *, char **, int);
uintmax_t strtoumax(const char *, char **, int);
imaxdiv_t imaxdiv(intmax_t, intmax_t);
__END_DECLS
#endif
