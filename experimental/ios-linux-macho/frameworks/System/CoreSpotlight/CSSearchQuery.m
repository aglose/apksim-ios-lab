// Queries of the app's index: `attribute operator value[modifiers]` and `InRange(attribute, low, high)`, put together
// with && and || and parentheses.
#include <stdatomic.h>
#import "Spotlight_Private.h"

enum { kLongest = 16384, kDeepest = 40 };
static const unichar kAny = 0xFFFF;  // a star that is not escaped, in a text that was read
typedef BOOL (^Test)(NSDictionary *attributes);
typedef struct {
  double from, to;  // the same for one number; a day or a week from its first moment up to the next one's
  __unsafe_unretained NSString *text;  // nil for a number
  BOOL words;
  NSStringCompareOptions how;
} Value;

// ---- Texts ----
static BOOL letter(unichar c) { return [NSCharacterSet.alphanumericCharacterSet characterIsMember:c]; }
// As documented a step from a lower to an upper case letter is the edge of a word as well.
static BOOL edge(NSString *s, NSUInteger i) {
  if (i == 0 || i >= s.length) return YES;
  unichar a = [s characterAtIndex:i - 1], b = [s characterAtIndex:i];
  return !letter(a) || !letter(b) ||
         ([NSCharacterSet.lowercaseLetterCharacterSet characterIsMember:a] && [NSCharacterSet.uppercaseLetterCharacterSet characterIsMember:b]);
}
// The parts between the stars, one after the other from `at`. The last one is to end the text, or for words a word.
static BOOL matchesAt(NSString *s, NSUInteger at, NSArray<NSString *> *parts, Value v) {
  for (NSUInteger i = 0; i < parts.count; i++) {
    BOOL last = i + 1 == parts.count;
    NSString *part = parts[i];
    if (!part.length) {
      if (last && i == 0) return !s.length;
      continue;  // a star at the start or the end takes everything
    }
    for (;;) {
      NSRange r = [s rangeOfString:part options:v.how | (i ? 0 : NSAnchoredSearch) range:NSMakeRange(at, s.length - at)];
      if (last && i && !v.words && r.location != NSNotFound)
        r = [s rangeOfString:part options:v.how | NSAnchoredSearch | NSBackwardsSearch range:NSMakeRange(at, s.length - at)];
      if (r.location == NSNotFound) return NO;
      BOOL ends = !last || (v.words ? edge(s, NSMaxRange(r)) : NSMaxRange(r) == s.length);
      if (ends) {
        at = NSMaxRange(r);
        break;
      }
      if (!i || !v.words) return NO;
      at = r.location + 1;
    }
  }
  return YES;
}
static BOOL textMatches(NSString *s, NSArray<NSString *> *parts, Value v) {
  if (matchesAt(s, 0, parts, v)) return YES;
  if (!v.words || !parts[0].length) return NO;
  for (NSUInteger i = 1; i < s.length; i++)
    if (edge(s, i) && matchesAt(s, i, parts, v)) return YES;
  return NO;
}

// ---- Values ----
static BOOL numeric(id v, double *n) {
  if ([v isKindOfClass:[NSDate class]]) return *n = [v timeIntervalSinceReferenceDate], YES;
  if ([v isKindOfClass:[NSNumber class]]) return *n = [v doubleValue], YES;
  return NO;
}
static BOOL compares(id has, NSString *op, NSArray<NSString *> *parts, Value v) {
  if ([has isKindOfClass:[NSArray class]]) {
    for (id one in has) if (compares(one, op, parts, v)) return YES;
    return NO;
  }
  double n;
  if ([has isKindOfClass:[NSString class]]) return parts && [op isEqual:@"=="] && textMatches(has, parts, v);
  if (!numeric(has, &n)) return NO;
  if (parts) {  // a number in quotes
    NSScanner *scanner = [NSScanner scannerWithString:v.text];
    if (![scanner scanDouble:&v.from] || !scanner.atEnd) return NO;
    v.to = v.from;
  }
  BOOL one = v.from == v.to;
  if ([op isEqual:@"=="]) return one ? n == v.from : n >= v.from && n < v.to;
  if ([op isEqual:@"<"]) return n < v.from;
  if ([op isEqual:@">="]) return n >= v.from;
  if ([op isEqual:@">"]) return one ? n > v.from : n >= v.to;
  return one ? n <= v.from : n < v.to;
}

