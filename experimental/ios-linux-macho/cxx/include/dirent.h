#ifndef APX_CXX_DIRENT_H
#define APX_CXX_DIRENT_H
#include_next <dirent.h>
#define DT_UNKNOWN 0
#define DT_FIFO 1
#define DT_CHR 2
#define DT_BLK 6
#define DT_SOCK 12
__BEGIN_DECLS
DIR *fdopendir(int);
int dirfd(DIR *);
void rewinddir(DIR *);
__END_DECLS
#endif
