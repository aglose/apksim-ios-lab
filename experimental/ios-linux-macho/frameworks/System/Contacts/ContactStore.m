// The app's address book: one file in its container, with every contact as an archive.
#import "Contacts_Private.h"

enum { kMostContacts = 20000, kMostBytes = 64 << 20 };
static os_unfair_lock gLock = OS_UNFAIR_LOCK_INIT;
static NSArray<CNContact *> *gAll;  // as they were added; replaced as a whole, never changed

// With the lock held.
static void load(void) {
  NSMutableArray *all = [NSMutableArray array];
  NSArray *kept = ApxStoreRead(@"contacts");
  if ([kept isKindOfClass:[NSArray class]])
    for (NSData *d in kept) {
      if (![d isKindOfClass:[NSData class]] || all.count >= kMostContacts) continue;
      CNContact *c = [NSKeyedUnarchiver unarchivedObjectOfClass:[CNContact class] fromData:d error:NULL];
      if (c) [all addObject:c];
    }
  gAll = all;
}
__attribute__((constructor)) static void keep(void) { ApxStoreKeep(&gLock, load); }
NSArray<CNContact *> *ApxContactsAll(void) {
  os_unfair_lock_lock(&gLock);
  if (!gAll) load();
  NSArray *all = gAll;
  os_unfair_lock_unlock(&gLock);
  return all;
}

static BOOL refuse(NSError **error, CNErrorCode code, NSString *why, NSArray *records) {
  NSMutableDictionary *info = [NSMutableDictionary dictionaryWithObject:why forKey:NSLocalizedDescriptionKey];
  if (records) {
    info[CNErrorUserInfoAffectedRecordsKey] = records;
    info[CNErrorUserInfoAffectedRecordIdentifiersKey] = [records valueForKey:@"identifier"];
  }
  if (error) *error = [NSError errorWithDomain:CNErrorDomain code:code userInfo:info];
  return NO;
}

@implementation CNContainer
- (NSString *)identifier { return ApxContactContainer; }
- (NSString *)name { return @""; }
- (CNContainerType)type { return CNContainerTypeLocal; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[CNContainer class]]; }
- (NSUInteger)hash { return 1; }
+ (NSPredicate *)predicateForContainersWithIdentifiers:(NSArray *)identifiers {
  return [NSPredicate predicateWithValue:[identifiers containsObject:ApxContactContainer]];
}
+ (NSPredicate *)predicateForContainerOfContactWithIdentifier:(NSString *)identifier {
  return [NSPredicate predicateWithBlock:^BOOL(id container, NSDictionary *bindings) {
    return [[ApxContactsAll() valueForKey:@"identifier"] containsObject:identifier];
  }];
}
@end

@implementation CNSaveRequest {
 @package
  NSMutableArray<NSArray *> *_changes;  // a word and a contact
}
- (instancetype)init {
  if ((self = [super init])) _changes = [NSMutableArray array];
  return self;
}
- (void)addContact:(CNMutableContact *)contact toContainerWithIdentifier:(NSString *)identifier {
  // The only other containers that there could be are those of accounts.
  if (contact) [_changes addObject:@[ !identifier || [identifier isEqual:ApxContactContainer] ? @"add" : @"lost", contact ]];
}
- (void)updateContact:(CNMutableContact *)contact { if (contact) [_changes addObject:@[ @"update", contact ]]; }
- (void)deleteContact:(CNMutableContact *)contact { if (contact) [_changes addObject:@[ @"delete", contact ]]; }
@end

