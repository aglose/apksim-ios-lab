// Lines, frames, runs and typesetters, all over ApxTextLayout: a line is one of a layout's lines.
#import <CoreText/CoreText.h>
#import <UIKit/NSParagraphStyle.h>
#import <UIKit/UIGeometry.h>
#import <UIKit/UIGraphics.h>
#import "CoreGraphics/CGPrivate.h"
#import "UIKit/gfx/ApxTextLayout.h"
#include "apx.h"
#include <math.h>
#include <string.h>

@interface ApxCTLine : NSObject {
 @public
  ApxTextLayout *layout;
  ApxTextLine *line;
  NSUInteger shift;  // of the layout's text in the framesetter's or typesetter's
  NSArray *runs;
}
@end
@interface ApxCTRun : NSObject {
 @public
  ApxCTLine *line;
  NSRange range;  // in the layout's text
  NSDictionary *attributes;
}
@end
@interface ApxCTFrame : NSObject {
 @public
  ApxTextLayout *layout;
  NSUInteger shift, length;
  id path;
  CGRect box;
  NSArray *lines;
}
@end
@interface ApxCTText : NSObject {  // a framesetter or a typesetter
 @public
  NSAttributedString *text;
}
@end
@implementation ApxCTLine
- (CFTypeID)_cfTypeID { return CTLineGetTypeID(); }
@end
@implementation ApxCTRun
- (CFTypeID)_cfTypeID { return CTRunGetTypeID(); }
@end
@implementation ApxCTFrame
- (CFTypeID)_cfTypeID { return CTFrameGetTypeID(); }
@end
@implementation ApxCTText
- (CFTypeID)_cfTypeID { return CTFramesetterGetTypeID(); }
@end
#define GIVE(type, object) ((__bridge_retained type)(object))
static ApxCTLine *ln(CTLineRef l) { return (__bridge ApxCTLine *)l; }
static ApxCTRun *rn(CTRunRef r) { return (__bridge ApxCTRun *)r; }
static ApxCTFrame *fr(CTFrameRef f) { return (__bridge ApxCTFrame *)f; }

// Core Text draws with y up: the layout's y goes the other way, from the point given.
static void draw(CGContextRef c, ApxTextLayout *layout, NSRange range, CGPoint topLeft) {
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, topLeft.x, topLeft.y);
  CGContextScaleCTM(c, 1, -1);
  UIGraphicsPushContext(c);
  [layout drawRange:range atPoint:CGPointZero color:nil];
  UIGraphicsPopContext();
  CGContextRestoreGState(c);
}

// ---- Lines ----

