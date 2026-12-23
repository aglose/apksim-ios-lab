#ifndef APX_CXX_STDLIB_H
#define APX_CXX_STDLIB_H
#include_next <stdlib.h>
typedef struct { long long quot, rem; } lldiv_t;
__BEGIN_DECLS
extern int __mb_cur_max;
#define MB_CUR_MAX __mb_cur_max
lldiv_t lldiv(long long, long long);
long double strtold(const char *, char **);
int posix_memalign(void **, size_t, size_t), system(const char *);
void *aligned_alloc(size_t, size_t);
int mblen(const char *, size_t), mbtowc(wchar_t *, const char *, size_t), wctomb(char *, wchar_t);
size_t mbstowcs(wchar_t *, const char *, size_t), wcstombs(char *, const wchar_t *, size_t);
int at_quick_exit(void (*)(void));
void quick_exit(int) __attribute__((noreturn));
__END_DECLS
#endif
