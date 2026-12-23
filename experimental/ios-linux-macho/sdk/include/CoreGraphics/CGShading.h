#ifndef CGSHADING_H
#define CGSHADING_H
#include <CoreGraphics/CGColorSpace.h>
#include <CoreGraphics/CGFunction.h>
#include <CoreGraphics/CGGeometry.h>
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGShadingGetTypeID(void);
CG_EXTERN CGShadingRef CGShadingCreateAxial(CGColorSpaceRef space, CGPoint start, CGPoint end, CGFunctionRef function,
                                            bool extendStart, bool extendEnd);
CG_EXTERN CGShadingRef CGShadingCreateRadial(CGColorSpaceRef space, CGPoint start, CGFloat startRadius, CGPoint end,
                                             CGFloat endRadius, CGFunctionRef function, bool extendStart,
                                             bool extendEnd);
CG_EXTERN CGShadingRef CGShadingRetain(CGShadingRef shading);
CG_EXTERN void CGShadingRelease(CGShadingRef shading);
CG_END_AUDITED
#endif
