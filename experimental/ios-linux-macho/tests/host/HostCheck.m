// What compiled apps expect of the runtime, GCD and the C library, checked against the ELF host alone (tests/host.py).
#include <assert.h>
#include <dispatch/dispatch.h>
#include <errno.h>
#include <fcntl.h>
#include <math.h>
#include <objc/message.h>
#include <objc/objc-internal.h>
#include <objc/runtime.h>
#include <os/lock.h>
#include <pthread.h>
#include <stdarg.h>
#include <stdatomic.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/stat.h>
#include <sys/sysctl.h>
#include <sys/utsname.h>
#include <dirent.h>
#include <time.h>
#include <unistd.h>

@protocol NSObject @end
@interface NSObject <NSObject> { Class isa; }
+ (instancetype)alloc; + (instancetype)new; + (Class)class; + (Class)superclass; + (BOOL)respondsToSelector:(SEL)s;
- (instancetype)init; - (Class)class; - (BOOL)isKindOfClass:(Class)c; - (BOOL)respondsToSelector:(SEL)s; - (id)copy;
@end
@interface NSString : NSObject - (const char *)UTF8String; - (unsigned long)length; @end
static int failed, passed;
#define CHECK(...) do { if (__VA_ARGS__) passed++; else { failed++; printf("FAIL %s:%d %s\n", __func__, __LINE__, #__VA_ARGS__); } } while (0)

static int deallocs, loads, inits;
@protocol Shape <NSObject> - (double)area; @optional - (void)grow; + (int)sides; @end
@interface Base : NSObject <Shape> { int _count; } @property(nonatomic) int count; @property(nonatomic, strong) id child; @property(nonatomic, weak) id parent; @property(copy) dispatch_block_t action; @end
@implementation Base
+ (void)load { loads++; }
+ (void)initialize { if (self == [Base class]) inits++; }
- (double)area { return 1.5; }
- (void)dealloc { deallocs++; }
- (int)describe:(int)a with:(double)b { return a + (int)b; }
@end
typedef struct { double x, y, w, h; } Rect;
typedef struct { long a, b, c; } Big;
@interface Derived : Base { @public double _extra; Rect _rect; } @end
@implementation Derived
- (double)area { return [super area] * 2; }
- (Rect)rect { return (Rect){1, 2, 3, 4}; }
- (Big)big { return (Big){7, 8, 9}; }
- (float)scale:(float)s by:(double)f { return s * (float)f; }
+ (int)sides { return 4; }
@end
@interface Base (More) - (int)more; + (int)classMore; - (int)describe:(int)a with:(double)b; @end
@implementation Base (More)
- (int)more { return 42; }
+ (int)classMore { return 43; }
- (int)describe:(int)a with:(double)b { return 1000 + a + (int)b; }
@end
static int sum(int n, ...) { va_list ap; va_start(ap, n); int t = 0; while (n--) t += va_arg(ap, int); va_end(ap); return t; }
@interface Spread : NSObject @end
@implementation Spread
- (int)sum:(int)n, ... { va_list ap; va_start(ap, n); int t = 0; while (n--) t += va_arg(ap, int); va_end(ap); return t; }
- (id)forwardTo { return nil; }
@end
@interface Doc : NSObject @end
@implementation Doc
- (void)unused {}
@end

