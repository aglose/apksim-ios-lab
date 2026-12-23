// The main run loop and Grand Central Dispatch.
//
// Each dispatch object is an Objective-C object (ARC retains it, collections hold it) whose one field points at a
// reference-counted C struct; queued work holds its own reference, so a queue released while busy finishes its work.
#include "host.h"

#include <errno.h>
#include <limits.h>
#include <math.h>
#include <time.h>
#include <unistd.h>

extern void apx_autorelease_thread_exit(void);

static struct timespec abs_time(double t) {
  if (t > 4e9) t = 4e9;
  if (t < 0) t = 0;
  struct timespec ts = {(time_t)t, (long)((t - floor(t)) * 1e9)};
  return ts;
}
double apx_now(void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec + (double)t.tv_nsec / 1e9;
}
static void cond_init(pthread_cond_t *c) {
  pthread_condattr_t a;
  pthread_condattr_init(&a);
  pthread_condattr_setclock(&a, CLOCK_MONOTONIC);
  pthread_cond_init(c, &a);
  pthread_condattr_destroy(&a);
}

// ---- Main loop ----
typedef struct Item { struct Item *next; apx_fn fn; void *ctx; } Item;
typedef struct Timer { struct Timer *next; uintptr_t id; double fire_at, interval; apx_fn fn; void *ctx; } Timer;
static pthread_mutex_t main_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t main_cond;
static pthread_t main_thread;
static Item *items, **items_tail = &items;
static Timer *timers;
static uintptr_t next_timer = 1;
static unsigned wakes;

int apx_is_main_thread(void) { return pthread_equal(pthread_self(), main_thread); }
void apx_main_async(apx_fn fn, void *ctx) {
  Item *i = malloc(sizeof *i);
  *i = (Item){NULL, fn, ctx};
  pthread_mutex_lock(&main_lock);
  *items_tail = i;
  items_tail = &i->next;
  pthread_cond_signal(&main_cond);
  pthread_mutex_unlock(&main_lock);
}
// The handle is a number that is never used twice, so stopping a timer that already fired or was stopped does nothing.
ApxTimer *apx_timer_start(double fire_at, double interval, apx_fn fn, void *ctx) {
  Timer *t = malloc(sizeof *t);
  pthread_mutex_lock(&main_lock);
  *t = (Timer){timers, next_timer++, fire_at, interval, fn, ctx};
  timers = t;
  uintptr_t handle = t->id;
  pthread_cond_signal(&main_cond);
  pthread_mutex_unlock(&main_lock);
  return (ApxTimer *)handle;
}
void apx_timer_stop(ApxTimer *handle) {
  pthread_mutex_lock(&main_lock);
  for (Timer **p = &timers; *p; p = &(*p)->next)
    if ((*p)->id == (uintptr_t)handle) { Timer *t = *p; *p = t->next; free(t); break; }
  pthread_mutex_unlock(&main_lock);
}
void apx_run_loop_wake(void) {
  pthread_mutex_lock(&main_lock);
  wakes++;
  pthread_cond_signal(&main_cond);
  pthread_mutex_unlock(&main_lock);
}
// Run loop observers (frameworks/Foundation/ApxLoop.h): fn(1) before the main loop waits, fn(0) after.
static void (*loop_observer)(int waiting);
void apx_loop_observe(void (*fn)(int waiting)) { loop_observer = fn; }
// Whether something is queued or a one-shot timer falls due within `horizon` seconds: `settle` waits for those.
int apx_loop_pending(double horizon) {
  double limit = apx_now() + horizon;
  pthread_mutex_lock(&main_lock);
  int busy = items != NULL;
  for (Timer *t = timers; t && !busy; t = t->next) busy = t->interval <= 0 && t->fire_at <= limit;
  pthread_mutex_unlock(&main_lock);
  return busy;
}
static void run(apx_fn fn, void *ctx) {
  void *pool = objc_autoreleasePoolPush();
  fn(ctx);
  objc_autoreleasePoolPop(pool);
}
static void observe(void *waiting) { if (loop_observer) loop_observer(waiting != NULL); }
int apx_run_loop(double until, int once) {
  int handled = 0;
  pthread_mutex_lock(&main_lock);
  unsigned seen = wakes;
  for (;;) {
    double now = apx_now(), next = until;
    int before = handled;
    Timer **due = NULL;
    for (Timer **p = &timers; *p; p = &(*p)->next) {
      if ((*p)->fire_at <= now) { if (!due || (*p)->fire_at < (*due)->fire_at || ((*p)->fire_at == (*due)->fire_at && (*p)->id < (*due)->id)) due = p; }
      else if ((*p)->fire_at < next) next = (*p)->fire_at;
    }
    if (due) {
      Timer *t = *due;
      apx_fn fn = t->fn;
      void *ctx = t->ctx;
      if (t->interval > 0) {
        t->fire_at += t->interval;
        if (t->fire_at <= now) t->fire_at = now + t->interval - fmod(now - t->fire_at, t->interval);  // missed ones are dropped
      } else { *due = t->next; free(t); }
      pthread_mutex_unlock(&main_lock);
      run(fn, ctx);
      pthread_mutex_lock(&main_lock);
      handled++;
      if (once) break;
    }
    Item *i = items;
    if (i) {
      if (!(items = i->next)) items_tail = &items;
      pthread_mutex_unlock(&main_lock);
      apx_fn fn = i->fn;
      void *ctx = i->ctx;
      free(i);  // first: an exception may leave the loop
      run(fn, ctx);
      pthread_mutex_lock(&main_lock);
      handled++;
      if (once) break;
    }
    if (handled != before) { if (apx_now() >= until) break; continue; }
    if (once && wakes != seen) break;
    if (apx_now() >= until) break;
    if (loop_observer) {
      unsigned woken = wakes;
      uintptr_t newest = next_timer;
      pthread_mutex_unlock(&main_lock);
      run(observe, (void *)1);
      pthread_mutex_lock(&main_lock);
      if (items || woken != wakes || newest != next_timer) continue;  // it made something to do
    }
    if (next == INFINITY) pthread_cond_wait(&main_cond, &main_lock);
    else { struct timespec ts = abs_time(next); pthread_cond_timedwait(&main_cond, &main_lock, &ts); }
    if (loop_observer) {
      pthread_mutex_unlock(&main_lock);
      run(observe, NULL);
      pthread_mutex_lock(&main_lock);
    }
  }
  pthread_mutex_unlock(&main_lock);
  return handled;
}
void apx_run_loop_forever(void) { for (;;) apx_run_loop(INFINITY, 0); }

