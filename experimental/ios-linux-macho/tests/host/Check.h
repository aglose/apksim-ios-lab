// What the checks of tests/host.py share: the kit's root class (MiniKit.m) and CHECK.
#include <dispatch/dispatch.h>
#include <objc/message.h>
#include <objc/objc-internal.h>
#include <objc/runtime.h>
#include <pthread.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

@protocol NSObject @end
@interface NSObject <NSObject> { Class isa; }
+ (instancetype)alloc; + (instancetype)new; + (Class)class; + (Class)superclass; + (BOOL)respondsToSelector:(SEL)s;
- (instancetype)init; - (Class)class; - (BOOL)isKindOfClass:(Class)c; - (BOOL)respondsToSelector:(SEL)s; - (id)copy;
@end
@interface NSString : NSObject - (const char *)UTF8String; - (unsigned long)length; @end
// Of <dispatch/dispatch.h>, what the kit's headers do not declare.
__BEGIN_DECLS
extern struct dispatch_source_type_apx _dispatch_source_type_data_add, _dispatch_source_type_data_or, _dispatch_source_type_data_replace;
#define SOURCE(kind) ((dispatch_source_type_t)&_dispatch_source_type_##kind)
dispatch_queue_t dispatch_queue_create_with_target(const char *, dispatch_queue_attr_t, dispatch_queue_t) __attribute__((ns_returns_retained));
dispatch_queue_attr_t dispatch_queue_attr_make_initially_inactive(dispatch_queue_attr_t);
void dispatch_set_target_queue(dispatch_object_t, dispatch_queue_t), dispatch_assert_queue(dispatch_queue_t), dispatch_assert_queue_not(dispatch_queue_t);
void dispatch_barrier_sync_f(dispatch_queue_t, void *, dispatch_function_t), dispatch_async_and_wait_f(dispatch_queue_t, void *, dispatch_function_t);
void dispatch_async_and_wait(dispatch_queue_t, __attribute__((noescape)) dispatch_block_t), dispatch_apply_f(size_t, dispatch_queue_t, void *, void (*)(void *, size_t));
void dispatch_source_merge_data(dispatch_source_t, uintptr_t), dispatch_source_set_registration_handler(dispatch_source_t, dispatch_block_t);
uintptr_t dispatch_source_get_data(dispatch_source_t), dispatch_source_get_handle(dispatch_source_t);
void dispatch_set_context(dispatch_object_t, void *), dispatch_set_finalizer_f(dispatch_object_t, dispatch_function_t), *dispatch_get_context(dispatch_object_t);
unsigned dispatch_queue_get_qos_class(dispatch_queue_t, int *), qos_class_self(void);
__END_DECLS

static _Atomic int failed, passed;
#define CHECK(...) do { if (__VA_ARGS__) passed++; else { failed++; printf("FAIL %s:%d %s\n", __func__, __LINE__, #__VA_ARGS__); } } while (0)
static inline double now_ms(void) { return (double)clock_gettime_nsec_np(CLOCK_MONOTONIC) / 1e6; }
static inline void done(void) {
  printf("host check: %d passed, %d failed\n", passed, failed);
  fflush(stdout);
  exit(failed ? 1 : 0);
}
static inline BOOL crash_wanted(const char *kind) { const char *v = getenv("HOSTCHECK_CRASH"); return v && !strcmp(v, kind); }
