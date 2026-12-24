#import "Managed_Private.h"

// Append only object identities and changed field names. The history must not
// keep live objects or the contents of deleted rows alive.
NSDictionary *ApxTransaction(NSDictionary *old, NSDictionary *rows, int64_t revision, NSManagedObjectContext *context) {
  NSMutableSet *keys = [NSMutableSet setWithArray:old.allKeys];
  [keys addObjectsFromArray:rows.allKeys];
  NSMutableArray *changes = [NSMutableArray array];
  for (NSString *key in keys) {
    NSDictionary *before = old[key], *after = rows[key];
    if ([before isEqual:after]) continue;
    NSMutableArray *fields = [NSMutableArray array];
    if (before && after) {
      NSMutableSet *names = [NSMutableSet setWithArray:[before[@"values"] allKeys]];
      [names addObjectsFromArray:[after[@"values"] allKeys]];
      for (NSString *name in names)
        if (![before[@"values"][name] isEqual:after[@"values"][name]]) [fields addObject:name];
    }
    [changes addObject:@{@"id":key, @"entity":(before ?: after)[@"entity"], @"fields":fields,
                         @"type":@(!before ? NSPersistentHistoryChangeTypeInsert :
                                   !after ? NSPersistentHistoryChangeTypeDelete : NSPersistentHistoryChangeTypeUpdate)}];
  }
  if (!changes.count) return nil;
  NSMutableDictionary *entry = [@{@"number":@(revision), @"time":NSDate.date, @"changes":changes,
      @"bundle":NSBundle.mainBundle.bundleIdentifier ?: @"", @"process":NSProcessInfo.processInfo.processName} mutableCopy];
  entry[@"name"] = context.name;
  entry[@"author"] = context.transactionAuthor;
  return [entry copy];
}

BOOL ApxValidHistory(NSArray *history, int64_t revision) {
  if (![history isKindOfClass:NSArray.class]) return NO;
  int64_t previous = 0;
  for (NSDictionary *entry in history) {
    if (![entry isKindOfClass:NSDictionary.class] || ![entry[@"number"] isKindOfClass:NSNumber.class] ||
        ![entry[@"time"] isKindOfClass:NSDate.class] || ![entry[@"changes"] isKindOfClass:NSArray.class] ||
        ![entry[@"bundle"] isKindOfClass:NSString.class] || ![entry[@"process"] isKindOfClass:NSString.class] ||
        (entry[@"name"] && ![entry[@"name"] isKindOfClass:NSString.class]) ||
        (entry[@"author"] && ![entry[@"author"] isKindOfClass:NSString.class])) return NO;
    int64_t number = [entry[@"number"] longLongValue];
    if (number <= previous || number > revision) return NO;
    previous = number;
    for (NSDictionary *item in entry[@"changes"]) {
      if (![item isKindOfClass:NSDictionary.class] || ![item[@"id"] isKindOfClass:NSString.class] ||
          ![item[@"entity"] isKindOfClass:NSString.class] || ![item[@"fields"] isKindOfClass:NSArray.class] ||
          ![item[@"type"] isKindOfClass:NSNumber.class] || [item[@"type"] unsignedIntegerValue] > 2) return NO;
      for (id field in item[@"fields"]) if (![field isKindOfClass:NSString.class]) return NO;
    }
  }
  return YES;
}

@interface NSPersistentHistoryToken ()
@property (readonly) NSString *_apxStoreID;
@property (readonly) int64_t _apxNumber;
@end
@implementation NSPersistentHistoryToken
- (instancetype)initApxStore:(NSString *)store number:(int64_t)number {
  if ((self = [super init])) {
    __apxStoreID = [store copy];
    __apxNumber = number;
  }
  return self;
}
- (BOOL)isEqual:(NSPersistentHistoryToken *)other {
  return [other isKindOfClass:NSPersistentHistoryToken.class] && __apxNumber == other._apxNumber &&
         [__apxStoreID isEqual:other._apxStoreID];
}
- (NSUInteger)hash { return __apxStoreID.hash ^ __apxNumber; }
- (id)copyWithZone:(NSZone *)zone { return self; }
+ (BOOL)supportsSecureCoding { return YES; }
- (void)encodeWithCoder:(NSCoder *)coder {
  [coder encodeInt64:__apxNumber forKey:@"revision"];
  [coder encodeObject:__apxStoreID forKey:@"store"];
}
- (instancetype)initWithCoder:(NSCoder *)coder {
  NSString *store = [coder decodeObjectOfClass:NSString.class forKey:@"store"];
  int64_t number = [coder decodeInt64ForKey:@"revision"];
  return store.length && number > 0 ? [self initApxStore:store number:number] : nil;
}
@end

NSPersistentHistoryToken *ApxHistoryToken(NSString *store, int64_t number) {
  return number > 0 ? [[NSPersistentHistoryToken alloc] initApxStore:store number:number] : nil;
}

