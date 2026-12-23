// The keychain: a property list in the app's container, so it goes away with the app's data (on a device it stays).
// Which attributes a class has, what makes an item unique and what is an error is as in Apple's documentation of
// SecItem.
#import <Security/Security.h>
#import "ApxSystem_Private.h"
#import "../LocalAuthentication/Biometrics_Private.h"
#include <CommonCrypto/CommonDigest.h>
#include <os/lock.h>
#define S(name) ((__bridge NSString *)name)

@interface __APXAccessControl : NSObject {
 @public
  NSString *_protection;
  SecAccessControlCreateFlags _flags;
}
@end
@implementation __APXAccessControl
- (CFTypeID)_cfTypeID { return SecAccessControlGetTypeID(); }
- (BOOL)isEqual:(id)o {
  return [o isKindOfClass:[__APXAccessControl class]] && ((__APXAccessControl *)o)->_flags == _flags &&
         [((__APXAccessControl *)o)->_protection isEqual:_protection];
}
- (NSUInteger)hash { return _protection.hash ^ _flags; }
- (NSString *)description {
  return [NSString stringWithFormat:@"<SecAccessControlRef: %@;flags(%lu)>", _protection, _flags];
}
@end
CFTypeID SecAccessControlGetTypeID(void) { return (CFTypeID)(__bridge void *)[__APXAccessControl class]; }
static NSSet *protections(void) {
  return [NSSet setWithObjects:@"ak", @"ck", @"dk", @"akpu", @"aku", @"cku", @"dku", nil];
}
SecAccessControlRef SecAccessControlCreateWithFlags(CFAllocatorRef allocator, CFTypeRef protection,
                                                    SecAccessControlCreateFlags flags, CFErrorRef *error) {
  if (error) *error = NULL;
  if (![protections() containsObject:(__bridge id)protection ?: @""]) {
    if (error)
      *error = (CFErrorRef)CFBridgingRetain([NSError errorWithDomain:NSOSStatusErrorDomain code:errSecParam
                                                            userInfo:nil]);
    return NULL;
  }
  __APXAccessControl *a = [__APXAccessControl new];
  a->_protection = [(__bridge NSString *)protection copy];
  a->_flags = flags;
  return (SecAccessControlRef)CFBridgingRetain(a);
}

// ---- Classes ----
// Attributes by class, the ones that make an item unique first, "|", then the rest. All have the common ones as well.
static NSString *const kCommon = @"agrp sync cdat mdat labl pdmn accc persistref vwht tkid";
static NSDictionary<NSString *, NSArray<NSSet *> *> *classes(void) {  // name: [unique attributes, all attributes]
  static NSDictionary *all;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSDictionary *text = @{
      @"genp" : @"acct svce|desc icmt crtr type scrp invi nega cusi prot gena",
      @"inet" : @"acct sdmn srvr ptcl atyp port path|desc icmt crtr type scrp invi nega cusi prot",
      @"cert" : @"ctyp issr slnr|cenc subj skid pkhh alis",
      @"keys" :
          @"kcls klbl atag crtr type bsiz esiz|perm priv modi sens asen extr next encr decr drve sign vrfy wrap unwp "
          @"snrc vyrc",
      @"idnt" :
          @"ctyp issr slnr|cenc subj skid pkhh kcls klbl atag type bsiz esiz perm encr decr drve sign vrfy wrap unwp",
    };
    NSMutableDictionary *out = [NSMutableDictionary dictionary];
    for (NSString *name in text) {
      NSArray *halves = [text[name] componentsSeparatedByString:@"|"];
      NSMutableSet *unique = [NSMutableSet setWithArray:[halves[0] componentsSeparatedByString:@" "]],
                   *every = [unique mutableCopy];
      [unique addObjectsFromArray:@[ @"agrp", @"sync" ]];
      [every addObjectsFromArray:[halves[1] componentsSeparatedByString:@" "]];
      [every addObjectsFromArray:[kCommon componentsSeparatedByString:@" "]];
      out[name] = @[ unique, every ];
    }
    all = out;
  });
  return all;
}

