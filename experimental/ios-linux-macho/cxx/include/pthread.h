#ifndef APX_CXX_PTHREAD_H
#define APX_CXX_PTHREAD_H
#include_next <pthread.h>
#include <sched.h>
typedef unsigned mach_port_t;
__BEGIN_DECLS
mach_port_t pthread_mach_thread_np(pthread_t);
__END_DECLS
#endif
