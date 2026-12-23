#ifndef CTRUN_H
#define CTRUN_H
#include <CoreText/CTFont.h>
typedef const struct __CTRun *CTRunRef;
typedef enum CTRunStatus : uint32_t {
  kCTRunStatusNoStatus = 0,
  kCTRunStatusRightToLeft = 1 << 0,
  kCTRunStatusNonMonotonic = 1 << 1,
  kCTRunStatusHasNonIdentityMatrix = 1 << 2,
} CTRunStatus;
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTRunGetTypeID(void);
CG_EXTERN CFIndex CTRunGetGlyphCount(CTRunRef run);
CG_EXTERN CFDictionaryRef CTRunGetAttributes(CTRunRef run);
CG_EXTERN CTRunStatus CTRunGetStatus(CTRunRef run);
CG_EXTERN CFRange CTRunGetStringRange(CTRunRef run);
CG_EXTERN void CTRunGetGlyphs(CTRunRef run, CFRange range, CGGlyph buffer[]);
CG_EXTERN void CTRunGetPositions(CTRunRef run, CFRange range, CGPoint buffer[]);
CG_EXTERN void CTRunGetAdvances(CTRunRef run, CFRange range, CGSize buffer[]);
CG_EXTERN void CTRunGetStringIndices(CTRunRef run, CFRange range, CFIndex buffer[]);
CG_EXTERN double CTRunGetTypographicBounds(CTRunRef run, CFRange range, CGFloat *ascent, CGFloat *descent,
                                           CGFloat *leading);
CG_EXTERN CGRect CTRunGetImageBounds(CTRunRef run, CGContextRef context, CFRange range);
CG_EXTERN CGAffineTransform CTRunGetTextMatrix(CTRunRef run);
CG_EXTERN void CTRunDraw(CTRunRef run, CGContextRef context, CFRange range);
CG_END_AUDITED
#endif
