#ifndef APX_DIRENT_H
#define APX_DIRENT_H
#include <sys/cdefs.h>
#include <sys/types.h>
#define DT_DIR 4
#define DT_REG 8
#define DT_LNK 10
struct dirent { ino_t d_ino; uint64_t d_seekoff; uint16_t d_reclen, d_namlen; uint8_t d_type; char d_name[1024]; };
typedef struct __apx_DIR DIR;
__BEGIN_DECLS
DIR *opendir(const char *);
struct dirent *readdir(DIR *);
int closedir(DIR *);
__END_DECLS
#endif