// ---- Objects ----
typedef struct { void *isa; void *impl; } Object;
typedef struct { atomic_int refs; void (*destroy)(void *); } Counted;
static ObjcClass *cls_queue, *cls_static, *cls_group, *cls_sem, *cls_source, *cls_other;
static void *counted(size_t n, void (*destroy)(void *)) {
  Counted *c = calloc(1, n);
  c->refs = 1;
  c->destroy = destroy;
  return c;
}
static void *hold(void *c) { atomic_fetch_add(&((Counted *)c)->refs, 1); return c; }
static void drop(void *p) {
  Counted *c = p;
  if (c && atomic_fetch_sub(&c->refs, 1) == 1) { if (c->destroy) c->destroy(c); free(c); }
}
static Object *object(ObjcClass *cls, void *impl) {
  Object *o = class_createInstance(cls, sizeof *o - sizeof(void *));
  o->impl = impl;
  return o;
}
static void object_dealloc(Object *o, SEL sel) { (void)sel; drop(o->impl); object_dispose(o); }
#define IMPL(type, o) ((type *)((Object *)(o))->impl)
ObjcClass *apx_os_object_class(void) { return cls_other; }

// ---- Queues ----
typedef struct Waiter { pthread_cond_t cond; bool go; } Waiter;
typedef struct Work {
  struct Work *next;
  struct Queue *queue;
  void *block;       // or fn(ctx)
  apx_fn fn;
  void *ctx;
  struct Group *group;
  Waiter *waiter;    // a dispatch_sync caller, which runs the work itself
  bool barrier;
} Work;
typedef struct Specific { struct Specific *next; const void *key; void *value; apx_fn destroy; } Specific;
typedef struct Queue {
  Counted c;
  pthread_mutex_t lock;
  char *label;
  bool concurrent, main, global;
  Work *head, **tail;
  int running, suspended;
  bool barrier;      // the one running is a barrier
  Specific *specifics;
  struct Queue *target;
  void *context;
  apx_fn finalizer;
} Queue;
struct { void *isa; Queue *impl; char pad[48]; } apx_main_queue;
static char queue_attr_concurrent[64];
static Object global_queues[4];

typedef struct Frame { struct Frame *up; Queue *q; } Frame;
static __thread Frame *frame;
static Queue *main_impl(void) { return apx_main_queue.impl; }
static Queue *current_queue(void) { return frame ? frame->q : apx_is_main_thread() ? main_impl() : NULL; }
static bool on_queue(Queue *q) {
  for (Frame *f = frame; f; f = f->up) if (f->q == q) return true;
  return q->main && apx_is_main_thread();
}

static void queue_destroy(void *p) {
  Queue *q = p;
  if (q->finalizer) q->finalizer(q->context);
  for (Specific *s = q->specifics, *n; s; s = n) { n = s->next; if (s->destroy) s->destroy(s->value); free(s); }
  drop(q->target);
  free(q->label);
  pthread_mutex_destroy(&q->lock);
}
static Queue *queue_new(const char *label, bool concurrent) {
  Queue *q = counted(sizeof *q, queue_destroy);
  pthread_mutex_init(&q->lock, NULL);
  q->label = strdup(label ? label : "");
  q->concurrent = concurrent;
  q->tail = &q->head;
  return q;
}
static Object *dispatch_queue_create(const char *label, void *attr) { return object(cls_queue, queue_new(label, attr == queue_attr_concurrent)); }
static Object *dispatch_queue_create_with_target(const char *label, void *attr, Object *target) {
  Object *o = dispatch_queue_create(label, attr);
  if (target) IMPL(Queue, o)->target = hold(IMPL(Queue, target));
  return o;
}
static void *dispatch_queue_attr_make_with_qos_class(void *attr, unsigned qos, int rel) { (void)qos; (void)rel; return attr; }
static void *attr_same(void *attr) { return attr; }
static Object *dispatch_get_global_queue(intptr_t id, uintptr_t flags) {
  (void)flags;
  return &global_queues[id == 2 || id == 0x21 || id == 0x19 ? 0 : id == 0 || id == 0x15 ? 1 : id == -2 || id == 0x11 ? 2 : 3];
}
static const char *dispatch_queue_get_label(Object *o) { Queue *q = o ? IMPL(Queue, o) : current_queue(); return q ? q->label : ""; }

// Worker threads: started when nobody is idle, up to a limit, and gone after a few idle seconds.
enum { MAX_WORKERS = 64 };
static pthread_mutex_t pool_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t pool_cond;
static Work *pool_head, **pool_tail = &pool_head;
static int workers, idle, pooled;
static void work_run(Work *w);

static void *worker(void *arg) {
  (void)arg;
  pthread_setname_np(pthread_self(), "dispatch");
  pthread_mutex_lock(&pool_lock);
  for (;;) {
    while (!pool_head) {
      struct timespec ts = abs_time(apx_now() + 5);
      idle++;
      int r = pthread_cond_timedwait(&pool_cond, &pool_lock, &ts);
      idle--;
      if (r == ETIMEDOUT && !pool_head) {
        workers--;
        pthread_mutex_unlock(&pool_lock);
        apx_autorelease_thread_exit();
        return NULL;
      }
    }
    Work *w = pool_head;
    if (!(pool_head = w->next)) pool_tail = &pool_head;
    pooled--;
    pthread_mutex_unlock(&pool_lock);
    work_run(w);
    pthread_mutex_lock(&pool_lock);
  }
}
static void pool_submit(Work *w) {
  w->next = NULL;
  pthread_mutex_lock(&pool_lock);
  *pool_tail = w;
  pool_tail = &w->next;
  pooled++;
  if (pooled > idle && workers < MAX_WORKERS) {
    pthread_t t;
    pthread_attr_t a;
    pthread_attr_init(&a);
    pthread_attr_setdetachstate(&a, PTHREAD_CREATE_DETACHED);
    pthread_attr_setstacksize(&a, 1 << 20);
    if (!pthread_create(&t, &a, worker, NULL)) workers++;
    else if (!workers) apx_fail(134, "cannot start a worker thread: %s", strerror(errno));
    pthread_attr_destroy(&a);
  }
  pthread_cond_signal(&pool_cond);
  pthread_mutex_unlock(&pool_lock);
}

