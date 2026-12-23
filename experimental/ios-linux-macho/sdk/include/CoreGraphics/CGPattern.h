#ifndef CGPATTERN_H
#define CGPATTERN_H
#include <CoreGraphics/CGAffineTransform.h>
typedef enum CGPatternTiling : int32_t {
  kCGPatternTilingNoDistortion, kCGPatternTilingConstantSpacingMinimalDistortion, kCGPatternTilingConstantSpacing
} CGPatternTiling;
typedef void (*CGPatternDrawPatternCallback)(void *info, CGContextRef context);
typedef void (*CGPatternReleaseInfoCallback)(void *info);
typedef struct CGPatternCallbacks {
  unsigned int version;
  CGPatternDrawPatternCallback drawPattern;
  CGPatternReleaseInfoCallback releaseInfo;
} CGPatternCallbacks;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGPatternGetTypeID(void);
CG_EXTERN CGPatternRef CGPatternCreate(void *info, CGRect bounds, CGAffineTransform matrix, CGFloat xStep,
                                       CGFloat yStep, CGPatternTiling tiling, bool isColored,
                                       const CGPatternCallbacks *callbacks);
CG_EXTERN CGPatternRef CGPatternRetain(CGPatternRef pattern);
CG_EXTERN void CGPatternRelease(CGPatternRef pattern);
CG_END_AUDITED
#endif
