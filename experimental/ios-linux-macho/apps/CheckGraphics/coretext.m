#import "check.h"
#import <CoreText/CoreText.h>
#import <UIKit/UIKit.h>

static NSAttributedString *styled(NSString *s, id font) {
  return [[NSAttributedString alloc] initWithString:s attributes:@{(__bridge NSString *)kCTFontAttributeName : font}];
}
static CGRect ink(CGContextRef c) {  // from the bottom left
  int x0 = 1 << 20, y0 = 1 << 20, x1 = -1, y1 = -1, w = (int)CGBitmapContextGetWidth(c),
      h = (int)CGBitmapContextGetHeight(c);
  for (int y = 0; y < h; y++)
    for (int x = 0; x < w; x++)
      if (at(c, x, y).a > 100) x0 = MIN(x0, x), y0 = MIN(y0, h - y - 1), x1 = MAX(x1, x), y1 = MAX(y1, h - y - 1);
  return x1 < 0 ? CGRectNull : CGRectMake(x0, y0, x1 - x0 + 1, y1 - y0 + 1);
}

static void fonts(void) {
  CTFontRef f = CTFontCreateWithName(CFSTR("Courier"), 10, NULL);
  id keep = CFBridgingRelease(f);
  SAME(CFBridgingRelease(CTFontCopyPostScriptName(f)), @"Courier", "CTFontCopyPostScriptName");
  NEAR(CTFontGetSize(f), 10, 0, "CTFontGetSize");
  NEAR(CTFontGetAscent(f), 7.539, 0.01, "CTFontGetAscent");
  NEAR(CTFontGetDescent(f), 2.461, 0.01, "CTFontGetDescent is positive");
  CHECK([keep isKindOfClass:[UIFont class]], "a CTFont is a UIFont", "%s", object_getClassName(keep));
  CGGlyph glyphs[2];
  CGSize advances[2];
  CHECK(CTFontGetGlyphsForCharacters(f, (const UniChar[]){'a', 'b'}, glyphs, 2), "CTFontGetGlyphsForCharacters",
        "failed");
  NEAR(CTFontGetAdvancesForGlyphs(f, kCTFontOrientationDefault, glyphs, advances, 2), 12, 0.02,
       "CTFontGetAdvancesForGlyphs");
  NEAR(advances[1].width, 6, 0.01, "advance of one glyph");

  CTFontRef system = CTFontCreateUIFontForLanguage(kCTFontUIFontSystem, 100, NULL);
  UniChar text[] = {'H', ' '};
  CTFontGetGlyphsForCharacters(system, text, glyphs, 2);
  CGPathRef p = CTFontCreatePathForGlyph(system, glyphs[0], NULL);
  CGRect box = CGPathGetPathBoundingBox(p);
  NEAR(box.origin.y, 0, 0.1, "the path of an H starts at the baseline");
  NEAR(CGRectGetMaxY(box), CTFontGetCapHeight(system), 0.5, "the path of an H goes up");
  CGPathRelease(p);
  p = CTFontCreatePathForGlyph(system, glyphs[1], NULL);
  CHECK(!p, "a space has no path", "it has");
  CGPathRelease(p);
  CTFontRef bold = CTFontCreateCopyWithSymbolicTraits(system, 0, NULL, kCTFontTraitBold, kCTFontTraitBold);
  CHECK(bold && CTFontGetSymbolicTraits(bold) & kCTFontTraitBold, "bold copy", "not bold");
  NEAR(CTFontGetSize(bold), 100, 0, "size 0 keeps the size");
  if (bold) CFRelease(bold);
  CFRelease(system);
}

