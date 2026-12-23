#ifndef CGCOLORSPACE_H
#define CGCOLORSPACE_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGBase.h>
typedef enum CGColorSpaceModel : int32_t {
  kCGColorSpaceModelUnknown = -1, kCGColorSpaceModelMonochrome, kCGColorSpaceModelRGB, kCGColorSpaceModelCMYK,
  kCGColorSpaceModelLab, kCGColorSpaceModelDeviceN, kCGColorSpaceModelIndexed, kCGColorSpaceModelPattern
} CGColorSpaceModel;
typedef enum CGColorRenderingIntent : int32_t {
  kCGRenderingIntentDefault, kCGRenderingIntentAbsoluteColorimetric, kCGRenderingIntentRelativeColorimetric,
  kCGRenderingIntentPerceptual, kCGRenderingIntentSaturation
} CGColorRenderingIntent;
CG_BEGIN_AUDITED
CG_EXTERN const CFStringRef kCGColorSpaceSRGB, kCGColorSpaceDisplayP3, kCGColorSpaceGenericGray,
    kCGColorSpaceGenericRGB;
CG_EXTERN const CFStringRef kCGColorSpaceGenericCMYK, kCGColorSpaceGenericRGBLinear, kCGColorSpaceGenericGrayGamma2_2;
CG_EXTERN const CFStringRef kCGColorSpaceExtendedSRGB, kCGColorSpaceLinearSRGB, kCGColorSpaceExtendedLinearSRGB;
CG_EXTERN const CFStringRef kCGColorSpaceExtendedGray, kCGColorSpaceLinearGray, kCGColorSpaceAdobeRGB1998;
CG_EXTERN CFTypeID CGColorSpaceGetTypeID(void);
CG_EXTERN CGColorSpaceRef CGColorSpaceCreateDeviceRGB(void);
CG_EXTERN CGColorSpaceRef CGColorSpaceCreateDeviceGray(void);
CG_EXTERN CGColorSpaceRef CGColorSpaceCreateDeviceCMYK(void);
CG_EXTERN CGColorSpaceRef CGColorSpaceCreateWithName(CFStringRef name);
CG_EXTERN CGColorSpaceRef CGColorSpaceCreatePattern(CGColorSpaceRef baseSpace);
CG_EXTERN CGColorSpaceRef CGColorSpaceRetain(CGColorSpaceRef space);
CG_EXTERN void CGColorSpaceRelease(CGColorSpaceRef space);
CG_EXTERN CFStringRef CGColorSpaceGetName(CGColorSpaceRef space);
CG_EXTERN CFStringRef CGColorSpaceCopyName(CGColorSpaceRef space);
CG_EXTERN size_t CGColorSpaceGetNumberOfComponents(CGColorSpaceRef space);
CG_EXTERN CGColorSpaceModel CGColorSpaceGetModel(CGColorSpaceRef space);
CG_EXTERN CGColorSpaceRef CGColorSpaceGetBaseColorSpace(CGColorSpaceRef space);
CG_EXTERN bool CGColorSpaceIsWideGamutRGB(CGColorSpaceRef space);
CG_EXTERN bool CGColorSpaceSupportsOutput(CGColorSpaceRef space);
CG_EXTERN bool CGColorSpaceUsesITUR_2100TF(CGColorSpaceRef space);  // PQ or HLG: none of the spaces above
CG_EXTERN bool CGColorSpaceUsesExtendedRange(CGColorSpaceRef space);
CG_EXTERN bool CGColorSpaceIsHDR(CGColorSpaceRef space);
CG_END_AUDITED
#endif
