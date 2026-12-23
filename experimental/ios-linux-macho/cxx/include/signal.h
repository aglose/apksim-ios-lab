#ifndef APX_CXX_SIGNAL_H
#define APX_CXX_SIGNAL_H
#include <sys/cdefs.h>
typedef int sig_atomic_t;
#define SIG_DFL ((void (*)(int))0)
#define SIG_IGN ((void (*)(int))1)
#define SIG_ERR ((void (*)(int)) - 1)
#define SIGINT 2
#define SIGILL 4
#define SIGABRT 6
#define SIGFPE 8
#define SIGSEGV 11
#define SIGTERM 15
__BEGIN_DECLS
void (*signal(int, void (*)(int)))(int);
int raise(int);
__END_DECLS
#endif
