// NSRunLoop, NSTimer, delayed performing and CFRunLoop. The main thread's loop is the host's (runtime/dispatch.c); other
// threads have a small one of their own. Modes are not told apart: everything runs in every mode. APX_NO_ARC
#import "Foundation_Private.h"
#import "ApxLoop.h"
#include <objc/message.h>
#include <pthread.h>

NSRunLoopMode const NSDefaultRunLoopMode = @"kCFRunLoopDefaultMode", NSRunLoopCommonModes = @"kCFRunLoopCommonModes";
const CFRunLoopMode kCFRunLoopDefaultMode = (CFStringRef)@"kCFRunLoopDefaultMode",
                    kCFRunLoopCommonModes = (CFStringRef)@"kCFRunLoopCommonModes";

@interface NSTimer () {
  @package
  id _target, _info;
  SEL _selector;
  NSInvocation *_invocation;
  void (^_block)(NSTimer *);
  CFRunLoopTimerCallBack _callout;
  CFRunLoopTimerContext _context;
  NSTimeInterval _interval;  // 0: once
  double _at;                // on apx_now()'s clock
  ApxTimer *_host;
  NSRunLoop *_loop;          // that has it; not retained
  NSTimeInterval _tolerance;
  BOOL _invalid;
}
- (void)apxFire;
- (nullable instancetype)initWithFireDate:(NSDate *)date interval:(NSTimeInterval)ti target:(nullable id)t
                                selector:(nullable SEL)s userInfo:(nullable id)ui repeats:(BOOL)rep;
@end
@interface __CFRunLoopSource : NSObject {
  @package
  CFRunLoopSourceContext _context;
  NSRunLoop *_loop;
  BOOL _invalid, _signalled;
}
@end
@interface __CFRunLoopObserver : NSObject {
  @package
  CFRunLoopObserverCallBack _callout;
  CFRunLoopObserverContext _context;
  void (^_block)(CFRunLoopObserverRef, CFRunLoopActivity);
  CFOptionFlags _activities;
  CFIndex _order;
  BOOL _repeats, _invalid;
}
@end

@implementation NSRunLoop {
  @package
  BOOL _main;
  pthread_mutex_t _lock;
  pthread_cond_t _cond;
  NSMutableArray *_timers, *_blocks, *_sources, *_observers;  // the main loop keeps only its observers and sources here
  unsigned _stops, _wakes, _ports;
  NSString *_mode;
}
- (id)init {
  if ((self = [super init])) {
    pthread_mutex_init(&_lock, NULL);
    pthread_cond_init(&_cond, NULL);
    _timers = [[NSMutableArray alloc] init];
    _blocks = [[NSMutableArray alloc] init];
    _sources = [[NSMutableArray alloc] init];
    _observers = [[NSMutableArray alloc] init];
  }
  return self;
}
- (void)dealloc {
  for (NSTimer *t in _timers) t->_loop = nil;
  [_timers release];
  [_blocks release];
  [_sources release];
  [_observers release];
  pthread_mutex_destroy(&_lock);
  pthread_cond_destroy(&_cond);
  [super dealloc];
}
+ (NSRunLoop *)mainRunLoop {
  static NSRunLoop *loop;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ loop = [[self alloc] init]; loop->_main = YES; });
  return loop;
}
NSRunLoop *APXRunLoopOfThread(NSThread *t) {
  if ([t isMainThread]) return [NSRunLoop mainRunLoop];
  NSMutableDictionary *d = [t threadDictionary];
  @synchronized(d) {
    NSRunLoop *loop = [d objectForKey:@"kNSRunLoop"];
    if (!loop) {
      loop = [[[NSRunLoop alloc] init] autorelease];
      [d setObject:loop forKey:@"kNSRunLoop"];
    }
    return loop;
  }
}
+ (NSRunLoop *)currentRunLoop { return apx_is_main_thread() ? [self mainRunLoop] : APXRunLoopOfThread([NSThread currentThread]); }
- (CFRunLoopRef)getCFRunLoop { return (CFRunLoopRef)self; }
- (NSRunLoopMode)currentMode { return _mode ?: _main ? NSDefaultRunLoopMode : nil; }

