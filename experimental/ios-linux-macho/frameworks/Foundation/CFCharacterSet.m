// CFCharacterSet over NSCharacterSet.
#import <CoreFoundation/CoreFoundation.h>
#import <Foundation/Foundation.h>

static NSCharacterSet *set(CFCharacterSetRef s) { return (__bridge NSCharacterSet *)s; }
static NSMutableCharacterSet *own(CFMutableCharacterSetRef s) { return (__bridge NSMutableCharacterSet *)s; }
#define KEEP(object) CFBridgingRetain(object)

CFTypeID CFCharacterSetGetTypeID(void) {
  static CFTypeID type;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ type = CFGetTypeID((__bridge CFTypeRef)[NSCharacterSet letterCharacterSet]); });
  return type;
}
CFCharacterSetRef CFCharacterSetGetPredefined(CFCharacterSetPredefinedSet which) {
  static NSArray *all;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    all = @[
      [NSCharacterSet controlCharacterSet], [NSCharacterSet whitespaceCharacterSet],
      [NSCharacterSet whitespaceAndNewlineCharacterSet], [NSCharacterSet decimalDigitCharacterSet],
      [NSCharacterSet letterCharacterSet], [NSCharacterSet lowercaseLetterCharacterSet],
      [NSCharacterSet uppercaseLetterCharacterSet], [NSCharacterSet nonBaseCharacterSet],
      [NSCharacterSet decomposableCharacterSet], [NSCharacterSet alphanumericCharacterSet],
      [NSCharacterSet punctuationCharacterSet], [NSCharacterSet illegalCharacterSet],
      [NSCharacterSet capitalizedLetterCharacterSet], [NSCharacterSet symbolCharacterSet],
      [NSCharacterSet newlineCharacterSet]
    ];
  });
  return which >= 1 && which <= (CFIndex)all.count ? (__bridge CFCharacterSetRef)all[which - 1] : NULL;
}
CFCharacterSetRef CFCharacterSetCreateWithCharactersInRange(CFAllocatorRef a, CFRange r) {
  return KEEP([NSCharacterSet characterSetWithRange:NSMakeRange(r.location, r.length)]);
}
CFCharacterSetRef CFCharacterSetCreateWithCharactersInString(CFAllocatorRef a, CFStringRef s) {
  return KEEP([NSCharacterSet characterSetWithCharactersInString:(__bridge NSString *)s]);
}
CFCharacterSetRef CFCharacterSetCreateInvertedSet(CFAllocatorRef a, CFCharacterSetRef s) {
  return KEEP([set(s) invertedSet]);
}
CFMutableCharacterSetRef CFCharacterSetCreateMutable(CFAllocatorRef a) {
  return (CFMutableCharacterSetRef)KEEP([[NSMutableCharacterSet alloc] init]);
}
CFMutableCharacterSetRef CFCharacterSetCreateMutableCopy(CFAllocatorRef a, CFCharacterSetRef s) {
  return (CFMutableCharacterSetRef)KEEP([set(s) mutableCopy]);
}
CFCharacterSetRef CFCharacterSetCreateCopy(CFAllocatorRef a, CFCharacterSetRef s) { return KEEP([set(s) copy]); }
Boolean CFCharacterSetIsCharacterMember(CFCharacterSetRef s, UniChar c) { return [set(s) characterIsMember:c]; }
Boolean CFCharacterSetIsLongCharacterMember(CFCharacterSetRef s, UTF32Char c) {
  return [set(s) longCharacterIsMember:c];
}
void CFCharacterSetAddCharactersInRange(CFMutableCharacterSetRef s, CFRange r) {
  [own(s) addCharactersInRange:NSMakeRange(r.location, r.length)];
}
void CFCharacterSetAddCharactersInString(CFMutableCharacterSetRef s, CFStringRef text) {
  [own(s) addCharactersInString:(__bridge NSString *)text];
}
void CFCharacterSetRemoveCharactersInRange(CFMutableCharacterSetRef s, CFRange r) {
  [own(s) removeCharactersInRange:NSMakeRange(r.location, r.length)];
}
void CFCharacterSetRemoveCharactersInString(CFMutableCharacterSetRef s, CFStringRef text) {
  [own(s) removeCharactersInString:(__bridge NSString *)text];
}
void CFCharacterSetUnion(CFMutableCharacterSetRef s, CFCharacterSetRef other) {
  [own(s) formUnionWithCharacterSet:set(other)];
}
void CFCharacterSetInvert(CFMutableCharacterSetRef s) { [own(s) invert]; }
