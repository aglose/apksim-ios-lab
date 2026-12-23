#ifndef APX_OBJC_PROTOCOL_H
#define APX_OBJC_PROTOCOL_H
#ifdef __OBJC__
#include <Foundation/NSObject.h>
@interface Protocol : NSObject
- (BOOL)isEqual:(id)other;
@end
#else
#include <objc/runtime.h>  // has the type for C
#endif
#endif
