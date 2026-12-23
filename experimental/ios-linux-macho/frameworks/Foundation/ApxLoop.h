// The host's side of run loop observers (runtime/dispatch.c).
#ifndef APX_LOOP_H
#define APX_LOOP_H
// fn runs on the main thread, outside any lock: 1 before the main loop waits for something to do, 0 after it woke.
// Work it queues is done before the wait. NULL: none.
void apx_loop_observe(void (*fn)(int waiting));
unsigned apx_loop_main_blocks(void);  // how many blocks of GCD's main queue have run
int apx_run_loop_pass(void);  // all that is ready now, without waiting; how many that were
unsigned apx_run_loop_wakes(void);  // how often the main loop was woken
// apx_run_loop, but a wake after apx_run_loop_wakes() returned `seen` ends it too. Whoever looks for something to do
// before the wait asks first: what another thread adds after the look would not be noticed otherwise.
int apx_run_loop_since(unsigned seen, double until, int once);
#ifdef __OBJC__
#import <Foundation/Foundation.h>
FOUNDATION_EXPORT NSRunLoop *APXRunLoopOfThread(NSThread *t);
// source: a run that ends after one source ends after this block.
FOUNDATION_EXPORT void APXRunLoopPerform(NSRunLoop *loop, NSArray<NSRunLoopMode> *modes, BOOL source,
                                         void (^block)(void));
// The thread, which says that it is finished, will not run its loop again: what waits there is let go of, and so is what
// comes later.
FOUNDATION_EXPORT void APXRunLoopEnd(NSThread *t);
// For UIKit, on the main thread: a scroll view starts or stops following a finger or slowing down. Meanwhile the main
// loop is in UITrackingRunLoopMode, where timers of the default mode wait, as on iOS.
FOUNDATION_EXPORT void APXRunLoopTracking(BOOL on);
#endif
#endif