@implementation CNContactStore
+ (CNAuthorizationStatus)authorizationStatusForEntityType:(CNEntityType)type {
  NSInteger a = ApxPermission(@"contacts");
  return !a      ? CNAuthorizationStatusNotDetermined
         : a > 0 ? CNAuthorizationStatusAuthorized
                 : CNAuthorizationStatusDenied;
}
- (void)requestAccessForEntityType:(CNEntityType)type completionHandler:(void (^)(BOOL, NSError *))handler {
  ApxPermissionAskSimple(@"contacts", @"NSContactsUsageDescription", @"Access Your Contacts", ^(NSInteger a) {
    NSError *error = nil;
    if (a <= 0) refuse(&error, CNErrorCodeAuthorizationDenied, @"Access Denied", nil);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{ if (handler) handler(a > 0, error); });
  });
}
- (BOOL)_apxAllowed:(NSError **)error {
  if ([CNContactStore authorizationStatusForEntityType:CNEntityTypeContacts] == CNAuthorizationStatusAuthorized)
    return YES;
  return refuse(error, CNErrorCodeAuthorizationDenied, @"Access Denied", nil);
}
- (NSArray *)unifiedContactsMatchingPredicate:(NSPredicate *)predicate
                                  keysToFetch:(NSArray *)keys
                                        error:(NSError **)error {
  if (![self _apxAllowed:error]) return nil;
  NSMutableArray *found = [NSMutableArray array];
  NSSet *names = ApxContactKeys(keys);
  for (CNContact *c in ApxContactsAll())
    if (!predicate || [predicate evaluateWithObject:c]) [found addObject:[c _apxWithKeys:names as:[CNContact class]]];
  return found;
}
- (CNContact *)unifiedContactWithIdentifier:(NSString *)identifier keysToFetch:(NSArray *)keys error:(NSError **)error {
  if (![self _apxAllowed:error]) return nil;
  for (CNContact *c in ApxContactsAll())
    if ([c.identifier isEqual:identifier]) return [c _apxWithKeys:ApxContactKeys(keys) as:[CNContact class]];
  refuse(error, CNErrorCodeRecordDoesNotExist, @"Updated Record Does Not Exist", nil);
  return nil;
}
- (BOOL)enumerateContactsWithFetchRequest:(CNContactFetchRequest *)request
                                    error:(NSError **)error
                               usingBlock:(void (^)(CNContact *, BOOL *))block {
  if (![self _apxAllowed:error]) return NO;
  NSArray<CNContact *> *all = ApxContactsAll();
  if (request.sortOrder != CNContactSortOrderNone)
    all = [all sortedArrayWithOptions:NSSortStable usingComparator:[CNContact comparatorForNameSortOrder:request.sortOrder]];
  NSSet *names = ApxContactKeys(request.keysToFetch);
  Class type = request.mutableObjects ? [CNMutableContact class] : [CNContact class];
  BOOL stop = NO;
  for (CNContact *c in all) {
    if (request.predicate && ![request.predicate evaluateWithObject:c]) continue;
    @autoreleasepool { block([c _apxWithKeys:names as:type], &stop); }
    if (stop) break;
  }
  return YES;
}
- (NSArray *)containersMatchingPredicate:(NSPredicate *)predicate error:(NSError **)error {
  if (![self _apxAllowed:error]) return nil;
  CNContainer *only = [CNContainer new];
  return !predicate || [predicate evaluateWithObject:only] ? @[ only ] : @[];
}
- (NSString *)defaultContainerIdentifier { return ApxContactContainer; }

// All of the request or nothing.
- (BOOL)executeSaveRequest:(CNSaveRequest *)request error:(NSError **)error {
  if (![self _apxAllowed:error]) return NO;
  if (!request->_changes.count) return YES;
  ApxContactsAll();
  os_unfair_lock_lock(&gLock);
  NSMutableArray<CNContact *> *all = [gAll mutableCopy];
  NSMutableDictionary<NSString *, NSNumber *> *places = [NSMutableDictionary dictionary];
  for (NSUInteger i = 0; i < all.count; i++) places[all[i].identifier] = @(i);
  NSMutableIndexSet *gone = [NSMutableIndexSet indexSet];
  CNErrorCode code = 0;
  NSString *why;
  CNContact *who;
  for (NSArray *change in request->_changes) {
    CNContact *c = change[1];
    NSString *what = change[0];
    NSNumber *place = places[c.identifier];
    who = c;
    if ([what isEqual:@"lost"]) code = CNErrorCodeRecordDoesNotExist, why = @"There is no such container.";
    else if ([what isEqual:@"add"]) {
      if (place) code = CNErrorCodeInsertedRecordAlreadyExists, why = @"The contact is already there.";
      else if (all.count >= kMostContacts) code = CNErrorCodePolicyViolation, why = @"There are too many contacts.";
      else {
        places[c.identifier] = @(all.count);
        [all addObject:[c _apxWhole]];
      }
    } else if (!place) code = CNErrorCodeRecordDoesNotExist, why = @"Updated Record Does Not Exist";
    else if ([what isEqual:@"update"]) all[place.unsignedIntegerValue] = [all[place.unsignedIntegerValue] _apxChangedBy:c];
    else {
      [gone addIndex:place.unsignedIntegerValue];
      places[c.identifier] = nil;
    }
    if (code) break;
  }
  [all removeObjectsAtIndexes:gone];
  NSMutableArray *kept = [NSMutableArray array];
  NSUInteger bytes = 0;
  if (!code)
    for (CNContact *c in all) {
      NSData *d = [NSKeyedArchiver archivedDataWithRootObject:c requiringSecureCoding:YES error:NULL];
      bytes += d.length;
      if (!d || bytes > kMostBytes) {
        code = d ? CNErrorCodePolicyViolation : CNErrorCodeDataAccessError, who = c;
        why = d ? @"The contacts take too much room." : @"The contact has a value that cannot be saved.";
        break;
      }
      [kept addObject:d];
    }
  if (!code && !ApxStoreWrite(@"contacts", kept)) code = CNErrorCodeDataAccessError, why = @"The contacts could not be saved.";
  if (!code) gAll = all;
  os_unfair_lock_unlock(&gLock);
  if (code) return refuse(error, code, why, @[ who ]);
  ApxOnMain(^{ [NSNotificationCenter.defaultCenter postNotificationName:CNContactStoreDidChangeNotification object:nil]; });
  return YES;
}
@end
