#import "Managed_Private.h"
#import <sqlite3.h>

NSString *const NSSQLiteStoreType = @"SQLite", *const NSBinaryStoreType = @"Binary",
                *const NSInMemoryStoreType = @"InMemory";
NSString *const NSMigratePersistentStoresAutomaticallyOption = @"NSMigratePersistentStoresAutomaticallyOption",
         *const NSInferMappingModelAutomaticallyOption = @"NSInferMappingModelAutomaticallyOption";
NSNotificationName const NSManagedObjectContextDidSaveNotification = @"NSManagingContextDidSaveChangesNotification",
                         NSManagedObjectContextWillSaveNotification = @"NSManagedObjectContextWillSaveNotification",
                         NSManagedObjectContextObjectsDidChangeNotification =
                             @"NSObjectsChangedInManagingContextNotification";
NSString *const NSInsertedObjectsKey = @"inserted", *const NSUpdatedObjectsKey = @"updated",
                *const NSDeletedObjectsKey = @"deleted", *const NSRefreshedObjectsKey = @"refreshed";
NSString *const NSValidationObjectErrorKey = @"NSValidationErrorObject", *const NSValidationKeyErrorKey = @"NSValidationErrorKey",
                *const NSValidationPredicateErrorKey = @"NSValidationErrorPredicate", *const NSValidationValueErrorKey = @"NSValidationErrorValue",
                *const NSAffectedStoresErrorKey = @"NSAffectedStoresErrorKey", *const NSAffectedObjectsErrorKey = @"NSAffectedObjectsErrorKey",
                *const NSPersistentStoreSaveConflictsErrorKey = @"conflictList", *const NSDetailedErrorsKey = @"NSDetailedErrors";
NSString *const NSInsertedObjectIDsKey = @"inserted_objectIDs", *const NSUpdatedObjectIDsKey = @"updated_objectIDs",
         *const NSDeletedObjectIDsKey = @"deleted_objectIDs", *const NSPersistentHistoryTrackingKey = @"NSPersistentHistoryTrackingKey",
         *const NSPersistentStoreRemoteChangeNotificationPostOptionKey = @"NSPersistentStoreRemoteChangeNotificationPostOptionKey",
         *const NSSQLitePragmasOption = @"NSSQLitePragmasOption";
