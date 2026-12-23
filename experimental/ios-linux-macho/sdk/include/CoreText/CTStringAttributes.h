#ifndef CTSTRINGATTRIBUTES_H
#define CTSTRINGATTRIBUTES_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
typedef enum CTUnderlineStyle : int32_t {
  kCTUnderlineStyleNone = 0,
  kCTUnderlineStyleSingle = 1,
  kCTUnderlineStyleThick = 2,
  kCTUnderlineStyleDouble = 9,
} CTUnderlineStyle;
CG_EXTERN const CFStringRef kCTFontAttributeName;
CG_EXTERN const CFStringRef kCTForegroundColorAttributeName;  // a CGColor
CG_EXTERN const CFStringRef kCTForegroundColorFromContextAttributeName;
CG_EXTERN const CFStringRef kCTBackgroundColorAttributeName;
CG_EXTERN const CFStringRef kCTKernAttributeName;
CG_EXTERN const CFStringRef kCTTrackingAttributeName;
CG_EXTERN const CFStringRef kCTLigatureAttributeName;
CG_EXTERN const CFStringRef kCTParagraphStyleAttributeName;
CG_EXTERN const CFStringRef kCTStrokeWidthAttributeName;
CG_EXTERN const CFStringRef kCTStrokeColorAttributeName;
CG_EXTERN const CFStringRef kCTUnderlineStyleAttributeName;
CG_EXTERN const CFStringRef kCTUnderlineColorAttributeName;
CG_EXTERN const CFStringRef kCTSuperscriptAttributeName;
CG_EXTERN const CFStringRef kCTBaselineOffsetAttributeName;
#endif