// ---- Storage ----
// An item is a dictionary of its attributes, v_Data, class, rowid and what an app does not see: accf, the flags of
// accc.
static os_unfair_lock gLock = OS_UNFAIR_LOCK_INIT;
static NSMutableArray<NSMutableDictionary *> *gItems;
static long long gNextRow;
static void load(void) {
  NSDictionary *saved = ApxStoreRead(@"keychain");
  gItems = [NSMutableArray array];
  for (NSDictionary *d in saved[@"items"]) [gItems addObject:[d mutableCopy]];
  gNextRow = MAX(1, [saved[@"next"] longLongValue]);
}
__attribute__((constructor)) static void keep(void) { ApxStoreKeep(&gLock, load); }
static NSMutableArray<NSMutableDictionary *> *items(void) {
  if (!gItems) load();
  return gItems;
}
static void save(void) { ApxStoreWrite(@"keychain", @{@"next" : @(gNextRow), @"items" : gItems}); }
static NSString *group(void) {
  return [@"APKSIM0000." stringByAppendingString:[NSBundle mainBundle].bundleIdentifier ?: @"app"];
}
static NSData *reference(NSDictionary *item) {  // the class and the row, as on iOS
  uint64_t row = __builtin_bswap64([item[@"rowid"] unsignedLongLongValue]);
  NSMutableData *d = [[item[@"class"] dataUsingEncoding:NSASCIIStringEncoding] mutableCopy];
  [d appendBytes:&row length:8];
  return d;
}

