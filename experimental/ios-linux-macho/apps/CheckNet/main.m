#import "Check.h"
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

int gChecks, gFailures;
const char *gGroup;

void Report(const char *file, int line, NSString *what, NSString *detail) {
  gFailures++;
  const char *name = strrchr(file, '/');
  printf("FAIL %s:%d %s%s%s\n", name ? name + 1 : file, line, what.UTF8String, detail ? ": " : "", detail ? detail.UTF8String : "");
  fflush(stdout);
}
void Same(const char *file, int line, NSString *what, id got, id want) {
  gChecks++;
  if (got == want || [got isEqual:want]) return;
  Report(file, line, what, [NSString stringWithFormat:@"got %@, want %@", got, want]);
}
NSString *Raises(void (^block)(void)) {
  @try {
    block();
  } @catch (NSException *e) {
    return e.name;
  }
  return nil;
}

int main(int argc, char **argv) {
  static const struct { const char *name; void (*run)(void); } groups[] = {{"url", CheckURL}, {"json", CheckJSON}, {"plist", CheckPlist},
      {"archive", CheckArchive}, {"collections", CheckCollections}, {"regex", CheckRegex},
      {"predicate", CheckPredicate}, {"xml", CheckXML}};
  const char *only = getenv("CHECKNET_ONLY");
  int total = 0, bad = 0;
  for (size_t i = 0; i < sizeof groups / sizeof *groups; i++) {
    if (only && !strstr(only, groups[i].name)) continue;
    gChecks = gFailures = 0;
    gGroup = groups[i].name;
    @autoreleasepool { groups[i].run(); }
    printf("%s %s (%d checks%s)\n", gFailures ? "FAIL" : "PASS", gGroup, gChecks,
           gFailures ? [NSString stringWithFormat:@", %d failed", gFailures].UTF8String : "");
    fflush(stdout);
    total += gChecks;
    bad += gFailures;
  }
  printf("%s: %d checks, %d failed\n", bad ? "FAILED" : "OK", total, bad);
  return bad ? 1 : 0;
}
