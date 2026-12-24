// A batch works on the committed store snapshot. No object is registered,
// refreshed, saved or deleted in the caller's context. Like a remote save,
// the IDs in a result can be used to explicitly merge its changes.
#import "Managed_Private.h"

@implementation NSPersistentStoreRequest
- (NSPersistentStoreRequestType)requestType {
  if ([self isKindOfClass:NSFetchRequest.class]) return NSFetchRequestType;
  if ([self isKindOfClass:NSBatchInsertRequest.class]) return NSBatchInsertRequestType;
  if ([self isKindOfClass:NSBatchUpdateRequest.class]) return NSBatchUpdateRequestType;
  if ([self isKindOfClass:NSBatchDeleteRequest.class]) return NSBatchDeleteRequestType;
  [NSException raise:NSInvalidArgumentException format:@"Unsupported persistent store request."];
  return 0;
}
- (id)copyWithZone:(NSZone *)zone {
  NSPersistentStoreRequest *copy = [[self.class alloc] init];
  copy.affectedStores = self.affectedStores;
  return copy;
}
@end
@implementation NSPersistentStoreResult
@end

@implementation NSBatchInsertRequest
+ (instancetype)batchInsertRequestWithEntityName:(NSString *)name objects:(NSArray *)objects {
  return [[self alloc] initWithEntityName:name objects:objects];
}
- (instancetype)initWithEntityName:(NSString *)name objects:(NSArray *)objects {
  if ((self = [super init])) {
    _entityName = [name copy];
    _objectsToInsert = [objects copy];
  }
  return self;
}
- (instancetype)initWithEntity:(NSEntityDescription *)e objects:(NSArray *)objects {
  if ((self = [self initWithEntityName:e.name objects:objects])) _entity = e;
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  NSBatchInsertRequest *copy = [super copyWithZone:zone];
  copy->_entity = _entity;
  copy->_entityName = _entityName;
  copy.objectsToInsert = self.objectsToInsert;
  copy.resultType = self.resultType;
  return copy;
}
@end

@implementation NSBatchUpdateRequest
+ (instancetype)batchUpdateRequestWithEntityName:(NSString *)name { return [[self alloc] initWithEntityName:name]; }
- (instancetype)initWithEntityName:(NSString *)name {
  if ((self = [super init])) {
    _entityName = [name copy];
    _includesSubentities = YES;
  }
  return self;
}
- (instancetype)initWithEntity:(NSEntityDescription *)e {
  if ((self = [self initWithEntityName:e.name])) _entity = e;
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  NSBatchUpdateRequest *copy = [super copyWithZone:zone];
  copy->_entity = _entity;
  copy->_entityName = _entityName;
  copy.includesSubentities = self.includesSubentities;
  copy.predicate = self.predicate;
  copy.propertiesToUpdate = self.propertiesToUpdate;
  copy.resultType = self.resultType;
  return copy;
}
@end

@interface NSBatchDeleteRequest ()
@property (nonatomic, copy) NSArray *_apxIDs;
@end
@implementation NSBatchDeleteRequest
- (instancetype)initWithFetchRequest:(NSFetchRequest *)fetch {
  if ((self = [super init])) _fetchRequest = [fetch copy];
  return self;
}
- (instancetype)initWithObjectIDs:(NSArray<NSManagedObjectID *> *)ids {
  if (!ids.count) [NSException raise:NSInvalidArgumentException format:@"A batch delete needs at least one object ID."];
  NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:ids.firstObject.entity.name];
  fetch.predicate = [NSPredicate predicateWithFormat:@"SELF IN %@", ids];
  if ((self = [self initWithFetchRequest:fetch])) self._apxIDs = ids;
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  NSBatchDeleteRequest *copy = [super copyWithZone:zone];
  copy->_fetchRequest = [_fetchRequest copy];
  copy._apxIDs = self._apxIDs;
  copy.resultType = self.resultType;
  return copy;
}
@end

#define BATCH_RESULT(Name) \
@implementation NSBatch##Name##Result \
- (instancetype)_initApxResult:(id)value type:(NSBatch##Name##RequestResultType)type { \
  if ((self = [super init])) { _result = value; _resultType = type; } \
  return self; \
} \
@end
BATCH_RESULT(Insert)
BATCH_RESULT(Update)
BATCH_RESULT(Delete)

static BOOL batchValues(NSEntityDescription *entity, NSDictionary *fields, NSMutableDictionary *values, NSError **error) {
  if (![fields isKindOfClass:NSDictionary.class])
    return ApxDataError(error, NSManagedObjectValidationError, @"Expected a dictionary of attributes.");
  for (id property in fields) {
    NSString *key = [property isKindOfClass:NSAttributeDescription.class] ? [property name] : property;
    NSAttributeDescription *a = entity.attributesByName[key];
    if (!a || a.transient) return ApxDataError(error, NSManagedObjectValidationError, @"Expected a stored attribute.");
    id value = fields[property];
    if ([value isKindOfClass:NSExpression.class]) {
      if ([value expressionType] != NSConstantValueExpressionType) {
        apx_gap("Core Data: nonconstant batch expression");
        return ApxDataError(error, NSCoreDataError, @"Batch expressions must be constant.");
      }
      value = [value constantValue];
    }
    if (value == NSNull.null) value = nil;
    if (value && ((a.attributeType == NSUUIDAttributeType && ![value isKindOfClass:NSUUID.class]) ||
                  (a.attributeType == NSURIAttributeType && ![value isKindOfClass:NSURL.class]) ||
                  (a.attributeType == NSDecimalAttributeType && ![value isKindOfClass:NSNumber.class])))
      return ApxDataError(error, NSManagedObjectValidationError, @"Invalid batch attribute type.");
    values[key] = ApxStoredValue(a, value);
  }
  for (NSAttributeDescription *a in entity.attributesByName.allValues)
    if (!a.transient && !a.optional && !values[a.name])
      return ApxDataError(error, NSManagedObjectValidationError, @"A required attribute is missing.");
  return YES;
}

