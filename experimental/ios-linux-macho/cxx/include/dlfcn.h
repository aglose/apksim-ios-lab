#ifndef APX_CXX_DLFCN_H
#define APX_CXX_DLFCN_H
#include <sys/cdefs.h>
#define RTLD_LAZY 0x1
#define RTLD_NOW 0x2
#define RTLD_NOLOAD 0x10
__BEGIN_DECLS
void *dlopen(const char *, int), *dlsym(void *, const char *);
int dlclose(void *);
char *dlerror(void);
__END_DECLS
#endif