@implementation NSPersistentStoreDescription
- (instancetype)init { return [self initWithURL:nil]; }
+ (instancetype)persistentStoreDescriptionWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
- (instancetype)initWithURL:(NSURL *)url {
  if ((self = [super init])) {
    _options = @{};
    _URL = [url copy];
    _type = NSSQLiteStoreType;
    _shouldMigrateStoreAutomatically = _shouldInferMappingModelAutomatically = YES;
  }
  return self;
}
- (void)setOption:(NSObject *)option forKey:(NSString *)key {
  NSMutableDictionary *options = [_options mutableCopy];
  options[key] = option;
  _options = [options copy];
}
- (id)copyWithZone:(NSZone *)zone {
  NSPersistentStoreDescription *d = [[NSPersistentStoreDescription alloc] initWithURL:_URL];
  d.type = _type;
  d->_options = _options;
  d.shouldAddStoreAsynchronously = _shouldAddStoreAsynchronously;
  d.shouldMigrateStoreAutomatically = _shouldMigrateStoreAutomatically;
  d.shouldInferMappingModelAutomatically = _shouldInferMappingModelAutomatically;
  return d;
}
@end
@implementation NSPersistentContainer
+ (instancetype)persistentContainerWithName:(NSString *)name { return [[self alloc] initWithName:name]; }
+ (instancetype)persistentContainerWithName:(NSString *)name managedObjectModel:(NSManagedObjectModel *)model {
  return [[self alloc] initWithName:name managedObjectModel:model];
}
+ (NSURL *)defaultDirectoryURL {
  NSString *path =
      NSSearchPathForDirectoriesInDomains(NSApplicationSupportDirectory, NSUserDomainMask, YES).firstObject;
  return [NSURL fileURLWithPath:path isDirectory:YES];
}
- (instancetype)initWithName:(NSString *)name {
  NSURL *url = [NSBundle.mainBundle URLForResource:name withExtension:@"momd"] ?: [NSBundle.mainBundle URLForResource:name withExtension:@"mom"];
  return [self initWithName:name managedObjectModel:url ? [[NSManagedObjectModel alloc] initWithContentsOfURL:url]
                                                        : [NSManagedObjectModel new]];
}
- (instancetype)initWithName:(NSString *)name managedObjectModel:(NSManagedObjectModel *)model {
  if ((self = [super init])) {
    _name = [name copy];
    _managedObjectModel = model;
    _persistentStoreCoordinator = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
    _viewContext = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
    _viewContext.persistentStoreCoordinator = _persistentStoreCoordinator;
    NSURL *url = [[NSPersistentContainer defaultDirectoryURL]
        URLByAppendingPathComponent:[name stringByAppendingString:@".sqlite"]];
    _persistentStoreDescriptions = @[ [NSPersistentStoreDescription persistentStoreDescriptionWithURL:url] ];
  }
  return self;
}
- (void)loadPersistentStoresWithCompletionHandler:(void (^)(NSPersistentStoreDescription *, NSError *))block {
  for (NSPersistentStoreDescription *d in self.persistentStoreDescriptions) {
    void (^load)(void) = ^{
      NSError *error = nil;
      NSMutableDictionary *options = [d.options mutableCopy];
      if (!options[NSMigratePersistentStoresAutomaticallyOption])
        options[NSMigratePersistentStoresAutomaticallyOption] = @(d.shouldMigrateStoreAutomatically);
      if (!options[NSInferMappingModelAutomaticallyOption])
        options[NSInferMappingModelAutomaticallyOption] = @(d.shouldInferMappingModelAutomatically);
      [self.persistentStoreCoordinator addPersistentStoreWithType:d.type configuration:nil URL:d.URL options:options error:&error];
      block(d, error);
    };
    if (d.shouldAddStoreAsynchronously) dispatch_async(dispatch_get_global_queue(0, 0), load);
    else load();
  }
}
- (NSManagedObjectContext *)newBackgroundContext {
  NSManagedObjectContext *c = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
  c.persistentStoreCoordinator = _persistentStoreCoordinator;
  return c;
}
- (void)performBackgroundTask:(void (^)(NSManagedObjectContext *))block {
  NSManagedObjectContext *c = [self newBackgroundContext];
  [c performBlock:^{ block(c); }];
}
@end

BOOL ApxDataError(NSError **error, NSInteger code, NSString *message) {
  if (error) *error = [NSError errorWithDomain:NSCocoaErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey:message}];
  return NO;
}

// Schema records describe the stored values only. A change of class or property
// order needs no migration. Never interpret a different SQLite format as ours.
static NSDictionary *schema(NSManagedObjectModel *model) {
  NSMutableDictionary *entities = [NSMutableDictionary dictionary];
  for (NSEntityDescription *e in model.entities) {
    NSMutableDictionary *columns = [NSMutableDictionary dictionary];
    for (NSPropertyDescription *p in e.properties) {
      if (p.transient) continue;
      if ([p isKindOfClass:NSAttributeDescription.class])
        columns[p.name] = @[@([e.attributesByName[p.name] attributeType]), @(p.optional)];
      else {
        NSRelationshipDescription *r = e.relationshipsByName[p.name];
        columns[p.name] = @[r.destinationEntity.name ?: @"", @(r.toMany), @(r.ordered), @(p.optional), @(r.minCount), @(r.maxCount)];
      }
    }
    entities[e.name] = columns;
  }
  return entities;
}

