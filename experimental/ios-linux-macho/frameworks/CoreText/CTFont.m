// CTFont is UIFont and CTFontDescriptor is UIFontDescriptor, as on iOS, where they are bridged.
#import <CoreText/CoreText.h>
#import <UIKit/NSAttributedString.h>
#import <UIKit/NSParagraphStyle.h>
#import "CoreGraphics/CGPrivate.h"
#import "UIKit/gfx/UIFont_Private.h"
#include <math.h>
#include <stdlib.h>
#include <string.h>

#define KEY(name, value) const CFStringRef name = CFSTR(value)
KEY(kCTFontURLAttribute, "NSCTFontFileURLAttribute");
KEY(kCTFontNameAttribute, "NSFontNameAttribute");
KEY(kCTFontDisplayNameAttribute, "NSFontVisibleNameAttribute");
KEY(kCTFontFamilyNameAttribute, "NSFontFamilyAttribute");
KEY(kCTFontStyleNameAttribute, "NSFontFaceAttribute");
KEY(kCTFontTraitsAttribute, "NSCTFontTraitsAttribute");
KEY(kCTFontSizeAttribute, "NSFontSizeAttribute");
KEY(kCTFontMatrixAttribute, "NSFontMatrixAttribute");
KEY(kCTFontFeatureSettingsAttribute, "NSCTFontFeatureSettingsAttribute");
KEY(kCTFontCascadeListAttribute, "NSCTFontCascadeListAttribute");
KEY(kCTFontSymbolicTrait, "NSCTFontSymbolicTrait");
KEY(kCTFontWeightTrait, "NSCTFontWeightTrait");
KEY(kCTFontWidthTrait, "NSCTFontProportionTrait");
KEY(kCTFontSlantTrait, "NSCTFontSlantTrait");
KEY(kCTFontManagerErrorDomain, "com.apple.CoreText.CTFontManagerErrorDomain");
KEY(kCTFontAttributeName, "NSFont");
KEY(kCTForegroundColorAttributeName, "CTForegroundColor");
KEY(kCTForegroundColorFromContextAttributeName, "CTForegroundColorFromContext");
KEY(kCTBackgroundColorAttributeName, "NSBackgroundColor");
KEY(kCTKernAttributeName, "NSKern");
KEY(kCTTrackingAttributeName, "CTTracking");
KEY(kCTLigatureAttributeName, "NSLigature");
KEY(kCTParagraphStyleAttributeName, "NSParagraphStyle");
KEY(kCTStrokeWidthAttributeName, "NSStrokeWidth");
KEY(kCTStrokeColorAttributeName, "NSStrokeColor");
KEY(kCTUnderlineStyleAttributeName, "NSUnderline");
KEY(kCTUnderlineColorAttributeName, "NSUnderlineColor");
KEY(kCTSuperscriptAttributeName, "NSSuperScript");
KEY(kCTBaselineOffsetAttributeName, "NSBaselineOffset");

static UIFont *font(CTFontRef f) { return (__bridge UIFont *)f; }
static UIFontDescriptor *descriptor(CTFontDescriptorRef d) { return (__bridge UIFontDescriptor *)d; }
#define GIVE(type, object) ((__bridge_retained type)(object))

// ---- Descriptors ----

CFTypeID CTFontDescriptorGetTypeID(void) { return (CFTypeID)(__bridge void *)[UIFontDescriptor class]; }
CTFontDescriptorRef CTFontDescriptorCreateWithNameAndSize(CFStringRef name, CGFloat size) {
  return GIVE(CTFontDescriptorRef, [UIFontDescriptor fontDescriptorWithName:(__bridge NSString *)name size:size]);
}
CTFontDescriptorRef CTFontDescriptorCreateWithAttributes(CFDictionaryRef attributes) {
  return GIVE(CTFontDescriptorRef,
              [UIFontDescriptor fontDescriptorWithFontAttributes:(__bridge NSDictionary *)attributes]);
}
CTFontDescriptorRef CTFontDescriptorCreateCopyWithAttributes(CTFontDescriptorRef d, CFDictionaryRef attributes) {
  return d ? GIVE(CTFontDescriptorRef,
                  [descriptor(d) fontDescriptorByAddingAttributes:(__bridge NSDictionary *)attributes])
           : NULL;
}
CFTypeRef CTFontDescriptorCopyAttribute(CTFontDescriptorRef d, CFStringRef key) {
  return d ? GIVE(CFTypeRef, [descriptor(d) objectForKey:(__bridge NSString *)key]) : NULL;
}
CFDictionaryRef CTFontDescriptorCopyAttributes(CTFontDescriptorRef d) {
  return d ? GIVE(CFDictionaryRef, descriptor(d).fontAttributes) : NULL;
}

