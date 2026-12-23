#ifndef APX_NSAUTORELEASEPOOL_H
#define APX_NSAUTORELEASEPOOL_H
#include <Foundation/NSObject.h>
NS_AUTOMATED_REFCOUNT_UNAVAILABLE
@interface NSAutoreleasePool : NSObject {
  void *_token;
}
+ (void)addObject:(id _Nonnull)anObject;
- (void)addObject:(id _Nonnull)anObject;
- (void)drain;
@end
#endif
