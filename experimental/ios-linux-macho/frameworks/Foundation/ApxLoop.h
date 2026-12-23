// The host's side of run loop observers (runtime/dispatch.c).
#ifndef APX_LOOP_H
#define APX_LOOP_H
// fn runs on the main thread, outside any lock: 1 before the main loop waits for something to do, 0 after it woke.
// Work it queues is done before the wait. NULL: none.
void apx_loop_observe(void (*fn)(int waiting));
#endif
