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
#define DISPATCH_SOURCE_TYPE_DATA_ADD ((dispatch_source_type_t)&_dispatch_source_type_data_add)
#define DISPATCH_SOURCE_TYPE_DATA_OR ((dispatch_source_type_t)&_dispatch_source_type_data_or)
#define DISPATCH_SOURCE_TYPE_DATA_REPLACE ((dispatch_source_type_t)&_dispatch_source_type_data_replace)
#define DISPATCH_TIMER_STRICT 1ul
#define DISPATCH_WALLTIME_NOW (~1ull)
#define DISPATCH_TARGET_QUEUE_DEFAULT NULL
#define DISPATCH_CURRENT_QUEUE_LABEL NULL
#define DISPATCH_APPLY_AUTO NULL
#define DISPATCH_QUEUE_SERIAL_WITH_AUTORELEASE_POOL dispatch_queue_attr_make_with_autorelease_frequency(DISPATCH_QUEUE_SERIAL, 1)
#define DISPATCH_QUEUE_CONCURRENT_WITH_AUTORELEASE_POOL dispatch_queue_attr_make_with_autorelease_frequency(DISPATCH_QUEUE_CONCURRENT, 1)
#define DISPATCH_AUTORELEASE_FREQUENCY_INHERIT 0ul
#define DISPATCH_AUTORELEASE_FREQUENCY_WORK_ITEM 1ul
#define DISPATCH_AUTORELEASE_FREQUENCY_NEVER 2ul
#define DISPATCH_BLOCK_BARRIER 1ul
#define DISPATCH_BLOCK_DETACHED 2ul
#define DISPATCH_BLOCK_ASSIGN_CURRENT 4ul
#define DISPATCH_BLOCK_NO_QOS_CLASS 8ul
#define DISPATCH_BLOCK_INHERIT_QOS_CLASS 0x10ul
#define DISPATCH_BLOCK_ENFORCE_QOS_CLASS 0x20ul
__BEGIN_DECLS
extern struct dispatch_queue_s _dispatch_main_q;
extern struct dispatch_queue_attr_s { char apx_opaque[64]; } _dispatch_queue_attr_concurrent;
extern struct dispatch_source_type_apx { char apx_opaque[64]; } _dispatch_source_type_timer, _dispatch_source_type_data_add, _dispatch_source_type_data_or, _dispatch_source_type_data_replace;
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
// The versions that take a function and a context, for C.
void dispatch_barrier_async_f(dispatch_queue_t, void *, dispatch_function_t), dispatch_barrier_sync_f(dispatch_queue_t, void *, dispatch_function_t), dispatch_async_and_wait_f(dispatch_queue_t, void *, dispatch_function_t), dispatch_barrier_async_and_wait_f(dispatch_queue_t, void *, dispatch_function_t);
void dispatch_after_f(dispatch_time_t, dispatch_queue_t, void *, dispatch_function_t), dispatch_apply_f(size_t, dispatch_queue_t, void *, void (*)(void *, size_t)), dispatch_once_f(dispatch_once_t *, void *, dispatch_function_t);
void dispatch_group_async_f(dispatch_group_t, dispatch_queue_t, void *, dispatch_function_t), dispatch_group_notify_f(dispatch_group_t, dispatch_queue_t, void *, dispatch_function_t);
void dispatch_source_set_event_handler_f(dispatch_source_t, dispatch_function_t), dispatch_source_set_cancel_handler_f(dispatch_source_t, dispatch_function_t);
void dispatch_async_and_wait(dispatch_queue_t, __attribute__((noescape)) dispatch_block_t), dispatch_barrier_async_and_wait(dispatch_queue_t, __attribute__((noescape)) dispatch_block_t);
void dispatch_set_context(dispatch_object_t, void *), dispatch_set_finalizer_f(dispatch_object_t, dispatch_function_t), dispatch_set_target_queue(dispatch_object_t, dispatch_queue_t);
void *dispatch_get_context(dispatch_object_t), *dispatch_queue_get_specific(dispatch_queue_t, const void *key);
dispatch_queue_t dispatch_queue_create_with_target(const char *label, dispatch_queue_attr_t, dispatch_queue_t target) __asm__("_dispatch_queue_create_with_target$V2") __attribute__((ns_returns_retained));
dispatch_queue_attr_t dispatch_queue_attr_make_initially_inactive(dispatch_queue_attr_t), dispatch_queue_attr_make_with_autorelease_frequency(dispatch_queue_attr_t, unsigned long);
void dispatch_assert_queue(dispatch_queue_t) __asm__("_dispatch_assert_queue$V2"), dispatch_assert_queue_not(dispatch_queue_t) __asm__("_dispatch_assert_queue_not$V2"), dispatch_assert_queue_barrier(dispatch_queue_t);
void dispatch_source_set_registration_handler(dispatch_source_t, dispatch_block_t), dispatch_source_merge_data(dispatch_source_t, uintptr_t);
uintptr_t dispatch_source_get_data(dispatch_source_t), dispatch_source_get_handle(dispatch_source_t), dispatch_source_get_mask(dispatch_source_t);
dispatch_block_t dispatch_block_create_with_qos_class(unsigned long flags, dispatch_qos_class_t, int, dispatch_block_t) __attribute__((ns_returns_retained));
dispatch_qos_class_t dispatch_queue_get_qos_class(dispatch_queue_t, int *), qos_class_self(void), qos_class_main(void);
#ifdef __OBJC__
#if __has_feature(objc_arc)
#define APX_DISPATCH_COUNTED __attribute__((unavailable("ARC counts dispatch objects")))
#endif
#endif
#ifndef APX_DISPATCH_COUNTED
#define APX_DISPATCH_COUNTED
#endif
void dispatch_retain(dispatch_object_t) APX_DISPATCH_COUNTED, dispatch_release(dispatch_object_t) APX_DISPATCH_COUNTED;
__END_DECLS
#endif
