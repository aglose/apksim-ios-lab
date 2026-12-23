#import "Check.h"
#import <UIKit/UIKit.h>
int checks, failures;
void report(BOOL ok, const char *file, int line, const char *what, NSString *detail) {
  @synchronized([NSObject class]) {
    checks++;
    if (ok) return;
    failures++;
    const char *slash = strrchr(file, '/');
    printf("FAIL %s:%d %s: %s\n", slash ? slash + 1 : file, line, what, detail.UTF8String);
  }
}
BOOL same(id a, id b) { return a == b || [a isEqual:b]; }
typedef struct { const char *name; void (*run)(void); } Area;
static void run(const Area *a, int count) {
  const char *only = getenv("CHECK_ONLY");
  for (; count--; a++) {
    if (only && !strstr(only, a->name)) continue;
    int checks_before = checks, failed_before = failures;
    @autoreleasepool {
      @try {
        a->run();
      } @catch (NSException *e) {
        report(NO, a->name, 0, "the area", F(@"ended by %@: %@\n%@", e.name, e.reason, e.callStackSymbols));
      }
    }
    if (failures == failed_before) printf("PASS %s (%d checks)\n", a->name, checks - checks_before);
    fflush(stdout);
  }
}
// The driver wants a window: the result is in it.
@interface Result : UIResponder <UIApplicationDelegate>
@property(strong, nonatomic) UIWindow *window;
@property(strong, nonatomic) UILabel *label;
@end
@implementation Result {
  _Atomic BOOL _busy;
}
- (BOOL)application:(UIApplication *)app didFinishLaunchingWithOptions:(NSDictionary *)options {
  self.window = [[UIWindow alloc] initWithFrame:UIScreen.mainScreen.bounds];
  self.window.rootViewController = [UIViewController new];
  self.label = [[UILabel alloc] initWithFrame:CGRectMake(20, 80, 300, 30)];
  self.label.text = F(@"%d checks, %d failed", checks, failures);
  [self.window.rootViewController.view addSubview:self.label];
  [self.window makeKeyAndVisible];
  if (failures)
    [NSTimer scheduledTimerWithTimeInterval:10 repeats:NO
                                      block:^(NSTimer *t) { exit(1); }];  // the driver has read the log
  return YES;
}
static void setCookie(NSString *name, NSString *value) {
  [NSHTTPCookieStorage.sharedHTTPCookieStorage setCookie:[NSHTTPCookie cookieWithProperties:@{
    NSHTTPCookieName : name, NSHTTPCookieValue : value, NSHTTPCookieDomain : @"example.com", NSHTTPCookiePath : @"/",
    NSHTTPCookieExpires : [NSDate dateWithTimeIntervalSinceNow:3600]
  }]];
}
static NSString *cookie(NSString *name) {
  for (NSHTTPCookie *c in NSHTTPCookieStorage.sharedHTTPCookieStorage.cookies) if ([c.name isEqual:name]) return c.value;
  return nil;
}
// For check.py. mark/X: X is the "mark" in the user defaults and among the cookies. set/X, save/X: so it is, and a thread
// sets something else all the time, and saves it. show: the thread ends and the window has both marks.
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url options:(NSDictionary *)options {
  NSUserDefaults *d = NSUserDefaults.standardUserDefaults;
  NSString *what = url.host;
  if ([what isEqual:@"show"]) {
    _busy = NO;
    self.label.text = F(@"mark %@, cookie %@", [d stringForKey:@"mark"], cookie(@"mark"));
    return YES;
  }
  [d setObject:url.lastPathComponent forKey:@"mark"];
  setCookie(@"mark", url.lastPathComponent);
  if ([what isEqual:@"mark"]) return YES;
  _busy = YES;
  dispatch_semaphore_t begun = dispatch_semaphore_create(0);
  [NSThread detachNewThreadWithBlock:^{
    for (int i = 0; self->_busy; i++) @autoreleasepool {
      [d setInteger:i forKey:@"turn"];
      if ([what isEqual:@"save"]) {
        [d synchronize];
        setCookie(@"turn", @(i).stringValue);  // saved at once
      }
      dispatch_semaphore_signal(begun);
    }
  }];
  dispatch_semaphore_wait(begun, DISPATCH_TIME_FOREVER);
  return YES;
}
@end
int main(int argc, char **argv) {
  static const Area first[] = {{"objects", check_objects},
                               {"strings", check_strings},
                               {"format", check_format},
                               {"numbers", check_numbers},
                               {"collections", check_collections},
                               {"data", check_data},
                               {"errors", check_errors},
                               {"invocation", check_invocation},
                               {"kvc", check_kvc},
                               {"kvo", check_kvo},
                               {"core", check_core},
                               {"notifications", check_notifications},
                               {"files", check_files},
                               {"defaults", check_defaults},
                               {"bundle", check_bundle},
                               {"values", check_values},
                               {"loop", check_loop},
                               {"threads", check_threads},
                               {"operations", check_operations}};
  static const Area second[] = {{"again", check_again}, {"bundle", check_bundle}};  // with what the first launch stored
  NSString *marker = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/launched"];
  if ([NSFileManager.defaultManager removeItemAtPath:marker error:NULL]) run(second, 2);
  else {
    run(first, sizeof first / sizeof *first);
    [@"" writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  }
  printf("%d checks, %d failed\n", checks, failures);
  fflush(stdout);
  return UIApplicationMain(argc, argv, nil, @"Result");
}