// ---- Queries ----
typedef struct {
  OSStatus status;
  __strong NSString *kind;
  __strong NSMutableDictionary *attributes;  // what an item has, or must have
  __strong NSData *data, *reference;
  __strong NSArray *itemList;
  NSInteger limit;  // -1: all; 0: not given
  BOOL wantsData, wantsAttributes, wantsRef, wantsReference, anySync, ignoresCase, matches, silent, skips;
} Query;
static BOOL yes(id v) { return [v respondsToSelector:@selector(boolValue)] && [v boolValue]; }
static BOOL validValue(NSString *key, id v) {
  static NSSet *data, *numbers, *dates;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    data = [NSSet setWithArray:@[ @"gena", @"issr", @"slnr", @"subj", @"skid", @"pkhh" ]];
    numbers = [NSSet setWithArray:@[ @"port", @"bsiz", @"esiz", @"crtr", @"invi", @"nega", @"ctyp", @"cenc" ]];
    dates = [NSSet setWithArray:@[ @"cdat", @"mdat" ]];
  });
  BOOL string = [v isKindOfClass:[NSString class]], number = [v isKindOfClass:[NSNumber class]];
  if ([dates containsObject:key]) return [v isKindOfClass:[NSDate class]];
  if ([data containsObject:key]) return [v isKindOfClass:[NSData class]] || string;
  if ([key isEqualToString:@"sync"] || [numbers containsObject:key]) return number || string;
  return string || number || [v isKindOfClass:[NSData class]];
}
static Query parse(CFDictionaryRef dictionary, BOOL hasClass) {
  Query q = {.attributes = [NSMutableDictionary dictionary]};
  NSDictionary *d = (__bridge NSDictionary *)dictionary;
  q.reference = d[S(kSecValuePersistentRef)];
  q.kind = d[S(kSecClass)];
  if (hasClass && !q.kind && [q.reference isKindOfClass:[NSData class]] && q.reference.length == 12)
    q.kind = [[NSString alloc] initWithData:[q.reference subdataWithRange:NSMakeRange(0, 4)]
                                   encoding:NSASCIIStringEncoding];
  NSSet *known = classes()[q.kind ?: @""][1];
  if (hasClass && !known) {
    q.status = q.kind ? errSecNoSuchClass : errSecParam;
    return q;
  }
  for (id key in d) {
    id v = d[key];
    if (![key isKindOfClass:[NSString class]]) {
      q.status = errSecParam;
    } else if ([key isEqual:S(kSecClass)]) {
      if (!hasClass) q.status = errSecParam;
    } else if ([key hasPrefix:@"r_"]) {
      if ([key isEqual:S(kSecReturnData)]) q.wantsData = yes(v);
      else if ([key isEqual:S(kSecReturnAttributes)]) q.wantsAttributes = yes(v);
      else if ([key isEqual:S(kSecReturnRef)]) q.wantsRef = yes(v);
      else if ([key isEqual:S(kSecReturnPersistentRef)]) q.wantsReference = yes(v);
    } else if ([key hasPrefix:@"m_"]) {
      if ([key isEqual:S(kSecMatchLimit)]) {
        if ([v isEqual:S(kSecMatchLimitAll)]) q.limit = -1;
        else if ([v isEqual:S(kSecMatchLimitOne)]) q.limit = 1;
        else if ([v isKindOfClass:[NSNumber class]] && [v integerValue] > 0) q.limit = [v integerValue];
        else q.status = errSecParam;
        continue;
      }
      q.matches = YES;
      if ([key isEqual:S(kSecMatchCaseInsensitive)]) q.ignoresCase = yes(v);
      else if ([key isEqual:S(kSecMatchItemList)]) q.itemList = v;
      else apx_gap("SecItem: the kSecMatch keys for certificates (policy, issuers, subject, date, trust)");
    } else if ([key hasPrefix:@"u_"] || [key isEqual:S(kSecUseDataProtectionKeychain)]) {
      if ([v isEqual:S(kSecUseAuthenticationUIFail)] || ([key isEqual:S(kSecUseNoAuthenticationUI)] && yes(v)))
        q.silent = YES;
      if ([v isEqual:S(kSecUseAuthenticationUISkip)]) q.silent = q.skips = YES;
    } else if ([key isEqual:S(kSecValueData)]) {
      if ([v isKindOfClass:[NSData class]]) q.data = v;
      else q.status = errSecParam;
    } else if ([key isEqual:S(kSecValueRef)]) {
      apx_gap("SecItem: kSecValueRef (certificates, keys and identities as items)");
      q.status = errSecUnimplemented;
    } else if ([key isEqual:S(kSecValuePersistentRef)]) {
      if (![v isKindOfClass:[NSData class]]) q.status = errSecParam;
    } else if (known && ![known containsObject:key]) {
      q.status = errSecNoSuchAttr;
    } else if ([key isEqual:S(kSecAttrSynchronizable)] && [v isEqual:S(kSecAttrSynchronizableAny)]) {
      q.anySync = YES;
    } else if ([key isEqual:S(kSecAttrAccessControl)]) {
      if ([v isKindOfClass:[__APXAccessControl class]]) {
        q.attributes[@"pdmn"] = ((__APXAccessControl *)v)->_protection;
        q.attributes[@"accf"] = @(((__APXAccessControl *)v)->_flags);
      } else {
        q.status = errSecParam;
      }
    } else if (!validValue(key, v) || ([key isEqual:S(kSecAttrAccessible)] && ![protections() containsObject:v])) {
      q.status = errSecParam;
    } else {
      q.attributes[key] = [key isEqual:S(kSecAttrSynchronizable)] ? @(yes(v) ? 1 : 0) : [v copy];
    }
    if (q.status) return q;
  }
  if (d[S(kSecAttrAccessControl)] && d[S(kSecAttrAccessible)]) q.status = errSecParam;  // one or the other
  return q;
}
static BOOL sameValue(id a, id b, BOOL ignoresCase) {
  if ([a isEqual:b]) return YES;
  if ([a isKindOfClass:[NSNumber class]] && [b isKindOfClass:[NSString class]]) return [[a stringValue] isEqual:b];
  if ([a isKindOfClass:[NSString class]] && [b isKindOfClass:[NSNumber class]]) return [a isEqual:[b stringValue]];
  if (![a isKindOfClass:[NSString class]] || ![b isKindOfClass:[NSString class]]) return NO;
  return ignoresCase && [a caseInsensitiveCompare:b] == NSOrderedSame;
}
static NSMutableArray<NSMutableDictionary *> *matching(Query *q) {  // in the order they were added
  NSMutableArray *found = [NSMutableArray array];
  for (NSMutableDictionary *item in items()) {
    if (![item[@"class"] isEqual:q->kind]) continue;
    if (q->reference && ![reference(item) isEqual:q->reference]) continue;
    if (q->itemList && ![q->itemList containsObject:reference(item)]) continue;
    if (q->data && ![q->data isEqual:item[@"v_Data"]]) continue;
    // Items that synchronize are found only when asked for.
    if (!q->anySync && !q->reference && [item[@"sync"] intValue] != [q->attributes[@"sync"] intValue]) continue;
    BOOL same = YES;
    for (NSString *key in q->attributes)
      if (![key isEqualToString:@"sync"] && !sameValue(item[key], q->attributes[key], q->ignoresCase)) same = NO;
    if (same) [found addObject:item];
  }
  return found;
}
static BOOL collides(NSDictionary *item) {  // with another item's unique attributes
  for (NSDictionary *other in items()) {
    if (other == item || ![other[@"class"] isEqual:item[@"class"]]) continue;
    BOOL same = YES;
    for (NSString *key in classes()[item[@"class"]][0])
      if (other[key] != item[key] && !sameValue(other[key], item[key], NO)) same = NO;
    if (same) return YES;
  }
  return NO;
}
static id resultFor(Query *q, NSDictionary *item) {
  int kinds = q->wantsData + q->wantsAttributes + q->wantsReference + q->wantsRef;
  if (q->wantsRef) apx_gap("SecItem: kSecReturnRef (certificates, keys and identities as objects)");
  if (kinds == 1 && q->wantsData) return item[@"v_Data"] ?: [NSData data];
  if (kinds == 1 && q->wantsReference) return reference(item);
  NSMutableDictionary *out = [NSMutableDictionary dictionary];
  if (q->wantsAttributes) {
    for (NSString *key in item)
      if (![@[ @"class", @"rowid", @"v_Data", @"accf" ] containsObject:key]) out[key] = item[key];
    if (item[@"accf"]) {
      __APXAccessControl *a = [__APXAccessControl new];
      a->_protection = item[@"pdmn"];
      a->_flags = [item[@"accf"] unsignedLongValue];
      out[@"accc"] = a;
    }
    NSData *data = item[@"v_Data"] ?: [NSData data];
    uint8_t sha[CC_SHA1_DIGEST_LENGTH];
    CC_SHA1(data.bytes, (CC_LONG)data.length, sha);
    out[@"sha1"] = [NSData dataWithBytes:sha length:sizeof sha];
  }
  if (q->wantsRef) out[S(kSecClass)] = item[@"class"];
  if (q->wantsData && item[@"v_Data"]) out[S(kSecValueData)] = item[@"v_Data"];
  if (q->wantsReference) out[S(kSecValuePersistentRef)] = reference(item);
  return out;
}
static BOOL returns(Query *q) { return q->wantsData || q->wantsAttributes || q->wantsRef || q->wantsReference; }