// ---- Fonts ----

CFTypeID CTFontGetTypeID(void) { return (CFTypeID)(__bridge void *)[UIFont class]; }
static CTFontRef give(UIFont *f, const CGAffineTransform *m) CF_RETURNS_RETAINED {
  if (m && !CGAffineTransformIsIdentity(*m)) apx_gap("CTFontCreate: the font's matrix");
  return GIVE(CTFontRef, f);
}
CTFontRef CTFontCreateWithName(CFStringRef name, CGFloat size, const CGAffineTransform *m) {
  if (size == 0) size = 12;
  UIFont *f = [UIFont fontWithName:(__bridge NSString *)name size:size];
  return give(f ?: [UIFont fontWithName:@"Helvetica" size:size], m);  // never NULL, as on iOS
}
CTFontRef CTFontCreateWithNameAndOptions(CFStringRef name, CGFloat size, const CGAffineTransform *m,
                                         CTFontOptions options) {
  return CTFontCreateWithName(name, size, m);
}
CTFontRef CTFontCreateWithFontDescriptor(CTFontDescriptorRef d, CGFloat size, const CGAffineTransform *m) {
  return give([UIFont fontWithDescriptor:descriptor(d) size:size], m);
}
CTFontRef CTFontCreateUIFontForLanguage(CTFontUIFontType type, CGFloat size, CFStringRef language) {
  bool bold = type == kCTFontUIFontEmphasizedSystem || type == kCTFontUIFontSmallEmphasizedSystem;
  if (size <= 0) size = type == kCTFontUIFontSmallSystem || type == kCTFontUIFontSmallEmphasizedSystem ? 11 : 13;
  if (type == kCTFontUIFontUserFixedPitch)
    return GIVE(CTFontRef, [UIFont monospacedSystemFontOfSize:size weight:UIFontWeightRegular]);
  return GIVE(CTFontRef, bold ? [UIFont boldSystemFontOfSize:size] : [UIFont systemFontOfSize:size]);
}
CTFontRef CTFontCreateCopyWithAttributes(CTFontRef f, CGFloat size, const CGAffineTransform *m, CTFontDescriptorRef d) {
  if (!f) return NULL;
  UIFontDescriptor *all = font(f).fontDescriptor;
  if (d) all = [all fontDescriptorByAddingAttributes:descriptor(d).fontAttributes];
  return give([UIFont fontWithDescriptor:all size:size > 0 ? size : font(f).pointSize], m);
}
CTFontRef CTFontCreateCopyWithSymbolicTraits(CTFontRef f, CGFloat size, const CGAffineTransform *m,
                                             CTFontSymbolicTraits value, CTFontSymbolicTraits mask) {
  if (!f) return NULL;
  UIFontDescriptor *d = font(f).fontDescriptor;
  d = [d fontDescriptorWithSymbolicTraits:(d.symbolicTraits & ~mask) | (value & mask)];
  return d ? give([UIFont fontWithDescriptor:d size:size > 0 ? size : font(f).pointSize], m) : NULL;
}
CTFontRef CTFontCreateForString(CTFontRef f, CFStringRef string, CFRange range) {
  return f ? CFRetain(f) : NULL;
}  // glyphs of other fonts are found when drawing
CTFontRef CTFontCreateWithGraphicsFont(CGFontRef g, CGFloat size, const CGAffineTransform *m, CTFontDescriptorRef d) {
  NSString *name = CFBridgingRelease(CGFontCopyPostScriptName(g));
  return name ? CTFontCreateWithName((__bridge CFStringRef)name, size, m) : NULL;
}
CGFontRef CTFontCopyGraphicsFont(CTFontRef f, CTFontDescriptorRef *d) {
  if (d) *d = f ? CTFontCopyFontDescriptor(f) : NULL;
  return f ? CGFontCreateWithFontName((__bridge CFStringRef)font(f).fontName) : NULL;
}
CTFontDescriptorRef CTFontCopyFontDescriptor(CTFontRef f) {
  return f ? GIVE(CTFontDescriptorRef, font(f).fontDescriptor) : NULL;
}
CFTypeRef CTFontCopyAttribute(CTFontRef f, CFStringRef key) {
  return f ? GIVE(CFTypeRef, [font(f).fontDescriptor objectForKey:(__bridge NSString *)key]) : NULL;
}
CGFloat CTFontGetSize(CTFontRef f) { return font(f).pointSize; }
CGAffineTransform CTFontGetMatrix(CTFontRef f) { return CGAffineTransformIdentity; }
CTFontSymbolicTraits CTFontGetSymbolicTraits(CTFontRef f) {
  return (CTFontSymbolicTraits)font(f).fontDescriptor.symbolicTraits;
}
CFDictionaryRef CTFontCopyTraits(CTFontRef f) { return CTFontCopyAttribute(f, kCTFontTraitsAttribute); }
CFStringRef CTFontCopyPostScriptName(CTFontRef f) { return f ? GIVE(CFStringRef, font(f).fontName) : NULL; }
CFStringRef CTFontCopyFamilyName(CTFontRef f) { return f ? GIVE(CFStringRef, font(f).familyName) : NULL; }
CFStringRef CTFontCopyFullName(CTFontRef f) { return CTFontCopyAttribute(f, kCTFontDisplayNameAttribute); }
CFStringRef CTFontCopyDisplayName(CTFontRef f) { return CTFontCopyFullName(f); }
CGFloat CTFontGetAscent(CTFontRef f) { return font(f).ascender; }
CGFloat CTFontGetDescent(CTFontRef f) { return -font(f).descender; }
CGFloat CTFontGetLeading(CTFontRef f) { return font(f).leading; }
CGFloat CTFontGetCapHeight(CTFontRef f) { return font(f).capHeight; }
CGFloat CTFontGetXHeight(CTFontRef f) { return font(f).xHeight; }
CGFloat CTFontGetUnderlinePosition(CTFontRef f) { return font(f).pointSize * -0.12; }
CGFloat CTFontGetUnderlineThickness(CTFontRef f) { return font(f).pointSize * 0.05; }
CGFloat CTFontGetSlantAngle(CTFontRef f) { return CTFontGetSymbolicTraits(f) & kCTFontTraitItalic ? -9.4 : 0; }
unsigned CTFontGetUnitsPerEm(CTFontRef f) { return f ? 2048 : 0; }