// ---- Reading ----
@interface ApxSearchReader : NSObject
@end
@implementation ApxSearchReader {
 @package
  NSString *_s;
  NSUInteger _at;
  NSMutableArray *_kept;  // the texts of the values
}
- (void)_apxSpace {
  while (_at < _s.length && [NSCharacterSet.whitespaceAndNewlineCharacterSet characterIsMember:[_s characterAtIndex:_at]]) _at++;
}
- (BOOL)_apxTake:(NSString *)word {
  [self _apxSpace];
  if (_s.length - _at < word.length || ![[_s substringWithRange:NSMakeRange(_at, word.length)] isEqual:word]) return NO;
  _at += word.length;
  return YES;
}
- (NSString *)_apxName {
  [self _apxSpace];
  NSUInteger from = _at;
  while (_at < _s.length) {
    unichar c = [_s characterAtIndex:_at];
    if (!((c >= 'a' && c <= 'z') || (c >= 'A' && c <= 'Z') || (c >= '0' && c <= '9') || c == '_')) break;
    _at++;
  }
  return _at > from ? [_s substringWithRange:NSMakeRange(from, _at - from)] : nil;
}
- (BOOL)_apxNumber:(double *)n {
  [self _apxSpace];
  NSScanner *scanner = [NSScanner scannerWithString:_s];
  scanner.scanLocation = _at;
  if (![scanner scanDouble:n] || !isfinite(*n)) return NO;
  _at = scanner.scanLocation;
  return YES;
}
// $time.today and the like, with a number in parentheses that goes on by so many days, weeks and so on.
- (BOOL)_apxTime:(Value *)v {
  NSString *name = [self _apxName];
  static NSDictionary *units;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    units = @{@"today" : @(NSCalendarUnitDay), @"yesterday" : @(NSCalendarUnitDay), @"this_week" : @(NSCalendarUnitWeekOfYear),
              @"last_week" : @(NSCalendarUnitWeekOfYear), @"this_month" : @(NSCalendarUnitMonth), @"this_year" : @(NSCalendarUnitYear)};
  });
  double by = 0;
  if ([name isEqual:@"iso"]) {
    if (![self _apxTake:@"("]) return NO;
    NSRange end = [_s rangeOfString:@")" options:0 range:NSMakeRange(_at, _s.length - _at)];
    if (end.location == NSNotFound) return NO;
    NSString *text = [[_s substringWithRange:NSMakeRange(_at, end.location - _at)]
        stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@" '\""]];
    _at = NSMaxRange(end);
    NSISO8601DateFormatter *f = [NSISO8601DateFormatter new];
    NSDate *d = [f dateFromString:text];
    if (!d) f.formatOptions = NSISO8601DateFormatWithFullDate, d = [f dateFromString:text];
    v->from = v->to = d.timeIntervalSinceReferenceDate;
    return d != nil;
  }
  if ([self _apxTake:@"("] && (![self _apxNumber:&by] || ![self _apxTake:@")"])) return NO;
  if ([name isEqual:@"now"]) return v->from = v->to = NSDate.timeIntervalSinceReferenceDate + by, YES;
  if (!units[name] || fabs(by) > 1e6) return NO;
  if ([name isEqual:@"yesterday"] || [name isEqual:@"last_week"]) by--;
  NSCalendar *calendar = NSCalendar.currentCalendar;
  NSCalendarUnit unit = [units[name] unsignedIntegerValue];
  NSDate *day = [calendar dateByAddingUnit:unit value:(NSInteger)by toDate:[NSDate date] options:0], *start;
  NSTimeInterval length;
  if (!day || ![calendar rangeOfUnit:unit startDate:&start interval:&length forDate:day]) return NO;
  v->from = start.timeIntervalSinceReferenceDate;
  v->to = v->from + length;
  return YES;
}
- (BOOL)_apxValue:(Value *)v {
  *v = (Value){0};
  if ([self _apxTake:@"$time."]) return [self _apxTime:v];
  unichar quote = _at < _s.length ? [_s characterAtIndex:_at] : 0;
  if (quote != '"' && quote != '\'') {
    BOOL fine = [self _apxNumber:&v->from];
    v->to = v->from;
    return fine;
  }
  NSMutableString *text = [NSMutableString string];
  for (_at++;; _at++) {
    if (_at >= _s.length) return NO;
    unichar c = [_s characterAtIndex:_at];
    if (c == quote) break;
    if (c == '*') c = kAny;
    else if (c == '\\' && ++_at < _s.length) c = [_s characterAtIndex:_at];
    [text appendString:[NSString stringWithCharacters:&c length:1]];
  }
  _at++;
  [_kept addObject:text];
  v->text = text;
  for (; _at < _s.length; _at++) {
    unichar c = [_s characterAtIndex:_at];
    if (c == 'c') v->how |= NSCaseInsensitiveSearch;
    else if (c == 'd') v->how |= NSDiacriticInsensitiveSearch;
    else if (c == 'w' || c == 't') v->words = YES;  // UNDOCUMENTED: what `t` does beyond `w`
    else break;
  }
  return YES;
}
- (Test)_apxOne:(int)depth {
  if (depth > kDeepest) return nil;
  if ([self _apxTake:@"("]) {
    Test inside = [self _apxAll:depth + 1];
    return inside && [self _apxTake:@")"] ? inside : nil;
  }
  NSString *name = [self _apxName];
  if (!name) return nil;
  Value v, high;
  if ([name isEqual:@"InRange"]) {
    if (![self _apxTake:@"("] || !(name = [self _apxName]) || ![self _apxTake:@","] || ![self _apxValue:&v] || ![self _apxTake:@","] ||
        ![self _apxValue:&high] || ![self _apxTake:@")"] || v.text || high.text) return nil;
    return ^BOOL(NSDictionary *a) { return compares(a[name], @">=", nil, v) && compares(a[name], @"<=", nil, high); };
  }
  NSString *op;
  for (NSString *one in @[ @"==", @"!=", @"<=", @">=", @"<", @">" ])
    if (!op && [self _apxTake:one]) op = one;
  if (!op || ![self _apxValue:&v]) return nil;
  BOOL not = [op isEqual:@"!="];
  if (not) op = @"==";
  NSString *text = v.text;
  if (text && ![op isEqual:@"=="]) return nil;  // as documented the others are for numbers and dates
  NSArray *parts = [text componentsSeparatedByString:[NSString stringWithCharacters:&kAny length:1]];
  if ([[parts componentsJoinedByString:@""] isEqual:@""] && parts.count > 1)  // only stars: is there such an attribute?
    return ^BOOL(NSDictionary *a) { return (a[name] != nil) != not; };
  return ^BOOL(NSDictionary *a) {
    Value w = v;
    w.text = text;  // this block keeps it
    return (a[name] && compares(a[name], op, parts, w)) != not;
  };
}
- (Test)_apxBoth:(int)depth {
  Test all = [self _apxOne:depth];
  while (all && [self _apxTake:@"&&"]) {
    Test first = all, second = [self _apxOne:depth];
    all = second ? ^BOOL(NSDictionary *a) { return first(a) && second(a); } : nil;
  }
  return all;
}
- (Test)_apxAll:(int)depth {
  Test all = [self _apxBoth:depth];
  while (all && [self _apxTake:@"||"]) {
    Test first = all, second = [self _apxBoth:depth];
    all = second ? ^BOOL(NSDictionary *a) { return first(a) || second(a); } : nil;
  }
  return all;
}
@end
BOOL (^ApxSearchTest(NSString *query))(NSDictionary *) {
  if (!query.length || query.length > kLongest) return nil;
  ApxSearchReader *r = [ApxSearchReader new];
  r->_s = query;
  r->_kept = [NSMutableArray array];
  Test test = [r _apxAll:0];
  [r _apxSpace];
  return test && r->_at == query.length ? test : nil;
}