CFTypeID CTLineGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCTLine class]; }
static ApxCTLine *line_of(ApxTextLayout *layout, NSUInteger i, NSUInteger shift) {
  ApxCTLine *l = [[ApxCTLine alloc] init];
  l->layout = layout;
  l->line = layout.lines[i];
  l->shift = shift;
  return l;
}
static ApxCTLine *whole_line(NSAttributedString *text, NSUInteger shift) {
  // One line whatever it holds: newlines are characters without width.
  if ([text.string rangeOfCharacterFromSet:[NSCharacterSet newlineCharacterSet]].length) {
    NSMutableAttributedString *flat = [text mutableCopy];
    for (NSUInteger i = 0; i < flat.length; i++)
      if ([[NSCharacterSet newlineCharacterSet] characterIsMember:[flat.string characterAtIndex:i]])
        [flat replaceCharactersInRange:NSMakeRange(i, 1) withString:@"\u200B"];
    text = flat;
  }
  ApxTextLayout *l = [[ApxTextLayout alloc] initWithAttributedString:text size:CGSizeZero];
  return line_of(l, 0, shift);
}
CTLineRef CTLineCreateWithAttributedString(CFAttributedStringRef text) {
  return text ? GIVE(CTLineRef, whole_line((__bridge NSAttributedString *)text, 0)) : NULL;
}
CTLineRef CTLineCreateTruncatedLine(CTLineRef ref, double width, CTLineTruncationType type, CTLineRef token) {
  if (!ref) return NULL;
  ApxCTLine *l = ln(ref);
  if (l->line.usedRect.size.width <= width) return CFRetain(ref);
  ApxTextLayout *cut = [[ApxTextLayout alloc]
      initWithAttributedString:[l->layout.attributedString attributedSubstringFromRange:l->line.range]
                          size:CGSizeMake(fmax(width, 0.1), 0)];
  cut.maximumNumberOfLines = 1;
  cut.truncation = type == kCTLineTruncationStart ? NSLineBreakByTruncatingHead
                   : type == kCTLineTruncationEnd ? NSLineBreakByTruncatingTail
                                                  : NSLineBreakByTruncatingMiddle;
  return GIVE(CTLineRef, line_of(cut, 0, l->shift + l->line.range.location));
}
CTLineRef CTLineCreateJustifiedLine(CTLineRef l, CGFloat factor, double width) {
  apx_gap("CTLineCreateJustifiedLine: the line is not stretched");
  return l ? CFRetain(l) : NULL;
}
CFRange CTLineGetStringRange(CTLineRef l) {
  return l ? CFRangeMake(ln(l)->line.range.location + ln(l)->shift, ln(l)->line.range.length) : CFRangeMake(0, 0);
}
double CTLineGetTypographicBounds(CTLineRef l, CGFloat *ascent, CGFloat *descent, CGFloat *leading) {
  if (!l) return 0;
  ApxTextLine *t = ln(l)->line;
  if (ascent) *ascent = t.ascent;
  if (descent) *descent = t.descent;
  if (leading) *leading = fmax(0, t.rect.size.height - t.ascent - t.descent);
  return t.usedRect.size.width + CTLineGetTrailingWhitespaceWidth(l);
}
double CTLineGetTrailingWhitespaceWidth(CTLineRef ref) {
  if (!ref) return 0;
  ApxCTLine *l = ln(ref);
  if (l->line.truncated) return 0;
  NSUInteger end = NSMaxRange(l->line.visibleRange), last = NSMaxRange(l->line.range);
  double w = 0;
  for (NSValue *r in [l->layout rectsForRange:NSMakeRange(end, last - end)]) w += r.CGRectValue.size.width;
  return w;
}
CGRect CTLineGetBoundsWithOptions(CTLineRef l, CTLineBoundsOptions options) {
  CGFloat a = 0, d = 0, g = 0, w = CTLineGetTypographicBounds(l, &a, &d, &g);
  if (options & kCTLineBoundsExcludeTypographicLeading) g = 0;
  return CGRectMake(0, -d, w, a + d + g);
}
CGRect CTLineGetImageBounds(CTLineRef l, CGContextRef c) {  // the ink, taken from the outlines
  if (!l) return CGRectNull;
  CGRect all = CGRectNull;
  for (id each in (__bridge NSArray *)CTLineGetGlyphRuns(l)) {
    ApxCTRun *r = each;
    NSString *s = ln(l)->layout.attributedString.string;
    CTFontRef f =
        (__bridge CTFontRef)(r->attributes[NSFontAttributeName] ?: [UIFont fontWithName:@"Helvetica" size:12]);
    for (NSUInteger i = r->range.location; i < NSMaxRange(r->range); i++) {
      CGGlyph g = [s characterAtIndex:i];
      CGRect box = CTFontGetBoundingRectsForGlyphs(f, kCTFontOrientationDefault, &g, NULL, 1);
      CGFloat x = [ln(l)->layout caretRectForIndex:i].origin.x - ln(l)->line.usedRect.origin.x;
      if (!CGRectIsEmpty(box)) all = CGRectUnion(all, CGRectOffset(box, x, 0));
    }
  }
  CGPoint p = c ? CGContextGetTextPosition(c) : CGPointZero;
  return CGRectIsNull(all) ? all : CGRectOffset(all, p.x, p.y);
}
double CTLineGetPenOffsetForFlush(CTLineRef l, CGFloat factor, double width) {
  double spare = l ? width - ln(l)->line.usedRect.size.width : 0;
  return spare > 0 ? spare * fmin(fmax(factor, 0), 1) : 0;
}
CFIndex CTLineGetStringIndexForPosition(CTLineRef ref, CGPoint p) {
  if (!ref) return kCFNotFound;
  ApxCTLine *l = ln(ref);
  return [l->layout closestIndexToPoint:CGPointMake(p.x + l->line.usedRect.origin.x, CGRectGetMidY(l->line.rect))] +
         l->shift;
}
CGFloat CTLineGetOffsetForStringIndex(CTLineRef ref, CFIndex index, CGFloat *secondary) {
  CGFloat x = 0;
  if (ref) {
    ApxCTLine *l = ln(ref);
    NSRange r = l->line.range;
    NSUInteger i = index < (CFIndex)l->shift ? 0 : index - l->shift;
    x = i >= NSMaxRange(r) ? CTLineGetTypographicBounds(ref, NULL, NULL, NULL)
        : i <= r.location  ? 0
                           : [l->layout caretRectForIndex:i].origin.x - l->line.usedRect.origin.x;
  }
  if (secondary) *secondary = x;
  return x;
}
void CTLineDraw(CTLineRef ref, CGContextRef c) {
  if (!ref || !c) return;
  ApxCTLine *l = ln(ref);
  CGPoint p = CGContextGetTextPosition(c);
  CGAffineTransform m = CGContextGetTextMatrix(c);
  CGContextSaveGState(c);
  CGContextTranslateCTM(c, p.x, p.y);
  CGContextConcatCTM(c, CGAffineTransformMake(m.a, m.b, m.c, m.d, 0, 0));
  draw(c, l->layout, l->line.range, CGPointMake(-l->line.usedRect.origin.x, l->line.baseline));
  CGContextRestoreGState(c);
  CGContextSetTextPosition(c, p.x + CTLineGetTypographicBounds(ref, NULL, NULL, NULL), p.y);
}