// ---- The four functions ----
OSStatus SecItemAdd(CFDictionaryRef attributes, CFTypeRef *result) {
  if (!attributes) return errSecParam;
  Query q = parse(attributes, YES);
  if (q.status) return q.status;
  if (q.limit || q.matches || q.reference) return errSecParam;  // kSecAttrSynchronizableAny is as if nothing was said
  if (([q.kind isEqual:@"cert"] || [q.kind isEqual:@"idnt"]) && !q.data) return errSecParam;
  NSMutableDictionary *item = [q.attributes mutableCopy];
  NSDate *now = [NSDate date];
  item[@"class"] = q.kind;
  item[@"v_Data"] = [q.data copy];
  item[@"cdat"] = item[@"cdat"] ?: now;
  item[@"mdat"] = item[@"mdat"] ?: now;
  item[@"pdmn"] = item[@"pdmn"] ?: @"ak";
  item[@"agrp"] = item[@"agrp"] ?: group();
  item[@"sync"] = item[@"sync"] ?: @0;
  // Password items have these even if the app gives none.
  for (NSString *key in [q.kind isEqual:@"genp"] ? @[ @"acct", @"svce" ] : [q.kind isEqual:@"inet"]
           ? @[ @"acct", @"sdmn", @"srvr", @"ptcl", @"atyp", @"path" ] : @[])
    item[key] = item[key] ?: @"";
  if ([q.kind isEqual:@"inet"]) item[@"port"] = item[@"port"] ?: @0;
  OSStatus status = errSecSuccess;
  id out = nil;
  os_unfair_lock_lock(&gLock);
  if (collides(item)) {
    status = errSecDuplicateItem;
  } else {
    item[@"rowid"] = @(gNextRow++);
    [items() addObject:item];
    save();
    if (returns(&q)) out = resultFor(&q, item);
  }
  os_unfair_lock_unlock(&gLock);
  if (result && !status) *result = out ? CFBridgingRetain(out) : NULL;
  return status;
}
// Items behind Face ID or a passcode ask when their data is read.
static OSStatus unlock(Query *q, NSArray<NSDictionary *> *found) {
  BOOL asks = NO;
  for (NSDictionary *item in found)
    asks = asks || ([item[@"accf"] unsignedLongValue] &
                    (kSecAccessControlUserPresence | kSecAccessControlBiometryAny |
                     kSecAccessControlBiometryCurrentSet | kSecAccessControlDevicePasscode));
  if (!asks || !q->wantsData) return errSecSuccess;
  if (q->silent) return errSecInteractionNotAllowed;
  switch (ApxBiometricsWait()) {
    case ApxBiometricsMatch: return errSecSuccess;
    case ApxBiometricsCancel: return errSecUserCanceled;
    default: return errSecAuthFailed;
  }
}
OSStatus SecItemCopyMatching(CFDictionaryRef query, CFTypeRef *result) {
  if (!query) return errSecParam;
  Query q = parse(query, YES);
  if (q.status) return q.status;
  if (result) *result = NULL;
  NSMutableArray *out = [NSMutableArray array], *copies = [NSMutableArray array];
  os_unfair_lock_lock(&gLock);
  NSArray<NSMutableDictionary *> *found = matching(&q);
  NSUInteger limit = q.limit < 0 ? NSUIntegerMax : MAX(1, q.limit);
  if (found.count > limit) found = [found subarrayWithRange:NSMakeRange(0, limit)];
  for (NSDictionary *item in found) [copies addObject:[item copy]];
  os_unfair_lock_unlock(&gLock);
  if (q.skips) {
    for (NSDictionary *item in [copies copy])
      if ([item[@"accf"] unsignedLongValue]) [copies removeObjectIdenticalTo:item];
  }
  if (!copies.count) return errSecItemNotFound;
  OSStatus status = unlock(&q, copies);
  if (status || !result || !returns(&q)) return status;
  for (NSDictionary *item in copies) [out addObject:resultFor(&q, item)];
  *result = CFBridgingRetain(q.limit < 0 || q.limit > 1 ? out : out[0]);
  return errSecSuccess;
}
OSStatus SecItemUpdate(CFDictionaryRef query, CFDictionaryRef attributesToUpdate) {
  if (!query || !attributesToUpdate) return errSecParam;
  Query q = parse(query, YES), u = parse(attributesToUpdate, NO);
  if (q.status || u.status) return q.status ?: u.status;
  if (returns(&q) || returns(&u) || u.limit || u.matches || u.reference) return errSecParam;
  for (NSString *key in u.attributes)
    if (![classes()[q.kind][1] containsObject:key] && ![key isEqualToString:@"accf"]) return errSecNoSuchAttr;
  OSStatus status = errSecSuccess;
  os_unfair_lock_lock(&gLock);
  NSArray<NSMutableDictionary *> *found = matching(&q);
  if (!found.count) status = errSecItemNotFound;
  NSMutableArray *before = [NSMutableArray array];
  for (NSMutableDictionary *item in found) [before addObject:[item copy]];
  for (NSMutableDictionary *item in found) {
    if (u.attributes[@"pdmn"]) [item removeObjectForKey:@"accf"];
    [item addEntriesFromDictionary:u.attributes];
    if (u.data) item[@"v_Data"] = [u.data copy];
    if (!u.attributes[@"mdat"]) item[@"mdat"] = [NSDate date];
  }
  for (NSMutableDictionary *item in found) if (!status && collides(item)) status = errSecDuplicateItem;
  if (status == errSecDuplicateItem)
    for (NSUInteger i = 0; i < found.count; i++) [found[i] setDictionary:before[i]];
  if (!status) save();
  os_unfair_lock_unlock(&gLock);
  return status;
}
OSStatus SecItemDelete(CFDictionaryRef query) {
  if (!query) return errSecParam;
  Query q = parse(query, YES);
  if (q.status) return q.status;
  if (q.limit > 0) return errSecParam;  // it deletes every match
  os_unfair_lock_lock(&gLock);
  NSArray<NSMutableDictionary *> *found = matching(&q);
  for (NSMutableDictionary *item in found) [items() removeObjectIdenticalTo:item];
  if (found.count) save();
  os_unfair_lock_unlock(&gLock);
  return found.count ? errSecSuccess : errSecItemNotFound;
}

