#ifndef APX_STDIO_H
#define APX_STDIO_H
#include <stdarg.h>
#include <sys/cdefs.h>
#include <sys/types.h>
typedef struct __sFILE FILE;
typedef long long fpos_t;
#define EOF (-1)
#define BUFSIZ 1024
#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2
__BEGIN_DECLS
extern FILE *__stdinp, *__stdoutp, *__stderrp;
#define stdin __stdinp
#define stdout __stdoutp
#define stderr __stderrp
int printf(const char *restrict, ...) __attribute__((format(printf, 1, 2)));
int fprintf(FILE *restrict, const char *restrict, ...) __attribute__((format(printf, 2, 3)));
int sprintf(char *restrict, const char *restrict, ...) __attribute__((format(printf, 2, 3)));
int snprintf(char *restrict, size_t, const char *restrict, ...) __attribute__((format(printf, 3, 4)));
int asprintf(char **restrict, const char *restrict, ...) __attribute__((format(printf, 2, 3)));
int sscanf(const char *restrict, const char *restrict, ...);
int vprintf(const char *restrict, va_list), vfprintf(FILE *restrict, const char *restrict, va_list);
int vsprintf(char *restrict, const char *restrict, va_list), vsnprintf(char *restrict, size_t, const char *restrict, va_list);
int vasprintf(char **restrict, const char *restrict, va_list);
int puts(const char *), putchar(int), fputs(const char *restrict, FILE *restrict), fputc(int, FILE *), putc(int, FILE *);
FILE *fopen(const char *restrict, const char *restrict), *fdopen(int, const char *);
int fclose(FILE *), fflush(FILE *), feof(FILE *), ferror(FILE *), fseek(FILE *, long, int), fgetc(FILE *), getc(FILE *), ungetc(int, FILE *), fileno(FILE *);
long ftell(FILE *);
void rewind(FILE *), perror(const char *);
size_t fread(void *restrict, size_t, size_t, FILE *restrict), fwrite(const void *restrict, size_t, size_t, FILE *restrict);
char *fgets(char *restrict, int, FILE *restrict);
int remove(const char *), rename(const char *, const char *);
__END_DECLS
#endif
