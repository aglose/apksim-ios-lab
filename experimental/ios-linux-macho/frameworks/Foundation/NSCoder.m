// NSCoder: the abstract class. A subclass has the six primitives of keyed coding or the two of sequential coding; the
// rest is built on them. APX_NO_ARC
#import "Foundation_Private.h"

#define ABSTRACT \
  APXRaise(NSInvalidArgumentException, @"*** %@: only defined for abstract class.  Define %@!", \
           [NSString stringWithFormat:@"-[%s %s]", "NSCoder", sel_getName(_cmd)], APXMethodName(self, _cmd))
@implementation NSCoder
- (void)encodeValueOfObjCType:(const char *)type at:(const void *)p { ABSTRACT; }
- (void)decodeValueOfObjCType:(const char *)type at:(void *)p size:(NSUInteger)size { [self decodeValueOfObjCType:type at:p]; }
- (void)decodeValueOfObjCType:(const char *)type at:(void *)p { ABSTRACT; }
- (void)encodeDataObject:(NSData *)data { ABSTRACT; }
- (NSData *)decodeDataObject { ABSTRACT; }
- (NSInteger)versionForClassName:(NSString *)name { ABSTRACT; }
@end
static NSError *corrupt(NSString *why) {
  return [NSError errorWithDomain:NSCocoaErrorDomain code:NSCoderReadCorruptError userInfo:@{@"NSDebugDescription" : why}];
}
@implementation NSCoder (NSExtendedCoder)
- (void)encodeObject:(id)o { [self encodeValueOfObjCType:"@" at:&o]; }
- (void)encodeRootObject:(id)o { [self encodeObject:o]; }
- (void)encodeConditionalObject:(id)o { [self encodeObject:o]; }
- (void)encodeBycopyObject:(id)o { [self encodeObject:o]; }
- (id)decodeObject {
  id o = nil;
  [self decodeValueOfObjCType:"@" at:&o size:sizeof o];  // +1
  return [o autorelease];
}
- (void)encodeArrayOfObjCType:(const char *)type count:(NSUInteger)n at:(const void *)p {
  NSUInteger size = APXTypeSize(type, NULL, NULL);
  for (NSUInteger i = 0; i < n; i++) [self encodeValueOfObjCType:type at:(const char *)p + i * size];
}
- (void)decodeArrayOfObjCType:(const char *)type count:(NSUInteger)n at:(void *)p {
  NSUInteger size = APXTypeSize(type, NULL, NULL);
  for (NSUInteger i = 0; i < n; i++) [self decodeValueOfObjCType:type at:(char *)p + i * size size:size];
}
- (void)encodeBytes:(const void *)p length:(NSUInteger)n { [self encodeDataObject:[NSData dataWithBytes:p length:n]]; }
- (unsigned)systemVersion { return 2000; }
- (BOOL)allowsKeyedCoding { return NO; }
- (BOOL)requiresSecureCoding { return NO; }
- (NSSet *)allowedClasses { return nil; }
- (NSDecodingFailurePolicy)decodingFailurePolicy { return NSDecodingFailurePolicyRaiseException; }
- (NSError *)error { return nil; }

