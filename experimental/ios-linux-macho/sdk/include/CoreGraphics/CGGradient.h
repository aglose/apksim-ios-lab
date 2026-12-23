#ifndef CGGRADIENT_H
#define CGGRADIENT_H
#include <CoreGraphics/CGColor.h>
typedef enum CGGradientDrawingOptions : uint32_t {
  kCGGradientDrawsBeforeStartLocation = 1 << 0, kCGGradientDrawsAfterEndLocation = 1 << 1
} CGGradientDrawingOptions;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGGradientGetTypeID(void);
CG_EXTERN CGGradientRef CGGradientCreateWithColorComponents(CGColorSpaceRef space, const CGFloat *components,
                                                            const CGFloat *locations, size_t count);
CG_EXTERN CGGradientRef CGGradientCreateWithColors(CGColorSpaceRef space, CFArrayRef colors, const CGFloat *locations);
CG_EXTERN CGGradientRef CGGradientRetain(CGGradientRef gradient);
CG_EXTERN void CGGradientRelease(CGGradientRef gradient);
CG_END_AUDITED
#endif
