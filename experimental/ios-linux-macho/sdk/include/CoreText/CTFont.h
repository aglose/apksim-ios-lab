#ifndef CTFONT_H
#define CTFONT_H
#include <CoreText/CTFontDescriptor.h>
typedef const struct __CTFont *CTFontRef;  // a UIFont
typedef enum CTFontOptions : CFOptionFlags {
  kCTFontOptionsDefault = 0,
  kCTFontOptionsPreventAutoActivation = 1 << 0,
  kCTFontOptionsPreferSystemFont = 1 << 2,
} CTFontOptions;
typedef enum CTFontUIFontType : uint32_t {
  kCTFontUIFontNone = (uint32_t)-1,
  kCTFontUIFontUser = 0,
  kCTFontUIFontUserFixedPitch = 1,
  kCTFontUIFontSystem = 2,
  kCTFontUIFontEmphasizedSystem = 3,
  kCTFontUIFontSmallSystem = 4,
  kCTFontUIFontSmallEmphasizedSystem = 5,
  kCTFontUIFontLabel = 10,
} CTFontUIFontType;
typedef enum CTFontOrientation : uint32_t {
  kCTFontOrientationDefault = 0,
  kCTFontOrientationHorizontal = 1,
  kCTFontOrientationVertical = 2,
} CTFontOrientation;
// Names for CTFontCopyName.
CG_EXTERN const CFStringRef kCTFontCopyrightNameKey;
CG_EXTERN const CFStringRef kCTFontFamilyNameKey;
CG_EXTERN const CFStringRef kCTFontSubFamilyNameKey;
CG_EXTERN const CFStringRef kCTFontStyleNameKey;
CG_EXTERN const CFStringRef kCTFontUniqueNameKey;
CG_EXTERN const CFStringRef kCTFontFullNameKey;
CG_EXTERN const CFStringRef kCTFontVersionNameKey;
CG_EXTERN const CFStringRef kCTFontPostScriptNameKey;
typedef enum CTFontTableOptions : uint32_t { kCTFontTableOptionNoOptions = 0 } CTFontTableOptions;
typedef FourCharCode CTFontTableTag;
enum {
  kCTFontTableCFF = 'CFF ',
  kCTFontTableCmap = 'cmap',
  kCTFontTableCOLR = 'COLR',
  kCTFontTableGlyf = 'glyf',
  kCTFontTableHead = 'head',
  kCTFontTableHhea = 'hhea',
  kCTFontTableHmtx = 'hmtx',
  kCTFontTableLoca = 'loca',
  kCTFontTableMaxp = 'maxp',
  kCTFontTableName = 'name',
  kCTFontTableOS2 = 'OS/2',
  kCTFontTablePost = 'post',
  kCTFontTableSbix = 'sbix',
  kCTFontTableSVG = 'SVG ',
};
CG_BEGIN_AUDITED
CG_EXTERN CFTypeID CTFontGetTypeID(void);
CG_EXTERN CTFontRef CTFontCreateWithName(CFStringRef name, CGFloat size, const CGAffineTransform *matrix);
CG_EXTERN CTFontRef CTFontCreateWithNameAndOptions(CFStringRef name, CGFloat size, const CGAffineTransform *matrix,
                                                   CTFontOptions options);
CG_EXTERN CTFontRef CTFontCreateWithFontDescriptor(CTFontDescriptorRef descriptor, CGFloat size,
                                                   const CGAffineTransform *matrix);
CG_EXTERN CTFontRef CTFontCreateUIFontForLanguage(CTFontUIFontType uiType, CGFloat size, CFStringRef language);
CG_EXTERN CTFontRef CTFontCreateCopyWithAttributes(CTFontRef font, CGFloat size, const CGAffineTransform *matrix,
                                                   CTFontDescriptorRef attributes);
CG_EXTERN CTFontRef CTFontCreateCopyWithSymbolicTraits(CTFontRef font, CGFloat size, const CGAffineTransform *matrix,
                                                       CTFontSymbolicTraits symTraitValue,
                                                       CTFontSymbolicTraits symTraitMask);
