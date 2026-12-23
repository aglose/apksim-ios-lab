#ifndef CGIMAGEDESTINATION_H
#define CGIMAGEDESTINATION_H
#include <CoreGraphics/CoreGraphics.h>
#include <ImageIO/CGImageSource.h>
CG_BEGIN_AUDITED
typedef struct CGImageDestination *CGImageDestinationRef;
CG_EXTERN const CFStringRef kCGImageDestinationLossyCompressionQuality;
CG_EXTERN const CFStringRef kCGImageDestinationBackgroundColor;
CG_EXTERN const CFStringRef kCGImageDestinationImageMaxPixelSize;
CG_EXTERN const CFStringRef kCGImageDestinationEmbedThumbnail;
CG_EXTERN CFTypeID CGImageDestinationGetTypeID(void);
CG_EXTERN CFArrayRef CGImageDestinationCopyTypeIdentifiers(void);
CG_EXTERN CGImageDestinationRef CGImageDestinationCreateWithData(CFMutableDataRef data, CFStringRef type, size_t count,
                                                                CFDictionaryRef options);
CG_EXTERN CGImageDestinationRef CGImageDestinationCreateWithURL(CFURLRef url, CFStringRef type, size_t count,
                                                               CFDictionaryRef options);
CG_EXTERN void CGImageDestinationSetProperties(CGImageDestinationRef idst, CFDictionaryRef properties);
CG_EXTERN void CGImageDestinationAddImage(CGImageDestinationRef idst, CGImageRef image, CFDictionaryRef properties);
CG_EXTERN void CGImageDestinationAddImageFromSource(CGImageDestinationRef idst, CGImageSourceRef isrc, size_t index,
                                                   CFDictionaryRef properties);
CG_EXTERN bool CGImageDestinationFinalize(CGImageDestinationRef idst);
CG_END_AUDITED
#endif
