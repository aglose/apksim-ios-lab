#ifndef CGLAYER_H
#define CGLAYER_H
#include <CoreGraphics/CGContext.h>
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGLayerGetTypeID(void);
CG_EXTERN CGLayerRef CGLayerCreateWithContext(CGContextRef context, CGSize size, CFDictionaryRef auxiliaryInfo);
CG_EXTERN CGLayerRef CGLayerRetain(CGLayerRef layer);
CG_EXTERN void CGLayerRelease(CGLayerRef layer);
CG_EXTERN CGSize CGLayerGetSize(CGLayerRef layer);
CG_EXTERN CGContextRef CGLayerGetContext(CGLayerRef layer);
CG_EXTERN void CGContextDrawLayerInRect(CGContextRef context, CGRect rect, CGLayerRef layer);
CG_EXTERN void CGContextDrawLayerAtPoint(CGContextRef context, CGPoint point, CGLayerRef layer);
CG_END_AUDITED
#endif