// ---- Runs ----

CFTypeID CTRunGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCTRun class]; }
CFArrayRef CTLineGetGlyphRuns(CTLineRef ref) {
  if (!ref) return NULL;
  ApxCTLine *l = ln(ref);
  @synchronized(l) {
    if (l->runs) return (__bridge CFArrayRef)l->runs;
    NSMutableArray *all = [NSMutableArray array];
    NSRange whole = l->line.truncated ? l->line.visibleRange : l->line.range;
    for (NSUInteger i = whole.location; i < NSMaxRange(whole);) {
      ApxCTRun *r = [[ApxCTRun alloc] init];
      NSRange range;
      r->attributes = [l->layout.attributedString attributesAtIndex:i effectiveRange:&range];
      r->range = NSIntersectionRange(range, whole);
      ApxCTLine *owner = [[ApxCTLine alloc] init];  // without the runs: no cycle
      owner->layout = l->layout, owner->line = l->line, owner->shift = l->shift;
      r->line = owner;
      [all addObject:r];
      i = NSMaxRange(r->range);
    }
    l->runs = all;
    return (__bridge CFArrayRef)all;
  }
}
CFIndex CTLineGetGlyphCount(CTLineRef l) {
  return l ? (CFIndex)(ln(l)->line.truncated ? ln(l)->line.visibleRange : ln(l)->line.range).length : 0;
}
CFIndex CTRunGetGlyphCount(CTRunRef r) { return r ? rn(r)->range.length : 0; }
CFDictionaryRef CTRunGetAttributes(CTRunRef r) { return r ? (__bridge CFDictionaryRef)rn(r)->attributes : NULL; }
CTRunStatus CTRunGetStatus(CTRunRef r) { return kCTRunStatusNoStatus; }
CFRange CTRunGetStringRange(CTRunRef r) {
  return r ? CFRangeMake(rn(r)->range.location + rn(r)->line->shift, rn(r)->range.length) : CFRangeMake(0, 0);
}
static NSRange part(CTRunRef r, CFRange range) {  // length 0 means to the end
  NSRange all = rn(r)->range;
  return NSIntersectionRange(
      all, NSMakeRange(all.location + range.location, range.length ? range.length : all.length - range.location));
}
static CGFloat x_of(ApxCTRun *r, NSUInteger i) {
  ApxCTLine *l = r->line;
  if (i >= NSMaxRange(l->line.range)) return CTLineGetTypographicBounds((__bridge CTLineRef)l, NULL, NULL, NULL);
  return [l->layout caretRectForIndex:i].origin.x - l->line.usedRect.origin.x;
}
void CTRunGetGlyphs(CTRunRef r, CFRange range, CGGlyph buffer[]) {
  [rn(r)->line->layout.attributedString.string getCharacters:buffer range:part(r, range)];
}
void CTRunGetPositions(CTRunRef r, CFRange range, CGPoint buffer[]) {
  NSRange p = part(r, range);
  for (NSUInteger i = 0; i < p.length; i++) buffer[i] = CGPointMake(x_of(rn(r), p.location + i), 0);
}
void CTRunGetAdvances(CTRunRef r, CFRange range, CGSize buffer[]) {
  NSRange p = part(r, range);
  for (NSUInteger i = 0; i < p.length; i++)
    buffer[i] = CGSizeMake(x_of(rn(r), p.location + i + 1) - x_of(rn(r), p.location + i), 0);
}
void CTRunGetStringIndices(CTRunRef r, CFRange range, CFIndex buffer[]) {
  NSRange p = part(r, range);
  for (NSUInteger i = 0; i < p.length; i++) buffer[i] = p.location + i + rn(r)->line->shift;
}
double CTRunGetTypographicBounds(CTRunRef r, CFRange range, CGFloat *ascent, CGFloat *descent, CGFloat *leading) {
  if (!r) return 0;
  UIFont *f = rn(r)->attributes[NSFontAttributeName] ?: [UIFont fontWithName:@"Helvetica" size:12];
  if (ascent) *ascent = f.ascender;
  if (descent) *descent = -f.descender;
  if (leading) *leading = f.leading;
  NSRange p = part(r, range);
  return x_of(rn(r), NSMaxRange(p)) - x_of(rn(r), p.location);
}
void CTRunDraw(CTRunRef ref, CGContextRef c, CFRange range) {
  if (!ref || !c) return;
  ApxCTLine *l = rn(ref)->line;
  CGPoint p = CGContextGetTextPosition(c);
  draw(c, l->layout, part(ref, range), CGPointMake(p.x - l->line.usedRect.origin.x, p.y + l->line.baseline));
}

