#ifndef CGFUNCTION_H
#define CGFUNCTION_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGBase.h>
typedef void (*CGFunctionEvaluateCallback)(void *info, const CGFloat *in, CGFloat *out);
typedef void (*CGFunctionReleaseInfoCallback)(void *info);
typedef struct CGFunctionCallbacks {
  unsigned int version;
  CGFunctionEvaluateCallback evaluate;
  CGFunctionReleaseInfoCallback releaseInfo;
} CGFunctionCallbacks;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGFunctionGetTypeID(void);
CG_EXTERN CGFunctionRef CGFunctionCreate(void *info, size_t domainDimension, const CGFloat *domain,
                                         size_t rangeDimension, const CGFloat *range,
                                         const CGFunctionCallbacks *callbacks);
CG_EXTERN CGFunctionRef CGFunctionRetain(CGFunctionRef function);
CG_EXTERN void CGFunctionRelease(CGFunctionRef function);
CG_END_AUDITED
#endif