- (void)wake {
  if (_main) { apx_run_loop_wake(); return; }
  pthread_mutex_lock(&_lock);
  _wakes++;
  pthread_cond_signal(&_cond);
  pthread_mutex_unlock(&_lock);
}
static void fire_from_host(void *t) { [(NSTimer *)t apxFire]; }
static void release_later(void *t) { [(id)t release]; }
- (void)addTimer:(NSTimer *)t forMode:(NSRunLoopMode)mode {
  if (!t || t->_invalid || t->_loop) return;  // a second mode is no second timer
  t->_loop = self;
  [t retain];
  if (_main) { t->_host = apx_timer_start(t->_at, t->_interval, fire_from_host, t); return; }
  pthread_mutex_lock(&_lock);
  [_timers addObject:t];
  pthread_cond_signal(&_cond);
  pthread_mutex_unlock(&_lock);
}
- (void)drop:(NSTimer *)t {
  if (t->_loop != self) return;
  t->_loop = nil;
  if (_main) {
    apx_timer_stop(t->_host);
    t->_host = NULL;
    if (apx_is_main_thread()) [t autorelease];
    else apx_main_async(release_later, t);  // the main thread may be about to fire it
    return;
  }
  pthread_mutex_lock(&_lock);
  [_timers removeObjectIdenticalTo:t];
  pthread_mutex_unlock(&_lock);
  [t autorelease];
}
- (void)moved:(NSTimer *)t {  // its time changed
  if (!_main) { [self wake]; return; }
  apx_timer_stop(t->_host);
  t->_host = apx_timer_start(t->_at, t->_interval, fire_from_host, t);
}
- (void)addPort:(NSPort *)port forMode:(NSRunLoopMode)mode { _ports++; }
- (void)removePort:(NSPort *)port forMode:(NSRunLoopMode)mode { if (_ports) _ports--; [self wake]; }
- (NSDate *)limitDateForMode:(NSRunLoopMode)mode {
  double next = INFINITY;
  for (NSTimer *t in _timers) next = MIN(next, t->_at);
  return next == INFINITY ? [NSDate distantFuture] : [NSDate dateWithTimeIntervalSinceNow:next - apx_now()];
}

static void tell(NSRunLoop *loop, CFRunLoopActivity what) {
  if (![loop->_observers count]) return;
  for (__CFRunLoopObserver *o in [[loop->_observers copy] autorelease]) {
    if (o->_invalid || !(o->_activities & what)) continue;
    if (!o->_repeats) {
      o->_invalid = YES;
      [loop->_observers removeObjectIdenticalTo:o];
    }
    if (o->_block) o->_block((CFRunLoopObserverRef)o, what);
    else if (o->_callout) o->_callout((CFRunLoopObserverRef)o, what, o->_context.info);
  }
}
static void main_loop_waits(int waiting) { tell([NSRunLoop mainRunLoop], waiting ? kCFRunLoopBeforeWaiting : kCFRunLoopAfterWaiting); }