static void line(void) {
  id f = CFBridgingRelease(CTFontCreateWithName(CFSTR("Courier"), 10, NULL));
  CTLineRef l = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)styled(@"Hello  ", f));
  CGFloat a = 0, d = 0, g = 0;
  NEAR(CTLineGetTypographicBounds(l, &a, &d, &g), 42, 0.05, "a line's width counts trailing spaces");
  NEAR(CTLineGetTrailingWhitespaceWidth(l), 12, 0.05, "CTLineGetTrailingWhitespaceWidth");
  NEAR(a, 7.539, 0.01, "a line's ascent");
  NEAR(d, 2.461, 0.01, "a line's descent");
  NEAR(CTLineGetOffsetForStringIndex(l, 2, NULL), 12, 0.03, "CTLineGetOffsetForStringIndex");
  CHECK(CTLineGetStringIndexForPosition(l, CGPointMake(13, 0)) == 2, "CTLineGetStringIndexForPosition", "%ld",
        (long)CTLineGetStringIndexForPosition(l, CGPointMake(13, 0)));
  CHECK(CTLineGetGlyphCount(l) == 7, "CTLineGetGlyphCount", "%ld", (long)CTLineGetGlyphCount(l));
  CFRelease(l);

  NSMutableAttributedString *two = [styled(@"abc", f) mutableCopy];
  [two addAttribute:@"mine" value:@1 range:NSMakeRange(1, 2)];
  l = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)two);
  NSArray *runs = (__bridge NSArray *)CTLineGetGlyphRuns(l);
  CHECK(runs.count == 2, "a run for each set of attributes", "%lu", (unsigned long)runs.count);
  if (runs.count == 2) {
    CTRunRef r = (__bridge CTRunRef)runs[1];
    CFRange range = CTRunGetStringRange(r);
    CHECK(range.location == 1 && range.length == 2, "CTRunGetStringRange", "%ld %ld", (long)range.location,
          (long)range.length);
    CHECK(CFDictionaryGetValue(CTRunGetAttributes(r), (__bridge const void *)@"mine"), "CTRunGetAttributes",
          "not there");
    CGPoint at[2];
    CTRunGetPositions(r, CFRangeMake(0, 0), at);
    NEAR(at[1].x, 12, 0.03, "CTRunGetPositions");
    NEAR(CTRunGetTypographicBounds(r, CFRangeMake(0, 0), NULL, NULL, NULL), 12, 0.03, "CTRunGetTypographicBounds");
  }
  CFRelease(l);

  UIFont *big = [UIFont systemFontOfSize:50];
  l = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)styled(@"H", big));
  CGContextRef c = bitmap(100, 100);
  CGContextSetTextPosition(c, 10, 20);
  CTLineDraw(l, c);
  CGRect r = ink(c);
  NEAR(r.origin.y, 20, 1, "CTLineDraw puts the baseline at the text position");
  NEAR(r.size.height, big.capHeight, 1.1, "CTLineDraw does not turn letters over");
  CHECK(r.origin.x >= 11 && r.origin.x < 18, "CTLineDraw starts at the text position", "%g", r.origin.x);
  CHECK(CGContextGetTextPosition(c).x > 40, "CTLineDraw moves the text position", "%g", CGContextGetTextPosition(c).x);
  CGContextRelease(c);
  CFRelease(l);

  CTTypesetterRef t =
      CTTypesetterCreateWithAttributedString((__bridge CFAttributedStringRef)styled(@"Hello brave world", f));
  CHECK(CTTypesetterSuggestLineBreak(t, 0, 67) == 12, "CTTypesetterSuggestLineBreak", "%ld",
        (long)CTTypesetterSuggestLineBreak(t, 0, 67));
  CHECK(CTTypesetterSuggestLineBreak(t, 12, 67) == 5, "CTTypesetterSuggestLineBreak from the middle", "%ld",
        (long)CTTypesetterSuggestLineBreak(t, 12, 67));
  CHECK(CTTypesetterSuggestClusterBreak(t, 0, 50) == 8, "CTTypesetterSuggestClusterBreak", "%ld",
        (long)CTTypesetterSuggestClusterBreak(t, 0, 50));
  l = CTTypesetterCreateLine(t, CFRangeMake(12, 5));
  CHECK(CTLineGetStringRange(l).location == 12, "CTLineGetStringRange of a typesetter's line", "%ld",
        (long)CTLineGetStringRange(l).location);
  CFRelease(l);
  CFRelease(t);
}