static void group_leave_impl(struct Group *g);
static void call(Queue *q, Work *w) {
  Frame f = {frame, q};
  frame = &f;
  void *pool = objc_autoreleasePoolPush();
  if (w->block) apx_callout((void *)((ApxBlock *)w->block)->invoke, w->block, 0);
  else apx_callout((void *)w->fn, w->ctx, 0);
  objc_autoreleasePoolPop(pool);
  frame = f.up;
}
// What may start now, given what runs: everything up to the next barrier on a concurrent queue, one at a time on a serial one.
static void queue_admit(Queue *q, Work ***tail) {
  while (q->head && !q->suspended && !q->barrier && !(q->running && (!q->concurrent || q->head->barrier))) {
    Work *w = q->head;
    if (!(q->head = w->next)) q->tail = &q->head;
    q->running++;
    q->barrier = w->barrier || !q->concurrent;
    if (w->waiter) { w->waiter->go = true; pthread_cond_signal(&w->waiter->cond); }
    else { w->next = NULL; **tail = w; *tail = &w->next; }
  }
}
static void start(Work *ready) { for (Work *n; ready; ready = n) { n = ready->next; pool_submit(ready); } }
static void queue_done(Queue *q) {
  Work *ready = NULL, **tail = &ready;
  pthread_mutex_lock(&q->lock);
  q->running--;
  q->barrier = false;
  queue_admit(q, &tail);
  pthread_mutex_unlock(&q->lock);
  start(ready);
}
static void work_free(Work *w) {
  if (w->block) _Block_release(w->block);
  if (w->group) group_leave_impl(w->group);
  drop(w->queue);
  free(w);
}
static void work_run(Work *w) {
  Queue *q = w->queue;
  call(q, w);
  if (!q->global) queue_done(q);
  work_free(w);
}
static void work_main(void *p) { Work *w = p; call(w->queue, w); work_free(w); }
static void enqueue(Queue *q, Work *w) {
  w->queue = hold(q);
  if (q->main) { apx_main_async(work_main, w); return; }
  if (q->global) { pool_submit(w); return; }
  Work *ready = NULL, **tail = &ready;
  pthread_mutex_lock(&q->lock);
  w->next = NULL;
  *q->tail = w;
  q->tail = &w->next;
  queue_admit(q, &tail);
  pthread_mutex_unlock(&q->lock);
  start(ready);
}
static Work *work_block(const void *block) {
  if (!block) apx_fail(134, "dispatch was given a NULL block");
  Work *w = calloc(1, sizeof *w);
  w->block = _Block_copy(block);
  return w;
}
static Work *work_fn(apx_fn fn, void *ctx) { Work *w = calloc(1, sizeof *w); w->fn = fn; w->ctx = ctx; return w; }
static Queue *checked(Object *o) { if (!o) apx_fail(134, "dispatch was given a NULL queue"); return IMPL(Queue, o); }

static void dispatch_async(Object *q, void *block) { enqueue(checked(q), work_block(block)); }
static void dispatch_async_f(Object *q, void *ctx, apx_fn fn) { enqueue(checked(q), work_fn(fn, ctx)); }
static void dispatch_barrier_async(Object *q, void *block) { Work *w = work_block(block); w->barrier = true; enqueue(checked(q), w); }
static void dispatch_barrier_async_f(Object *q, void *ctx, apx_fn fn) { Work *w = work_fn(fn, ctx); w->barrier = true; enqueue(checked(q), w); }

typedef struct { Work *w; pthread_mutex_t lock; Waiter wait; } MainSync;
static void main_sync(void *p) {
  MainSync *s = p;
  call(main_impl(), s->w);
  pthread_mutex_lock(&s->lock);
  s->wait.go = true;
  pthread_cond_signal(&s->wait.cond);
  pthread_mutex_unlock(&s->lock);
}
static void sync_work(Object *o, Work *w) {
  Queue *q = checked(o);
  if (q->global) { call(q, w); return; }
  if (on_queue(q) && (!q->concurrent || w->barrier))
    apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: dispatch_sync called on queue \"%s\" already owned by current thread", q->label);
  if (q->main) {
    MainSync s = {.w = w, .lock = PTHREAD_MUTEX_INITIALIZER};
    cond_init(&s.wait.cond);
    apx_main_async(main_sync, &s);
    pthread_mutex_lock(&s.lock);
    while (!s.wait.go) pthread_cond_wait(&s.wait.cond, &s.lock);
    pthread_mutex_unlock(&s.lock);
    pthread_cond_destroy(&s.wait.cond);
    return;
  }
  Waiter me = {.go = false};
  cond_init(&me.cond);
  w->waiter = &me;
  Work *ready = NULL, **tail = &ready;
  pthread_mutex_lock(&q->lock);
  w->next = NULL;
  *q->tail = w;
  q->tail = &w->next;
  queue_admit(q, &tail);
  if (ready) { pthread_mutex_unlock(&q->lock); start(ready); pthread_mutex_lock(&q->lock); }
  while (!me.go) pthread_cond_wait(&me.cond, &q->lock);
  pthread_mutex_unlock(&q->lock);
  pthread_cond_destroy(&me.cond);
  call(q, w);
  queue_done(q);
}
static void dispatch_sync(Object *q, void *block) { Work w = {.block = block}; hold(checked(q)); Queue *k = IMPL(Queue, q); sync_work(q, &w); drop(k); }
static void dispatch_sync_f(Object *q, void *ctx, apx_fn fn) { Work w = {.fn = fn, .ctx = ctx}; sync_work(q, &w); }
static void dispatch_barrier_sync(Object *q, void *block) { Work w = {.block = block, .barrier = true}; sync_work(q, &w); }

