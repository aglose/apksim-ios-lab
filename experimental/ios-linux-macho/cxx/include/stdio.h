#ifndef APX_CXX_STDIO_H
#define APX_CXX_STDIO_H
#include_next <stdio.h>
#define _IOFBF 0
#define _IOLBF 1
#define _IONBF 2
#define FOPEN_MAX 20
#define FILENAME_MAX 1024
#define L_tmpnam 1024
#define TMP_MAX 308915776
__BEGIN_DECLS
int fscanf(FILE *, const char *, ...), scanf(const char *, ...), vfscanf(FILE *, const char *, va_list), vscanf(const char *, va_list);
int vsscanf(const char *, const char *, va_list), fgetpos(FILE *, fpos_t *), fsetpos(FILE *, const fpos_t *), getchar(void);
int setvbuf(FILE *, char *, int, size_t), fseeko(FILE *, off_t, int);
off_t ftello(FILE *);
void setbuf(FILE *, char *), clearerr(FILE *);
FILE *freopen(const char *, const char *, FILE *), *tmpfile(void);
char *tmpnam(char *);
__END_DECLS
#endif
