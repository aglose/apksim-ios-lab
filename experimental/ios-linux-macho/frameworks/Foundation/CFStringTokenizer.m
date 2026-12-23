// CFStringTokenizer, on enumerateSubstringsInRange:.
#import "Foundation_Private.h"

@interface ApxStringTokenizer : NSObject {
 @public
  NSString *_string;
  NSRange _range, _token;
  NSUInteger _next;  // where AdvanceToNextToken looks on
  CFOptionFlags _options;
}
@end
@implementation ApxStringTokenizer
@end
#define T ((__bridge ApxStringTokenizer *)tokenizer)

CFTypeID CFStringTokenizerGetTypeID(void) { return 0x5447; }
void CFStringTokenizerSetString(CFStringTokenizerRef tokenizer, CFStringRef string, CFRange range) {
  T->_string = [(__bridge NSString *)string copy];
  T->_range = NSMakeRange((NSUInteger)range.location, (NSUInteger)range.length);
  T->_token = NSMakeRange(NSNotFound, 0);
  T->_next = T->_range.location;
}
CFStringTokenizerRef CFStringTokenizerCreate(CFAllocatorRef alloc, CFStringRef string, CFRange range, CFOptionFlags options, CFLocaleRef locale) {
  CFStringTokenizerRef tokenizer = (__bridge_retained CFStringTokenizerRef)[ApxStringTokenizer new];
  T->_options = options;
  CFStringTokenizerSetString(tokenizer, string, range);
  return tokenizer;
}
static CFStringTokenizerTokenType found(ApxStringTokenizer *t, NSRange token) {
  t->_token = token;
  if (token.location == NSNotFound) return kCFStringTokenizerTokenNone;
  t->_next = NSMaxRange(token);
  CFStringTokenizerTokenType type = kCFStringTokenizerTokenNormal;
  if ([t->_string rangeOfCharacterFromSet:[NSCharacterSet decimalDigitCharacterSet] options:0 range:token].location != NSNotFound)
    type |= kCFStringTokenizerTokenHasHasNumbersMask;
  if ([t->_string rangeOfCharacterFromSet:[[NSCharacterSet letterCharacterSet] invertedSet] options:0 range:token].location != NSNotFound)
    type |= kCFStringTokenizerTokenHasNonLettersMask;
  return type;
}
// The first token that ends after `at`, or with `holding` the one that has it.
static CFStringTokenizerTokenType look(ApxStringTokenizer *t, NSUInteger at, BOOL holding) {
  NSUInteger end = NSMaxRange(t->_range), unit = t->_options & 0xFFFF;
  if (at < t->_range.location || at >= end) return found(t, NSMakeRange(NSNotFound, 0));
  if (unit == kCFStringTokenizerUnitLineBreak) apx_gap("CFStringTokenizer with kCFStringTokenizerUnitLineBreak (words are used)");
  NSStringEnumerationOptions by = unit == kCFStringTokenizerUnitSentence ? NSStringEnumerationBySentences
                                  : unit == kCFStringTokenizerUnitParagraph ? NSStringEnumerationByParagraphs : NSStringEnumerationByWords;
  BOOL gaps = unit == kCFStringTokenizerUnitWordBoundary;  // what lies between words is a token too
  NSUInteger from = holding ? t->_range.location : at;
  __block NSRange token = NSMakeRange(NSNotFound, 0);
  __block NSUInteger last = from;
  [t->_string enumerateSubstringsInRange:NSMakeRange(from, end - from) options:by | NSStringEnumerationSubstringNotRequired
                              usingBlock:^(NSString *s, NSRange word, NSRange whole, BOOL *stop) {
    if (by == NSStringEnumerationByParagraphs) word = whole;
    if (NSMaxRange(word) <= at) { last = NSMaxRange(word); return; }
    if (gaps && word.location > last && word.location > at) token = NSMakeRange(last, word.location - last);
    else if (!holding || NSLocationInRange(at, word)) token = word;
    *stop = YES;
  }];
  if (token.location == NSNotFound && gaps && last < end) token = NSMakeRange(last, end - last);
  return found(t, token);
}
CFStringTokenizerTokenType CFStringTokenizerAdvanceToNextToken(CFStringTokenizerRef tokenizer) { return look(T, T->_next, NO); }
CFStringTokenizerTokenType CFStringTokenizerGoToTokenAtIndex(CFStringTokenizerRef tokenizer, CFIndex index) {
  return look(T, (NSUInteger)index, YES);
}
CFRange CFStringTokenizerGetCurrentTokenRange(CFStringTokenizerRef tokenizer) {
  NSRange r = T->_token;
  return r.location == NSNotFound ? CFRangeMake(kCFNotFound, 0) : CFRangeMake((CFIndex)r.location, (CFIndex)r.length);
}
CFTypeRef CFStringTokenizerCopyCurrentTokenAttribute(CFStringTokenizerRef tokenizer, CFOptionFlags attribute) {
  if (attribute != kCFStringTokenizerAttributeLatinTranscription || T->_token.location == NSNotFound) {
    apx_gap("CFStringTokenizerCopyCurrentTokenAttribute: the language");
    return NULL;
  }
  return CFBridgingRetain([[T->_string substringWithRange:T->_token] stringByApplyingTransform:NSStringTransformToLatin reverse:NO]);
}
CFStringRef CFStringTokenizerCopyBestStringLanguage(CFStringRef string, CFRange range) {
  apx_gap("CFStringTokenizerCopyBestStringLanguage");
  return NULL;
}
