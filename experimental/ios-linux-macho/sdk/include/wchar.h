#ifndef APX_WCHAR_H
#define APX_WCHAR_H
#include <sys/cdefs.h>
#include <sys/types.h>
#include <stdio.h>
typedef int wint_t;
typedef union { char __mbstate8[128]; long long _mbstateL; } mbstate_t;
#define WEOF ((wint_t)-1)
#ifndef WCHAR_MAX
#define WCHAR_MAX 0x7fffffff
#define WCHAR_MIN (-0x7fffffff - 1)
#endif
__BEGIN_DECLS
size_t wcslen(const wchar_t *), wcsnlen(const wchar_t *, size_t), mbrtowc(wchar_t *__restrict, const char *__restrict, size_t, mbstate_t *__restrict), wcrtomb(char *__restrict, wchar_t, mbstate_t *__restrict), mbrlen(const char *__restrict, size_t, mbstate_t *__restrict), mbsrtowcs(wchar_t *__restrict, const char **__restrict, size_t, mbstate_t *__restrict), wcsrtombs(char *__restrict, const wchar_t **__restrict, size_t, mbstate_t *__restrict);
wchar_t *wcscpy(wchar_t *__restrict, const wchar_t *__restrict), *wcsncpy(wchar_t *__restrict, const wchar_t *__restrict, size_t), *wcscat(wchar_t *__restrict, const wchar_t *__restrict), *wcsncat(wchar_t *__restrict, const wchar_t *__restrict, size_t), *wcschr(const wchar_t *, wchar_t), *wcsrchr(const wchar_t *, wchar_t), *wcsstr(const wchar_t *, const wchar_t *), *wcsdup(const wchar_t *);
wchar_t *wmemcpy(wchar_t *__restrict, const wchar_t *__restrict, size_t), *wmemmove(wchar_t *, const wchar_t *, size_t), *wmemset(wchar_t *, wchar_t, size_t), *wmemchr(const wchar_t *, wchar_t, size_t);
int wcscmp(const wchar_t *, const wchar_t *), wcsncmp(const wchar_t *, const wchar_t *, size_t), wcscasecmp(const wchar_t *, const wchar_t *), wmemcmp(const wchar_t *, const wchar_t *, size_t), wctob(wint_t), mbsinit(const mbstate_t *);
long wcstol(const wchar_t *__restrict, wchar_t **__restrict, int);
unsigned long wcstoul(const wchar_t *__restrict, wchar_t **__restrict, int);
double wcstod(const wchar_t *__restrict, wchar_t **__restrict);
wint_t btowc(int), fgetwc(FILE *), fputwc(wchar_t, FILE *);
__END_DECLS
#endif