@interface NSPersistentHistoryChange ()
@property NSPersistentHistoryTransaction *_apxOwner;
@end
@implementation NSPersistentHistoryChange
+ (NSFetchRequest *)fetchRequest { return [NSFetchRequest fetchRequestWithEntityName:@"Change"]; }
- (instancetype)initApxRecord:(NSDictionary *)record id:(NSManagedObjectID *)oid
                      number:(int64_t)number transaction:(NSPersistentHistoryTransaction *)transaction {
  if ((self = [super init])) {
    _changeID = number;
    _changedObjectID = oid;
    _transaction = transaction;
    _changeType = [record[@"type"] integerValue];
    if (_changeType == NSPersistentHistoryChangeTypeUpdate) {
      NSMutableSet *fields = [NSMutableSet set];
      for (NSString *name in record[@"fields"]) {
        NSPropertyDescription *p = oid.entity.propertiesByName[name];
        if (!p) {
          p = [NSPropertyDescription new];
          p.name = name;
        }
        [fields addObject:p];
      }
      _updatedProperties = [fields copy];
    }
  }
  return self;
}
@end

static void addIDs(NSMutableDictionary *info, NSArray *changes) {
  NSArray *keys = @[NSInsertedObjectIDsKey, NSUpdatedObjectIDsKey, NSDeletedObjectIDsKey];
  for (NSPersistentHistoryChange *change in changes) {
    NSString *key = keys[change.changeType];
    if (!info[key]) info[key] = [NSMutableSet set];
    [info[key] addObject:change.changedObjectID];
  }
}

@implementation NSPersistentHistoryTransaction
+ (NSFetchRequest *)fetchRequest { return [NSFetchRequest fetchRequestWithEntityName:@"Transaction"]; }
- (instancetype)initApxRecord:(NSDictionary *)record store:(NSPersistentStore *)store
                        model:(NSManagedObjectModel *)model includeChanges:(BOOL)include {
  if ((self = [super init])) {
    _storeID = store.identifier;
    _transactionNumber = [record[@"number"] longLongValue];
    _author = record[@"author"];
    _contextName = record[@"name"];
    _timestamp = record[@"time"];
    _bundleID = record[@"bundle"];
    _processID = record[@"process"];
    _token = [[NSPersistentHistoryToken alloc] initApxStore:_storeID number:_transactionNumber];
    if (include) {
      NSMutableArray *changes = [NSMutableArray array];
      for (NSDictionary *item in record[@"changes"]) {
        NSManagedObjectID *oid = [NSManagedObjectID new];
        oid._apxKey = item[@"id"];
        oid.persistentStore = store;
        oid.entity = model.entitiesByName[item[@"entity"]];
        if (!oid.entity) {
          // Automatic migration can drop an empty entity. Its past IDs still
          // need the original name for URI representation and filtering.
          NSEntityDescription *historical = [NSEntityDescription new];
          historical.name = item[@"entity"];
          oid.entity = historical;
        }
        int64_t number = (int64_t)(((uint64_t)_transactionNumber << 32) | (changes.count + 1));
        [changes addObject:[[NSPersistentHistoryChange alloc] initApxRecord:item id:oid number:number transaction:self]];
      }
      _changes = [changes copy];
    }
  }
  return self;
}
// Standalone change results need transaction metadata for predicates and
// later reads. Reverse the ownership so we do not create a retain cycle.
- (NSArray *)_apxDetachChanges {
  NSArray *items = _changes;
  _changes = nil;
  for (NSPersistentHistoryChange *change in items) change._apxOwner = self;
  return items;
}
- (NSNotification *)objectIDNotification {
  NSMutableDictionary *info = [NSMutableDictionary dictionary];
  addIDs(info, _changes);
  return [NSNotification notificationWithName:NSManagedObjectContextDidSaveNotification object:nil userInfo:info];
}
@end

@interface NSPersistentHistoryChangeRequest ()
@property NSDate *_apxDate;
@property BOOL _apxDelete;
@end
@implementation NSPersistentHistoryChangeRequest
- (NSPersistentStoreRequestType)requestType { return NSPersistentHistoryRequestType; }
+ (instancetype)fetchHistoryAfterToken:(NSPersistentHistoryToken *)token {
  NSPersistentHistoryChangeRequest *request = [self new];
  request->_token = token;
  request.resultType = NSPersistentHistoryResultTypeTransactionsAndChanges;
  return request;
}
+ (instancetype)fetchHistoryAfterTransaction:(NSPersistentHistoryTransaction *)t { return [self fetchHistoryAfterToken:t.token]; }
+ (instancetype)fetchHistoryAfterDate:(NSDate *)date {
  NSPersistentHistoryChangeRequest *r = [self fetchHistoryAfterToken:nil];
  r._apxDate = date;
  return r;
}
+ (instancetype)fetchHistoryWithFetchRequest:(NSFetchRequest *)request {
  NSPersistentHistoryChangeRequest *r = [self fetchHistoryAfterToken:nil];
  r.fetchRequest = request;
  if ([request.entityName isEqual:@"Change"]) r.resultType = NSPersistentHistoryResultTypeChangesOnly;
  return r;
}
+ (instancetype)deleteHistoryBeforeToken:(NSPersistentHistoryToken *)token {
  NSPersistentHistoryChangeRequest *r = [self fetchHistoryAfterToken:token];
  r._apxDelete = YES;
  r.resultType = NSPersistentHistoryResultTypeStatusOnly;
  return r;
}
+ (instancetype)deleteHistoryBeforeTransaction:(NSPersistentHistoryTransaction *)t { return [self deleteHistoryBeforeToken:t.token]; }
+ (instancetype)deleteHistoryBeforeDate:(NSDate *)date {
  NSPersistentHistoryChangeRequest *r = [self deleteHistoryBeforeToken:nil];
  r._apxDate = date;
  return r;
}
- (id)copyWithZone:(NSZone *)zone {
  NSPersistentHistoryChangeRequest *r = [super copyWithZone:zone];
  r->_token = _token;
  r._apxDate = __apxDate;
  r._apxDelete = __apxDelete;
  r.resultType = _resultType;
  r.fetchRequest = [_fetchRequest copy];
  return r;
}
@end

