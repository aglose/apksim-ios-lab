#ifndef CTFRAME_H
#define CTFRAME_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
typedef const struct __CTFrame *CTFrameRef;
typedef enum CTFrameProgression : uint32_t {
  kCTFrameProgressionTopToBottom = 0,
  kCTFrameProgressionRightToLeft = 1,
  kCTFrameProgressionLeftToRight = 2,
} CTFrameProgression;
typedef enum CTFramePathFillRule : uint32_t {
  kCTFramePathFillEvenOdd = 0,
  kCTFramePathFillWindingNumber = 1,
} CTFramePathFillRule;
CG_EXTERN const CFStringRef kCTFrameProgressionAttributeName;
CG_EXTERN const CFStringRef kCTFramePathFillRuleAttributeName;
CG_EXTERN const CFStringRef kCTFramePathWidthAttributeName;
CG_EXTERN const CFStringRef kCTFrameClippingPathsAttributeName;
CG_EXTERN const CFStringRef kCTFramePathClippingPathAttributeName;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTFrameGetTypeID(void);
CG_EXTERN CFRange CTFrameGetStringRange(CTFrameRef frame);
CG_EXTERN CFRange CTFrameGetVisibleStringRange(CTFrameRef frame);
CG_EXTERN CGPathRef CTFrameGetPath(CTFrameRef frame);
CG_EXTERN CFDictionaryRef CTFrameGetFrameAttributes(CTFrameRef frame);
CG_EXTERN CFArrayRef CTFrameGetLines(CTFrameRef frame);
CG_EXTERN void CTFrameGetLineOrigins(CTFrameRef frame, CFRange range, CGPoint origins[]);
CG_EXTERN void CTFrameDraw(CTFrameRef frame, CGContextRef context);
CG_END_AUDITED
#endif
