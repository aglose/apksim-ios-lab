#ifndef CGDATACONSUMER_H
#define CGDATACONSUMER_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGBase.h>
typedef size_t (*CGDataConsumerPutBytesCallback)(void *info, const void *buffer, size_t count);
typedef void (*CGDataConsumerReleaseInfoCallback)(void *info);
typedef struct CGDataConsumerCallbacks {
  CGDataConsumerPutBytesCallback putBytes;
  CGDataConsumerReleaseInfoCallback releaseConsumer;
} CGDataConsumerCallbacks;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGDataConsumerGetTypeID(void);
CG_EXTERN CGDataConsumerRef CGDataConsumerCreate(void *info, const CGDataConsumerCallbacks *cbks);
CG_EXTERN CGDataConsumerRef CGDataConsumerCreateWithCFData(CFMutableDataRef data);
CG_EXTERN CGDataConsumerRef CGDataConsumerCreateWithURL(CFURLRef url);
CG_EXTERN CGDataConsumerRef CGDataConsumerRetain(CGDataConsumerRef consumer);
CG_EXTERN void CGDataConsumerRelease(CGDataConsumerRef consumer);
CG_END_AUDITED
#endif