// ---- Glyphs ----

bool CTFontGetGlyphsForCharacters(CTFontRef f, const UniChar text[], CGGlyph glyphs[], CFIndex n) {
  memcpy(glyphs, text, n * sizeof *glyphs);
  return true;
}
double CTFontGetAdvancesForGlyphs(CTFontRef f, CTFontOrientation o, const CGGlyph glyphs[], CGSize advances[],
                                  CFIndex n) {
  if (!f || n <= 0) return 0;
  double *each = malloc(n * sizeof *each),
         width = apx_text_width(font(f)._apxFace->font, font(f).pointSize, glyphs, n, each);
  for (CFIndex i = 0; advances && i < n; i++) advances[i] = CGSizeMake(each[i], 0);
  free(each);
  return width;
}
void apx_text_path(void *cr, ApxFont *font, double size, const uint16_t *text, size_t n, double x, double baseline);
CGPathRef CTFontCreatePathForGlyph(CTFontRef f, CGGlyph glyph, const CGAffineTransform *m) {
  if (!f) return NULL;
  cairo_surface_t *s = cairo_image_surface_create(CAIRO_FORMAT_A8, 1, 1);
  cairo_t *cr = cairo_create(s);
  CGAffineTransform up = CGAffineTransformMakeScale(1, -1);  // glyphs have y up
  if (m) up = CGAffineTransformConcat(up, *m);
  apx_text_path(cr, font(f)._apxFace->font, font(f).pointSize, &glyph, 1, 0, 0);
  cairo_path_t *all = cairo_copy_path(cr);
  CGMutablePathRef p = CGPathCreateMutable();
  for (int i = 0; i < all->num_data; i += all->data[i].header.length) {
    const cairo_path_data_t *d = &all->data[i];
    if (d->header.type == 0) CGPathMoveToPoint(p, &up, d[1].point.x, d[1].point.y);
    else if (d->header.type == 1) CGPathAddLineToPoint(p, &up, d[1].point.x, d[1].point.y);
    else if (d->header.type == 2)
      CGPathAddCurveToPoint(p, &up, d[1].point.x, d[1].point.y, d[2].point.x, d[2].point.y, d[3].point.x, d[3].point.y);
    else CGPathCloseSubpath(p);
  }
  cairo_path_destroy(all);
  cairo_destroy(cr);
  cairo_surface_destroy(s);
  if (CGPathIsEmpty(p)) {  // a space has none
    CGPathRelease(p);
    return NULL;
  }
  return p;
}
CGRect CTFontGetBoundingRectsForGlyphs(CTFontRef f, CTFontOrientation o, const CGGlyph glyphs[], CGRect rects[],
                                       CFIndex n) {
  CGRect all = CGRectNull;
  for (CFIndex i = 0; i < n; i++) {
    CGPathRef p = CTFontCreatePathForGlyph(f, glyphs[i], NULL);
    CGRect r = p ? CGPathGetPathBoundingBox(p) : CGRectZero;
    CGPathRelease(p);
    if (rects) rects[i] = r;
    if (!CGRectIsEmpty(r)) all = CGRectUnion(all, r);
  }
  return CGRectIsNull(all) ? CGRectZero : all;
}
void CTFontDrawGlyphs(CTFontRef f, const CGGlyph glyphs[], const CGPoint at[], size_t n, CGContextRef c) {
  if (!f || !c) return;
  CGPoint keep = CGContextGetTextPosition(c);
  for (size_t i = 0; i < n; i++) {
    CGPoint p = CGPointApplyAffineTransform(at[i], CGContextGetTextMatrix(c));
    CGContextSaveGState(c);
    CGAffineTransform m = CGContextGetTextMatrix(c);
    CGContextSetTextPosition(c, p.x, p.y);
    ApxCGContextShowText(c, font(f)._apxFace->font, font(f).pointSize, &glyphs[i], 1);
    CGContextSetTextMatrix(c, m);
    CGContextRestoreGState(c);
  }
  CGContextSetTextPosition(c, keep.x, keep.y);
}