static void frame(void) {
  CTTextAlignment right = kCTTextAlignmentRight;
  CTParagraphStyleSetting setting = {kCTParagraphStyleSpecifierAlignment, sizeof right, &right};
  CTParagraphStyleRef style = CTParagraphStyleCreate(&setting, 1);
  CTTextAlignment back = 99;
  CHECK(CTParagraphStyleGetValueForSpecifier(style, kCTParagraphStyleSpecifierAlignment, sizeof back, &back) &&
            back == right,
        "CTParagraphStyle alignment", "%d", back);
  CHECK([(__bridge NSParagraphStyle *)style alignment] == NSTextAlignmentRight,
        "a CTParagraphStyle is an NSParagraphStyle", "not right");
  UIFont *f = [UIFont fontWithName:@"Courier" size:10];
  NSMutableAttributedString *s = [styled(@"Hello brave new world", f) mutableCopy];
  CTFramesetterRef setter = CTFramesetterCreateWithAttributedString((__bridge CFAttributedStringRef)s);
  CGPathRef path = CGPathCreateWithRect(CGRectMake(5, 5, 67, 50), NULL);
  CTFrameRef frame = CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, NULL);
  NSArray *lines = (__bridge NSArray *)CTFrameGetLines(frame);
  CHECK(lines.count == 2, "a frame's lines", "%lu", (unsigned long)lines.count);
  CGPoint origins[2] = {{0}};
  CTFrameGetLineOrigins(frame, CFRangeMake(0, 2), origins);
  NEAR(origins[0].y, 50 - f.ascender, 0.6, "line origins are from the bottom");
  NEAR(origins[0].y - origins[1].y, f.lineHeight, 0.6, "distance of line origins");
  CGPathRelease(path);
  CFRelease(frame);
  path = CGPathCreateWithRect(CGRectMake(0, 0, 67, 11), NULL);
  frame = CTFramesetterCreateFrame(setter, CFRangeMake(0, 0), path, NULL);
  CHECK(CTFrameGetVisibleStringRange(frame).length == 12, "text that does not fit is left out", "%ld",
        (long)CTFrameGetVisibleStringRange(frame).length);
  CGContextRef c = bitmap(70, 40);
  CTFrameDraw(frame, c);
  CGRect r = ink(c);
  CHECK(r.origin.y >= 0 && CGRectGetMaxY(r) <= 12, "CTFrameDraw draws in the box", "%g to %g", r.origin.y,
        CGRectGetMaxY(r));
  CGContextRelease(c);
  CGPathRelease(path);
  CFRelease(frame);
  CFRange fit = {0};
  CGSize size =
      CTFramesetterSuggestFrameSizeWithConstraints(setter, CFRangeMake(0, 0), NULL, CGSizeMake(67, CGFLOAT_MAX), &fit);
  NEAR(size.height, 20, 1, "suggested height");
  CHECK(fit.length == 21, "the range that fits", "%ld", (long)fit.length);
  CFRelease(setter);
  CFRelease(style);
}

static void html(void) {
  NSString *source =
      @"<html><head><style>.x{color:#00ff00}</style></head><body><p>One <b>two</b> &amp;\n  <i class='x'>three</i></p>"
      @"<p>A<br>B</p><ul><li>item</li></ul><a href=\"https://example.com\">link</a></body></html>";
  NSError *error = nil;
  NSAttributedString *s =
      [[NSAttributedString alloc] initWithData:[source dataUsingEncoding:NSUTF8StringEncoding]
                                       options:@{
                                         NSDocumentTypeDocumentAttribute : NSHTMLTextDocumentType,
                                         NSCharacterEncodingDocumentAttribute : @(NSUTF8StringEncoding)
                                       }
                            documentAttributes:nil
                                         error:&error];
  SAME(s.string, @"One two & three\nA\u2028B\n\t\u2022\titem\nlink", "text of an HTML string");
  if (s.length < 15) return;
  UIFont *b = [s attribute:NSFontAttributeName atIndex:5 effectiveRange:NULL], *r = [s attribute:NSFontAttributeName
                                                                                          atIndex:0
                                                                                   effectiveRange:NULL];
  CHECK(b.fontDescriptor.symbolicTraits & UIFontDescriptorTraitBold, "<b> is bold", "it is not");
  CHECK(!(r.fontDescriptor.symbolicTraits & UIFontDescriptorTraitBold), "text before <b> is not bold", "it is");
  NEAR(r.pointSize, 12, 0, "HTML text without a size is 12 point");
  UIColor *green = [s attribute:NSForegroundColorAttributeName atIndex:11 effectiveRange:NULL];
  CGFloat rr = 0, g = 0, bb = 0;
  [green getRed:&rr green:&g blue:&bb alpha:NULL];
  CHECK(g == 1 && !rr && !bb, "colour from a class", "%g %g %g", rr, g, bb);
  NSAttributedString *bad =
      [[NSAttributedString alloc] initWithData:[@"{\\rtf1 x}" dataUsingEncoding:NSUTF8StringEncoding]
                                       options:@{}
                            documentAttributes:nil
                                         error:&error];
  CHECK(!bad && error, "RTF is refused with an error", "it is not");
}

void core_text(void) {
  fonts();
  line();
  frame();
  html();
}
