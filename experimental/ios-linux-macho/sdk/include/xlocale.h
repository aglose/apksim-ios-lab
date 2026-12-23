#ifndef APX_XLOCALE_H
#define APX_XLOCALE_H
#include <sys/cdefs.h>
#include <sys/types.h>
#include <locale.h>
#include <stdio.h>
struct tm;
typedef struct _xlocale *locale_t;
#define LC_GLOBAL_LOCALE ((locale_t)-1)
#define LC_C_LOCALE ((locale_t)0)
#define LC_COLLATE_MASK (1 << 0)
#define LC_CTYPE_MASK (1 << 1)
#define LC_MESSAGES_MASK (1 << 2)
#define LC_MONETARY_MASK (1 << 3)
#define LC_NUMERIC_MASK (1 << 4)
#define LC_TIME_MASK (1 << 5)
#define LC_ALL_MASK 0x3f
__BEGIN_DECLS
locale_t newlocale(int mask, const char *, locale_t base), uselocale(locale_t), duplocale(locale_t);
int freelocale(locale_t), strcoll_l(const char *, const char *, locale_t), strcasecmp_l(const char *, const char *, locale_t), strncasecmp_l(const char *, const char *, size_t, locale_t), tolower_l(int, locale_t), toupper_l(int, locale_t);
int snprintf_l(char *__restrict, size_t, locale_t, const char *__restrict, ...), sprintf_l(char *__restrict, locale_t, const char *__restrict, ...), fprintf_l(FILE *__restrict, locale_t, const char *__restrict, ...), asprintf_l(char **__restrict, locale_t, const char *__restrict, ...), sscanf_l(const char *__restrict, locale_t, const char *__restrict, ...);
int vsnprintf_l(char *__restrict, size_t, locale_t, const char *__restrict, va_list), vasprintf_l(char **__restrict, locale_t, const char *__restrict, va_list);
struct lconv *localeconv_l(locale_t);
double strtod_l(const char *__restrict, char **__restrict, locale_t), atof_l(const char *, locale_t);
float strtof_l(const char *__restrict, char **__restrict, locale_t);
long strtol_l(const char *__restrict, char **__restrict, int, locale_t);
unsigned long strtoul_l(const char *__restrict, char **__restrict, int, locale_t);
long long strtoll_l(const char *__restrict, char **__restrict, int, locale_t);
unsigned long long strtoull_l(const char *__restrict, char **__restrict, int, locale_t);
size_t strftime_l(char *__restrict, size_t, const char *__restrict, const struct tm *__restrict, locale_t), strxfrm_l(char *__restrict, const char *__restrict, size_t, locale_t);
char *strptime_l(const char *__restrict, const char *__restrict, struct tm *__restrict, locale_t);
__END_DECLS
#endif