CG_EXTERN CTFontRef CTFontCreateForString(CTFontRef currentFont, CFStringRef string, CFRange range);
CG_EXTERN CTFontRef CTFontCreateWithGraphicsFont(CGFontRef graphicsFont, CGFloat size, const CGAffineTransform *matrix,
                                                 CTFontDescriptorRef attributes);
CG_EXTERN CGFontRef CTFontCopyGraphicsFont(CTFontRef font, CTFontDescriptorRef *attributes);
CG_EXTERN CTFontDescriptorRef CTFontCopyFontDescriptor(CTFontRef font);
CG_EXTERN CFTypeRef CTFontCopyAttribute(CTFontRef font, CFStringRef attribute);
CG_EXTERN CGFloat CTFontGetSize(CTFontRef font);
CG_EXTERN CGAffineTransform CTFontGetMatrix(CTFontRef font);
CG_EXTERN CTFontSymbolicTraits CTFontGetSymbolicTraits(CTFontRef font);
CG_EXTERN CFDictionaryRef CTFontCopyTraits(CTFontRef font);
CG_EXTERN CFStringRef CTFontCopyPostScriptName(CTFontRef font);
CG_EXTERN CFStringRef CTFontCopyFamilyName(CTFontRef font);
CG_EXTERN CFStringRef CTFontCopyFullName(CTFontRef font);
CG_EXTERN CFStringRef CTFontCopyDisplayName(CTFontRef font);
CG_EXTERN CFStringRef CTFontCopyName(CTFontRef font, CFStringRef nameKey);
CG_EXTERN CFStringRef CTFontCopyLocalizedName(CTFontRef font, CFStringRef nameKey, CFStringRef *actualLanguage);
CG_EXTERN CFCharacterSetRef CTFontCopyCharacterSet(CTFontRef font);
CG_EXTERN CFArrayRef CTFontCopyAvailableTables(CTFontRef font, CTFontTableOptions options);
CG_EXTERN CFDataRef CTFontCopyTable(CTFontRef font, CTFontTableTag table, CTFontTableOptions options);
CG_EXTERN CFIndex CTFontGetGlyphCount(CTFontRef font);
CG_EXTERN CGRect CTFontGetBoundingBox(CTFontRef font);
CG_EXTERN void CTFontGetVerticalTranslationsForGlyphs(CTFontRef font, const CGGlyph glyphs[], CGSize translations[],
                                                      CFIndex count);
CG_EXTERN CGFloat CTFontGetAscent(CTFontRef font);
CG_EXTERN CGFloat CTFontGetDescent(CTFontRef font);
CG_EXTERN CGFloat CTFontGetLeading(CTFontRef font);
CG_EXTERN CGFloat CTFontGetCapHeight(CTFontRef font);
CG_EXTERN CGFloat CTFontGetXHeight(CTFontRef font);
CG_EXTERN CGFloat CTFontGetUnderlinePosition(CTFontRef font);
CG_EXTERN CGFloat CTFontGetUnderlineThickness(CTFontRef font);
CG_EXTERN CGFloat CTFontGetSlantAngle(CTFontRef font);
CG_EXTERN unsigned CTFontGetUnitsPerEm(CTFontRef font);
// Glyphs here are UTF-16 units: they come from CTFontGetGlyphsForCharacters and mean something only to these functions.
CG_EXTERN bool CTFontGetGlyphsForCharacters(CTFontRef font, const UniChar characters[], CGGlyph glyphs[],
                                            CFIndex count);
CG_EXTERN double CTFontGetAdvancesForGlyphs(CTFontRef font, CTFontOrientation orientation, const CGGlyph glyphs[],
                                            CGSize advances[], CFIndex count);
CG_EXTERN CGRect CTFontGetBoundingRectsForGlyphs(CTFontRef font, CTFontOrientation orientation, const CGGlyph glyphs[],
                                                 CGRect boundingRects[], CFIndex count);
CG_EXTERN CGPathRef CTFontCreatePathForGlyph(CTFontRef font, CGGlyph glyph, const CGAffineTransform *matrix);
CG_EXTERN void CTFontDrawGlyphs(CTFontRef font, const CGGlyph glyphs[], const CGPoint positions[], size_t count,
                                CGContextRef context);
CG_END_AUDITED
#endif
