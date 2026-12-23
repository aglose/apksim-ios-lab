#ifndef APX_DISPATCH_DISPATCH_H
#define APX_DISPATCH_DISPATCH_H
#include <objc/objc.h>
#include <stdint.h>
#include <sys/cdefs.h>
#include <sys/types.h>
#include <time.h>
#ifdef __OBJC__
@protocol OS_dispatch_object @end
#define APX_DISPATCH_DECL(name) @protocol OS_##name <OS_dispatch_object> @end typedef id<OS_##name> name##_t
typedef id<OS_dispatch_object> dispatch_object_t;
#else
#define APX_DISPATCH_DECL(name) typedef struct name##_s *name##_t
typedef void *dispatch_object_t;
#endif
APX_DISPATCH_DECL(dispatch_queue);
APX_DISPATCH_DECL(dispatch_group);
APX_DISPATCH_DECL(dispatch_semaphore);
APX_DISPATCH_DECL(dispatch_source);
typedef dispatch_queue_t dispatch_queue_global_t, dispatch_queue_main_t, dispatch_queue_serial_t, dispatch_queue_concurrent_t;
typedef void *dispatch_queue_attr_t;
typedef void (^dispatch_block_t)(void);
typedef void (*dispatch_function_t)(void *);
typedef uint64_t dispatch_time_t;
typedef long dispatch_once_t;
typedef unsigned dispatch_qos_class_t;
typedef const struct dispatch_source_type_s *dispatch_source_type_t;
#define DISPATCH_TIME_NOW 0ull
#define DISPATCH_TIME_FOREVER (~0ull)
#define NSEC_PER_SEC 1000000000ull
#define NSEC_PER_MSEC 1000000ull
#define NSEC_PER_USEC 1000ull
#define USEC_PER_SEC 1000000ull
#define MSEC_PER_SEC 1000ull
#define DISPATCH_QUEUE_PRIORITY_HIGH 2
#define DISPATCH_QUEUE_PRIORITY_DEFAULT 0
#define DISPATCH_QUEUE_PRIORITY_LOW (-2)
#define DISPATCH_QUEUE_PRIORITY_BACKGROUND (-32768)
#define QOS_CLASS_USER_INTERACTIVE 0x21
#define QOS_CLASS_USER_INITIATED 0x19
#define QOS_CLASS_DEFAULT 0x15
#define QOS_CLASS_UTILITY 0x11
#define QOS_CLASS_BACKGROUND 0x09
#define QOS_CLASS_UNSPECIFIED 0
#define DISPATCH_QUEUE_SERIAL ((dispatch_queue_attr_t)0)
#define DISPATCH_QUEUE_CONCURRENT ((dispatch_queue_attr_t)&_dispatch_queue_attr_concurrent)
#define DISPATCH_SOURCE_TYPE_TIMER ((dispatch_source_type_t)&_dispatch_source_type_timer)
__BEGIN_DECLS
extern struct dispatch_queue_s _dispatch_main_q;
extern struct dispatch_queue_attr_s { char apx_opaque[64]; } _dispatch_queue_attr_concurrent;
extern struct dispatch_source_type_apx { char apx_opaque[64]; } _dispatch_source_type_timer;
#ifdef __OBJC__
#define dispatch_get_main_queue() ((__bridge dispatch_queue_main_t)(void *)&_dispatch_main_q)
#else
#define dispatch_get_main_queue() ((dispatch_queue_main_t)(void *)&_dispatch_main_q)
#endif
dispatch_queue_global_t dispatch_get_global_queue(intptr_t identifier, uintptr_t flags) __attribute__((ns_returns_autoreleased));
dispatch_queue_t dispatch_queue_create(const char *label, dispatch_queue_attr_t) __attribute__((ns_returns_retained));
dispatch_queue_attr_t dispatch_queue_attr_make_with_qos_class(dispatch_queue_attr_t, dispatch_qos_class_t, int);
const char *dispatch_queue_get_label(dispatch_queue_t);
void dispatch_async(dispatch_queue_t, dispatch_block_t), dispatch_sync(dispatch_queue_t, __attribute__((noescape)) dispatch_block_t), dispatch_barrier_async(dispatch_queue_t, dispatch_block_t), dispatch_barrier_sync(dispatch_queue_t, __attribute__((noescape)) dispatch_block_t);
void dispatch_async_f(dispatch_queue_t, void *, dispatch_function_t), dispatch_sync_f(dispatch_queue_t, void *, dispatch_function_t);
void dispatch_after(dispatch_time_t, dispatch_queue_t, dispatch_block_t);
void dispatch_apply(size_t, dispatch_queue_t, __attribute__((noescape)) void (^)(size_t));
dispatch_time_t dispatch_time(dispatch_time_t, int64_t), dispatch_walltime(const struct timespec *, int64_t);
void dispatch_once(dispatch_once_t *, __attribute__((noescape)) dispatch_block_t);
dispatch_group_t dispatch_group_create(void) __attribute__((ns_returns_retained));
void dispatch_group_async(dispatch_group_t, dispatch_queue_t, dispatch_block_t), dispatch_group_enter(dispatch_group_t), dispatch_group_leave(dispatch_group_t), dispatch_group_notify(dispatch_group_t, dispatch_queue_t, dispatch_block_t);
intptr_t dispatch_group_wait(dispatch_group_t, dispatch_time_t);
dispatch_semaphore_t dispatch_semaphore_create(intptr_t) __attribute__((ns_returns_retained));
intptr_t dispatch_semaphore_wait(dispatch_semaphore_t, dispatch_time_t), dispatch_semaphore_signal(dispatch_semaphore_t);
dispatch_source_t dispatch_source_create(dispatch_source_type_t, uintptr_t, uintptr_t, dispatch_queue_t) __attribute__((ns_returns_retained));
void dispatch_source_set_timer(dispatch_source_t, dispatch_time_t, uint64_t interval, uint64_t leeway), dispatch_source_set_event_handler(dispatch_source_t, dispatch_block_t), dispatch_source_set_cancel_handler(dispatch_source_t, dispatch_block_t), dispatch_source_cancel(dispatch_source_t);
intptr_t dispatch_source_testcancel(dispatch_source_t);
void dispatch_resume(dispatch_object_t), dispatch_suspend(dispatch_object_t), dispatch_activate(dispatch_object_t);
void dispatch_queue_set_specific(dispatch_queue_t, const void *key, void *context, dispatch_function_t);
void *dispatch_get_specific(const void *key);
dispatch_block_t dispatch_block_create(unsigned long flags, dispatch_block_t) __attribute__((ns_returns_retained));
void dispatch_block_cancel(dispatch_block_t), dispatch_block_perform(unsigned long flags, __attribute__((noescape)) dispatch_block_t), dispatch_block_notify(dispatch_block_t, dispatch_queue_t, dispatch_block_t);
intptr_t dispatch_block_testcancel(dispatch_block_t), dispatch_block_wait(dispatch_block_t, dispatch_time_t);
void dispatch_main(void) __attribute__((noreturn));
__END_DECLS
#endif