static void dispatch_queue_set_specific(Object *o, const void *key, void *value, apx_fn destroy) {
  Queue *q = checked(o);
  pthread_mutex_lock(&q->lock);
  Specific **p = &q->specifics;
  while (*p && (*p)->key != key) p = &(*p)->next;
  Specific *old = *p;
  if (old) *p = old->next;
  if (value) { Specific *s = malloc(sizeof *s); *s = (Specific){q->specifics, key, value, destroy}; q->specifics = s; }
  pthread_mutex_unlock(&q->lock);
  if (old) { if (old->destroy) old->destroy(old->value); free(old); }
}
static void *specific_of(Queue *q, const void *key) {
  for (; q; q = q->target) {
    pthread_mutex_lock(&q->lock);
    for (Specific *s = q->specifics; s; s = s->next) if (s->key == key) { void *v = s->value; pthread_mutex_unlock(&q->lock); return v; }
    pthread_mutex_unlock(&q->lock);
  }
  return NULL;
}
static void *dispatch_get_specific(const void *key) { return specific_of(current_queue(), key); }
static void *dispatch_queue_get_specific(Object *o, const void *key) { return specific_of(IMPL(Queue, o), key); }
static void assert_queue(Object *o) {
  if (!on_queue(checked(o))) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Assertion failed: Block was expected to execute on queue [%s]", IMPL(Queue, o)->label);
}
static void assert_queue_not(Object *o) {
  if (on_queue(checked(o))) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Assertion failed: Block was not expected to execute on queue [%s]", IMPL(Queue, o)->label);
}
static void dispatch_set_target_queue(Object *o, Object *target) {
  if (((Object *)o)->isa != cls_queue) return;
  Queue *q = IMPL(Queue, o), *old = q->target;
  q->target = target ? hold(IMPL(Queue, target)) : NULL;
  drop(old);
}

// ---- Timers for dispatch_after and timer sources: one thread that hands due work to its queue ----
struct Source;
typedef struct Alarm { struct Alarm *next; double at; Queue *queue; Work *work; struct Source *source; } Alarm;
static pthread_mutex_t alarm_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t alarm_cond;
static Alarm *alarms;
static bool alarm_thread;
static void source_fire(struct Source *s);

static void *alarm_main(void *arg) {
  (void)arg;
  pthread_setname_np(pthread_self(), "dispatch-timers");
  pthread_mutex_lock(&alarm_lock);
  for (;;) {
    double now = apx_now(), next = INFINITY;
    Alarm **due = NULL;
    for (Alarm **p = &alarms; *p; p = &(*p)->next) {
      if ((*p)->at <= now) { if (!due || (*p)->at < (*due)->at) due = p; }
      else if ((*p)->at < next) next = (*p)->at;
    }
    if (due) {
      Alarm *a = *due;
      *due = a->next;
      pthread_mutex_unlock(&alarm_lock);
      if (a->source) source_fire(a->source);
      else { enqueue(a->queue, a->work); drop(a->queue); }
      drop(a->source);
      free(a);
      pthread_mutex_lock(&alarm_lock);
      continue;
    }
    if (next == INFINITY) pthread_cond_wait(&alarm_cond, &alarm_lock);
    else { struct timespec ts = abs_time(next); pthread_cond_timedwait(&alarm_cond, &alarm_lock, &ts); }
  }
  return NULL;
}
static void alarm_add(Alarm a) {
  Alarm *n = malloc(sizeof *n);
  *n = a;
  n->next = NULL;
  pthread_mutex_lock(&alarm_lock);
  // Kept in order of arrival, so that equal times run first come, first served.
  Alarm **p = &alarms;
  while (*p) p = &(*p)->next;
  *p = n;
  if (!alarm_thread) {
    pthread_t t;
    if (pthread_create(&t, NULL, alarm_main, NULL)) apx_fail(134, "cannot start the timer thread");
    pthread_detach(t);
    alarm_thread = true;
  }
  pthread_cond_signal(&alarm_cond);
  pthread_mutex_unlock(&alarm_lock);
}
static void alarm_remove(struct Source *s) {
  pthread_mutex_lock(&alarm_lock);
  for (Alarm **p = &alarms; *p;) {
    if ((*p)->source == s) { Alarm *a = *p; *p = a->next; drop(s); free(a); }
    else p = &(*p)->next;
  }
  pthread_mutex_unlock(&alarm_lock);
}

// A dispatch_time_t is nanoseconds of uptime, or minus the nanoseconds since 1970 for a wall time.
static int64_t wall_ns(void) { struct timespec t; clock_gettime(CLOCK_REALTIME, &t); return (int64_t)t.tv_sec * 1000000000 + t.tv_nsec; }
static uint64_t dispatch_time(uint64_t base, int64_t delta) {
  if (base == ~0ull) return base;
  if ((int64_t)base < 0) { int64_t w = -(int64_t)base + delta; return w > 1 ? (uint64_t)-w : ~0ull; }
  int64_t t = base ? (int64_t)base : (int64_t)(apx_now() * 1e9);
  if (delta > 0 && t > INT64_MAX - delta) return ~0ull;
  t += delta;
  return t > 0 ? (uint64_t)t : 1;
}
static uint64_t dispatch_walltime(const struct timespec *t, int64_t delta) {
  int64_t w = (t ? (int64_t)t->tv_sec * 1000000000 + t->tv_nsec : wall_ns()) + delta;
  return w > 1 ? (uint64_t)-w : ~0ull;
}
static double when(uint64_t t) {  // on apx_now()'s clock
  if (t == ~0ull) return INFINITY;
  if (!t) return apx_now();
  if ((int64_t)t < 0) return apx_now() + (double)(-(int64_t)t - wall_ns()) / 1e9;
  return (double)t / 1e9;
}
static void after(uint64_t t, Object *o, Work *w) {
  Queue *q = checked(o);
  double at = when(t);
  if (at == INFINITY) { w->queue = hold(q); work_free(w); return; }
  if (q->main) { w->queue = hold(q); apx_timer_start(at, 0, work_main, w); return; }  // a main-loop timer, which `settle` sees
  alarm_add((Alarm){.at = at, .queue = hold(q), .work = w});
}
static void dispatch_after(uint64_t t, Object *q, void *block) { after(t, q, work_block(block)); }
static void dispatch_after_f(uint64_t t, Object *q, void *ctx, apx_fn fn) { after(t, q, work_fn(fn, ctx)); }