static void objects(void) {
  CHECK(loads == 1);
  CHECK(inits == 0);
  Derived *d = [Derived new];
  CHECK(inits == 1);
  CHECK(d.area == 3.0);
  CHECK([d more] == 42);
  CHECK([Derived classMore] == 43);
  CHECK([d describe:1 with:2.0] == 1003);
  Rect r = [d rect];
  CHECK(r.x == 1 && r.y == 2 && r.w == 3 && r.h == 4);
  Big b = [d big];
  CHECK(b.a == 7 && b.b == 8 && b.c == 9);
  CHECK([d scale:2.5f by:4] == 10.0f);
  d->_extra = 5; d.count = 3;
  CHECK(d->_extra == 5 && d.count == 3);
  CHECK([d isKindOfClass:[Base class]] && ![d isKindOfClass:[Doc class]]);
  CHECK(class_conformsToProtocol([Base class], @protocol(Shape)));
  CHECK([d respondsToSelector:@selector(area)] && ![d respondsToSelector:@selector(grow)] && [Derived respondsToSelector:@selector(sides)]);
  CHECK(sum(4, 1, 2, 3, 4) == 10);
  CHECK([[Spread new] sum:3, 10, 20, 30] == 60);
  CHECK(((int (*)(id, SEL, int, double))objc_msgSend)(d, sel_registerName("describe:with:"), 5, 6) == 1011);
  id nothing = nil;
  CHECK([nothing length] == 0 && [(Derived *)nothing rect].w == 0 && [(Base *)nothing area] == 0);
  Class made = objc_allocateClassPair([Base class], "Made", 0);
  class_addMethod(made, sel_registerName("more"), imp_implementationWithBlock(^(id self) { return 99; }), "i@:");
  class_addIvar(made, "tag", 8, 3, "q");
  objc_registerClassPair(made);
  Base *m = [made new];
  CHECK([m more] == 99);
  CHECK(!strcmp(class_getName([m class]), "Made") && objc_getClass("Made") == made);
  Method a = class_getInstanceMethod([Base class], @selector(more)), c = class_getInstanceMethod([Doc class], @selector(unused));
  CHECK(a && c && !strcmp(sel_getName(method_getName(a)), "more"));
  unsigned n = 0;
  objc_property_t *props = class_copyPropertyList([Base class], &n);
  CHECK(n == 4 && !strcmp(property_getName(props[0]), "count"));
  free(props);
  static char key;
  objc_setAssociatedObject(d, &key, m, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  CHECK(objc_getAssociatedObject(d, &key) == m);
  CHECK(strcmp(@"constant".UTF8String, "constant") == 0 && @"constant".length == 8);
}
static void memory(void) {
  deallocs = 0;
  __weak Base *weak;
  @autoreleasepool {
    Base *parent = [Base new];
    parent.child = [Base new];
    ((Base *)parent.child).parent = parent;
    weak = parent.child;
    CHECK(weak != nil && weak.parent == parent);
    static char key;
    objc_setAssociatedObject(parent, &key, [Base new], OBJC_ASSOCIATION_RETAIN);
  }
  CHECK(weak == nil);
  CHECK(deallocs == 3);
  deallocs = 0;
  __block int calls = 0;
  @autoreleasepool {
    Base *owner = [Base new];
    __weak Base *w = owner;
    owner.action = ^{ if (w) calls++; };
    owner.action();
    Base *kept = [Base new];
    dispatch_block_t b = ^{ calls += kept ? 10 : 0; };
    b();
    b = [(id)b copy];
    b();
  }
  CHECK(calls == 21);
  CHECK(deallocs == 2);
  // Weak references raced against the last release.
  for (int round = 0; round < 200; round++) {
    __block Base *obj = [Base new];
    __weak Base *w = obj;
    dispatch_group_t g = dispatch_group_create();
    for (int t = 0; t < 3; t++) dispatch_group_async(g, dispatch_get_global_queue(0, 0), ^{ for (int i = 0; i < 20; i++) { Base *s = w; if (s) (void)[s more]; } });
    obj = nil;
    dispatch_group_wait(g, DISPATCH_TIME_FOREVER);
    if (round == 199) CHECK(w == nil);
  }
}
static __thread int tls = 7;
static __thread char tls_zero[100];
static void gcd(void) {
  dispatch_queue_t serial = dispatch_queue_create("test.serial", DISPATCH_QUEUE_SERIAL), conc = dispatch_queue_create("test.conc", DISPATCH_QUEUE_CONCURRENT);
  CHECK(!strcmp(dispatch_queue_get_label(serial), "test.serial") && !strcmp(dispatch_queue_get_label(dispatch_get_main_queue()), "com.apple.main-thread"));
  __block int order = 0, wrong = 0;
  for (int i = 0; i < 500; i++) dispatch_async(serial, ^{ if (order++ != i) wrong++; });
  __block int seen = 0;
  dispatch_sync(serial, ^{ seen = order; });
  CHECK(seen == 500 && wrong == 0);
  __block _Atomic int readers = 0, bad = 0;
  __block int value = 0;
  for (int i = 0; i < 200; i++) {
    if (i % 10) dispatch_async(conc, ^{ readers++; if (value % 2) bad++; readers--; });
    else dispatch_barrier_async(conc, ^{ if (readers) bad++; value++; if (readers) bad++; value++; });
  }
  dispatch_barrier_sync(conc, ^{ CHECK(readers == 0); });
  CHECK(value == 40 && bad == 0);
  static dispatch_once_t once;
  __block _Atomic int ran = 0;
  dispatch_apply(100, dispatch_get_global_queue(0, 0), ^(size_t i) { dispatch_once(&once, ^{ usleep(2000); ran++; }); if (ran != 1) bad++; });
  CHECK(ran == 1 && bad == 0);
  dispatch_semaphore_t sem = dispatch_semaphore_create(0);
  double t = (double)clock_gettime_nsec_np(CLOCK_MONOTONIC);
  CHECK(dispatch_semaphore_wait(sem, dispatch_time(DISPATCH_TIME_NOW, 50 * NSEC_PER_MSEC)) != 0);
  double waited = ((double)clock_gettime_nsec_np(CLOCK_MONOTONIC) - t) / 1e6;
  CHECK(waited > 45 && waited < 2000);
  dispatch_async(conc, ^{ tls = 9; tls_zero[5] = 1; dispatch_semaphore_signal(sem); });
  CHECK(dispatch_semaphore_wait(sem, dispatch_walltime(NULL, 20 * NSEC_PER_SEC)) == 0);
  CHECK(tls == 7 && tls_zero[5] == 0);
  static char specific;
  dispatch_queue_set_specific(serial, &specific, &specific, NULL);
  dispatch_sync(serial, ^{ CHECK(dispatch_get_specific(&specific) == &specific); });
  CHECK(dispatch_get_specific(&specific) == NULL);
}
static int compare(const void *a, const void *b) { return *(const int *)a - *(const int *)b; }
static int wrap(char *out, size_t n, const char *fmt, ...) { va_list ap; va_start(ap, fmt); int r = vsnprintf(out, n, fmt, ap); va_end(ap); return r; }
static pthread_mutex_t mutex = PTHREAD_MUTEX_INITIALIZER, recursive = PTHREAD_RECURSIVE_MUTEX_INITIALIZER;
static pthread_cond_t cond = PTHREAD_COND_INITIALIZER;
static int turn;
static void *thread(void *arg) { pthread_mutex_lock(&mutex); turn = 1; pthread_cond_signal(&cond); while (turn != 2) pthread_cond_wait(&cond, &mutex); pthread_mutex_unlock(&mutex); return arg; }
static void libc(void) {
  char s[256];
  CHECK(snprintf(s, sizeof s, "%d %s %.2f %c %5ld|%-5u|%llx %%", -3, "text", 2.5, 'x', 12345678901L, 7u, 0xabcdefULL) > 0);
  CHECK(!strcmp(s, "-3 text 2.50 x 12345678901|7    |abcdef %"));
  long double ld = 1.25L;
  CHECK(wrap(s, sizeof s, "%Lf %d", ld, 5) == 10 && !strcmp(s, "1.250000 5"));
  int a = 0; double d = 0; char w[16];
  CHECK(sscanf("12 3.5 word", "%d %lf %15s", &a, &d, w) == 3 && a == 12 && d == 3.5 && !strcmp(w, "word"));
  errno = 0;
  CHECK(open("/nonexistent/file", O_RDONLY) == -1 && errno == ENOENT);
  errno = 0;
  CHECK(strtol("99999999999999999999", NULL, 10) == __LONG_MAX__ && errno == ERANGE);
  char dir[64] = "/tmp/hostcheck.XXXXXX", path[128];
  CHECK(mkdtemp(dir) != NULL);
  snprintf(path, sizeof path, "%s/f", dir);
  int fd = open(path, O_CREAT | O_EXCL | O_RDWR, 0640);
  CHECK(fd >= 0 && write(fd, "hello", 5) == 5 && close(fd) == 0);
  CHECK(open(path, O_CREAT | O_EXCL | O_RDWR, 0640) == -1 && errno == EEXIST);
  struct stat st;
  CHECK(stat(path, &st) == 0 && st.st_size == 5 && S_ISREG(st.st_mode) && (st.st_mode & 0777) == 0640 && st.st_mtime > 1600000000);
  CHECK(rmdir(dir) == -1 && errno == ENOTEMPTY);
  DIR *dp = opendir(dir);
  int names = 0, f = 0;
  for (struct dirent *e; (e = readdir(dp));) { names++; if (!strcmp(e->d_name, "f") && e->d_type == DT_REG && e->d_namlen == 1) f++; }
  closedir(dp);
  CHECK(names == 3 && f == 1);
  unlink(path); rmdir(dir);
  int v[] = {5, 3, 9, 1};
  qsort(v, 4, sizeof *v, compare);
  CHECK(v[0] == 1 && v[3] == 9);
  qsort_b(v, 4, sizeof *v, ^(const void *x, const void *y) { return *(const int *)y - *(const int *)x; });
  CHECK(v[0] == 9 && v[3] == 1);
  volatile double x = 0.5;
  CHECK(fabs(sin(x) * sin(x) + cos(x) * cos(x) - 1) < 1e-12 && fabs(__sincospi_stret(x).__sinval - 1) < 1e-12);
  char pat[10];
  memset_pattern4(pat, "abcd", 10);
  CHECK(!memcmp(pat, "abcdabcdab", 10));
  struct utsname u;
  CHECK(uname(&u) == 0 && !strncmp(u.machine, "iPhone", 6));
  size_t n = sizeof s;
  CHECK(sysctlbyname("hw.machine", s, &n, NULL, 0) == 0 && !strncmp(s, "iPhone", 6));
  int cpus = 0; n = sizeof cpus;
  CHECK(sysctlbyname("hw.ncpu", &cpus, &n, NULL, 0) == 0 && cpus > 0);
  struct timespec t1, t2;
  clock_gettime(CLOCK_MONOTONIC, &t1); usleep(3000); clock_gettime(CLOCK_MONOTONIC, &t2);
  CHECK((t2.tv_sec - t1.tv_sec) * 1000000000 + t2.tv_nsec - t1.tv_nsec > 2000000);
  pthread_t t;
  void *r = NULL;
  CHECK(pthread_create(&t, NULL, thread, (void *)5) == 0);
  pthread_mutex_lock(&mutex);
  while (turn != 1) pthread_cond_wait(&cond, &mutex);
  turn = 2;
  pthread_cond_signal(&cond);
  pthread_mutex_unlock(&mutex);
  CHECK(pthread_join(t, &r) == 0 && r == (void *)5);
  CHECK(pthread_mutex_lock(&recursive) == 0 && pthread_mutex_trylock(&recursive) == 0 && pthread_mutex_unlock(&recursive) == 0 && pthread_mutex_unlock(&recursive) == 0);
  struct timespec past = {1, 0};
  pthread_mutex_lock(&mutex);
  CHECK(pthread_cond_timedwait(&cond, &mutex, &past) == ETIMEDOUT);
  pthread_mutex_unlock(&mutex);
  static os_unfair_lock lock = OS_UNFAIR_LOCK_INIT;
  __block int total = 0;
  dispatch_apply(8, dispatch_get_global_queue(0, 0), ^(size_t i) { for (int k = 0; k < 2000; k++) { os_unfair_lock_lock(&lock); total++; os_unfair_lock_unlock(&lock); } });
  CHECK(total == 16000);
}
static void done(void) {
  printf("host check: %d passed, %d failed\n", passed, failed);
  fflush(stdout);
  exit(failed ? 1 : 0);
}
static void loop(void) {
  __block int steps = 0;
  double t = (double)clock_gettime_nsec_np(CLOCK_MONOTONIC);
  dispatch_group_t g = dispatch_group_create();
  dispatch_group_enter(g);
  dispatch_async(dispatch_get_main_queue(), ^{ CHECK(pthread_main_np()); steps++; dispatch_group_leave(g); });
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    __block int got = 0;
    dispatch_sync(dispatch_get_main_queue(), ^{ got = pthread_main_np(); });
    CHECK(got == 1 && !pthread_main_np());
  });
  dispatch_block_t cancelled = dispatch_block_create(0, ^{ CHECK(!"cancelled block ran"); });
  dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 30 * NSEC_PER_MSEC), dispatch_get_main_queue(), cancelled);
  dispatch_block_cancel(cancelled);
  static dispatch_source_t timer;
  timer = dispatch_source_create(DISPATCH_SOURCE_TYPE_TIMER, 0, 0, dispatch_get_main_queue());
  dispatch_source_set_timer(timer, dispatch_time(DISPATCH_TIME_NOW, 0), 5 * NSEC_PER_MSEC, 0);
  dispatch_source_set_event_handler(timer, ^{ if (++steps == 6) dispatch_source_cancel(timer); });
  dispatch_source_set_cancel_handler(timer, ^{
    CHECK(steps >= 6);
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_MSEC), dispatch_get_main_queue(), ^{
      double ms = ((double)clock_gettime_nsec_np(CLOCK_MONOTONIC) - t) / 1e6;
      CHECK(ms > 60);
      dispatch_group_notify(g, dispatch_get_main_queue(), ^{ done(); });
    });
  });
  dispatch_resume(timer);
}
int main(int argc, char **argv) {
  CHECK(argc == 1 && strstr(argv[0], "HostCheck"));
  const char *crash = getenv("HOSTCHECK_CRASH");
  if (crash && !strcmp(crash, "null")) { *(volatile int *)16 = 1; }
  if (crash && !strcmp(crash, "selector")) { CHECK(((long (*)(id, SEL))objc_msgSend)([Doc new], sel_registerName("neverHeardOf")) == 0); done(); }
  if (crash && !strcmp(crash, "assert")) __assert_rtn("main", "HostCheck.m", 1, "0 == 1");
  if (crash && !strcmp(crash, "sync")) dispatch_sync(dispatch_get_main_queue(), ^{});
  if (crash && !strcmp(crash, "hang")) for (;;) usleep(1000);
  @autoreleasepool { objects(); }
  memory();
  gcd();
  libc();
  loop();
  dispatch_main();
}
