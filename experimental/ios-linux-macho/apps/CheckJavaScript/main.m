#import <JavaScriptCore/JavaScriptCore.h>
#include "Check.h"
int failures, checks;
int main(void) {
  check_c();
  printf("%d checks, %d failures\n", checks, failures);
  return failures != 0;
}