- (void)encodeObject:(id)o forKey:(NSString *)key { ABSTRACT; }
- (void)encodeConditionalObject:(id)o forKey:(NSString *)key { ABSTRACT; }
- (void)encodeBool:(BOOL)v forKey:(NSString *)key { ABSTRACT; }
- (void)encodeInt:(int)v forKey:(NSString *)key { [self encodeInt32:v forKey:key]; }
- (void)encodeInt32:(int32_t)v forKey:(NSString *)key { ABSTRACT; }
- (void)encodeInt64:(int64_t)v forKey:(NSString *)key { ABSTRACT; }
- (void)encodeInteger:(NSInteger)v forKey:(NSString *)key { [self encodeInt64:v forKey:key]; }
- (void)encodeFloat:(float)v forKey:(NSString *)key { ABSTRACT; }
- (void)encodeDouble:(double)v forKey:(NSString *)key { ABSTRACT; }
- (void)encodeBytes:(const uint8_t *)p length:(NSUInteger)n forKey:(NSString *)key { ABSTRACT; }
- (BOOL)containsValueForKey:(NSString *)key { ABSTRACT; }
- (id)decodeObjectForKey:(NSString *)key { ABSTRACT; }
- (BOOL)decodeBoolForKey:(NSString *)key { ABSTRACT; }
- (int)decodeIntForKey:(NSString *)key { return [self decodeInt32ForKey:key]; }
- (int32_t)decodeInt32ForKey:(NSString *)key { ABSTRACT; }
- (int64_t)decodeInt64ForKey:(NSString *)key { ABSTRACT; }
- (NSInteger)decodeIntegerForKey:(NSString *)key { return [self decodeInt64ForKey:key]; }
- (float)decodeFloatForKey:(NSString *)key { ABSTRACT; }
- (double)decodeDoubleForKey:(NSString *)key { ABSTRACT; }
- (const uint8_t *)decodeBytesForKey:(NSString *)key returnedLength:(NSUInteger *)n { ABSTRACT; }

- (void)failWithError:(NSError *)error {
  if ([self decodingFailurePolicy] == NSDecodingFailurePolicyRaiseException)
    APXRaise(@"NSInvalidUnarchiveOperationException", @"%@", [[error userInfo] objectForKey:@"NSDebugDescription"] ?: [error description]);
}
static id checked(NSCoder *self, id o, NSSet *classes, NSString *key) {
  if (!o || !classes) return o;
  for (Class c in classes) if ([o isKindOfClass:c]) return o;
  [self failWithError:corrupt([NSString stringWithFormat:@"value for key '%@' was of unexpected class '%@'. Allowed classes are '%@'.", key,
                                                         [o class], classes])];
  return nil;
}
- (id)decodeObjectOfClasses:(NSSet *)classes forKey:(NSString *)key { return checked(self, [self decodeObjectForKey:key], classes, key); }
- (id)decodeObjectOfClass:(Class)c forKey:(NSString *)key {
  return [self decodeObjectOfClasses:c ? [NSSet setWithObject:c] : nil forKey:key];
}
- (NSArray *)decodeArrayOfObjectsOfClasses:(NSSet *)classes forKey:(NSString *)key {
  NSArray *a = [self decodeObjectOfClasses:[classes setByAddingObject:[NSArray class]] forKey:key];
  if (a && ![a isKindOfClass:[NSArray class]]) return checked(self, a, [NSSet setWithObject:[NSArray class]], key);
  for (id o in a) if (!checked(self, o, classes, key)) return nil;
  return a;
}
- (NSArray *)decodeArrayOfObjectsOfClass:(Class)c forKey:(NSString *)key {
  return [self decodeArrayOfObjectsOfClasses:[NSSet setWithObject:c] forKey:key];
}
- (NSDictionary *)decodeDictionaryWithKeysOfClass:(Class)kc objectsOfClass:(Class)oc forKey:(NSString *)key {
  NSDictionary *d = [self decodeObjectOfClasses:[NSSet setWithObjects:kc, oc, [NSDictionary class], nil] forKey:key];
  if (d && ![d isKindOfClass:[NSDictionary class]]) return checked(self, d, [NSSet setWithObject:[NSDictionary class]], key);
  for (id k in d)
    if (!checked(self, k, [NSSet setWithObject:kc], key) || !checked(self, [d objectForKey:k], [NSSet setWithObject:oc], key)) return nil;
  return d;
}
- (id)decodeTopLevelObjectOfClass:(Class)c forKey:(NSString *)key error:(NSError **)error {
  id o = [self decodeObjectOfClass:c forKey:key];
  if (error) *error = o ? nil : [self error];
  return o;
}
- (id)decodePropertyListForKey:(NSString *)key {
  return [self decodeObjectOfClasses:[NSSet setWithObjects:[NSString class], [NSNumber class], [NSData class], [NSDate class], [NSArray class],
                                                           [NSDictionary class], nil] forKey:key];
}
@end
