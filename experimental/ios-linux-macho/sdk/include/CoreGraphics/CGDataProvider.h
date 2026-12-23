#ifndef CGDATAPROVIDER_H
#define CGDATAPROVIDER_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGBase.h>
typedef void (*CGDataProviderReleaseDataCallback)(void *info, const void *data, size_t size);
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGDataProviderGetTypeID(void);
CG_EXTERN CGDataProviderRef CGDataProviderCreateWithData(void *info, const void *data, size_t size,
                                                         CGDataProviderReleaseDataCallback releaseData);
CG_EXTERN CGDataProviderRef CGDataProviderCreateWithCFData(CFDataRef data);
CG_EXTERN CGDataProviderRef CGDataProviderCreateWithURL(CFURLRef url);
CG_EXTERN CGDataProviderRef CGDataProviderCreateWithFilename(const char *filename);
CG_EXTERN CGDataProviderRef CGDataProviderRetain(CGDataProviderRef provider);
CG_EXTERN void CGDataProviderRelease(CGDataProviderRef provider);
CG_EXTERN CFDataRef CGDataProviderCopyData(CGDataProviderRef provider);
CG_END_AUDITED
#endif
