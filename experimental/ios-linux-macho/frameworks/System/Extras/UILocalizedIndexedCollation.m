#import <UIKit/UILocalizedIndexedCollation.h>
#include "apx.h"
#include <objc/message.h>

// Letters that a language files after Z instead of with their base letter.
static NSString *ownLetters(NSString *language) {
  NSDictionary *own = @{@"sv" : @"ÅÄÖ", @"fi" : @"ÅÄÖ", @"da" : @"ÆØÅ", @"nb" : @"ÆØÅ", @"no" : @"ÆØÅ", @"nn" : @"ÆØÅ"};
  return own[language] ?: @"";
}
// Letters without a decomposition that a collation still puts next to their base letter.
static unichar baseLetter(unichar c) {
  static const unichar map[][2] = {{0xC6, 'A'},  {0xD8, 'O'},  {0x110, 'D'}, {0xD0, 'D'},   {0x141, 'L'},
                                   {0x152, 'O'}, {0xDE, 'T'},  {0xDF, 'S'},  {0x1E9E, 'S'}, {0x131, 'I'},
                                   {0x126, 'H'}, {0x166, 'T'}, {0x14A, 'N'}};
  for (size_t i = 0; i < sizeof map / sizeof *map; i++) if (map[i][0] == c) return map[i][1];
  return c;
}

@implementation UILocalizedIndexedCollation {
  NSString *_letters;
  NSArray<NSString *> *_titles;
}
+ (instancetype)currentCollation {
  static UILocalizedIndexedCollation *shared;
  static NSString *language;
  NSString *now = [NSBundle mainBundle].preferredLocalizations.firstObject ?: @"en";
  now = [now componentsSeparatedByString:@"-"].firstObject;
  @synchronized(self) {
    if (!shared || ![now isEqualToString:language]) {
      language = now;
      shared = [[self alloc] init];
      shared->_letters = [@"ABCDEFGHIJKLMNOPQRSTUVWXYZ" stringByAppendingString:ownLetters(now)];
      if ([@[ @"ja", @"ko", @"zh", @"ru", @"uk", @"bg", @"el", @"ar", @"he", @"th", @"hi" ] containsObject:now])
        apx_gap("UILocalizedIndexedCollation: the sections of languages in other scripts (it has A-Z and #)");
      NSMutableArray *all = [NSMutableArray array];
      for (NSUInteger i = 0; i < shared->_letters.length; i++)
        [all addObject:[shared->_letters substringWithRange:NSMakeRange(i, 1)]];
      [all addObject:@"#"];
      shared->_titles = [all copy];
    }
    return shared;
  }
}
- (NSArray<NSString *> *)sectionTitles { return _titles; }
- (NSArray<NSString *> *)sectionIndexTitles { return _titles; }
- (NSInteger)sectionForSectionIndexTitleAtIndex:(NSInteger)index {
  return MAX(0, MIN(index, (NSInteger)_titles.count - 1));
}
static NSString *stringOf(id object, SEL selector) {
  id s = ((id(*)(id, SEL))objc_msgSend)(object, selector);
  return [s isKindOfClass:[NSString class]] ? s : @"";
}
- (NSInteger)sectionForObject:(id)object collationStringSelector:(SEL)selector {
  NSString *s = stringOf(object, selector);
  NSUInteger i = 0, n = s.length;
  while (i < n && [[NSCharacterSet whitespaceAndNewlineCharacterSet] characterIsMember:[s characterAtIndex:i]]) i++;
  if (i == n) return _titles.count - 1;
  NSString *first =
      [s substringWithRange:[s rangeOfComposedCharacterSequenceAtIndex:i]].precomposedStringWithCanonicalMapping;
  NSRange own = [_letters rangeOfString:first.uppercaseString];
  if (own.location != NSNotFound) return own.location;
  unichar c = baseLetter([first.decomposedStringWithCanonicalMapping characterAtIndex:0]);  // before ß becomes SS
  if (c < 128) c = toupper(c);
  else c = baseLetter([[NSString stringWithCharacters:&c length:1].uppercaseString characterAtIndex:0]);
  return c >= 'A' && c <= 'Z' ? c - 'A' : (NSInteger)_titles.count - 1;
}
- (NSArray *)sortedArrayFromArray:(NSArray *)array collationStringSelector:(SEL)selector {
  return [array sortedArrayWithOptions:NSSortStable usingComparator:^NSComparisonResult(id a, id b) {
    return [stringOf(a, selector) localizedCompare:stringOf(b, selector)];
  }];
}
@end