// Reject a damaged archive before interpreting its keys, or migrating and
// overwriting it. The SQLite header alone does not identify a valid snapshot.
static BOOL wellFormed(NSDictionary *rows, NSDictionary *schema) {
  for (NSString *name in schema) {
    if (![name isKindOfClass:NSString.class] || ![schema[name] isKindOfClass:NSDictionary.class]) return NO;
    for (NSString *key in schema[name]) {
      NSArray *field = schema[name][key];
      if (![field isKindOfClass:NSArray.class] || (field.count != 2 && field.count != 6)) return NO;
    }
  }
  for (NSString *key in rows) {
    NSDictionary *record = rows[key];
    if (![key isKindOfClass:NSString.class] || ![record isKindOfClass:NSDictionary.class] ||
        ![record[@"entity"] isKindOfClass:NSString.class] || ![record[@"values"] isKindOfClass:NSDictionary.class]) return NO;
    NSDictionary *columns = schema[record[@"entity"]];
    if (!columns) return NO;
    for (NSString *name in record[@"values"]) {
      NSArray *type = columns[name];
      if (!type) return NO;
      id value = record[@"values"][name];
      if (type.count == 6) {
        if (![type[1] isKindOfClass:NSNumber.class]) return NO;
        if ([type[1] boolValue]) {
          if (![value isKindOfClass:NSArray.class]) return NO;
          for (id uuid in value) if (![uuid isKindOfClass:NSString.class]) return NO;
        } else if (![value isKindOfClass:NSString.class]) return NO;
      } else {
        if (![type[0] isKindOfClass:NSNumber.class]) return NO;
        Class cls;
        switch ([type[0] unsignedIntegerValue]) {
          case NSStringAttributeType: case NSUUIDAttributeType: case NSURIAttributeType:
          case NSDecimalAttributeType: cls = NSString.class; break;
          case NSDateAttributeType: cls = NSDate.class; break;
          case NSBinaryDataAttributeType: cls = NSData.class; break;
          case NSInteger16AttributeType: case NSInteger32AttributeType: case NSInteger64AttributeType:
          case NSDoubleAttributeType: case NSFloatAttributeType: case NSBooleanAttributeType: cls = NSNumber.class; break;
          default: apx_gap("Core Data: unsupported stored attribute type"); return NO;
        }
        if (![value isKindOfClass:cls]) return NO;
      }
    }
  }
  return YES;
}

static NSDictionary *migrate(NSDictionary *rows, NSDictionary *old, NSDictionary *current, NSManagedObjectModel *model) {
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in rows) {
    NSString *name = rows[key][@"entity"];
    NSEntityDescription *e = model.entitiesByName[name];
    if (!e) return nil;
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *field in current[name]) {
      NSPropertyDescription *p = e.propertiesByName[field];
      NSString *source = old[name][field] ? field : p.renamingIdentifier;
      id type = source ? old[name][source] : nil;
      if (type && ![type isEqual:current[name][field]]) return nil;
      id v = type ? rows[key][@"values"][source] : e._apxDefaults[field];
      if (!v && !p.optional && ![e.relationshipsByName[field] isToMany]) return nil;
      if (v) values[field] = v;
    }
    result[key] = @{@"entity":name, @"values":values};
  }
  return result;
}

