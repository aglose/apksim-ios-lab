#ifndef CTRUNDELEGATE_H
#define CTRUNDELEGATE_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
typedef const struct __CTRunDelegate *CTRunDelegateRef;
typedef void (*CTRunDelegateDeallocateCallback)(void *refCon);
typedef CGFloat (*CTRunDelegateGetAscentCallback)(void *refCon);
typedef CGFloat (*CTRunDelegateGetDescentCallback)(void *refCon);
typedef CGFloat (*CTRunDelegateGetWidthCallback)(void *refCon);
typedef struct {
  CFIndex version;
  CTRunDelegateDeallocateCallback dealloc;
  CTRunDelegateGetAscentCallback getAscent;
  CTRunDelegateGetDescentCallback getDescent;
  CTRunDelegateGetWidthCallback getWidth;
} CTRunDelegateCallbacks;
enum { kCTRunDelegateVersion1 = 1, kCTRunDelegateCurrentVersion = kCTRunDelegateVersion1 };
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTRunDelegateGetTypeID(void);
CG_EXTERN CTRunDelegateRef CTRunDelegateCreate(const CTRunDelegateCallbacks *callbacks, void *refCon);
CG_EXTERN void *CTRunDelegateGetRefCon(CTRunDelegateRef runDelegate);
CG_END_AUDITED
#endif
