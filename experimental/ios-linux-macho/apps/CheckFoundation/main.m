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
int main(void) {
  static const struct { const char *name; void (*run)(void); } areas[] = {
      {"objects", check_objects}, {"strings", check_strings}, {"format", check_format}, {"numbers", check_numbers},
      {"collections", check_collections}, {"data", check_data}, {"errors", check_errors}, {"invocation", check_invocation},
      {"kvc", check_kvc}, {"kvo", check_kvo}, {"core", check_core}, {"notifications", check_notifications},
      {"files", check_files}, {"defaults", check_defaults}, {"bundle", check_bundle}, {"loop", check_loop},
      {"threads", check_threads}, {"operations", check_operations}};
  const char *only = getenv("CHECK_ONLY");
  for (unsigned i = 0; i < sizeof areas / sizeof *areas; i++) {
    if (only && !strstr(only, areas[i].name)) continue;
    int checks_before = checks, failed_before = failures;
    @autoreleasepool {
      @try {
        areas[i].run();
      } @catch (NSException *e) {
        report(NO, areas[i].name, 0, "the area", F(@"ended by %@: %@\n%@", e.name, e.reason, e.callStackSymbols));
      }
    }
    if (failures == failed_before) printf("PASS %s (%d checks)\n", areas[i].name, checks - checks_before);
  }
  printf("%d checks, %d failed\n", checks, failures);
  fflush(stdout);
  if (failures) exit(1);
  [[NSRunLoop mainRunLoop] run];  // for the test to ask for gaps
  return 0;
}