// ---- The query ----
NSString *const CSSearchQueryErrorDomain = @"CSSearchQueryErrorDomain";
@implementation CSSearchQueryContext
- (instancetype)init {
  if ((self = [super init])) _fetchAttributes = _filterQueries = @[];
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  CSSearchQueryContext *c = [CSSearchQueryContext new];
  c.fetchAttributes = _fetchAttributes;
  c.filterQueries = _filterQueries;
  c.keyboardLanguage = _keyboardLanguage;
  c.sourceOptions = _sourceOptions;
  return c;
}
@end
@implementation CSSearchQuery {
  NSString *_query;
  CSSearchQueryContext *_context;
  _Atomic BOOL _started, _stopped;
  _Atomic NSUInteger _found;
}
- (instancetype)initWithQueryString:(NSString *)query queryContext:(CSSearchQueryContext *)context {
  if ((self = [super init])) {
    _query = [query copy];
    _context = [context copy] ?: [CSSearchQueryContext new];
    _protectionClasses = @[];
  }
  return self;
}
- (instancetype)initWithQueryString:(NSString *)query attributes:(NSArray<NSString *> *)attributes {
  CSSearchQueryContext *c = [CSSearchQueryContext new];
  c.fetchAttributes = attributes ?: @[];
  return [self initWithQueryString:query queryContext:c];
}
- (BOOL)isCancelled { return _stopped; }
- (NSUInteger)foundItemCount { return _found; }
- (void)cancel { _stopped = YES; }
- (void)start {
  if (atomic_exchange(&_started, YES)) return;  // as documented it runs once
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSMutableArray<Test> *tests = [NSMutableArray array];
    BOOL fine = YES;
    for (NSString *one in [@[ self->_query ?: @"" ] arrayByAddingObjectsFromArray:self->_context.filterQueries]) {
      Test t = ApxSearchTest(one);
      if (t) [tests addObject:t];
      else fine = NO;
    }
    NSSet *names = [NSSet setWithArray:self->_context.fetchAttributes];
    NSMutableArray *batch = [NSMutableArray array];
    void (^give)(void) = ^{
      if (batch.count && !self->_stopped) {
        self->_found += batch.count;
        if (self.foundItemsHandler) self.foundItemsHandler([batch copy]);
      }
      [batch removeAllObjects];
    };
    if (fine)
      for (NSDictionary *r in ApxIndexed()) {
        if (self->_stopped) break;
        @autoreleasepool {
          BOOL all = YES;
          for (Test t in tests) all = all && t(r[@"attributes"]);
          if (all) [batch addObject:ApxIndexedItem(r, names)];
          if (batch.count == 100) give();
        }
      }
    give();
    if (!self.completionHandler) return;
    NSInteger code = !fine ? CSSearchQueryErrorCodeInvalidQuery : self->_stopped ? CSSearchQueryErrorCodeCancelled : 0;
    self.completionHandler(code ? [NSError errorWithDomain:CSSearchQueryErrorDomain code:code userInfo:nil] : nil);
  });
}
@end
