// The functions of Foundation that only its Swift side calls.
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>
#include <stdlib.h>
#include <sys/mman.h>

typedef void (^Deallocator)(void *, NSUInteger);
const Deallocator NSDataDeallocatorVM = ^(void *bytes, NSUInteger length) { munmap(bytes, length); };  // vm_allocate is mmap here
const Deallocator NSDataDeallocatorUnmap = ^(void *bytes, NSUInteger length) { munmap(bytes, length); };
const Deallocator NSDataDeallocatorFree = ^(void *bytes, NSUInteger length) { free(bytes); };

BOOL __NSDataWriteToURL(__attribute__((ns_consumed)) NSData *data, __attribute__((ns_consumed)) NSURL *url, NSDataWritingOptions options, NSError **error) {
  return [data writeToURL:url options:options error:error];
}

#define SET(part) CFCharacterSetRef _CFURLComponentsGetURL##part##AllowedCharacterSet(void) { \
  static CFCharacterSetRef set; \
  static dispatch_once_t once; \
  dispatch_once(&once, ^{ set = CFBridgingRetain(NSCharacterSet.URL##part##AllowedCharacterSet); }); \
  return set; \
}
SET(User) SET(Password) SET(Host) SET(Path) SET(Query) SET(Fragment)
