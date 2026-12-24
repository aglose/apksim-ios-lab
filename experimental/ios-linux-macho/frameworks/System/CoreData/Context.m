#import "Managed_Private.h"

id NSErrorMergePolicy, NSMergeByPropertyObjectTrumpMergePolicy, NSMergeByPropertyStoreTrumpMergePolicy,
   NSOverwriteMergePolicy, NSRollbackMergePolicy;

@implementation NSMergePolicy
- (instancetype)initWithMergeType:(NSMergePolicyType)type {
  if ((self = [super init])) _mergeType = type;
  return self;
}
+ (NSMergePolicy *)errorMergePolicy { return NSErrorMergePolicy; }
+ (NSMergePolicy *)mergeByPropertyObjectTrumpMergePolicy { return NSMergeByPropertyObjectTrumpMergePolicy; }
+ (NSMergePolicy *)mergeByPropertyStoreTrumpMergePolicy { return NSMergeByPropertyStoreTrumpMergePolicy; }
+ (NSMergePolicy *)overwriteMergePolicy { return NSOverwriteMergePolicy; }
+ (NSMergePolicy *)rollbackMergePolicy { return NSRollbackMergePolicy; }
@end

__attribute__((constructor)) static void policies(void) {
  NSErrorMergePolicy = [[NSMergePolicy alloc] initWithMergeType:NSErrorMergePolicyType];
  NSMergeByPropertyObjectTrumpMergePolicy = [[NSMergePolicy alloc] initWithMergeType:NSMergeByPropertyObjectTrumpMergePolicyType];
  NSMergeByPropertyStoreTrumpMergePolicy = [[NSMergePolicy alloc] initWithMergeType:NSMergeByPropertyStoreTrumpMergePolicyType];
  NSOverwriteMergePolicy = [[NSMergePolicy alloc] initWithMergeType:NSOverwriteMergePolicyType];
  NSRollbackMergePolicy = [[NSMergePolicy alloc] initWithMergeType:NSRollbackMergePolicyType];
}

@implementation NSFetchRequest
+ (instancetype)fetchRequestWithEntityName:(NSString *)name { return [[self alloc] initWithEntityName:name]; }
- (instancetype)init { return [self initWithEntityName:nil]; }
- (instancetype)initWithEntityName:(NSString *)name {
  if ((self = [super init])) {
    _entityName = [name copy];
    _returnsObjectsAsFaults = YES;
  }
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  NSFetchRequest *r = [[NSFetchRequest alloc] initWithEntityName:_entityName];
  r.affectedStores = self.affectedStores;
  r.entity = _entity;
  r.predicate = _predicate;
  r.sortDescriptors = _sortDescriptors;
  r.fetchLimit = _fetchLimit;
  r.fetchOffset = _fetchOffset;
  r.fetchBatchSize = _fetchBatchSize;
  r.resultType = _resultType;
  r.propertiesToFetch = _propertiesToFetch;
  r.returnsObjectsAsFaults = _returnsObjectsAsFaults;
  return r;
}
@end

static BOOL same(id a, id b) { return a == b || [a isEqual:b]; }
static NSDictionary *merge(NSDictionary *base, NSDictionary *local, NSDictionary *stored, NSMergePolicyType policy) {
  if (same(base, stored) || policy == NSOverwriteMergePolicyType) return local;
  if (policy == NSRollbackMergePolicyType) return stored;
  if (!stored || !local) return policy == NSMergeByPropertyObjectTrumpMergePolicyType ? local : stored;
  NSMutableDictionary *values = [stored mutableCopy];
  NSMutableSet *keys = [NSMutableSet setWithArray:local.allKeys];
  [keys addObjectsFromArray:base.allKeys];
  for (NSString *key in keys) {
    if (same(base[key], local[key])) continue;
    if (policy == NSMergeByPropertyObjectTrumpMergePolicyType || same(stored[key], base[key])) values[key] = local[key];
  }
  return [values copy];
}

