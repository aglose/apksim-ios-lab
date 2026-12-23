#ifndef APX_CXX_SYS_STATVFS_H
#define APX_CXX_SYS_STATVFS_H
#include <sys/cdefs.h>
struct statvfs {
  unsigned long f_bsize, f_frsize;
  unsigned f_blocks, f_bfree, f_bavail, f_files, f_ffree, f_favail;
  unsigned long f_fsid, f_flag, f_namemax;
};
__BEGIN_DECLS
int statvfs(const char *, struct statvfs *), fstatvfs(int, struct statvfs *);
__END_DECLS
#endif