// ---- Fonts of files ----

static bool fail(CFErrorRef *error, CTFontManagerError code) {
  if (error)
    *error = GIVE(CFErrorRef, [NSError errorWithDomain:(__bridge NSString *)kCTFontManagerErrorDomain
                                                  code:code
                                              userInfo:nil]);
  return false;
}
CFArrayRef CTFontManagerCopyAvailableFontFamilyNames(void) { return GIVE(CFArrayRef, [UIFont familyNames]); }
CFArrayRef CTFontManagerCopyAvailablePostScriptNames(void) {
  NSMutableArray *all = [NSMutableArray array];
  for (NSString *family in [UIFont familyNames]) [all addObjectsFromArray:[UIFont fontNamesForFamilyName:family]];
  return GIVE(CFArrayRef, all);
}
CFArrayRef CTFontManagerCreateFontDescriptorsFromURL(CFURLRef url) {
  NSMutableArray *all = [NSMutableArray array];
  for (ApxFontFace *f in [ApxFontFace registerFile:[(__bridge NSURL *)url path]])
    [all addObject:[UIFont _apxFontWithFace:f size:12].fontDescriptor];
  return all.count ? GIVE(CFArrayRef, all) : NULL;
}
CTFontDescriptorRef CTFontManagerCreateFontDescriptorFromData(CFDataRef data) {
  CGDataProviderRef p = CGDataProviderCreateWithCFData(data);
  CGFontRef f = p ? CGFontCreateWithDataProvider(p) : NULL;
  CGDataProviderRelease(p);
  CTFontDescriptorRef d = f ? CTFontDescriptorCreateWithNameAndSize(
                                  (__bridge CFStringRef)(NSString *)CFBridgingRelease(CGFontCopyPostScriptName(f)), 0)
                            : NULL;
  CGFontRelease(f);
  return d;
}
bool CTFontManagerRegisterFontsForURL(CFURLRef url, CTFontManagerScope scope, CFErrorRef *error) {
  NSString *path = [(__bridge NSURL *)url path];
  if (![[NSFileManager defaultManager] fileExistsAtPath:path]) return fail(error, kCTFontManagerErrorFileNotFound);
  static NSMutableSet *done;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ done = [NSMutableSet set]; });
  @synchronized(done) {
    if ([done containsObject:path]) return fail(error, kCTFontManagerErrorAlreadyRegistered);
    if (![ApxFontFace registerFile:path].count) return fail(error, kCTFontManagerErrorUnrecognizedFormat);
    [done addObject:path];
  }
  return true;
}
bool CTFontManagerUnregisterFontsForURL(CFURLRef url, CTFontManagerScope scope, CFErrorRef *error) {
  return true;
}  // the font stays: nothing asks for it any more
bool CTFontManagerRegisterGraphicsFont(CGFontRef f, CFErrorRef *error) {
  return f ? true : fail(error, kCTFontManagerErrorUnrecognizedFormat);
}
bool CTFontManagerUnregisterGraphicsFont(CGFontRef f, CFErrorRef *error) { return true; }