@implementation NSPersistentStore {
  sqlite3 *_db;
  NSDictionary *_rows, *_schema;
  sqlite3_int64 _revision;
  NSArray *_history;
  BOOL _tracking;
}
- (void)dealloc { if (_db) sqlite3_close(_db); }
- (NSDictionary *)_apxRows { @synchronized (self) { return _rows; } }
- (NSArray *)_apxHistory { @synchronized (self) { return _tracking ? _history : nil; } }
- (BOOL)_apxPrune:(NSArray *)records replacing:(NSArray *)previous error:(NSError **)error {
  @synchronized (self) {
    if (_history != previous) return ApxDataError(error, NSCoreDataError, @"History changed during prune.");
    return [self _apxWrite:_rows history:records error:error];
  }
}
// Small test stores use one atomic snapshot. A stale writer must fail, including
// when another coordinator opened the same file and has since committed.
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context error:(NSError **)error {
  @synchronized (self) {
    if (_rows != old) return ApxDataError(error, NSCoreDataError, @"Concurrent save. Retry the transaction.");
    if (!wellFormed(rows, _schema))
      return ApxDataError(error, NSManagedObjectValidationError, @"Invalid value for the store's schema.");
    NSArray *next = _history;
    if (_tracking && context) {
      NSDictionary *record = ApxTransaction(old, rows, _revision + 1, context);
      if (record) next = [_history arrayByAddingObject:record];
    }
    return [self _apxWrite:rows history:next error:error];
  }
}
// Publish both parts only after the same compare-and-swap SQLite write succeeds.
- (BOOL)_apxWrite:(NSDictionary *)rows history:(NSArray *)history error:(NSError **)error {
  if (_db) {
    NSDictionary *snapshot = @{@"rows":rows, @"schema":_schema, @"id":_identifier, @"history":history};
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0
                                                             options:0 error:error];
    if (!bytes) return NO;
    const char *sql = _revision ? "UPDATE apx_coredata SET data=?1, revision=revision+1 WHERE revision=?2 AND id=1"
                                : "INSERT INTO apx_coredata(id,data,revision) VALUES(1,?1,1)";
    sqlite3_stmt *stmt = NULL;
    BOOL ok = sqlite3_prepare_v2(_db, sql, -1, &stmt, NULL) == SQLITE_OK &&
              bytes.length <= INT_MAX && sqlite3_bind_blob(stmt, 1, bytes.bytes, (int)bytes.length, SQLITE_TRANSIENT) == SQLITE_OK &&
              (!_revision || sqlite3_bind_int64(stmt, 2, _revision) == SQLITE_OK) &&
              sqlite3_step(stmt) == SQLITE_DONE && sqlite3_changes(_db) == 1;
    sqlite3_finalize(stmt);
    if (!ok) return ApxDataError(error, NSCoreDataError, @"Could not write the SQLite store or it changed on disk.");
  }
  _revision++;
  _history = [history copy];
  _rows = [rows copy];
  return YES;
}
- (BOOL)_apxOpen:(NSString *)type url:(NSURL *)url model:(NSManagedObjectModel *)model
         options:(NSDictionary *)options error:(NSError **)error {
  _type = [type copy];
  _URL = url;
  _rows = @{};
  _tracking = [options[NSPersistentHistoryTrackingKey] boolValue];
  _history = @[];
  _identifier = NSUUID.UUID.UUIDString;
  _schema = schema(model);
  if ([type isEqual:NSInMemoryStoreType] || ([type isEqual:NSSQLiteStoreType] && [url.path isEqual:@"/dev/null"])) return YES;
  if (![type isEqual:NSSQLiteStoreType] || !url.isFileURL || !url.path.length) {
    apx_gap("Core Data: only SQLite file and in-memory stores are supported");
    return ApxDataError(error, NSPersistentStoreOpenError, @"Unsupported store type or URL.");
  }
  if (![NSFileManager.defaultManager createDirectoryAtPath:url.path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:error]) return NO;
  BOOL empty = ![NSFileManager.defaultManager attributesOfItemAtPath:url.path error:NULL].fileSize;
  if (sqlite3_open(url.path.fileSystemRepresentation, &_db) != SQLITE_OK ||
      (empty && sqlite3_exec(_db, "CREATE TABLE apx_coredata(id INTEGER PRIMARY KEY,data BLOB,revision INTEGER)",
                             NULL, NULL, NULL) != SQLITE_OK))
    return ApxDataError(error, NSPersistentStoreOpenError, @"Could not create the SQLite store.");
  sqlite3_stmt *stmt = NULL;
  if (sqlite3_prepare_v2(_db, "SELECT data,revision FROM apx_coredata WHERE id=1", -1, &stmt, NULL) != SQLITE_OK)
    return ApxDataError(error, NSPersistentStoreOpenError, @"This isn't an apksim Core Data store.");
  int status = sqlite3_step(stmt);
  NSData *data = nil;
  if (status == SQLITE_ROW) {
    data = [NSData dataWithBytes:sqlite3_column_blob(stmt, 0) length:sqlite3_column_bytes(stmt, 0)];
    _revision = sqlite3_column_int64(stmt, 1);
  }
  sqlite3_finalize(stmt);
  if (status == SQLITE_DONE) return [self _apxCommit:_rows replacing:_rows context:nil error:error];
  NSDictionary *snapshot = data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL] : nil;
  if (![snapshot isKindOfClass:NSDictionary.class] || ![snapshot[@"rows"] isKindOfClass:NSDictionary.class] ||
      ![snapshot[@"id"] isKindOfClass:NSString.class] || ![snapshot[@"schema"] isKindOfClass:NSDictionary.class] || _revision < 1 ||
      !wellFormed(snapshot[@"rows"], snapshot[@"schema"]) ||
      (snapshot[@"history"] && !ApxValidHistory(snapshot[@"history"], _revision)))
    return ApxDataError(error, NSPersistentStoreOpenError, @"Damaged Core Data store.");
  _identifier = snapshot[@"id"];
  _rows = snapshot[@"rows"];
  _history = snapshot[@"history"] ?: @[];
  if ([_schema isEqual:snapshot[@"schema"]]) return YES;
  if ([options[NSMigratePersistentStoresAutomaticallyOption] boolValue] && [options[NSInferMappingModelAutomaticallyOption] boolValue]) {
    NSDictionary *next = migrate(_rows, snapshot[@"schema"], _schema, model);
    if (next) return [self _apxCommit:next replacing:_rows context:nil error:error];
  }
  return ApxDataError(error, NSPersistentStoreIncompatibleVersionHashError, @"The model and store are incompatible.");
}
@end