// ---- Sources: timers and merged data. Other kinds (files, signals, processes) never fire and are reported ----
typedef struct Source {
  Counted c;
  pthread_mutex_t lock;
  int kind;  // 0 timer, 1 data add, 2 data or, 3 not supported
  Queue *queue;
  void *handler, *cancel_handler, *registration;
  apx_fn handler_f, cancel_f;
  void *context;
  int suspended;
  bool cancelled, cancel_sent, queued, armed;
  double interval, next_at;
  uint64_t pending, data;
} Source;
static char source_timer[64], source_add[64], source_or[64], source_replace[64];
static void source_destroy(void *p) {
  Source *s = p;
  _Block_release(s->handler); _Block_release(s->cancel_handler); _Block_release(s->registration);
  drop(s->queue);
  pthread_mutex_destroy(&s->lock);
}
static void source_dealloc(Object *o, SEL sel) {
  (void)sel;
  Source *s = o->impl;
  pthread_mutex_lock(&s->lock);
  s->cancelled = true;
  pthread_mutex_unlock(&s->lock);
  alarm_remove(s);
  drop(s);
  object_dispose(o);
}
static Object *dispatch_source_create(const void *type, uintptr_t handle, uintptr_t mask, Object *queue) {
  (void)handle; (void)mask;
  Source *s = counted(sizeof *s, source_destroy);
  pthread_mutex_init(&s->lock, NULL);
  s->kind = type == source_timer ? 0 : type == source_add ? 1 : type == source_or ? 2 : 3;
  if (s->kind == 3) apx_gap("dispatch_source_create for a kind other than timer or data");
  s->queue = hold(queue ? IMPL(Queue, queue) : IMPL(Queue, &global_queues[1]));
  s->suspended = 1;
  s->next_at = INFINITY;
  return object(cls_source, s);
}
static void source_event(void *p) {
  Source *s = p;
  pthread_mutex_lock(&s->lock);
  s->queued = false;
  bool ok = !s->cancelled && !s->suspended;
  if (ok) { s->data = s->pending; s->pending = 0; }
  void *b = ok && s->handler ? _Block_copy(s->handler) : NULL;
  apx_fn f = ok ? s->handler_f : NULL;
  pthread_mutex_unlock(&s->lock);
  if (b) { CALL_BLOCK(b); _Block_release(b); }
  else if (f) f(s->context);
  drop(s);
}
static void source_queue(Source *s) {  // lock held
  if (!s->pending || s->queued || s->suspended || s->cancelled) return;
  s->queued = true;
  enqueue(s->queue, work_fn(source_event, hold(s)));
}
static void source_arm(Source *s) {  // lock held
  if (s->kind || s->armed || s->suspended || s->cancelled || s->next_at == INFINITY) return;
  s->armed = true;
  alarm_add((Alarm){.at = s->next_at, .source = hold(s)});
}
static void source_fire(Source *s) {
  pthread_mutex_lock(&s->lock);
  s->armed = false;
  double now = apx_now();
  if (!s->cancelled && s->next_at <= now) {
    s->pending++;
    if (s->interval > 0) {
      double missed = floor((now - s->next_at) / s->interval);
      s->pending += (uint64_t)missed;
      s->next_at += (missed + 1) * s->interval;
    } else s->next_at = INFINITY;
    source_queue(s);
  }
  source_arm(s);
  pthread_mutex_unlock(&s->lock);
}
static void dispatch_source_set_timer(Object *o, uint64_t start_at, uint64_t interval, uint64_t leeway) {
  (void)leeway;
  Source *s = IMPL(Source, o);
  alarm_remove(s);
  pthread_mutex_lock(&s->lock);
  s->armed = false;
  s->pending = 0;
  s->next_at = when(start_at);
  s->interval = interval && interval != ~0ull && (int64_t)interval > 0 ? (double)(interval < 1000 ? 1000 : interval) / 1e9 : 0;
  source_arm(s);
  pthread_mutex_unlock(&s->lock);
}
static void set_block(Source *s, void **slot, void *block) {
  void *b = block ? _Block_copy(block) : NULL;
  pthread_mutex_lock(&s->lock);
  void *old = *slot;
  *slot = b;
  pthread_mutex_unlock(&s->lock);
  _Block_release(old);
}
static void dispatch_source_set_event_handler(Object *o, void *b) { Source *s = IMPL(Source, o); set_block(s, &s->handler, b); }
static void dispatch_source_set_cancel_handler(Object *o, void *b) { Source *s = IMPL(Source, o); set_block(s, &s->cancel_handler, b); }
static void dispatch_source_set_registration_handler(Object *o, void *b) { Source *s = IMPL(Source, o); set_block(s, &s->registration, b); }
static void dispatch_source_set_event_handler_f(Object *o, apx_fn f) { IMPL(Source, o)->handler_f = f; }
static void dispatch_source_set_cancel_handler_f(Object *o, apx_fn f) { IMPL(Source, o)->cancel_f = f; }
static void source_cancelled(void *p) {
  Source *s = p;
  pthread_mutex_lock(&s->lock);
  void *h = s->handler, *c = s->cancel_handler;
  s->handler = s->cancel_handler = NULL;
  pthread_mutex_unlock(&s->lock);
  if (c) CALL_BLOCK(c);
  else if (s->cancel_f) s->cancel_f(s->context);
  _Block_release(c);
  _Block_release(h);
  drop(s);
}
static void dispatch_source_cancel(Object *o) {
  Source *s = IMPL(Source, o);
  alarm_remove(s);
  pthread_mutex_lock(&s->lock);
  s->cancelled = true;
  bool send = !s->cancel_sent && !s->suspended;
  if (send) s->cancel_sent = true;
  pthread_mutex_unlock(&s->lock);
  if (send) enqueue(s->queue, work_fn(source_cancelled, hold(s)));
}
static intptr_t dispatch_source_testcancel(Object *o) { return IMPL(Source, o)->cancelled; }
static uintptr_t dispatch_source_get_data(Object *o) { return IMPL(Source, o)->data; }
static void dispatch_source_merge_data(Object *o, uintptr_t v) {
  Source *s = IMPL(Source, o);
  pthread_mutex_lock(&s->lock);
  s->pending = s->kind == 2 ? s->pending | v : s->pending + v;
  source_queue(s);
  pthread_mutex_unlock(&s->lock);
}

