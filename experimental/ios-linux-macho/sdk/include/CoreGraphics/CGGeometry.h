#ifndef CGGEOMETRY_H
#define CGGEOMETRY_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreGraphics/CGBase.h>
typedef struct CG_BOXABLE CGPoint { CGFloat x, y; } CGPoint;
typedef struct CG_BOXABLE CGSize { CGFloat width, height; } CGSize;
typedef struct CG_BOXABLE CGVector { CGFloat dx, dy; } CGVector;
typedef struct CG_BOXABLE CGRect { CGPoint origin; CGSize size; } CGRect;
typedef struct CG_BOXABLE CGAffineTransform { CGFloat a, b, c, d, tx, ty; } CGAffineTransform;
typedef enum CGRectEdge : uint32_t { CGRectMinXEdge, CGRectMinYEdge, CGRectMaxXEdge, CGRectMaxYEdge } CGRectEdge;
#define CGVECTOR_DEFINED 1
CG_EXTERN const CGPoint CGPointZero;
CG_EXTERN const CGSize CGSizeZero;
CG_EXTERN const CGRect CGRectZero, CGRectNull, CGRectInfinite;
CG_INLINE CGPoint CGPointMake(CGFloat x, CGFloat y) { CGPoint p = {x, y}; return p; }
CG_INLINE CGSize CGSizeMake(CGFloat w, CGFloat h) { CGSize s = {w, h}; return s; }
CG_INLINE CGVector CGVectorMake(CGFloat dx, CGFloat dy) { CGVector v = {dx, dy}; return v; }
CG_INLINE CGRect CGRectMake(CGFloat x, CGFloat y, CGFloat w, CGFloat h) { CGRect r = {{x, y}, {w, h}}; return r; }
CG_INLINE bool CGPointEqualToPoint(CGPoint a, CGPoint b) { return a.x == b.x && a.y == b.y; }
CG_INLINE bool CGSizeEqualToSize(CGSize a, CGSize b) { return a.width == b.width && a.height == b.height; }
CG_EXTERN CGFloat CGRectGetMinX(CGRect), CGRectGetMidX(CGRect), CGRectGetMaxX(CGRect);
CG_EXTERN CGFloat CGRectGetMinY(CGRect), CGRectGetMidY(CGRect), CGRectGetMaxY(CGRect);
CG_EXTERN CGFloat CGRectGetWidth(CGRect), CGRectGetHeight(CGRect);
CG_EXTERN bool CGRectEqualToRect(CGRect, CGRect), CGRectIsEmpty(CGRect), CGRectIsNull(CGRect), CGRectIsInfinite(CGRect);
CG_EXTERN bool CGRectContainsPoint(CGRect, CGPoint), CGRectContainsRect(CGRect, CGRect),
    CGRectIntersectsRect(CGRect, CGRect);
CG_EXTERN CGRect CGRectStandardize(CGRect), CGRectIntegral(CGRect);
CG_EXTERN CGRect CGRectInset(CGRect, CGFloat dx, CGFloat dy), CGRectOffset(CGRect, CGFloat dx, CGFloat dy);
CG_EXTERN CGRect CGRectUnion(CGRect, CGRect), CGRectIntersection(CGRect, CGRect);
CG_EXTERN void CGRectDivide(CGRect, CGRect *slice, CGRect *remainder, CGFloat amount, CGRectEdge);
CG_EXTERN CFDictionaryRef CGPointCreateDictionaryRepresentation(CGPoint) CF_RETURNS_RETAINED;
CG_EXTERN CFDictionaryRef CGSizeCreateDictionaryRepresentation(CGSize) CF_RETURNS_RETAINED;
CG_EXTERN CFDictionaryRef CGRectCreateDictionaryRepresentation(CGRect) CF_RETURNS_RETAINED;
CG_EXTERN bool CGPointMakeWithDictionaryRepresentation(CFDictionaryRef, CGPoint *);
CG_EXTERN bool CGSizeMakeWithDictionaryRepresentation(CFDictionaryRef, CGSize *);
CG_EXTERN bool CGRectMakeWithDictionaryRepresentation(CFDictionaryRef, CGRect *);
#endif
