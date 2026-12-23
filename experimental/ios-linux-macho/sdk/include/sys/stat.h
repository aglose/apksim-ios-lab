#ifndef APX_SYS_STAT_H
#define APX_SYS_STAT_H
#include <time.h>
struct stat {
  dev_t st_dev; mode_t st_mode; uint16_t st_nlink; ino_t st_ino; uid_t st_uid; gid_t st_gid; dev_t st_rdev;
  struct timespec st_atimespec, st_mtimespec, st_ctimespec, st_birthtimespec;
  off_t st_size; int64_t st_blocks; int32_t st_blksize; uint32_t st_flags, st_gen; int32_t st_lspare; int64_t st_qspare[2];
};
#define st_mtime st_mtimespec.tv_sec
#define S_IFMT 0170000
#define S_IFDIR 0040000
#define S_IFREG 0100000
#define S_IFLNK 0120000
#define S_ISDIR(m) (((m) & S_IFMT) == S_IFDIR)
#define S_ISREG(m) (((m) & S_IFMT) == S_IFREG)
#define S_ISLNK(m) (((m) & S_IFMT) == S_IFLNK)
__BEGIN_DECLS
int stat(const char *restrict, struct stat *restrict), lstat(const char *restrict, struct stat *restrict), fstat(int, struct stat *);
int mkdir(const char *, mode_t), chmod(const char *, mode_t);
__END_DECLS
#endif
