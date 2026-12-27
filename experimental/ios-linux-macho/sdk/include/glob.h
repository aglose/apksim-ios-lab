#ifndef APX_GLOB_H
#define APX_GLOB_H
#include <sys/types.h>
#include <sys/cdefs.h>
typedef struct { size_t gl_pathc; int gl_matchc; size_t gl_offs; int gl_flags; char **gl_pathv; void *apx_functions[6]; } glob_t;
#define GLOB_ERR 0x4
#define GLOB_MARK 0x8
#define GLOB_NOCHECK 0x10
#define GLOB_NOSORT 0x20
#define GLOB_BRACE 0x80
#define GLOB_TILDE 0x800
#define GLOB_NOSPACE (-1)
#define GLOB_ABORTED (-2)
#define GLOB_NOMATCH (-3)
__BEGIN_DECLS
int glob(const char *, int, int (*)(const char *, int), glob_t *);
void globfree(glob_t *);
__END_DECLS
#endif