// ---- Random numbers, messages ----
const SecRandomRef kSecRandomDefault = NULL;
int SecRandomCopyBytes(SecRandomRef rnd, size_t count, void *bytes) {
  if (!bytes && count) return errSecParam;
  arc4random_buf(bytes, count);
  return errSecSuccess;
}
CFStringRef SecCopyErrorMessageString(OSStatus status, void *reserved) {
  static const struct { OSStatus status; __unsafe_unretained NSString *text; } texts[] = {
      {errSecSuccess, @"No error."},
      {errSecUnimplemented, @"Function or operation not implemented."},
      {errSecParam, @"One or more parameters passed to a function were not valid."},
      {errSecAllocate, @"Failed to allocate memory."},
      {errSecUserCanceled, @"User canceled the operation."},
      {errSecNotAvailable, @"No keychain is available. You may need to restart your computer."},
      {errSecAuthFailed, @"The user name or passphrase you entered is not correct."},
      {errSecDuplicateItem, @"The specified item already exists in the keychain."},
      {errSecItemNotFound, @"The specified item could not be found in the keychain."},
      {errSecNoSuchAttr, @"The specified attribute does not exist."},
      {errSecNoSuchClass, @"The specified item does not appear to be a valid keychain item."},
      {errSecInteractionNotAllowed, @"User interaction is not allowed."},
      {errSecDecode, @"Unable to decode the provided data."},
      {errSecMissingEntitlement, @"A required entitlement isn't present."},
  };
  for (size_t i = 0; i < sizeof texts / sizeof *texts; i++)
    if (texts[i].status == status) return (CFStringRef)CFBridgingRetain(texts[i].text);
  return (CFStringRef)CFBridgingRetain([NSString stringWithFormat:@"OSStatus %d", (int)status]);
}
