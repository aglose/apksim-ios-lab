// The CFCharacterSet functions, over NSCharacterSet.
#import <CoreFoundation/CFCharacterSet.h>
#import <Foundation/Foundation.h>

#define C(ref) ((__bridge NSCharacterSet *)(ref))
#define M(ref) ((__bridge NSMutableCharacterSet *)(ref))
#define S(ref) ((__bridge NSString *)(ref))
static NSRange range(CFRange r) { return NSMakeRange((NSUInteger)r.location, (NSUInteger)r.length); }

CFCharacterSetRef CFCharacterSetGetPredefined(CFCharacterSetPredefinedSet which) {
  static NSCharacterSet *all[kCFCharacterSetNewline + 1];
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSArray *sets = @[ NSCharacterSet.controlCharacterSet, NSCharacterSet.whitespaceCharacterSet, NSCharacterSet.whitespaceAndNewlineCharacterSet,
                       NSCharacterSet.decimalDigitCharacterSet, NSCharacterSet.letterCharacterSet, NSCharacterSet.lowercaseLetterCharacterSet,
                       NSCharacterSet.uppercaseLetterCharacterSet, NSCharacterSet.nonBaseCharacterSet, NSCharacterSet.decomposableCharacterSet,
                       NSCharacterSet.alphanumericCharacterSet, NSCharacterSet.punctuationCharacterSet, NSCharacterSet.illegalCharacterSet,
                       NSCharacterSet.capitalizedLetterCharacterSet, NSCharacterSet.symbolCharacterSet, NSCharacterSet.newlineCharacterSet ];
    for (NSUInteger i = 0; i < sets.count; i++) all[i + 1] = sets[i];
  });
  return which >= 1 && which <= kCFCharacterSetNewline ? (__bridge CFCharacterSetRef)all[which] : NULL;
}
CFCharacterSetRef CFCharacterSetCreateWithCharactersInRange(CFAllocatorRef a, CFRange r) { return CFBridgingRetain([NSCharacterSet characterSetWithRange:range(r)]); }
CFCharacterSetRef CFCharacterSetCreateWithCharactersInString(CFAllocatorRef a, CFStringRef s) { return CFBridgingRetain([NSCharacterSet characterSetWithCharactersInString:S(s)]); }
CFCharacterSetRef CFCharacterSetCreateInvertedSet(CFAllocatorRef a, CFCharacterSetRef c) { return CFBridgingRetain(C(c).invertedSet); }
CFCharacterSetRef CFCharacterSetCreateCopy(CFAllocatorRef a, CFCharacterSetRef c) { return CFBridgingRetain([C(c) copy]); }
CFMutableCharacterSetRef CFCharacterSetCreateMutable(CFAllocatorRef a) { return (CFMutableCharacterSetRef)CFBridgingRetain([NSMutableCharacterSet new]); }
CFMutableCharacterSetRef CFCharacterSetCreateMutableCopy(CFAllocatorRef a, CFCharacterSetRef c) { return (CFMutableCharacterSetRef)CFBridgingRetain([C(c) mutableCopy]); }
Boolean CFCharacterSetIsCharacterMember(CFCharacterSetRef c, UniChar character) { return [C(c) characterIsMember:character]; }
Boolean CFCharacterSetIsLongCharacterMember(CFCharacterSetRef c, UTF32Char character) { return [C(c) longCharacterIsMember:character]; }
void CFCharacterSetAddCharactersInRange(CFMutableCharacterSetRef c, CFRange r) { [M(c) addCharactersInRange:range(r)]; }
void CFCharacterSetRemoveCharactersInRange(CFMutableCharacterSetRef c, CFRange r) { [M(c) removeCharactersInRange:range(r)]; }
void CFCharacterSetAddCharactersInString(CFMutableCharacterSetRef c, CFStringRef s) { [M(c) addCharactersInString:S(s)]; }
void CFCharacterSetRemoveCharactersInString(CFMutableCharacterSetRef c, CFStringRef s) { [M(c) removeCharactersInString:S(s)]; }
void CFCharacterSetUnion(CFMutableCharacterSetRef c, CFCharacterSetRef other) { [M(c) formUnionWithCharacterSet:C(other)]; }
void CFCharacterSetIntersect(CFMutableCharacterSetRef c, CFCharacterSetRef other) { [M(c) formIntersectionWithCharacterSet:C(other)]; }
void CFCharacterSetInvert(CFMutableCharacterSetRef c) { [M(c) invert]; }
