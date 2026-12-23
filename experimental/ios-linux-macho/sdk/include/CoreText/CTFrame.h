#ifndef CTFRAME_H
#define CTFRAME_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CoreGraphics.h>
typedef const struct __CTFrame *CTFrameRef;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTFrameGetTypeID(void);
CG_EXTERN CFRange CTFrameGetStringRange(CTFrameRef frame);
CG_EXTERN CFRange CTFrameGetVisibleStringRange(CTFrameRef frame);
CG_EXTERN CGPathRef CTFrameGetPath(CTFrameRef frame);
CG_EXTERN CFArrayRef CTFrameGetLines(CTFrameRef frame);
CG_EXTERN void CTFrameGetLineOrigins(CTFrameRef frame, CFRange range, CGPoint origins[]);
CG_EXTERN void CTFrameDraw(CTFrameRef frame, CGContextRef context);
CG_END_AUDITED
#endif
