#ifndef APX_CXX_STRING_H
#define APX_CXX_STRING_H
#include_next <string.h>
__BEGIN_DECLS
size_t strxfrm(char *, const char *, size_t);
int strerror_r(int, char *, size_t);
__END_DECLS
#endif