@implementation NSManagedObjectContext (ApxBatch)
- (NSPersistentStoreResult *)_apxBatch:(NSPersistentStoreRequest *)request error:(NSError **)error {
  NSPersistentStore *store = self.persistentStoreCoordinator.persistentStores.firstObject;
  NSBatchInsertRequest *insert = [request isKindOfClass:NSBatchInsertRequest.class] ? (id)request : nil;
  NSBatchUpdateRequest *update = [request isKindOfClass:NSBatchUpdateRequest.class] ? (id)request : nil;
  NSBatchDeleteRequest *remove = [request isKindOfClass:NSBatchDeleteRequest.class] ? (id)request : nil;
  NSFetchRequest *fetch = remove.fetchRequest;
  NSString *name = insert.entityName ?: update.entityName ?: fetch.entity.name ?: fetch.entityName;
  NSEntityDescription *entity = name ? self._apxModel.entitiesByName[name] : nil;
  NSEntityDescription *specified = insert.entity ?: update.entity ?: fetch.entity;
  NSUInteger type = insert ? insert.resultType : update ? update.resultType : remove.resultType;
  if (!store || !entity || (specified && entity != specified) || (request.affectedStores && ![request.affectedStores containsObject:store]) ||
      (insert && !insert.objectsToInsert) || (update && !update.propertiesToUpdate.count) || type > 2) {
    ApxDataError(error, NSCoreDataError, @"Invalid batch request, entity or store.");
    return nil;
  }
  BOOL relationships = entity.relationshipsByName.count != 0;
  if (remove) for (NSEntityDescription *other in self._apxModel.entities)
    for (NSRelationshipDescription *r in other.relationshipsByName.allValues)
      if (r.destinationEntity == entity) relationships = YES;
  if (relationships || ![store.type isEqual:NSSQLiteStoreType]) {
    apx_gap("Core Data: batches require an attribute-only SQLite entity");
    ApxDataError(error, NSCoreDataError, @"Unsupported entity or store for a batch.");
    return nil;
  }
  NSDictionary *old = store._apxRows;
  NSMutableDictionary *rows = [old mutableCopy];
  NSMutableArray<NSManagedObjectID *> *ids = [NSMutableArray array];
  if (insert) {
    for (NSDictionary *fields in insert.objectsToInsert) {
      NSMutableDictionary *values = [entity._apxDefaults mutableCopy];
      if (!batchValues(entity, fields, values, error)) return nil;
      NSManagedObjectID *oid = [NSManagedObjectID new];
      oid._apxKey = NSUUID.UUID.UUIDString;
      oid.entity = entity;
      oid.persistentStore = store;
      rows[oid._apxKey] = @{@"entity":name, @"values":[values copy]};
      [ids addObject:oid];
    }
  } else if (remove._apxIDs) {
    for (NSManagedObjectID *oid in remove._apxIDs) {
      if (oid.entity != entity || oid.persistentStore != store || oid.temporaryID) {
        ApxDataError(error, NSCoreDataError, @"Batch delete needs permanent IDs in the same entity and store.");
        return nil;
      }
      if (rows[oid._apxKey]) {
        [ids addObject:oid];
        [rows removeObjectForKey:oid._apxKey];
      }
    }
  } else {
    // Match committed data in a separate context. A concurrent writer
    // invalidates the snapshot at commit so it cannot be overwritten.
    NSManagedObjectContext *reader = [NSManagedObjectContext new];
    reader.persistentStoreCoordinator = self.persistentStoreCoordinator;
    NSFetchRequest *selection = fetch ? [fetch copy] : [NSFetchRequest fetchRequestWithEntityName:name];
    if (update) selection.predicate = update.predicate;
    selection.resultType = NSManagedObjectIDResultType;
    __block NSArray *matches;
    __block NSError *failure;
    [reader performBlockAndWait:^{ matches = [reader executeFetchRequest:selection error:&failure]; }];
    if (!matches) {
      if (error) *error = failure;
      return nil;
    }
    for (NSManagedObjectID *oid in matches) {
      NSString *key = oid._apxKey;
      if (update) {
        NSMutableDictionary *values = [old[key][@"values"] mutableCopy];
        if (!values || !batchValues(entity, update.propertiesToUpdate, values, error)) return nil;
        rows[key] = @{@"entity":name, @"values":[values copy]};
      } else [rows removeObjectForKey:key];
      [ids addObject:oid];
    }
  }
  if (ids.count && ![store _apxCommit:rows replacing:old context:self error:error]) return nil;
  id value = type == 0 ? @YES : type == 1 ? [ids copy] : @(ids.count);
  if (insert) return [[NSBatchInsertResult alloc] _initApxResult:value type:type];
  if (update) return [[NSBatchUpdateResult alloc] _initApxResult:value type:type];
  return [[NSBatchDeleteResult alloc] _initApxResult:value type:type];
}
@end