// One turn of a loop that is not the main one: 1 when something was done, 0 at the deadline, -1 when it has nothing to
// wait for.
- (int)turnUntil:(double)limit {
  pthread_mutex_lock(&_lock);
  for (;;) {
    double now = apx_now(), next = limit;
    NSTimer *due = nil;
    for (NSTimer *t in _timers) {
      if (t->_at <= now) { if (!due || t->_at < due->_at) due = t; }
      else next = MIN(next, t->_at);
    }
    void (^block)(void) = nil;
    __CFRunLoopSource *source = nil;
    if (!due) {
      if ([_blocks count]) { block = [[_blocks objectAtIndex:0] retain]; [_blocks removeObjectAtIndex:0]; }
      else for (__CFRunLoopSource *s in _sources) if (s->_signalled) { source = [s retain]; source->_signalled = NO; break; }
    }
    if (due || block || source) {
      [due retain];
      pthread_mutex_unlock(&_lock);
      void *pool = objc_autoreleasePoolPush();
      if (due) [due apxFire];
      if (block) block();
      if (source && source->_context.perform) source->_context.perform(source->_context.info);
      [due release];
      [block release];
      [source release];
      objc_autoreleasePoolPop(pool);
      return 1;
    }
    if (![_timers count] && ![_sources count] && !_ports) { pthread_mutex_unlock(&_lock); return -1; }
    if (now >= limit) { pthread_mutex_unlock(&_lock); return 0; }
    unsigned wakes = _wakes;
    pthread_mutex_unlock(&_lock);
    tell(self, kCFRunLoopBeforeWaiting);
    pthread_mutex_lock(&_lock);
    if (![_blocks count] && wakes == _wakes) {
      extern int pthread_cond_timedwait_relative_np(pthread_cond_t *, pthread_mutex_t *, const struct timespec *);
      double wait = MIN(MAX(next - apx_now(), 0), 1e8);
      struct timespec ts = {.tv_sec = (time_t)wait, .tv_nsec = (long)((wait - floor(wait)) * 1e9)};
      pthread_cond_timedwait_relative_np(&_cond, &_lock, &ts);
    }
    pthread_mutex_unlock(&_lock);
    tell(self, kCFRunLoopAfterWaiting);
    pthread_mutex_lock(&_lock);
    if (wakes != _wakes) { pthread_mutex_unlock(&_lock); return 0; }
  }
}
static double clock_of(NSDate *date) { return apx_now() + MIN([date timeIntervalSinceNow], 1e9); }
static CFRunLoopRunResult run(NSRunLoop *loop, double limit, BOOL once) {
  unsigned stops = loop->_stops;
  tell(loop, kCFRunLoopEntry);
  CFRunLoopRunResult r = kCFRunLoopRunTimedOut;
  for (;;) {
    int did = loop->_main ? (apx_run_loop(limit, 1) ? 1 : 0) : [loop turnUntil:limit];
    if (loop->_stops != stops) r = kCFRunLoopRunStopped;
    else if (did < 0) r = kCFRunLoopRunFinished;
    else if (did && once) r = kCFRunLoopRunHandledSource;
    else if (apx_now() < limit) continue;
    break;
  }
  tell(loop, kCFRunLoopExit);
  return r;
}
- (void)run { while (run(self, INFINITY, NO) == kCFRunLoopRunStopped) {} }
- (void)runUntilDate:(NSDate *)limit { while (run(self, clock_of(limit), NO) == kCFRunLoopRunStopped) {} }
- (BOOL)runMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limit {
  if (!_main && ![_timers count] && ![_sources count] && ![_blocks count] && !_ports) return NO;
  NSString *old = _mode;
  _mode = mode;
  run(self, clock_of(limit), YES);
  _mode = old;
  return YES;
}
- (void)acceptInputForMode:(NSRunLoopMode)mode beforeDate:(NSDate *)limit { [self runMode:mode beforeDate:limit]; }
- (void)performBlock:(void (^)(void))block {
  if (_main) { dispatch_async(dispatch_get_main_queue(), block); return; }
  block = [block copy];
  pthread_mutex_lock(&_lock);
  [_blocks addObject:block];
  pthread_cond_signal(&_cond);
  pthread_mutex_unlock(&_lock);
  [block release];
}
- (void)performInModes:(NSArray *)modes block:(void (^)(void))block { [self performBlock:block]; }

- (void)performSelector:(SEL)sel target:(id)target argument:(id)arg order:(NSUInteger)order modes:(NSArray *)modes {
  [target performSelector:sel withObject:arg afterDelay:0 inModes:modes];
}
- (void)cancelPerformSelector:(SEL)sel target:(id)target argument:(id)arg {
  [NSObject cancelPreviousPerformRequestsWithTarget:target selector:sel object:arg];
}
- (void)cancelPerformSelectorsWithTarget:(id)target { [NSObject cancelPreviousPerformRequestsWithTarget:target]; }
@end

@implementation NSPort { BOOL _invalid; }
+ (NSPort *)port { return [[[self alloc] init] autorelease]; }
- (id)copyWithZone:(NSZone *)zone { return [self retain]; }
- (void)invalidate { _invalid = YES; }
- (BOOL)isValid { return !_invalid; }
@end
@implementation NSMachPort
@end