// ---- Frames ----

CFTypeID CTFramesetterGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCTText class]; }
CFTypeID CTFrameGetTypeID(void) { return (CFTypeID)(__bridge void *)[ApxCTFrame class]; }
static ApxCTText *holder(CFAttributedStringRef text) {
  ApxCTText *t = [[ApxCTText alloc] init];
  t->text = [(__bridge NSAttributedString *)text copy];
  return t;
}
CTFramesetterRef CTFramesetterCreateWithAttributedString(CFAttributedStringRef text) {
  return text ? GIVE(CTFramesetterRef, holder(text)) : NULL;
}
static NSRange clamp(NSAttributedString *text, CFRange r) {  // length 0 means to the end
  NSUInteger n = text.length, from = r.location < 0 ? 0 : (NSUInteger)r.location > n ? n : r.location;
  NSUInteger length = r.length <= 0 || (NSUInteger)r.length > n - from ? n - from : r.length;
  return NSMakeRange(from, length);
}
static ApxTextLayout *lay_out(ApxCTText *t, NSRange range, CGSize size) {
  ApxTextLayout *l = [[ApxTextLayout alloc] initWithAttributedString:[t->text attributedSubstringFromRange:range]
                                                                size:size];
  l.limitsToHeight = YES;
  return l;
}
CGSize CTFramesetterSuggestFrameSizeWithConstraints(CTFramesetterRef f, CFRange range, CFDictionaryRef attributes,
                                                    CGSize limits, CFRange *fit) {
  if (!f) return CGSizeZero;
  ApxCTText *t = (__bridge ApxCTText *)f;
  NSRange r = clamp(t->text, range);
  if (!r.length) return CGSizeZero;
  ApxTextLayout *l = lay_out(t, r, limits);
  if (fit) *fit = CFRangeMake(r.location, NSMaxRange(l.lines.lastObject.range));
  CGSize s = l.usedSize;
  return CGSizeMake(s.width, ceil(s.height));
}
CTFrameRef CTFramesetterCreateFrame(CTFramesetterRef ref, CFRange range, CGPathRef path, CFDictionaryRef attributes) {
  if (!ref || !path) return NULL;
  ApxCTText *t = (__bridge ApxCTText *)ref;
  ApxCTFrame *f = [[ApxCTFrame alloc] init];
  CGRect box;
  if (!CGPathIsRect(path, &box)) {
    apx_gap("CTFramesetterCreateFrame: text fills the path's bounding box");
    box = CGPathGetPathBoundingBox(path);
  }
  NSRange r = clamp(t->text, range);
  f->layout = lay_out(t, r, box.size);
  f->shift = r.location;
  f->length = r.length;
  f->path = (__bridge id)path;
  f->box = box;
  NSMutableArray *lines = [NSMutableArray array];
  ApxTextLine *last = f->layout.lines.lastObject;
  bool none = !r.length || (f->layout.lines.count == 1 &&
                            last.rect.size.height > box.size.height + 0.01);  // not even the first line fits
  for (NSUInteger i = 0; !none && i < f->layout.lines.count; i++) [lines addObject:line_of(f->layout, i, r.location)];
  f->lines = lines;
  return GIVE(CTFrameRef, f);
}
CFRange CTFrameGetStringRange(CTFrameRef f) { return f ? CFRangeMake(fr(f)->shift, fr(f)->length) : CFRangeMake(0, 0); }
CFRange CTFrameGetVisibleStringRange(CTFrameRef f) {
  if (!f || !fr(f)->lines.count) return CFRangeMake(f ? fr(f)->shift : 0, 0);
  return CFRangeMake(fr(f)->shift, NSMaxRange(fr(f)->layout.lines.lastObject.range));
}
CGPathRef CTFrameGetPath(CTFrameRef f) { return f ? (__bridge CGPathRef)fr(f)->path : NULL; }
CFArrayRef CTFrameGetLines(CTFrameRef f) { return f ? (__bridge CFArrayRef)fr(f)->lines : NULL; }
void CTFrameGetLineOrigins(CTFrameRef f, CFRange range, CGPoint origins[]) {  // from the box's bottom left
  if (!f) return;
  NSUInteger n = fr(f)->lines.count, end = range.length ? range.location + range.length : n;
  for (NSUInteger i = range.location; i < end && i < n; i++) {
    ApxTextLine *l = fr(f)->layout.lines[i];
    origins[i - range.location] = CGPointMake(l.usedRect.origin.x, fr(f)->box.size.height - l.baseline);
  }
}
void CTFrameDraw(CTFrameRef f, CGContextRef c) {
  if (!f || !c || !fr(f)->lines.count) return;
  draw(c, fr(f)->layout, NSMakeRange(0, fr(f)->length),
       CGPointMake(CGRectGetMinX(fr(f)->box), CGRectGetMaxY(fr(f)->box)));
}

