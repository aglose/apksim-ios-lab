#ifndef CGFONT_H
#define CGFONT_H
#include <CoreGraphics/CGDataProvider.h>
#include <CoreGraphics/CGGeometry.h>
typedef unsigned short CGFontIndex;
typedef CGFontIndex CGGlyph;
#define kCGFontIndexMax ((1 << 16) - 2)
#define kCGFontIndexInvalid ((1 << 16) - 1)
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CGFontGetTypeID(void);
CG_EXTERN CGFontRef CGFontCreateWithDataProvider(CGDataProviderRef provider);
CG_EXTERN CGFontRef CGFontCreateWithFontName(CFStringRef name);
CG_EXTERN CGFontRef CGFontRetain(CGFontRef font);
CG_EXTERN void CGFontRelease(CGFontRef font);
CG_EXTERN int CGFontGetUnitsPerEm(CGFontRef font);
CG_EXTERN int CGFontGetAscent(CGFontRef font);
CG_EXTERN int CGFontGetDescent(CGFontRef font);
CG_EXTERN int CGFontGetLeading(CGFontRef font);
CG_EXTERN int CGFontGetCapHeight(CGFontRef font);
CG_EXTERN int CGFontGetXHeight(CGFontRef font);
CG_EXTERN CFStringRef CGFontCopyPostScriptName(CGFontRef font);
CG_EXTERN CFStringRef CGFontCopyFullName(CGFontRef font);
CG_EXTERN CFArrayRef CGFontCopyTableTags(CGFontRef font);  // uint32_t values, not objects
CG_EXTERN CFDataRef CGFontCopyTableForTag(CGFontRef font, uint32_t tag);
CG_END_AUDITED
#endif