static void resume_source(Source *s) {
  pthread_mutex_lock(&s->lock);
  if (s->suspended <= 0) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Over-resume of an object");
  s->suspended--;
  bool active = !s->suspended, send = active && s->cancelled && !s->cancel_sent;
  if (send) s->cancel_sent = true;
  if (active) { source_queue(s); source_arm(s); }
  void *reg = active ? s->registration : NULL;
  if (reg) s->registration = NULL;
  pthread_mutex_unlock(&s->lock);
  if (send) enqueue(s->queue, work_fn(source_cancelled, hold(s)));
  if (reg) { Work *w = calloc(1, sizeof *w); w->block = reg; enqueue(s->queue, w); }
}
static void dispatch_resume(Object *o) {
  if (o->isa == cls_source) { resume_source(IMPL(Source, o)); return; }
  if (o->isa != cls_queue) return;
  Queue *q = IMPL(Queue, o);
  Work *ready = NULL, **tail = &ready;
  pthread_mutex_lock(&q->lock);
  if (q->suspended <= 0) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Over-resume of an object");
  q->suspended--;
  queue_admit(q, &tail);
  pthread_mutex_unlock(&q->lock);
  start(ready);
}
static void dispatch_suspend(Object *o) {
  if (o->isa == cls_source) { Source *s = IMPL(Source, o); pthread_mutex_lock(&s->lock); s->suspended++; pthread_mutex_unlock(&s->lock); }
  else if (o->isa == cls_queue) { Queue *q = IMPL(Queue, o); pthread_mutex_lock(&q->lock); q->suspended++; pthread_mutex_unlock(&q->lock); }
}
static void dispatch_activate(Object *o) {  // starts an inactive object; no effect on an active one
  if (o->isa == cls_source && IMPL(Source, o)->suspended == 1) resume_source(IMPL(Source, o));
}

// ---- Groups ----
typedef struct Group { Counted c; pthread_mutex_t lock; pthread_cond_t cond; long count; Work *notify, **notify_tail; } Group;
static void group_destroy(void *p) { Group *g = p; pthread_mutex_destroy(&g->lock); pthread_cond_destroy(&g->cond); }
static Object *dispatch_group_create(void) {
  Group *g = counted(sizeof *g, group_destroy);
  pthread_mutex_init(&g->lock, NULL);
  cond_init(&g->cond);
  g->notify_tail = &g->notify;
  return object(cls_group, g);
}
static void group_enter_impl(Group *g) { pthread_mutex_lock(&g->lock); g->count++; pthread_mutex_unlock(&g->lock); }
static void group_notify_all(Work *w) {
  for (Work *n; w; w = n) { n = w->next; Queue *q = w->queue; enqueue(q, w); drop(q); }
}
static void group_leave_impl(Group *g) {
  Work *notify = NULL;
  pthread_mutex_lock(&g->lock);
  if (g->count <= 0) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Unbalanced call to dispatch_group_leave()");
  if (!--g->count) { notify = g->notify; g->notify = NULL; g->notify_tail = &g->notify; pthread_cond_broadcast(&g->cond); }
  pthread_mutex_unlock(&g->lock);
  group_notify_all(notify);
  drop(g);
}
static void dispatch_group_enter(Object *o) { group_enter_impl(hold(IMPL(Group, o))); }
static void dispatch_group_leave(Object *o) { group_leave_impl(IMPL(Group, o)); }
static void group_async(Object *o, Object *q, Work *w) { w->group = hold(IMPL(Group, o)); group_enter_impl(w->group); enqueue(checked(q), w); }
static void dispatch_group_async(Object *o, Object *q, void *block) { group_async(o, q, work_block(block)); }
static void dispatch_group_async_f(Object *o, Object *q, void *ctx, apx_fn fn) { group_async(o, q, work_fn(fn, ctx)); }
static void group_notify(Object *o, Object *q, Work *w) {
  Group *g = IMPL(Group, o);
  w->queue = hold(checked(q));
  w->next = NULL;
  pthread_mutex_lock(&g->lock);
  bool now = !g->count;
  if (!now) { *g->notify_tail = w; g->notify_tail = &w->next; }
  pthread_mutex_unlock(&g->lock);
  if (now) group_notify_all(w);
}
static void dispatch_group_notify(Object *o, Object *q, void *block) { group_notify(o, q, work_block(block)); }
static void dispatch_group_notify_f(Object *o, Object *q, void *ctx, apx_fn fn) { group_notify(o, q, work_fn(fn, ctx)); }
static bool wait_until(pthread_cond_t *c, pthread_mutex_t *l, double at) {  // false: timed out
  if (at == INFINITY) return !pthread_cond_wait(c, l);
  struct timespec ts = abs_time(at);
  return pthread_cond_timedwait(c, l, &ts) != ETIMEDOUT;
}
static intptr_t dispatch_group_wait(Object *o, uint64_t t) {
  Group *g = IMPL(Group, o);
  double at = when(t);
  pthread_mutex_lock(&g->lock);
  while (g->count && wait_until(&g->cond, &g->lock, at)) {}
  intptr_t r = g->count != 0;
  pthread_mutex_unlock(&g->lock);
  return r;
}

// ---- Semaphores ----
typedef struct { Counted c; pthread_mutex_t lock; pthread_cond_t cond; long value, waiting; } Semaphore;
static void sem_destroy_impl(void *p) { Semaphore *s = p; pthread_mutex_destroy(&s->lock); pthread_cond_destroy(&s->cond); }
static Object *dispatch_semaphore_create(intptr_t value) {
  if (value < 0) return NULL;
  Semaphore *s = counted(sizeof *s, sem_destroy_impl);
  pthread_mutex_init(&s->lock, NULL);
  cond_init(&s->cond);
  s->value = value;
  return object(cls_sem, s);
}
static intptr_t dispatch_semaphore_signal(Object *o) {
  Semaphore *s = IMPL(Semaphore, o);
  pthread_mutex_lock(&s->lock);
  s->value++;
  intptr_t woke = s->waiting > 0;
  pthread_cond_signal(&s->cond);
  pthread_mutex_unlock(&s->lock);
  return woke;
}
static intptr_t dispatch_semaphore_wait(Object *o, uint64_t t) {
  Semaphore *s = IMPL(Semaphore, o);
  double at = when(t);
  pthread_mutex_lock(&s->lock);
  s->waiting++;
  while (s->value <= 0 && wait_until(&s->cond, &s->lock, at)) {}
  s->waiting--;
  intptr_t r = s->value <= 0;
  if (!r) s->value--;
  pthread_mutex_unlock(&s->lock);
  return r;
}