static NSDictionary *changes(NSSet *inserted, NSSet *updated, NSSet *deleted) {
  return @{NSInsertedObjectsKey:inserted, NSUpdatedObjectsKey:updated, NSDeletedObjectsKey:deleted,
           NSInsertedObjectIDsKey:[inserted valueForKey:@"objectID"], NSUpdatedObjectIDsKey:[updated valueForKey:@"objectID"],
           NSDeletedObjectIDsKey:[deleted valueForKey:@"objectID"]};
}
static NSDictionary *storedValues(NSEntityDescription *entity, NSDictionary *live) {
  NSMutableDictionary *values = [live mutableCopy];
  for (NSPropertyDescription *p in entity.properties)
    if (p.transient) [values removeObjectForKey:p.name];
  return [values copy];
}
static id row(NSManagedObject *o) {
  return @{@"entity":o.entity.name, @"values":storedValues(o.entity, o._apxValues)};
}
static BOOL valid(NSManagedObject *o, NSDictionary *values, NSError **error) {
  for (NSPropertyDescription *p in o.entity.properties) {
    if (p.transient) continue;
    id value = values[p.name];
    NSRelationshipDescription *r = o.entity.relationshipsByName[p.name];
    NSUInteger count = r.toMany ? [value count] : (value ? 1 : 0);
    if ((!count && !p.optional) || (count && (count < r.minCount || (r.maxCount && count > r.maxCount))))
      return ApxDataError(error, NSManagedObjectValidationError,
                          [NSString stringWithFormat:@"Invalid value for %@.%@", o.entity.name, p.name]);
  }
  return YES;
}

@interface NSManagedObjectContext (ApxBatch)
- (NSPersistentStoreResult *)_apxBatch:(NSPersistentStoreRequest *)request error:(NSError **)error;
@end