@implementation NSPersistentHistoryResult
- (instancetype)initApxResult:(id)result type:(NSPersistentHistoryResultType)type {
  if ((self = [super init])) { _resultType = type; _result = result; }
  return self;
}
@end

NSPersistentHistoryResult *ApxExecuteHistory(NSManagedObjectContext *context, NSPersistentHistoryChangeRequest *request, NSError **error) {
  NSPersistentStore *store = nil;
  for (NSPersistentStore *s in request.affectedStores ?: context.persistentStoreCoordinator.persistentStores) {
    if (!s._apxHistory || (request.token && ![request.token._apxStoreID isEqual:s.identifier])) continue;
    if (store) apx_gap("Core Data: the history of several stores at once (that of the first is given)");
    else store = s;
  }
  NSArray *history = store._apxHistory;
  NSFetchRequest *fetch = request.fetchRequest;
  BOOL deleting = request._apxDelete;
  BOOL byChange = [fetch.entityName isEqual:@"Change"];
  NSPersistentHistoryResultType type = request.resultType;
  if (!history || ![context.persistentStoreCoordinator.persistentStores containsObject:store]) {
    ApxDataError(error, NSCoreDataError, @"A history request needs a matching store with history tracking enabled.");
    return nil;
  }
  if ((deleting && (fetch || type != NSPersistentHistoryResultTypeStatusOnly)) ||
      (fetch && !byChange && ![fetch.entityName isEqual:@"Transaction"]) || (byChange && type != NSPersistentHistoryResultTypeChangesOnly) ||
      type < 0 || type > NSPersistentHistoryResultTypeTransactionsAndChanges) {
    apx_gap("Core Data: unsupported history request");
    ApxDataError(error, NSCoreDataError, @"Unsupported history request.");
    return nil;
  }
  NSMutableArray *items = [NSMutableArray array];
  for (NSDictionary *entry in history) {
    NSComparisonResult order = NSOrderedDescending;
    if (request.token) order = [entry[@"number"] compare:@(request.token._apxNumber)];
    else if (request._apxDate) order = [entry[@"time"] compare:request._apxDate];
    if (deleting) {
      if ((request.token || request._apxDate) && order != NSOrderedAscending) [items addObject:entry];
      continue;
    }
    if (order != NSOrderedDescending) continue;
    NSPersistentHistoryTransaction *transaction = [[NSPersistentHistoryTransaction alloc]
        initApxRecord:entry store:store model:context._apxModel includeChanges:type != NSPersistentHistoryResultTypeTransactionsOnly];
    if (byChange) [items addObjectsFromArray:[transaction _apxDetachChanges]];
    else [items addObject:transaction];
  }
  if (deleting && items.count != history.count && ![store _apxPrune:items replacing:history error:error]) return nil;
  if (fetch.predicate) [items filterUsingPredicate:fetch.predicate];
  if (fetch.sortDescriptors.count) [items sortUsingDescriptors:fetch.sortDescriptors];
  NSUInteger start = MIN(fetch.fetchOffset, items.count);
  NSUInteger count = items.count - start;
  if (fetch.fetchLimit) count = MIN(count, fetch.fetchLimit);
  NSArray *selected = [items subarrayWithRange:NSMakeRange(start, count)];
  id result = selected;
  if (type == NSPersistentHistoryResultTypeStatusOnly) result = @YES;
  else if (type == NSPersistentHistoryResultTypeCount) result = @(selected.count);
  else if (type == NSPersistentHistoryResultTypeChangesOnly && !byChange) {
    NSMutableArray *changes = [NSMutableArray array];
    for (NSPersistentHistoryTransaction *tx in selected) [changes addObjectsFromArray:[tx _apxDetachChanges]];
    result = [changes copy];
  } else if (type == NSPersistentHistoryResultTypeObjectIDs) {
    NSMutableDictionary *ids = [NSMutableDictionary dictionary];
    for (NSPersistentHistoryTransaction *tx in selected) addIDs(ids, tx.changes);
    result = [ids copy];
  }
  return [[NSPersistentHistoryResult alloc] initApxResult:result type:type];
}