// ---- once, apply, blocks ----
static pthread_mutex_t once_lock = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t once_cond = PTHREAD_COND_INITIALIZER;
static void once(_Atomic long *p, void *block, apx_fn fn, void *ctx) {
  if (atomic_load(p) == ~0l) return;
  pthread_mutex_lock(&once_lock);
  while (atomic_load(p) == 1) pthread_cond_wait(&once_cond, &once_lock);
  if (atomic_load(p) == ~0l) { pthread_mutex_unlock(&once_lock); return; }
  atomic_store(p, 1);
  pthread_mutex_unlock(&once_lock);
  if (block) apx_callout((void *)((ApxBlock *)block)->invoke, block, 0);
  else apx_callout((void *)fn, ctx, 0);
  pthread_mutex_lock(&once_lock);
  atomic_store(p, ~0l);
  pthread_cond_broadcast(&once_cond);
  pthread_mutex_unlock(&once_lock);
}
static void dispatch_once(_Atomic long *p, void *block) { once(p, block, NULL, NULL); }
static void dispatch_once_f(_Atomic long *p, void *ctx, apx_fn fn) { once(p, NULL, fn, ctx); }

typedef struct { Counted c; pthread_mutex_t lock; pthread_cond_t cond; atomic_size_t next, done; size_t n; void *block; Queue *q; } Apply;
static void apply_destroy(void *p) { Apply *a = p; pthread_mutex_destroy(&a->lock); pthread_cond_destroy(&a->cond); }
static void apply_run(void *p) {
  Apply *a = p;
  for (size_t i; (i = atomic_fetch_add(&a->next, 1)) < a->n;) {
    apx_callout((void *)((ApxBlock *)a->block)->invoke, a->block, i);
    if (atomic_fetch_add(&a->done, 1) + 1 == a->n) {
      pthread_mutex_lock(&a->lock);
      pthread_cond_signal(&a->cond);
      pthread_mutex_unlock(&a->lock);
    }
  }
}
static void apply_help(void *p) { apply_run(p); drop(p); }
static void dispatch_apply(size_t n, Object *o, void *block) {
  Queue *q = o ? IMPL(Queue, o) : IMPL(Queue, &global_queues[1]);
  if (!n) return;
  long cpus = sysconf(_SC_NPROCESSORS_ONLN);
  Apply *a = counted(sizeof *a, apply_destroy);
  pthread_mutex_init(&a->lock, NULL);
  cond_init(&a->cond);
  a->n = n;
  a->block = block;
  if (q->concurrent || q->global)
    for (long i = 1; i < cpus && (size_t)i < n; i++) enqueue(IMPL(Queue, &global_queues[1]), work_fn(apply_help, hold(a)));
  // The caller works too, so this ends even when every worker is taken. A late helper finds no index left.
  if (q->concurrent || q->global || on_queue(q)) apply_run(a);
  else { Work w = {.fn = apply_run, .ctx = a}; Object tmp = {cls_queue, q}; sync_work(&tmp, &w); }
  pthread_mutex_lock(&a->lock);
  while (atomic_load(&a->done) < n) pthread_cond_wait(&a->cond, &a->lock);
  pthread_mutex_unlock(&a->lock);
  drop(a);
}

// A block made by dispatch_block_create wraps the original with a state that can be cancelled and waited for.
typedef struct { Counted c; atomic_int cancelled; Object *group; } BlockState;
typedef struct { ApxBlock b; void *inner; BlockState *state; } StateBlock;
static void state_destroy(void *p) { objc_release(((BlockState *)p)->group); }
static void state_copy(void *dst, const void *src) { const StateBlock *s = src; StateBlock *d = dst; d->inner = _Block_copy(s->inner); d->state = hold(s->state); }
static void state_dispose(const void *p) { const StateBlock *s = p; _Block_release(s->inner); drop(s->state); }
static void state_invoke(void *p, ...) {
  StateBlock *s = p;
  if (!atomic_load(&s->state->cancelled)) CALL_BLOCK(s->inner);
  if (atomic_exchange(&s->state->cancelled, atomic_load(&s->state->cancelled) | 2) < 2) dispatch_group_leave(s->state->group);
}
static const struct { uintptr_t reserved, size; void (*copy)(void *, const void *); void (*dispose)(const void *); } state_desc = {0, sizeof(StateBlock), state_copy, state_dispose};
extern void *_NSConcreteStackBlock[];
static void *dispatch_block_create(unsigned long flags, void *block) {
  (void)flags;
  BlockState *st = counted(sizeof *st, state_destroy);
  st->group = dispatch_group_create();
  dispatch_group_enter(st->group);
  StateBlock s = {{_NSConcreteStackBlock, 1 << 25, 0, state_invoke, (void *)&state_desc}, block, st};
  void *r = _Block_copy(&s);
  drop(st);
  return r;
}
static void *dispatch_block_create_with_qos_class(unsigned long flags, unsigned qos, int rel, void *block) { (void)qos; (void)rel; return dispatch_block_create(flags, block); }
static BlockState *state_of(void *block) {
  if (((ApxBlock *)block)->invoke != state_invoke) apx_fail(134, "BUG IN CLIENT OF LIBDISPATCH: Invalid block object");
  return ((StateBlock *)block)->state;
}
static void dispatch_block_cancel(void *b) { atomic_fetch_or(&state_of(b)->cancelled, 1); }
static intptr_t dispatch_block_testcancel(void *b) { return atomic_load(&state_of(b)->cancelled) & 1; }
static intptr_t dispatch_block_wait(void *b, uint64_t t) { return dispatch_group_wait(state_of(b)->group, t); }
static void dispatch_block_notify(void *b, Object *q, void *block) { dispatch_group_notify(state_of(b)->group, q, block); }
static void dispatch_block_perform(unsigned long flags, void *block) { (void)flags; CALL_BLOCK(block); }