@implementation NSPersistentStoreCoordinator
- (instancetype)initWithManagedObjectModel:(NSManagedObjectModel *)model {
  if ((self = [super init])) {
    _managedObjectModel = model;
    _persistentStores = @[];
  }
  return self;
}
- (NSPersistentStore *)addPersistentStoreWithType:(NSString *)type configuration:(NSString *)configuration
                                             URL:(NSURL *)url options:(NSDictionary *)options error:(NSError **)error {
  @synchronized (self) {
    if (!_managedObjectModel.entities.count) {
      apx_gap("Core Data (stores do not load, fetches and saves fail)");
      ApxDataError(error, NSPersistentStoreOpenError, @"No managed object model was found.");
      return nil;
    }
    if (_persistentStores.count || configuration) {
      apx_gap("Core Data: multiple stores and named configurations");
      ApxDataError(error, NSPersistentStoreOpenError, @"Only a single store with the default configuration is supported.");
      return nil;
    }
    for (NSString *key in options) {
      if ([key isEqual:NSPersistentHistoryTrackingKey]) continue;
      if ([key isEqual:NSPersistentStoreRemoteChangeNotificationPostOptionKey]) {
        if ([options[key] boolValue]) apx_gap("Core Data: remote change notifications unavailable");
        continue;
      }
      if (![key isEqual:NSMigratePersistentStoresAutomaticallyOption] && ![key isEqual:NSInferMappingModelAutomaticallyOption]) {
        apx_gap("Core Data: unsupported persistent store option");
        ApxDataError(error, NSPersistentStoreOpenError, [NSString stringWithFormat:@"Unsupported store option %@", key]);
        return nil;
      }
    }
    NSPersistentStore *store = [NSPersistentStore new];
    if (![store _apxOpen:type url:url model:_managedObjectModel options:options error:error]) return nil;
    _persistentStores = @[store];
    return store;
  }
}
@end

// An inferred mapping is a pair of value schemas. Use the same migration
// rules when copying a store as when opening it with auto-migration enabled.
@interface NSMappingModel ()
@property (readonly) NSDictionary *_apxSource, *_apxDestination;
@end
@implementation NSMappingModel
+ (instancetype)inferredMappingModelForSourceModel:(NSManagedObjectModel *)source
    destinationModel:(NSManagedObjectModel *)destination error:(NSError **)error {
  NSMappingModel *mapping = [self new];
  mapping->__apxSource = schema(source);
  mapping->__apxDestination = schema(destination);
  for (NSString *name in mapping->__apxSource) {
    NSEntityDescription *entity = destination.entitiesByName[name];
    NSDictionary *columns = mapping->__apxSource[name];
    if (!entity) {
      ApxDataError(error, NSPersistentStoreIncompatibleVersionHashError, @"A source entity is missing in the destination.");
      return nil;
    }
    for (NSString *field in mapping->__apxDestination[name]) {
      NSPropertyDescription *property = entity.propertiesByName[field];
      id type = columns[field] ?: (property.renamingIdentifier ? columns[property.renamingIdentifier] : nil);
      if (type ? ![type isEqual:mapping->__apxDestination[name][field]]
               : (!property.optional && !entity._apxDefaults[field] && !entity.relationshipsByName[field].toMany)) {
        ApxDataError(error, NSPersistentStoreIncompatibleVersionHashError, @"The change needs a custom mapping.");
        return nil;
      }
    }
  }
  return mapping;
}
@end