// ---- NSTimer ----
@implementation NSTimer
- (id)initWithFireDate:(NSDate *)date interval:(NSTimeInterval)ti target:(id)t selector:(SEL)s userInfo:(id)ui repeats:(BOOL)rep {
  if (!date) APXRaise(NSInvalidArgumentException, @"*** %@: date cannot be nil", APXMethodName(self, _cmd));
  if ((self = [super init])) {
    _at = apx_now() + [date timeIntervalSinceNow];
    _interval = rep ? MAX(ti, 0.0001) : 0;
    _target = [t retain];
    _selector = s;
    _info = [ui retain];
  }
  return self;
}
- (id)initWithFireDate:(NSDate *)date interval:(NSTimeInterval)ti repeats:(BOOL)rep block:(void (^)(NSTimer *))block {
  if (!block) APXRaise(NSInvalidArgumentException, @"*** %@: block cannot be nil", APXMethodName(self, _cmd));
  if ((self = [self initWithFireDate:date interval:ti target:nil selector:NULL userInfo:nil repeats:rep])) _block = [block copy];
  return self;
}
static NSTimer *make_timer(NSTimeInterval ti, id target, SEL sel, id info, void (^block)(NSTimer *), NSInvocation *inv, BOOL rep) {
  NSDate *date = [NSDate dateWithTimeIntervalSinceNow:MAX(ti, 0.0001)];
  NSTimer *t = [[NSTimer alloc] initWithFireDate:date interval:ti target:target selector:sel userInfo:info repeats:rep];
  t->_block = [block copy];
  t->_invocation = [inv retain];
  if (inv) [inv retainArguments];
  return [t autorelease];
}
static NSTimer *schedule(NSTimer *t) { [[NSRunLoop currentRunLoop] addTimer:t forMode:NSDefaultRunLoopMode]; return t; }
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti invocation:(NSInvocation *)i repeats:(BOOL)r {
  return make_timer(ti, nil, NULL, nil, nil, i, r);
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti invocation:(NSInvocation *)i repeats:(BOOL)r {
  return schedule(make_timer(ti, nil, NULL, nil, nil, i, r));
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti target:(id)t selector:(SEL)s userInfo:(id)ui repeats:(BOOL)r {
  return make_timer(ti, t, s, ui, nil, nil, r);
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti target:(id)t selector:(SEL)s userInfo:(id)ui repeats:(BOOL)r {
  return schedule(make_timer(ti, t, s, ui, nil, nil, r));
}
+ (NSTimer *)timerWithTimeInterval:(NSTimeInterval)ti repeats:(BOOL)r block:(void (^)(NSTimer *))block {
  return make_timer(ti, nil, NULL, nil, block, nil, r);
}
+ (NSTimer *)scheduledTimerWithTimeInterval:(NSTimeInterval)ti repeats:(BOOL)r block:(void (^)(NSTimer *))block {
  return schedule(make_timer(ti, nil, NULL, nil, block, nil, r));
}
- (void)dealloc {
  if (_context.release && _context.info) _context.release(_context.info);
  [_target release];
  [_info release];
  [_invocation release];
  [_block release];
  [super dealloc];
}
- (void)fire {
  if (_invalid) return;
  [[self retain] autorelease];
  id target = [_target retain];
  void (^block)(NSTimer *) = [_block retain];
  if (block) block(self);
  else if (_callout) _callout((CFRunLoopTimerRef)self, _context.info);
  else if (_invocation) [_invocation invoke];
  else if (target) ((void (*)(id, SEL, id))objc_msgSend)(target, _selector, self);
  [target release];
  [block release];
  if (!_interval) [self invalidate];
}
- (void)apxFire {
  if (_interval) {  // missed firings are dropped, and the rhythm stays
    double now = apx_now(), late = MAX(now - _at, 0);
    _at += _interval * (floor(late / _interval) + 1);
  }
  [self fire];
}
- (void)invalidate {
  if (_invalid) return;
  _invalid = YES;
  [[self retain] autorelease];
  [_loop drop:self];
  id target = _target, info = _info;
  void (^block)(NSTimer *) = _block;
  _target = _info = nil;
  _block = nil;
  [target release];
  [info release];
  [block release];
}
- (BOOL)isValid { return !_invalid; }
- (id)userInfo { return _info; }
- (NSTimeInterval)timeInterval { return _interval; }
- (NSTimeInterval)tolerance { return _tolerance; }
- (void)setTolerance:(NSTimeInterval)t { _tolerance = t; }
- (NSDate *)fireDate { return [NSDate dateWithTimeIntervalSinceNow:_at - apx_now()]; }
- (void)setFireDate:(NSDate *)date {
  _at = apx_now() + MIN([date timeIntervalSinceNow], 1e10);
  [_loop moved:self];
}
@end

// ---- performSelector:withObject:afterDelay: ----
@interface _APXDelayedPerform : NSObject {
  @package
  id _target, _arg;
  SEL _selector;
  NSTimer *_timer;
}
@end
static NSMutableArray *delayed;  // under its class's lock
@implementation _APXDelayedPerform
- (void)dealloc { [_target release]; [_arg release]; [super dealloc]; }
- (void)go:(NSTimer *)t {
  @synchronized([_APXDelayedPerform class]) { [delayed removeObjectIdenticalTo:self]; }
  ((void (*)(id, SEL, id))objc_msgSend)(_target, _selector, _arg);
}
@end
@implementation NSObject (NSDelayedPerforming)
- (void)performSelector:(SEL)sel withObject:(id)arg afterDelay:(NSTimeInterval)delay {
  _APXDelayedPerform *p = [[_APXDelayedPerform alloc] init];
  p->_target = [self retain];
  p->_arg = [arg retain];
  p->_selector = sel;
  @synchronized([_APXDelayedPerform class]) {
    if (!delayed) delayed = [[NSMutableArray alloc] init];
    [delayed addObject:p];
  }
  NSTimer *t = [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceNow:MAX(delay, 0)] interval:0 target:p
                                        selector:@selector(go:) userInfo:nil repeats:NO];
  p->_timer = t;
  [[NSRunLoop currentRunLoop] addTimer:t forMode:NSDefaultRunLoopMode];
  [t release];
  [p release];
}
- (void)performSelector:(SEL)sel withObject:(id)arg afterDelay:(NSTimeInterval)delay inModes:(NSArray *)modes {
  [self performSelector:sel withObject:arg afterDelay:delay];
}
static void cancel(id target, SEL sel, id arg) {
  NSMutableArray *found = nil;
  @synchronized([_APXDelayedPerform class]) {
    for (NSUInteger i = [delayed count]; i--;) {
      _APXDelayedPerform *p = [delayed objectAtIndex:i];
      if (p->_target != target || (sel && (p->_selector != sel || (p->_arg != arg && ![p->_arg isEqual:arg])))) continue;
      if (!found) found = [NSMutableArray array];
      [found addObject:p];
      [delayed removeObjectAtIndex:i];
    }
  }
  for (_APXDelayedPerform *p in found) [p->_timer invalidate];
}
+ (void)cancelPreviousPerformRequestsWithTarget:(id)target selector:(SEL)sel object:(id)arg { cancel(target, sel, arg); }
+ (void)cancelPreviousPerformRequestsWithTarget:(id)target { cancel(target, NULL, nil); }
@end

// ---- CFRunLoop ----
@implementation __CFRunLoopSource
- (void)dealloc { if (_context.release && _context.info) _context.release(_context.info); [super dealloc]; }
@end
@implementation __CFRunLoopObserver
- (void)dealloc { [_block release]; if (_context.release && _context.info) _context.release(_context.info); [super dealloc]; }
@end
CFRunLoopRef CFRunLoopGetCurrent(void) { return (CFRunLoopRef)[NSRunLoop currentRunLoop]; }
CFRunLoopRef CFRunLoopGetMain(void) { return (CFRunLoopRef)[NSRunLoop mainRunLoop]; }
CFRunLoopMode CFRunLoopCopyCurrentMode(CFRunLoopRef rl) { return (CFStringRef)[[(NSRunLoop *)rl currentMode] copy]; }
void CFRunLoopRun(void) { run([NSRunLoop currentRunLoop], INFINITY, NO); }
CFRunLoopRunResult CFRunLoopRunInMode(CFRunLoopMode mode, CFTimeInterval seconds, Boolean once) {
  return run([NSRunLoop currentRunLoop], apx_now() + MIN(seconds, 1e9), once);
}
Boolean CFRunLoopIsWaiting(CFRunLoopRef rl) { return rl != CFRunLoopGetCurrent(); }
void CFRunLoopWakeUp(CFRunLoopRef rl) { [(NSRunLoop *)rl wake]; }
void CFRunLoopStop(CFRunLoopRef rl) {
  ((NSRunLoop *)rl)->_stops++;
  [(NSRunLoop *)rl wake];
}
void CFRunLoopPerformBlock(CFRunLoopRef rl, CFTypeRef mode, void (^block)(void)) { [(NSRunLoop *)rl performBlock:block]; }

static CFRunLoopObserverRef make_observer(CFOptionFlags what, Boolean repeats, CFIndex order, CFRunLoopObserverCallBack fn,
                                          CFRunLoopObserverContext *ctx, id block) {
  __CFRunLoopObserver *o = [[__CFRunLoopObserver alloc] init];
  o->_activities = what;
  o->_repeats = repeats;
  o->_order = order;
  o->_callout = fn;
  o->_block = [block copy];
  if (ctx) { o->_context = *ctx; if (ctx->retain && ctx->info) o->_context.info = (void *)ctx->retain(ctx->info); }
  return (CFRunLoopObserverRef)o;
}
CFRunLoopObserverRef CFRunLoopObserverCreateWithHandler(CFAllocatorRef a, CFOptionFlags what, Boolean repeats, CFIndex order,
                                                        void (^block)(CFRunLoopObserverRef, CFRunLoopActivity)) {
  return make_observer(what, repeats, order, NULL, NULL, block);
}
CFRunLoopObserverRef CFRunLoopObserverCreate(CFAllocatorRef a, CFOptionFlags what, Boolean repeats, CFIndex order,
                                             CFRunLoopObserverCallBack fn, CFRunLoopObserverContext *ctx) {
  return make_observer(what, repeats, order, fn, ctx, nil);
}
void CFRunLoopAddObserver(CFRunLoopRef rl, CFRunLoopObserverRef ref, CFRunLoopMode mode) {
  NSRunLoop *loop = (NSRunLoop *)rl;
  __CFRunLoopObserver *o = (__CFRunLoopObserver *)ref;
  if (o->_invalid || [loop->_observers indexOfObjectIdenticalTo:o] != NSNotFound) return;
  NSUInteger i = 0;
  for (__CFRunLoopObserver *p in loop->_observers) { if (p->_order > o->_order) break; i++; }
  [loop->_observers insertObject:o atIndex:i];
  if (loop->_main) apx_loop_observe(main_loop_waits);
}
void CFRunLoopRemoveObserver(CFRunLoopRef rl, CFRunLoopObserverRef o, CFRunLoopMode mode) {
  [((NSRunLoop *)rl)->_observers removeObjectIdenticalTo:(id)o];
}
Boolean CFRunLoopContainsObserver(CFRunLoopRef rl, CFRunLoopObserverRef o, CFRunLoopMode mode) {
  return [((NSRunLoop *)rl)->_observers indexOfObjectIdenticalTo:(id)o] != NSNotFound;
}
void CFRunLoopObserverInvalidate(CFRunLoopObserverRef o) { ((__CFRunLoopObserver *)o)->_invalid = YES; }
Boolean CFRunLoopObserverIsValid(CFRunLoopObserverRef o) { return !((__CFRunLoopObserver *)o)->_invalid; }

CFRunLoopSourceRef CFRunLoopSourceCreate(CFAllocatorRef a, CFIndex order, CFRunLoopSourceContext *ctx) {
  __CFRunLoopSource *s = [[__CFRunLoopSource alloc] init];
  if (ctx) { s->_context = *ctx; if (ctx->retain && ctx->info) s->_context.info = (void *)ctx->retain(ctx->info); }
  return (CFRunLoopSourceRef)s;
}
void CFRunLoopAddSource(CFRunLoopRef rl, CFRunLoopSourceRef source, CFRunLoopMode mode) {
  __CFRunLoopSource *s = (__CFRunLoopSource *)source;
  NSRunLoop *loop = (NSRunLoop *)rl;
  if (s->_loop == loop || s->_invalid) return;
  s->_loop = loop;
  pthread_mutex_lock(&loop->_lock);
  [loop->_sources addObject:s];
  pthread_mutex_unlock(&loop->_lock);
  if (s->_context.schedule) s->_context.schedule(s->_context.info, rl, mode);
  if (s->_signalled) CFRunLoopSourceSignal(source);
}
void CFRunLoopRemoveSource(CFRunLoopRef rl, CFRunLoopSourceRef source, CFRunLoopMode mode) {
  __CFRunLoopSource *s = [[(__CFRunLoopSource *)source retain] autorelease];
  NSRunLoop *loop = (NSRunLoop *)rl;
  if (s->_loop != loop) return;
  s->_loop = nil;
  pthread_mutex_lock(&loop->_lock);
  [loop->_sources removeObjectIdenticalTo:s];
  pthread_mutex_unlock(&loop->_lock);
  if (s->_context.cancel) s->_context.cancel(s->_context.info, rl, mode);
}
Boolean CFRunLoopContainsSource(CFRunLoopRef rl, CFRunLoopSourceRef s, CFRunLoopMode mode) {
  return ((__CFRunLoopSource *)s)->_loop == (NSRunLoop *)rl;
}
void CFRunLoopSourceSignal(CFRunLoopSourceRef source) {
  __CFRunLoopSource *s = (__CFRunLoopSource *)source;
  if (s->_invalid) return;
  s->_signalled = YES;
  if (!s->_loop || !s->_loop->_main) return;  // another thread's loop looks at it on its next turn
  dispatch_async(dispatch_get_main_queue(), ^{
    if (!s->_signalled || s->_invalid || !s->_loop) return;
    s->_signalled = NO;
    if (s->_context.perform) s->_context.perform(s->_context.info);
  });
}
void CFRunLoopSourceInvalidate(CFRunLoopSourceRef source) {
  __CFRunLoopSource *s = (__CFRunLoopSource *)source;
  if (s->_invalid) return;
  s->_invalid = YES;
  if (s->_loop) CFRunLoopRemoveSource((CFRunLoopRef)s->_loop, source, kCFRunLoopCommonModes);
}
Boolean CFRunLoopSourceIsValid(CFRunLoopSourceRef s) { return !((__CFRunLoopSource *)s)->_invalid; }

static NSTimer *cf_timer(CFAbsoluteTime at, CFTimeInterval interval) {
  return [[NSTimer alloc] initWithFireDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at] interval:interval target:nil
                                  selector:NULL userInfo:nil repeats:interval > 0];
}
CFRunLoopTimerRef CFRunLoopTimerCreateWithHandler(CFAllocatorRef a, CFAbsoluteTime at, CFTimeInterval interval, CFOptionFlags f,
                                                  CFIndex order, void (^block)(CFRunLoopTimerRef)) {
  NSTimer *t = cf_timer(at, interval);
  t->_block = (id)[block copy];
  return (CFRunLoopTimerRef)t;
}
CFRunLoopTimerRef CFRunLoopTimerCreate(CFAllocatorRef a, CFAbsoluteTime at, CFTimeInterval interval, CFOptionFlags f,
                                       CFIndex order, CFRunLoopTimerCallBack fn, CFRunLoopTimerContext *ctx) {
  NSTimer *t = cf_timer(at, interval);
  t->_callout = fn;
  if (ctx) { t->_context = *ctx; if (ctx->retain && ctx->info) t->_context.info = (void *)ctx->retain(ctx->info); }
  return (CFRunLoopTimerRef)t;
}
void CFRunLoopAddTimer(CFRunLoopRef rl, CFRunLoopTimerRef t, CFRunLoopMode mode) {
  [(NSRunLoop *)rl addTimer:(NSTimer *)t forMode:(NSString *)mode];
}
void CFRunLoopRemoveTimer(CFRunLoopRef rl, CFRunLoopTimerRef t, CFRunLoopMode mode) { [(NSRunLoop *)rl drop:(NSTimer *)t]; }
void CFRunLoopTimerInvalidate(CFRunLoopTimerRef t) { [(NSTimer *)t invalidate]; }
Boolean CFRunLoopTimerIsValid(CFRunLoopTimerRef t) { return [(NSTimer *)t isValid]; }
void CFRunLoopTimerSetNextFireDate(CFRunLoopTimerRef t, CFAbsoluteTime at) {
  [(NSTimer *)t setFireDate:[NSDate dateWithTimeIntervalSinceReferenceDate:at]];
}
CFAbsoluteTime CFRunLoopTimerGetNextFireDate(CFRunLoopTimerRef t) { return [[(NSTimer *)t fireDate] timeIntervalSinceReferenceDate]; }