static void dispatch_set_context(Object *o, void *ctx) {
  if (o->isa == cls_source) IMPL(Source, o)->context = ctx;
  else if (o->isa == cls_queue || o->isa == cls_static) IMPL(Queue, o)->context = ctx;
}
static void *dispatch_get_context(Object *o) { return o->isa == cls_source ? IMPL(Source, o)->context : o->isa == cls_queue || o->isa == cls_static ? IMPL(Queue, o)->context : NULL; }
static void dispatch_set_finalizer_f(Object *o, apx_fn fn) { if (o->isa == cls_queue) IMPL(Queue, o)->finalizer = fn; }
static unsigned dispatch_queue_get_qos_class(Object *o, int *rel) { (void)o; if (rel) *rel = 0; return 0x15; }
static unsigned qos_class_self(void) { return apx_is_main_thread() ? 0x21 : 0x15; }
static Object *dispatch_get_current_queue(void) {
  Queue *q = current_queue();
  return !q || q->main ? (Object *)&apx_main_queue : q->global ? &global_queues[1] : objc_autorelease(object(cls_queue, hold(q)));
}

void apx_dispatch_early_init(void) {
  main_thread = pthread_self();
  cond_init(&main_cond);
  cond_init(&pool_cond);
  cond_init(&alarm_cond);
}
void apx_dispatch_init(void) {
  ObjcClass *root = objc_lookUpClass("NSObject");
  if (!root) apx_fail(1, "the frameworks define no NSObject");
  ObjcClass **classes[] = {&cls_queue, &cls_static, &cls_group, &cls_sem, &cls_source, &cls_other};
  const char *names[] = {"OS_dispatch_queue", "OS_dispatch_queue_static", "OS_dispatch_group", "OS_dispatch_semaphore", "OS_dispatch_source", "OS_object"};
  for (int i = 0; i < 6; i++) {
    *classes[i] = objc_allocateClassPair(root, names[i], 0);
    if (i != 1 && i != 5) class_addMethod(*classes[i], sel_registerName("dealloc"), i == 4 ? (void *)source_dealloc : (void *)object_dealloc, "v16@0:8");
    objc_registerClassPair(*classes[i]);
  }
  apx_class_set_immortal(cls_static);
  apx_main_queue.isa = cls_static;
  apx_main_queue.impl = queue_new("com.apple.main-thread", false);
  apx_main_queue.impl->main = true;
  static const char *const labels[] = {"user-initiated", "default", "utility", "background"};
  for (int i = 0; i < 4; i++) {
    char label[64];
    snprintf(label, sizeof label, "com.apple.root.%s-qos", labels[i]);
    global_queues[i] = (Object){cls_static, queue_new(label, true)};
    IMPL(Queue, &global_queues[i])->global = true;
  }
}

#define AS(name, fn) {name, (void *)fn}
const ApxSym apx_syms_dispatch[] = {
    // SYMBOLS-BEGIN
    {"__dispatch_main_q", &apx_main_queue}, {"__dispatch_queue_attr_concurrent", queue_attr_concurrent},
    {"__dispatch_source_type_timer", source_timer}, {"__dispatch_source_type_data_add", source_add},
    {"__dispatch_source_type_data_or", source_or}, {"__dispatch_source_type_data_replace", source_replace},
    X(dispatch_queue_create) AS("_dispatch_queue_create_with_target$V2", dispatch_queue_create_with_target),
    AS("_dispatch_queue_create_with_target", dispatch_queue_create_with_target),
    X(dispatch_queue_attr_make_with_qos_class) AS("_dispatch_queue_attr_make_initially_inactive", attr_same),
    AS("_dispatch_queue_attr_make_with_autorelease_frequency", attr_same),
    X(dispatch_get_global_queue) X(dispatch_queue_get_label) X(dispatch_async) X(dispatch_async_f) X(dispatch_sync) X(dispatch_sync_f)
    X(dispatch_barrier_async) X(dispatch_barrier_async_f) X(dispatch_barrier_sync)
    AS("_dispatch_async_and_wait", dispatch_sync), AS("_dispatch_barrier_async_and_wait", dispatch_barrier_sync),
    X(dispatch_queue_set_specific) X(dispatch_queue_get_specific) X(dispatch_get_specific) X(dispatch_set_target_queue)
    AS("_dispatch_assert_queue$V2", assert_queue), AS("_dispatch_assert_queue_not$V2", assert_queue_not),
    AS("_dispatch_assert_queue_barrier", assert_queue), AS("_dispatch_assert_queue", assert_queue), AS("_dispatch_assert_queue_not", assert_queue_not),
    X(dispatch_time) X(dispatch_walltime) X(dispatch_after) X(dispatch_after_f) X(dispatch_once) X(dispatch_once_f) X(dispatch_apply)
    X(dispatch_group_create) X(dispatch_group_enter) X(dispatch_group_leave) X(dispatch_group_async) X(dispatch_group_async_f)
    X(dispatch_group_notify) X(dispatch_group_notify_f) X(dispatch_group_wait)
    X(dispatch_semaphore_create) X(dispatch_semaphore_signal) X(dispatch_semaphore_wait)
    X(dispatch_source_create) X(dispatch_source_set_timer) X(dispatch_source_set_event_handler) X(dispatch_source_set_event_handler_f)
    X(dispatch_source_set_cancel_handler) X(dispatch_source_set_cancel_handler_f) X(dispatch_source_set_registration_handler)
    X(dispatch_source_cancel) X(dispatch_source_testcancel) X(dispatch_source_get_data) X(dispatch_source_merge_data)
    X(dispatch_resume) X(dispatch_suspend) X(dispatch_activate) AS("_dispatch_retain", objc_retain), AS("_dispatch_release", objc_release),
    X(dispatch_set_context) X(dispatch_get_context) X(dispatch_set_finalizer_f) X(dispatch_queue_get_qos_class) X(qos_class_self)
    AS("_qos_class_main", qos_class_self), X(dispatch_get_current_queue) AS("_dispatch_main", apx_run_loop_forever),
    X(dispatch_block_create) X(dispatch_block_create_with_qos_class) X(dispatch_block_cancel) X(dispatch_block_testcancel)
    X(dispatch_block_wait) X(dispatch_block_notify) X(dispatch_block_perform)
    // SYMBOLS-END
    {NULL, NULL}};
