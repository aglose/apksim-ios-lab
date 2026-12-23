#ifndef APX_STDLIB_H
#define APX_STDLIB_H
#include <sys/cdefs.h>
#include <sys/types.h>
#define EXIT_SUCCESS 0
#define EXIT_FAILURE 1
#define RAND_MAX 0x7fffffff
typedef struct { int quot, rem; } div_t;
typedef struct { long quot, rem; } ldiv_t;
__BEGIN_DECLS
void *malloc(size_t), *calloc(size_t, size_t), *realloc(void *, size_t), *reallocf(void *, size_t);
void free(void *);
void abort(void) __attribute__((noreturn)), exit(int) __attribute__((noreturn)), _Exit(int) __attribute__((noreturn));
int atexit(void (*)(void));
int atoi(const char *), abs(int), rand(void), rand_r(unsigned *);
long atol(const char *), labs(long), random(void);
long long atoll(const char *), llabs(long long);
double atof(const char *), strtod(const char *restrict, char **restrict), drand48(void);
float strtof(const char *restrict, char **restrict);
long strtol(const char *restrict, char **restrict, int);
unsigned long strtoul(const char *restrict, char **restrict, int);
long long strtoll(const char *restrict, char **restrict, int);
unsigned long long strtoull(const char *restrict, char **restrict, int);
void srand(unsigned), srandom(unsigned), srand48(long);
uint32_t arc4random(void), arc4random_uniform(uint32_t);
void arc4random_buf(void *, size_t);
void qsort(void *, size_t, size_t, int (*)(const void *, const void *));
void qsort_b(void *, size_t, size_t, int (^)(const void *, const void *));
void *bsearch(const void *, const void *, size_t, size_t, int (*)(const void *, const void *));
char *getenv(const char *), *realpath(const char *restrict, char *restrict), *mkdtemp(char *);
int setenv(const char *, const char *, int), unsetenv(const char *), mkstemp(char *);
div_t div(int, int);
ldiv_t ldiv(long, long);
__END_DECLS
#define alloca(n) __builtin_alloca(n)
#endif