// ---- Paragraph styles: NSParagraphStyle ----

CFTypeID CTParagraphStyleGetTypeID(void) { return (CFTypeID)(__bridge void *)[NSParagraphStyle class]; }
#define NUMBERS(X)                                                                                                  \
  X(FirstLineHeadIndent, firstLineHeadIndent)                                                                       \
  X(HeadIndent, headIndent) X(TailIndent, tailIndent) X(DefaultTabInterval, defaultTabInterval)                     \
      X(LineHeightMultiple, lineHeightMultiple) X(MaximumLineHeight, maximumLineHeight)                             \
          X(MinimumLineHeight, minimumLineHeight) X(LineSpacing, lineSpacing) X(ParagraphSpacing, paragraphSpacing) \
              X(ParagraphSpacingBefore, paragraphSpacingBefore) X(LineSpacingAdjustment, lineSpacing)               \
                  X(MinimumLineSpacing, lineSpacing)
static const NSTextAlignment to_ns[] = {NSTextAlignmentLeft, NSTextAlignmentRight, NSTextAlignmentCenter,
                                        NSTextAlignmentJustified, NSTextAlignmentNatural};
CTParagraphStyleRef CTParagraphStyleCreate(const CTParagraphStyleSetting *s, size_t n) {
  NSMutableParagraphStyle *p = [[NSMutableParagraphStyle alloc] init];
  for (size_t i = 0; i < n; i++) {
    const void *v = s[i].value;
    switch (s[i].spec) {
#define X(Name, name) \
  case kCTParagraphStyleSpecifier##Name: p.name = *(const CGFloat *)v; break;
      NUMBERS(X)
#undef X
      case kCTParagraphStyleSpecifierAlignment: p.alignment = to_ns[*(const uint8_t *)v % 5]; break;
      case kCTParagraphStyleSpecifierLineBreakMode: p.lineBreakMode = *(const uint8_t *)v; break;
      case kCTParagraphStyleSpecifierBaseWritingDirection: p.baseWritingDirection = *(const int8_t *)v; break;
      default: apx_gap("CTParagraphStyleCreate: tab stops, maximum line spacing or line bounds");
    }
  }
  return GIVE(CTParagraphStyleRef, [p copy]);
}
CTParagraphStyleRef CTParagraphStyleCreateCopy(CTParagraphStyleRef p) { return p ? CFRetain(p) : NULL; }
bool CTParagraphStyleGetValueForSpecifier(CTParagraphStyleRef ref, CTParagraphStyleSpecifier spec, size_t size,
                                          void *out) {
  NSParagraphStyle *p = (__bridge NSParagraphStyle *)ref;
  if (!p || !out) return false;
  switch (spec) {
#define X(Name, name) \
  case kCTParagraphStyleSpecifier##Name: \
    if (size < sizeof(CGFloat)) return false; \
    *(CGFloat *)out = p.name; \
    return true;
    NUMBERS(X)
#undef X
    case kCTParagraphStyleSpecifierAlignment:
      for (int i = 0; i < 5; i++)
        if (to_ns[i] == p.alignment) *(uint8_t *)out = i;
      return true;
    case kCTParagraphStyleSpecifierLineBreakMode: *(uint8_t *)out = p.lineBreakMode; return true;
    case kCTParagraphStyleSpecifierBaseWritingDirection: *(int8_t *)out = p.baseWritingDirection; return true;
    default: return false;
  }
}
