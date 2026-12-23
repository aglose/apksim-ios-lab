#ifndef APX_UNISTD_H
#define APX_UNISTD_H
#include <sys/cdefs.h>
#include <sys/types.h>
#define STDIN_FILENO 0
#define STDOUT_FILENO 1
#define STDERR_FILENO 2
#define F_OK 0
#define X_OK 1
#define W_OK 2
#define R_OK 4
#ifndef SEEK_SET
#define SEEK_SET 0
#define SEEK_CUR 1
#define SEEK_END 2
#endif
__BEGIN_DECLS
int close(int), unlink(const char *), rmdir(const char *), access(const char *, int), usleep(useconds_t), fsync(int), ftruncate(int, off_t), chdir(const char *), isatty(int), gethostname(char *, size_t);
unsigned sleep(unsigned);
ssize_t read(int, void *, size_t), write(int, const void *, size_t), pread(int, void *, size_t, off_t), pwrite(int, const void *, size_t, off_t);
off_t lseek(int, off_t, int);
pid_t getpid(void), getppid(void);
uid_t getuid(void);
char *getcwd(char *, size_t);
void _exit(int) __attribute__((noreturn));
__END_DECLS
#endif