@implementation NSMigrationManager {
  NSError *_cancelled;
}
- (instancetype)initWithSourceModel:(NSManagedObjectModel *)sourceModel destinationModel:(NSManagedObjectModel *)destinationModel {
  if ((self = [super init])) {
    _sourceModel = sourceModel;
    _destinationModel = destinationModel;
  }
  return self;
}
- (void)reset {
  _mappingModel = nil;
  _migrationProgress = 0;
  @synchronized (self) { _cancelled = nil; }
}
- (void)cancelMigrationWithError:(NSError *)error { @synchronized (self) { _cancelled = error; } }
- (BOOL)migrateStoreFromURL:(NSURL *)sourceURL type:(NSString *)sourceType options:(NSDictionary *)sourceOptions
           withMappingModel:(NSMappingModel *)mapping toDestinationURL:(NSURL *)destinationURL
            destinationType:(NSString *)destinationType destinationOptions:(NSDictionary *)destinationOptions error:(NSError **)error {
  _migrationProgress = 0;
  @synchronized (self) {
    if (_cancelled) {
      if (error) *error = _cancelled;
      _cancelled = nil;
      return NO;
    }
  }
  NSFileManager *files = NSFileManager.defaultManager;
  if (!sourceURL.isFileURL || !destinationURL.isFileURL || ![sourceType isEqual:NSSQLiteStoreType] ||
      ![destinationType isEqual:NSSQLiteStoreType] || ![files attributesOfItemAtPath:sourceURL.path error:NULL].fileSize ||
      [files fileExistsAtPath:destinationURL.path]) {
    return ApxDataError(error, NSPersistentStoreOpenError, @"Migration needs an existing SQLite source and a new file URL.");
  }
  if (![mapping._apxSource isEqual:schema(_sourceModel)] || ![mapping._apxDestination isEqual:schema(_destinationModel)]) {
    apx_gap("Core Data: custom migration mapping");
    return ApxDataError(error, NSCoreDataError, @"The mapping must be inferred from the supplied models.");
  }
  _mappingModel = mapping;
  NSMutableDictionary *options = [sourceOptions mutableCopy] ?: [NSMutableDictionary dictionary];
  options[NSMigratePersistentStoresAutomaticallyOption] = @NO;
  NSPersistentStoreCoordinator *input = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:_sourceModel];
  NSPersistentStore *store = [input addPersistentStoreWithType:sourceType configuration:nil URL:sourceURL options:options error:error];
  if (!store) return NO;
  NSDictionary *rows = migrate(store._apxRows, mapping._apxSource, mapping._apxDestination, _destinationModel);
  if (!rows) return ApxDataError(error, NSCoreDataError, @"The destination cannot represent the source values.");
  NSURL *temp = [destinationURL.URLByDeletingLastPathComponent URLByAppendingPathComponent:NSUUID.UUID.UUIDString];
  NSPersistentStoreCoordinator *output = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:_destinationModel];
  NSPersistentStore *copy = [output addPersistentStoreWithType:destinationType configuration:nil URL:temp options:destinationOptions error:error];
  BOOL ok = copy && [copy _apxCommit:rows replacing:copy._apxRows context:nil error:error];
  @synchronized (self) {
    if (_cancelled) { if (error) *error = _cancelled; _cancelled = nil; ok = NO; }
  }
  if (ok) ok = [files moveItemAtURL:temp toURL:destinationURL error:error];
  if (!ok) [files removeItemAtURL:temp error:NULL];
  else _migrationProgress = 1;
  return ok;
}
@end

static BOOL customPolicy(NSError **error) {
  apx_gap("Core Data: custom migration policy");
  return ApxDataError(error, NSCoreDataError, @"Only inferred mappings are supported.");
}
@implementation NSEntityMigrationPolicy
- (BOOL)beginEntityMapping:(NSEntityMapping *)mapping manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)createDestinationInstancesForSourceInstance:(NSManagedObject *)object entityMapping:(NSEntityMapping *)mapping
                                           manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)endInstanceCreationForEntityMapping:(NSEntityMapping *)mapping manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)createRelationshipsForDestinationInstance:(NSManagedObject *)object entityMapping:(NSEntityMapping *)mapping
                                         manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)endRelationshipCreationForEntityMapping:(NSEntityMapping *)mapping manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)performCustomValidationForEntityMapping:(NSEntityMapping *)mapping manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
- (BOOL)endEntityMapping:(NSEntityMapping *)mapping manager:(NSMigrationManager *)manager error:(NSError **)error {
  return customPolicy(error);
}
@end
