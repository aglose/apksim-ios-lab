#import "Check.h"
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
int main(void) {
  static const Area first[] = {
      {"objects", check_objects}, {"strings", check_strings}, {"format", check_format}, {"numbers", check_numbers},
      {"collections", check_collections}, {"data", check_data}, {"errors", check_errors}, {"invocation", check_invocation},
      {"kvc", check_kvc}, {"kvo", check_kvo}, {"core", check_core}, {"notifications", check_notifications},
      {"files", check_files}, {"defaults", check_defaults}, {"bundle", check_bundle}, {"loop", check_loop},
      {"threads", check_threads}, {"operations", check_operations}};
  static const Area second[] = {{"again", check_again}, {"bundle", check_bundle}};  // with what the first launch stored
  NSString *marker = [NSHomeDirectory() stringByAppendingPathComponent:@"Documents/launched"];
  if ([NSFileManager.defaultManager removeItemAtPath:marker error:NULL]) run(second, 2);
  else {
    run(first, sizeof first / sizeof *first);
    [@"" writeToFile:marker atomically:YES encoding:NSUTF8StringEncoding error:NULL];
  }
  printf("%d checks, %d failed\n", checks, failures);
  fflush(stdout);
  if (failures) exit(1);
  [[NSRunLoop mainRunLoop] run];  // for the test to ask for gaps
  return 0;
}