@interface NSQueryGenerationToken ()
@property (readonly) NSString *_apxIdentifier;
@property (readonly) NSDictionary *_apxRows;
@end
@implementation NSQueryGenerationToken
+ (NSQueryGenerationToken *)currentQueryGenerationToken {
  static NSQueryGenerationToken *current;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ current = [NSQueryGenerationToken new]; });
  return current;
}
- (instancetype)initApxStore:(NSPersistentStore *)store {
  if ((self = [super init])) {
    __apxIdentifier = store.identifier;
    __apxRows = store._apxRows;
  }
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
@end

@implementation NSManagedObjectContext {
  dispatch_queue_t _queue;
  NSMutableDictionary<NSString *, NSManagedObject *> *_objects;
  NSMutableSet *_inserted, *_updated, *_deleted;
  NSMutableSet *_pendingInserts, *_pendingUpdates, *_pendingDeletes, *_pendingRefreshes;
  BOOL _drainScheduled;
}
- (instancetype)initWithConcurrencyType:(NSManagedObjectContextConcurrencyType)type {
  if ((self = [super init])) {
    _mergePolicy = NSErrorMergePolicy;
    _concurrencyType = type;
    if (type != NSMainQueueConcurrencyType) {
      _queue = dispatch_queue_create("NSManagedObjectContext", NULL);
      dispatch_queue_set_specific(_queue, (__bridge void *)self, (__bridge void *)self, NULL);
    }
    _objects = [NSMutableDictionary dictionary];
    _inserted = [NSMutableSet set];
    _updated = [NSMutableSet set];
    _deleted = [NSMutableSet set];
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(_apxSaved:)
                                               name:NSManagedObjectContextDidSaveNotification object:nil];
  }
  return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (instancetype)init { return [self initWithConcurrencyType:NSPrivateQueueConcurrencyType]; }
- (NSSet *)insertedObjects { return [_inserted copy]; }
- (NSSet *)updatedObjects { return [_updated copy]; }
- (NSSet *)deletedObjects { return [_deleted copy]; }
- (NSSet *)registeredObjects { return [NSSet setWithArray:_objects.allValues]; }
- (BOOL)hasChanges { return _inserted.count || _updated.count || _deleted.count; }
- (void)performBlock:(void (^)(void))block { dispatch_async(_queue ?: dispatch_get_main_queue(), block); }
- (void)performBlockAndWait:(NS_NOESCAPE void (^)(void))block {
  if (_queue ? dispatch_get_specific((__bridge void *)self) != NULL : NSThread.isMainThread) block();
  else dispatch_sync(_queue ?: dispatch_get_main_queue(), block);
}
- (NSManagedObjectModel *)_apxModel {
  return _parentContext ? _parentContext._apxModel : _persistentStoreCoordinator.managedObjectModel;
}
- (NSPersistentStore *)_apxStore {
  return _parentContext ? _parentContext._apxStore : _persistentStoreCoordinator.persistentStores.firstObject;
}
- (BOOL)setQueryGenerationFromToken:(NSQueryGenerationToken *)generation error:(NSError **)error {
  if (generation && (_parentContext || !self._apxStore))
    return ApxDataError(error, NSCoreDataError, @"A generation needs a root context with a loaded store.");
  if (generation == NSQueryGenerationToken.currentQueryGenerationToken)
    generation = [[NSQueryGenerationToken alloc] initApxStore:self._apxStore];
  if (generation && ![generation._apxIdentifier isEqual:self._apxStore.identifier])
    return ApxDataError(error, NSCoreDataError, @"The generation belongs to a different store.");
  _queryGenerationToken = generation;
  return YES;
}
- (NSDictionary *)_apxSource {
  if (!_parentContext) return _queryGenerationToken._apxRows ?: self._apxStore._apxRows;
  __block NSDictionary *snapshot;
  [_parentContext performBlockAndWait:^{ snapshot = self->_parentContext._apxSnapshot; }];
  return snapshot;
}
- (NSDictionary *)_apxSnapshot {
  NSMutableDictionary *rows = [self._apxSource mutableCopy];
  for (NSManagedObject *o in _inserted) rows[o.objectID._apxKey] = row(o);
  for (NSManagedObject *o in _updated) rows[o.objectID._apxKey] = row(o);
  for (NSManagedObject *o in _deleted) [rows removeObjectForKey:o.objectID._apxKey];
  return [rows copy];
}
// A delegate must not see an insertion half way through initializing its attributes.
// These sets cover one turn of the context queue, independently of the unsaved changes.
- (void)_apxNotify:(NSDictionary *)info {
  if (!_pendingInserts) {
    _pendingInserts = [NSMutableSet set];
    _pendingUpdates = [NSMutableSet set];
    _pendingDeletes = [NSMutableSet set];
    _pendingRefreshes = [NSMutableSet set];
  }
  for (id object in info[NSInsertedObjectsKey]) {
    if ([_pendingDeletes containsObject:object]) {
      [_pendingDeletes removeObject:object];
      [_pendingUpdates addObject:object];
    } else [_pendingInserts addObject:object];
  }
  for (id object in info[NSUpdatedObjectsKey])
    if (![_pendingInserts containsObject:object] && ![_pendingDeletes containsObject:object])
      [_pendingUpdates addObject:object];
  for (id object in info[NSRefreshedObjectsKey]) [_pendingRefreshes addObject:object];
  for (id object in info[NSDeletedObjectsKey]) {
    [_pendingUpdates removeObject:object];
    [_pendingRefreshes removeObject:object];
    if ([_pendingInserts containsObject:object]) [_pendingInserts removeObject:object];
    else [_pendingDeletes addObject:object];
  }
  if (_drainScheduled) return;
  _drainScheduled = YES;
  __weak NSManagedObjectContext *weak = self;
  [self performBlock:^{
    NSManagedObjectContext *context = weak;
    if (!context) return;
    context->_drainScheduled = NO;
    [context processPendingChanges];
  }];
}
- (void)processPendingChanges {
  if (!_pendingInserts.count && !_pendingUpdates.count && !_pendingDeletes.count && !_pendingRefreshes.count) return;
  NSMutableDictionary *info = [changes([_pendingInserts copy], [_pendingUpdates copy], [_pendingDeletes copy]) mutableCopy];
  if (_pendingRefreshes.count) info[NSRefreshedObjectsKey] = [_pendingRefreshes copy];
  _pendingInserts = _pendingUpdates = _pendingDeletes = _pendingRefreshes = nil;
  [NSNotificationCenter.defaultCenter postNotificationName:NSManagedObjectContextObjectsDidChangeNotification
                                                     object:self userInfo:info];
}
- (void)_apxChanged:(NSManagedObject *)object {
  if (![_inserted containsObject:object] && ![_deleted containsObject:object]) {
    if ([object._apxValues isEqual:object._apxCommitted]) [_updated removeObject:object];
    else [_updated addObject:object];
  }
  [self _apxNotify:@{NSUpdatedObjectsKey:[NSSet setWithObject:object]}];
}
- (void)insertObject:(NSManagedObject *)object {
  if (object.managedObjectContext && object.managedObjectContext != self)
    [NSException raise:NSInvalidArgumentException format:@"The object already belongs to a different context."];
  if (object.managedObjectContext == self) return;
  object.managedObjectContext = self;
  _objects[object.objectID._apxKey] = object;
  [_inserted addObject:object];
  [object awakeFromInsert];
  [self _apxNotify:@{NSInsertedObjectsKey:[NSSet setWithObject:object]}];
}
- (void)_apxDetach:(NSManagedObject *)o {
  [_objects removeObjectForKey:o.objectID._apxKey];
  o.managedObjectContext = nil;
}
- (void)deleteObject:(NSManagedObject *)object {
  if (object.managedObjectContext != self || [_deleted containsObject:object]) return;
  [object _apxWillChange];
  [_deleted addObject:object];
  [_updated removeObject:object];
  [object prepareForDeletion];
  for (NSRelationshipDescription *r in object.entity.relationshipsByName.allValues) {
    if (r.deleteRule == NSCascadeDeleteRule) {
      id value = [object valueForKey:r.name];
      if (r.toMany) { for (NSManagedObject *o in value) [self deleteObject:o]; }
      else if (value) [self deleteObject:value];
    }
    if (r.deleteRule == NSCascadeDeleteRule || r.deleteRule == NSNullifyDeleteRule)
      [object setValue:nil forKey:r.name];
  }
  if ([_inserted containsObject:object]) {
    [_inserted removeObject:object];
    [_deleted removeObject:object];
    [self _apxDetach:object];
  }
  [self _apxNotify:@{NSDeletedObjectsKey:[NSSet setWithObject:object]}];
}
- (void)reset {
  NSSet *gone = self.registeredObjects;
  for (NSManagedObject *o in gone) o.managedObjectContext = nil;
  [_objects removeAllObjects];
  [_inserted removeAllObjects];
  [_updated removeAllObjects];
  [_deleted removeAllObjects];
  if (_queryGenerationToken) _queryGenerationToken = [[NSQueryGenerationToken alloc] initApxStore:self._apxStore];
  [self _apxNotify:@{NSDeletedObjectsKey:gone}];
}
- (void)rollback {
  NSSet *gone = self.insertedObjects, *restored = self.deletedObjects, *changed = self.updatedObjects;
  for (NSManagedObject *o in gone) [self _apxDetach:o];
  for (NSManagedObject *o in [restored setByAddingObjectsFromSet:changed]) {
    [o _apxWillChange];
    o._apxValues = o._apxCommitted;
  }
  [_inserted removeAllObjects];
  [_updated removeAllObjects];
  [_deleted removeAllObjects];
  [self _apxNotify:changes(restored, changed, gone)];
}
- (NSManagedObject *)_apxObject:(NSString *)key row:(NSDictionary *)record {
  NSManagedObject *o = _objects[key];
  if (!o && record) {
    NSEntityDescription *e = self._apxModel.entitiesByName[record[@"entity"]];
    o = [[e._apxClass alloc] initWithEntity:e insertIntoManagedObjectContext:nil];
    o.managedObjectContext = self;
    o.objectID._apxKey = key;
    o.objectID.temporaryID = NO;
    o.objectID.persistentStore = self._apxStore;
    o._apxCommitted = record[@"values"];
    o.fault = YES;
    _objects[key] = o;
  }
  return o;
}
- (NSManagedObject *)_apxObject:(NSString *)key { return _objects[key] ?: [self _apxObject:key row:self._apxSource[key]]; }
- (NSManagedObject *)objectRegisteredForID:(NSManagedObjectID *)oid { return _objects[oid._apxKey]; }
- (NSManagedObject *)objectWithID:(NSManagedObjectID *)oid {
  NSManagedObject *obj = [self _apxObject:oid._apxKey];
  if (!obj) [NSException raise:NSInvalidArgumentException format:@"Object not found: %@", oid.URIRepresentation];
  return obj;
}
- (NSManagedObject *)existingObjectWithID:(NSManagedObjectID *)oid error:(NSError **)error {
  NSManagedObject *o = [self _apxObject:oid._apxKey];
  if (!o || [_deleted containsObject:o]) {
    ApxDataError(error, NSCoreDataError, @"The managed object does not exist.");
    return nil;
  }
  return o;
}
- (NSArray *)executeFetchRequest:(NSFetchRequest *)request error:(NSError **)error {
  NSEntityDescription *entity = request.entity ?: self._apxModel.entitiesByName[request.entityName];
  NSDictionary *rows = self._apxSnapshot;
  if (!entity || !rows) {
    ApxDataError(error, NSCoreDataError, @"Fetch requires an entity and a loaded store.");
    return nil;
  }
  if (self._apxModel.entitiesByName[entity.name] != entity) {
    ApxDataError(error, NSCoreDataError, @"The fetch entity belongs to another model.");
    return nil;
  }
  request.entity = entity;
  NSMutableArray *matches = [NSMutableArray array];
  for (NSString *key in rows) {
    if (![rows[key][@"entity"] isEqual:entity.name]) continue;
    NSManagedObject *o = [self _apxObject:key row:rows[key]];
    if (!request.returnsObjectsAsFaults && o.fault) {
      o._apxValues = o._apxCommitted;
      o.fault = NO;
      [o awakeFromFetch];
    }
    if (!request.predicate || [request.predicate evaluateWithObject:o]) [matches addObject:o];
  }
  if (request.sortDescriptors.count) [matches sortUsingDescriptors:request.sortDescriptors];
  NSUInteger start = MIN(matches.count, request.fetchOffset);
  NSUInteger count = matches.count - start;
  if (request.fetchLimit) count = MIN(count, request.fetchLimit);
  NSArray *result = [matches subarrayWithRange:NSMakeRange(start, count)];
  if (request.resultType == NSCountResultType) return @[@(count)];
  if (request.resultType == NSManagedObjectIDResultType) return [result valueForKey:@"objectID"];
  if (request.resultType == NSDictionaryResultType) return ApxDictionaries(request, result, error);
  return result;
}
- (NSUInteger)countForFetchRequest:(NSFetchRequest *)request error:(NSError **)error {
  NSFetchRequest *copy = [request copy];
  copy.resultType = NSCountResultType;
  NSArray *answer = [self executeFetchRequest:copy error:error];
  return answer ? [answer.firstObject unsignedIntegerValue] : NSNotFound;
}
// A child cannot read the parent's transient state. Pass only the transient
// edits up the queue boundary and combine them with the parent's live values.
static NSDictionary *parentValues(NSManagedObject *object, NSDictionary *stored, NSDictionary *edits) {
  NSMutableDictionary *live = [stored mutableCopy];
  NSDictionary *previous = object.fault ? object._apxCommitted : object._apxValues;
  for (NSPropertyDescription *p in object.entity.properties) {
    if (!p.transient) continue;
    id value = edits[p.name] ?: previous[p.name];
    live[p.name] = value == NSNull.null ? nil : value;
  }
  return [live copy];
}
- (void)_apxApply:(NSDictionary *)rows keys:(NSSet *)keys childEdits:(NSDictionary *)edits {
  BOOL child = edits != nil;
  NSMutableSet *inserted = [NSMutableSet set], *updated = [NSMutableSet set], *deleted = [NSMutableSet set];
  for (NSString *key in keys) {
    NSManagedObject *o = _objects[key];
    NSDictionary *record = rows[key];
    if (!child && o.hasChanges) continue;
    if (!record) {
      if (!o) continue;
      [o _apxWillChange];
      [deleted addObject:o];
      if (child && ![_inserted containsObject:o]) {
        [_deleted addObject:o];
        [_updated removeObject:o];
      } else {
        [_inserted removeObject:o];
        [self _apxDetach:o];
      }
    } else if (!o) {
      o = [self _apxObject:key row:record];
      [inserted addObject:o];
      if (child) {
        [_inserted addObject:o];
        o.fault = NO;
        o._apxValues = parentValues(o, record[@"values"], edits[key]);
        o._apxCommitted = nil;
      }
    } else {
      [o _apxWillChange];
      if (!child) o._apxCommitted = record[@"values"];
      else if (![_inserted containsObject:o]) [_updated addObject:o];
      o._apxValues = child ? parentValues(o, record[@"values"], edits[key]) : record[@"values"];
      o.fault = NO;
      [updated addObject:o];
    }
  }
  if (inserted.count || updated.count || deleted.count) [self _apxNotify:changes(inserted, updated, deleted)];
  // Explicit merges finish delivering the change set on the destination queue.
  if (!child) [self processPendingChanges];
}
- (NSPersistentStoreResult *)executeRequest:(NSPersistentStoreRequest *)request error:(NSError **)error {
  if ([request isKindOfClass:NSPersistentHistoryChangeRequest.class]) return ApxExecuteHistory(self, (id)request, error);
  return [self _apxBatch:request error:error];
}
+ (void)mergeChangesFromRemoteContextSave:(NSDictionary *)changes intoContexts:(NSArray *)contexts {
  NSMutableSet *keys = [NSMutableSet set];
  for (NSString *field in @[NSInsertedObjectsKey, NSUpdatedObjectsKey, NSDeletedObjectsKey,
                             NSInsertedObjectIDsKey, NSUpdatedObjectIDsKey, NSDeletedObjectIDsKey])
    for (id oid in changes[field])
      if ([oid isKindOfClass:NSManagedObjectID.class]) [keys addObject:[oid _apxKey]];
  for (NSManagedObjectContext *context in contexts)
    [context performBlockAndWait:^{
      if (context.queryGenerationToken)
        [context setQueryGenerationFromToken:NSQueryGenerationToken.currentQueryGenerationToken error:NULL];
      [context _apxApply:context._apxSource keys:keys childEdits:nil];
    }];
}
- (void)_apxSaved:(NSNotification *)note {
  NSManagedObjectContext *source = note.object;
  if (source == self || !self.automaticallyMergesChangesFromParent ||
      !(source == self.parentContext || (source.persistentStoreCoordinator && source.persistentStoreCoordinator == self.persistentStoreCoordinator))) return;
  [self performBlock:^{ [self mergeChangesFromContextDidSaveNotification:note]; }];
}
- (void)mergeChangesFromContextDidSaveNotification:(NSNotification *)note {
  NSMutableSet *keys = [NSMutableSet set];
  for (NSString *field in @[NSInsertedObjectIDsKey, NSUpdatedObjectIDsKey, NSDeletedObjectIDsKey])
    for (NSManagedObjectID *oid in note.userInfo[field]) [keys addObject:oid._apxKey];
  if (_queryGenerationToken) _queryGenerationToken = [[NSQueryGenerationToken alloc] initApxStore:self._apxStore];
  [self _apxApply:self._apxSource keys:keys childEdits:nil];
}
- (void)refreshObject:(NSManagedObject *)o mergeChanges:(BOOL)flag {
  NSDictionary *stored = self._apxSource[o.objectID._apxKey][@"values"];
  if (!stored) return;
  [o _apxWillChange];
  o._apxValues = flag && !o.fault ? merge(o._apxCommitted, o._apxValues, stored, NSMergeByPropertyObjectTrumpMergePolicyType) : stored;
  o.fault = !flag;
  o._apxCommitted = stored;
  if ([o._apxValues isEqual:stored]) [_updated removeObject:o];
  [self _apxNotify:@{NSRefreshedObjectsKey:[NSSet setWithObject:o]}];
}
- (BOOL)save:(NSError **)error {
  if (!self._apxStore) return ApxDataError(error, NSPersistentStoreOpenError, @"No persistent store.");
  [NSNotificationCenter.defaultCenter postNotificationName:NSManagedObjectContextWillSaveNotification object:self];
  for (NSManagedObject *o in _objects.allValues) if (o.hasChanges) [o willSave];
  [self processPendingChanges];
  NSSet *inserted = self.insertedObjects, *updated = self.updatedObjects, *deleted = self.deletedObjects;
  NSSet *affected = [[inserted setByAddingObjectsFromSet:updated] setByAddingObjectsFromSet:deleted];
  // Pins constrain reads. A root save must preserve unrelated changes made
  // since then (including batch writes), and compare touched rows against
  // their committed values below. The store checks for races during commit.
  NSDictionary *old = _parentContext ? self._apxSource : self._apxStore._apxRows;
  NSMutableDictionary *rows = [old mutableCopy];
  NSMutableSet *keys = [NSMutableSet set];
  NSMutableDictionary *childEdits = _parentContext ? [NSMutableDictionary dictionary] : nil;
  for (NSManagedObject *o in affected) {
    NSString *key = o.objectID._apxKey;
    [keys addObject:key];
    if ([deleted containsObject:o]) {
      for (NSRelationshipDescription *r in o.entity.relationshipsByName.allValues) {
        if (r.deleteRule != NSDenyDeleteRule) continue;
        id target = [o valueForKey:r.name];
        if (r.toMany ? [target count] > 0 : target != nil)
          return ApxDataError(error, NSManagedObjectValidationError, @"The relationship denies deletion.");
      }
    }
    NSDictionary *stored = old[key][@"values"], *values = [deleted containsObject:o] ? nil : row(o)[@"values"];
    NSDictionary *base = storedValues(o.entity, o._apxCommitted);
    if (![inserted containsObject:o] && !same(stored, base)) {
      NSMergePolicyType type = [_mergePolicy mergeType];
      if (type == NSErrorMergePolicyType)
        return ApxDataError(error, NSCoreDataError, @"Another context changed this object.");
      values = merge(base, values, stored, type);
    }
    if (values && !valid(o, values, error)) return NO;
    if (childEdits && values) {
      for (NSPropertyDescription *p in o.entity.properties) {
        if (!p.transient || same(o._apxValues[p.name], o._apxCommitted[p.name])) continue;
        if (!childEdits[key]) childEdits[key] = [NSMutableDictionary dictionary];
        childEdits[key][p.name] = o._apxValues[p.name] ?: NSNull.null;
      }
    }
    rows[key] = values ? @{@"entity":o.entity.name, @"values":values} : nil;
  }
  if (_parentContext) {
    __block BOOL stale = NO;
    [_parentContext performBlockAndWait:^{
      // The parent may have serviced another queued request during validation.
      NSDictionary *current = self->_parentContext._apxSnapshot;
      for (NSString *key in keys) if (!same(current[key], old[key])) { stale = YES; return; }
      // An updated or deleted row may never have been registered in the parent.
      for (NSString *key in keys) if (old[key]) [self->_parentContext _apxObject:key row:old[key]];
      [self->_parentContext _apxApply:rows keys:keys childEdits:childEdits];
    }];
    if (stale) return ApxDataError(error, NSCoreDataError, @"The parent context changed during save.");
  } else if (keys.count && ![self._apxStore _apxCommit:rows replacing:old context:self error:error]) return NO;
  if (_queryGenerationToken) _queryGenerationToken = [[NSQueryGenerationToken alloc] initApxStore:self._apxStore];
  for (NSManagedObject *o in affected) {
    NSDictionary *values = rows[o.objectID._apxKey][@"values"];
    if (!values) [self _apxDetach:o];
    else {
      o.objectID.temporaryID = NO;
      o.objectID.persistentStore = self._apxStore;
      // Transient values belong to the registered object. Keep them in its
      // rollback image but never include them in a store or parent snapshot.
      NSMutableDictionary *live = [values mutableCopy];
      for (NSPropertyDescription *p in o.entity.properties)
        if (p.transient) live[p.name] = o._apxValues[p.name];
      o._apxCommitted = live;
      o._apxValues = o._apxCommitted;
    }
  }
  [_inserted removeAllObjects];
  [_updated removeAllObjects];
  [_deleted removeAllObjects];
  for (NSManagedObject *o in affected) [o didSave];
  [NSNotificationCenter.defaultCenter postNotificationName:NSManagedObjectContextDidSaveNotification object:self
                                                 userInfo:changes(inserted, updated, deleted)];
  return YES;
}
@end