// ---- Typesetters ----

CFTypeID CTTypesetterGetTypeID(void) { return CTFramesetterGetTypeID(); }
CTTypesetterRef CTTypesetterCreateWithAttributedString(CFAttributedStringRef text) {
  return text ? GIVE(CTTypesetterRef, holder(text)) : NULL;
}
CTLineRef CTTypesetterCreateLine(CTTypesetterRef ref, CFRange range) {
  if (!ref) return NULL;
  ApxCTText *t = (__bridge ApxCTText *)ref;
  NSRange r = clamp(t->text, range);
  return GIVE(CTLineRef, whole_line([t->text attributedSubstringFromRange:r], r.location));
}
static CFIndex suggest(CTTypesetterRef ref, CFIndex start, double width, NSLineBreakMode mode) {
  ApxCTText *t = (__bridge ApxCTText *)ref;
  if (!t || start >= (CFIndex)t->text.length) return 0;
  // Enough text for the line, and not all that follows for each of its lines.
  for (NSUInteger window = 512;; window *= 4) {
    NSRange r = clamp(t->text, CFRangeMake(start, window));
    ApxTextLayout *l = [[ApxTextLayout alloc] initWithAttributedString:[t->text attributedSubstringFromRange:r]
                                                                  size:CGSizeMake(fmax(width, 0.1), 0)];
    l.maximumNumberOfLines = 1;
    l.truncation = mode;
    NSUInteger n = l.lines[0].range.length;
    if (n < r.length || NSMaxRange(r) == t->text.length) return n;
  }
}
CFIndex CTTypesetterSuggestLineBreak(CTTypesetterRef t, CFIndex start, double width) {
  return suggest(t, start, width, NSLineBreakByWordWrapping);
}
CFIndex CTTypesetterSuggestClusterBreak(CTTypesetterRef t, CFIndex start, double width) {
  return suggest(t, start, width, NSLineBreakByCharWrapping);
}
