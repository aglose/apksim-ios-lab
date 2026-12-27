#import "Managed_Private.h"
#import <sqlite3.h>

NSString *const NSSQLiteStoreType = @"SQLite", *const NSBinaryStoreType = @"Binary",
                *const NSInMemoryStoreType = @"InMemory";
NSString *const NSMigratePersistentStoresAutomaticallyOption = @"NSMigratePersistentStoresAutomaticallyOption",
         *const NSInferMappingModelAutomaticallyOption = @"NSInferMappingModelAutomaticallyOption";
NSNotificationName const NSManagedObjectContextDidSaveNotification = @"NSManagingContextDidSaveChangesNotification",
                         NSManagedObjectContextWillSaveNotification = @"NSManagedObjectContextWillSaveNotification",
                         NSManagedObjectContextObjectsDidChangeNotification =
                             @"NSObjectsChangedInManagingContextNotification",
                         NSPersistentStoreRemoteChangeNotification = @"NSPersistentStoreRemoteChangeNotification";
NSString *const NSPersistentStoreURLKey = @"storeURL", *const NSPersistentHistoryTokenKey = @"historyToken";
NSString *const NSStoreTypeKey = @"NSStoreType", *const NSStoreUUIDKey = @"NSStoreUUID",
                *const NSStoreModelVersionHashesKey = @"NSStoreModelVersionHashes",
                *const NSReadOnlyPersistentStoreOption = @"NSReadOnlyPersistentStoreOption",
                *const NSPersistentStoreFileProtectionKey = @"NSPersistentStoreFileProtectionKey",
                *const NSPersistentStoreTimeoutOption = @"NSPersistentStoreTimeoutOption",
                *const NSPersistentStoreForceDestroyOption = @"NSPersistentStoreForceDestroyOption",
                *const NSSQLiteAnalyzeOption = @"NSSQLiteAnalyzeOption",
                *const NSSQLiteManualVacuumOption = @"NSSQLiteManualVacuumOption";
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
  d.configuration = _configuration;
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
    NSURL *url = [[self.class defaultDirectoryURL]
        URLByAppendingPathComponent:[name stringByAppendingString:@".sqlite"]];
    _persistentStoreDescriptions = @[ [NSPersistentStoreDescription persistentStoreDescriptionWithURL:url] ];
  }
  return self;
}
- (void)loadPersistentStoresWithCompletionHandler:(void (^)(NSPersistentStoreDescription *, NSError *))block {
  for (NSPersistentStoreDescription *d in self.persistentStoreDescriptions)
    [self.persistentStoreCoordinator addPersistentStoreWithDescription:d completionHandler:block];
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
NSDictionary *ApxEntitySchema(NSEntityDescription *e) {
  NSMutableDictionary *columns = [NSMutableDictionary dictionary];
  for (NSPropertyDescription *p in e.properties) {
    if (p.transient || !p.name) continue;
    if ([p isKindOfClass:NSAttributeDescription.class])
      columns[p.name] = @[@([e.attributesByName[p.name] attributeType]), @(p.optional)];
    else {
      NSRelationshipDescription *r = e.relationshipsByName[p.name];
      columns[p.name] = @[r.destinationEntity.name ?: @"", @(r.toMany), @(r.ordered), @(p.optional), @(r.minCount), @(r.maxCount)];
    }
  }
  return [columns copy];
}
// A store of a configuration has only the entities that are in it.
static NSDictionary *schema(NSManagedObjectModel *model, NSString *configuration) {
  NSMutableDictionary *entities = [NSMutableDictionary dictionary];
  for (NSEntityDescription *e in [model entitiesForConfiguration:configuration]) entities[e.name] = ApxEntitySchema(e);
  return [entities copy];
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
          case NSTransformableAttributeType:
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

// The changes that need no mapping model: properties and entities that are new, gone or renamed, and other cardinalities.
static BOOL converts(NSArray *from, NSArray *to) {
  if (from.count != to.count) return NO;
  return [from[0] isEqual:to[0]] && (from.count == 2 || [to[1] boolValue] || ![from[1] boolValue]);  // to-many to to-one drops objects
}
static NSString *sourceEntity(NSEntityDescription *e, NSDictionary *old) {
  if (old[e.name]) return e.name;
  return e.renamingIdentifier && old[e.renamingIdentifier] ? e.renamingIdentifier : nil;
}
static NSString *sourceField(NSPropertyDescription *p, NSDictionary *columns) {
  if (columns[p.name]) return p.name;
  return p.renamingIdentifier && columns[p.renamingIdentifier] ? p.renamingIdentifier : nil;
}
static NSArray *renamedType(NSArray *type, NSManagedObjectModel *model, NSDictionary *old) {
  if (type.count != 6) return type;
  for (NSEntityDescription *e in model.entities)
    if ([e.name isEqual:type[0]]) {
      NSMutableArray *source = [type mutableCopy];
      source[0] = sourceEntity(e, old) ?: type[0];
      return source;
    }
  return type;
}
// Nil when the change needs a mapping model of its own.
static NSDictionary *migrate(NSDictionary *rows, NSDictionary *old, NSDictionary *current, NSManagedObjectModel *model) {
  NSMutableDictionary<NSString *, NSEntityDescription *> *targets = [NSMutableDictionary dictionary];
  for (NSEntityDescription *e in model.entities) if (sourceEntity(e, old)) targets[sourceEntity(e, old)] = e;
  NSMutableDictionary *result = [NSMutableDictionary dictionary];
  for (NSString *key in rows) {
    NSString *source = rows[key][@"entity"];
    NSEntityDescription *e = targets[source];
    if (!current[e.name]) continue;  // nor when the configuration has it no more
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *field in current[e.name]) {
      NSPropertyDescription *p = e.propertiesByName[field];
      NSString *name = sourceField(p, old[source]);
      NSArray *type = name ? old[source][name] : nil;
      if (type && !converts(type, renamedType(current[e.name][field], model, old))) return nil;
      id v = type ? rows[key][@"values"][name] : nil;
      NSRelationshipDescription *r = e.relationshipsByName[field];
      if (r && v) {
        NSMutableArray *kept = [NSMutableArray array];
        for (NSString *uuid in [type[1] boolValue] ? v : @[v]) if (rows[uuid] && targets[rows[uuid][@"entity"]]) [kept addObject:uuid];
        v = r.toMany ? kept : kept.firstObject;
      }
      if (!v) v = e._apxDefaults[field];
      if (!v && !p.optional && !r.toMany) return nil;
      if (v) values[field] = v;
    }
    result[key] = @{@"entity":e.name, @"values":values};
  }
  return result;
}

static NSHashTable<NSPersistentStore *> *opened;  // under a lock on NSPersistentStore's class

@interface NSPersistentStore ()
@property (readwrite, weak) NSPersistentStoreCoordinator *persistentStoreCoordinator;
@end
@implementation NSPersistentStore {
  sqlite3 *_db;
  sqlite3_stmt *_version;
  int64_t _seen;  // SQLite's count of the changes that others made to the file
  NSDictionary *_rows, *_schema;
  NSString *_configuration;  // nil for the default one, of all entities
  sqlite3_int64 _revision;
  NSArray *_history;
  NSMutableDictionary *_extra;  // what the app put into the metadata
  BOOL _tracking, _announces, _lost;
}
- (void)dealloc {
  sqlite3_finalize(_version);
  if (_db) sqlite3_close(_db);
}
- (NSString *)configurationName { return _configuration ?: @"PF_DEFAULT_CONFIGURATION_NAME"; }
- (BOOL)_apxTakes:(NSEntityDescription *)entity { return _schema[entity.name] != nil; }
- (NSDictionary *)_apxRows { @synchronized (self) { [self _apxCatchUp]; return _rows; } }
- (NSArray *)_apxHistory { @synchronized (self) { [self _apxCatchUp]; return _tracking ? _history : nil; } }
- (NSDictionary *)metadata {
  @synchronized (self) {
    NSMutableDictionary *all = [NSMutableDictionary dictionaryWithDictionary:_extra ?: @{}];
    all[NSStoreTypeKey] = _type;
    all[NSStoreUUIDKey] = _identifier;
    all[NSStoreModelVersionHashesKey] = ApxVersionHashes(_schema);
    all[@"apxSchema"] = _schema;
    return [all copy];
  }
}
- (void)setMetadata:(NSDictionary *)metadata {
  @synchronized (self) {
    _extra = [metadata mutableCopy];
    [_extra removeObjectsForKeys:@[NSStoreTypeKey, NSStoreUUIDKey, NSStoreModelVersionHashesKey, @"apxSchema"]];
    [self _apxCatchUp];
    NSError *error;
    if (![self _apxWrite:_rows history:_history moved:NULL error:&error]) NSLog(@"The metadata of the store was not saved: %@", error);
  }
}
// Another coordinator, or another process, may have written to the file since.
- (void)_apxCatchUp {
  if (!_db || !_revision || _lost) return;
  if (!_version && sqlite3_prepare_v2(_db, "PRAGMA data_version", -1, &_version, NULL) != SQLITE_OK) return;
  int64_t seen = sqlite3_step(_version) == SQLITE_ROW ? sqlite3_column_int64(_version, 0) : _seen;
  sqlite3_reset(_version);
  if (seen == _seen) return;
  _seen = seen;
  sqlite3_int64 revision = 0;
  NSDictionary *snapshot = [self _apxRead:&revision];
  if (revision == _revision) return;
  if (!snapshot || ![_schema isEqual:snapshot[@"schema"]] || ![_identifier isEqual:snapshot[@"id"]]) {
    _lost = YES;  // the saves of this coordinator fail from here on, as the revision tells
    apx_gap("Core Data: another coordinator migrated or replaced a store that is open");
    return;
  }
  [self _apxTake:snapshot revision:revision];
}
- (void)_apxTake:(NSDictionary *)snapshot revision:(sqlite3_int64)revision {
  _identifier = snapshot[@"id"];
  _rows = snapshot[@"rows"];
  _history = snapshot[@"history"] ?: @[];
  _extra = [snapshot[@"metadata"] mutableCopy];
  _revision = revision;
}
// Nil for a file without a snapshot (revision 0) and for a damaged one.
- (NSDictionary *)_apxRead:(sqlite3_int64 *)revision {
  sqlite3_stmt *stmt = NULL;
  NSData *data = nil;
  *revision = -1;
  if (sqlite3_prepare_v2(_db, "SELECT data,revision FROM apx_coredata WHERE id=1", -1, &stmt, NULL) != SQLITE_OK) return nil;
  int status = sqlite3_step(stmt);
  if (status == SQLITE_ROW) {
    data = [NSData dataWithBytes:sqlite3_column_blob(stmt, 0) length:sqlite3_column_bytes(stmt, 0)];
    *revision = sqlite3_column_int64(stmt, 1);
  } else if (status == SQLITE_DONE) *revision = 0;
  sqlite3_finalize(stmt);
  NSDictionary *snapshot = data ? [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL] : nil;
  if (![snapshot isKindOfClass:NSDictionary.class] || ![snapshot[@"rows"] isKindOfClass:NSDictionary.class] ||
      ![snapshot[@"id"] isKindOfClass:NSString.class] || ![snapshot[@"schema"] isKindOfClass:NSDictionary.class] || *revision < 1 ||
      !wellFormed(snapshot[@"rows"], snapshot[@"schema"]) ||
      (snapshot[@"metadata"] && ![snapshot[@"metadata"] isKindOfClass:NSDictionary.class]) ||
      (snapshot[@"history"] && !ApxValidHistory(snapshot[@"history"], *revision))) return nil;
  return snapshot;
}
- (BOOL)_apxPrune:(NSArray *)records replacing:(NSArray *)previous error:(NSError **)error {
  @synchronized (self) {
    [self _apxCatchUp];
    if (_history != previous) return ApxDataError(error, NSCoreDataError, @"History changed during prune.");
    return [self _apxWrite:_rows history:records moved:NULL error:error];
  }
}
// The store is one atomic snapshot. Whoever built the next one on an older snapshot is told so and builds it again; only
// the caller knows which objects matter to it.
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context
             moved:(BOOL *)moved error:(NSError **)error {
  if (moved) *moved = NO;
  @synchronized (self) {
    if (_readOnly) return ApxDataError(error, NSPersistentStoreSaveError, @"The store is read only.");
    [self _apxCatchUp];
    if (_rows != old) {
      if (moved) *moved = YES;
      return ApxDataError(error, NSManagedObjectMergeError, @"The store changed during the save.");
    }
    if (!wellFormed(rows, _schema))
      return ApxDataError(error, NSManagedObjectValidationError, @"Invalid value for the store's schema.");
    NSArray *next = _history;
    if (_tracking && context) {
      NSDictionary *record = ApxTransaction(old, rows, _revision + 1, context);
      if (record) next = [_history arrayByAddingObject:record];
    }
    if (![self _apxWrite:rows history:next moved:moved error:error]) return NO;
  }
  [self _apxAnnounce];
  return YES;
}
// Publish both parts only after the same compare-and-swap SQLite write succeeds.
- (BOOL)_apxWrite:(NSDictionary *)rows history:(NSArray *)history moved:(BOOL *)moved error:(NSError **)error {
  if (_db) {
    NSDictionary *snapshot = @{@"rows":rows, @"schema":_schema, @"id":_identifier, @"history":history, @"metadata":_extra ?: @{}};
    NSData *bytes = [NSPropertyListSerialization dataWithPropertyList:snapshot format:NSPropertyListBinaryFormat_v1_0
                                                             options:0 error:error];
    if (!bytes) return NO;
    if (bytes.length > INT_MAX) return ApxDataError(error, NSPersistentStoreSaveError, @"The store is too large.");
    const char *sql = _revision ? "UPDATE apx_coredata SET data=?1, revision=revision+1 WHERE revision=?2 AND id=1"
                                : "INSERT OR IGNORE INTO apx_coredata(id,data,revision) VALUES(1,?1,1)";
    sqlite3_stmt *stmt = NULL;
    BOOL ok = sqlite3_prepare_v2(_db, sql, -1, &stmt, NULL) == SQLITE_OK &&
              sqlite3_bind_blob(stmt, 1, bytes.bytes, (int)bytes.length, SQLITE_TRANSIENT) == SQLITE_OK &&
              (!_revision || sqlite3_bind_int64(stmt, 2, _revision) == SQLITE_OK) &&
              sqlite3_step(stmt) == SQLITE_DONE;
    sqlite3_finalize(stmt);
    if (!ok) return ApxDataError(error, NSPersistentStoreSaveError,
                                 [NSString stringWithFormat:@"Could not write the store: %s.", sqlite3_errmsg(_db)]);
    if (sqlite3_changes(_db) != 1) {
      if (moved) *moved = !_lost;
      return ApxDataError(error, NSManagedObjectMergeError, @"Somebody else changed the store.");
    }
  }
  _revision++;
  _history = [history copy];
  _rows = [rows copy];
  return YES;
}
// To every coordinator in this process that has the file open and asked for it.
- (void)_apxAnnounce {
  NSArray *stores;
  @synchronized (NSPersistentStore.class) { stores = opened.allObjects; }
  for (NSPersistentStore *s in stores) {
    if (!s->_announces || (s != self && !(_db && s->_db && [s->_URL.path isEqual:_URL.path]))) continue;
    NSPersistentStoreCoordinator *coordinator = s.persistentStoreCoordinator;
    if (!coordinator) continue;
    NSMutableDictionary *info = [@{NSStoreUUIDKey:_identifier} mutableCopy];
    info[NSPersistentStoreURLKey] = s->_URL;
    info[NSPersistentHistoryTokenKey] = ApxHistoryToken(_identifier, [[s _apxHistory].lastObject[@"number"] longLongValue]);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
      [NSNotificationCenter.defaultCenter postNotificationName:NSPersistentStoreRemoteChangeNotification object:coordinator userInfo:info];
    });
  }
}
- (BOOL)_apxOpen:(NSString *)type configuration:(NSString *)configuration url:(NSURL *)url model:(NSManagedObjectModel *)model
         options:(NSDictionary *)options error:(NSError **)error {
  _type = [type copy];
  _configuration = [configuration copy];
  _URL = [url copy];
  _options = [options copy];
  _readOnly = [options[NSReadOnlyPersistentStoreOption] boolValue];
  _rows = @{};
  _tracking = [options[NSPersistentHistoryTrackingKey] boolValue];
  _announces = [options[NSPersistentStoreRemoteChangeNotificationPostOptionKey] boolValue];
  _history = @[];
  _identifier = NSUUID.UUID.UUIDString;
  _schema = schema(model, _configuration);
  @synchronized (NSPersistentStore.class) {
    if (!opened) opened = [NSHashTable weakObjectsHashTable];
    [opened addObject:self];
  }
  if ([type isEqual:NSInMemoryStoreType] || ([type isEqual:NSSQLiteStoreType] && [url.path isEqual:@"/dev/null"])) return YES;
  if (![type isEqual:NSSQLiteStoreType] || !url.isFileURL || !url.path.length) {
    apx_gap("Core Data: only SQLite file and in-memory stores are supported");
    return ApxDataError(error, NSPersistentStoreInvalidTypeError, @"Unsupported store type or URL.");
  }
  if (![NSFileManager.defaultManager createDirectoryAtPath:url.path.stringByDeletingLastPathComponent
                              withIntermediateDirectories:YES attributes:nil error:error]) return NO;
  if (sqlite3_open(url.path.fileSystemRepresentation, &_db) != SQLITE_OK)
    return ApxDataError(error, NSPersistentStoreOpenError, @"Could not open the SQLite store.");
  sqlite3_busy_timeout(_db, 10000);
  BOOL empty = ![NSFileManager.defaultManager attributesOfItemAtPath:url.path error:NULL].fileSize;
  if (empty && sqlite3_exec(_db, "CREATE TABLE IF NOT EXISTS apx_coredata(id INTEGER PRIMARY KEY,data BLOB,revision INTEGER)",
                            NULL, NULL, NULL) != SQLITE_OK)
    return ApxDataError(error, NSPersistentStoreOpenError, @"Could not create the SQLite store.");
  for (;;) {
    sqlite3_int64 revision;
    NSDictionary *snapshot = [self _apxRead:&revision];
    if (revision < 0) {
      if (!empty) apx_gap("Core Data: a SQLite store that this runner did not write");
      return ApxDataError(error, NSPersistentStoreOpenError, @"This isn't an apksim Core Data store.");
    }
    if (revision && !snapshot) return ApxDataError(error, NSPersistentStoreOpenError, @"Damaged Core Data store.");
    BOOL moved = NO;
    if (!revision) {
      if ([self _apxWrite:_rows history:_history moved:&moved error:error]) return YES;
      if (!moved) return NO;
      continue;  // another coordinator was first
    }
    [self _apxTake:snapshot revision:revision];
    if ([_schema isEqual:snapshot[@"schema"]]) return YES;
    if (![options[NSMigratePersistentStoresAutomaticallyOption] boolValue] || ![options[NSInferMappingModelAutomaticallyOption] boolValue])
      return ApxDataError(error, NSPersistentStoreIncompatibleVersionHashError, @"The model used to open the store is incompatible with the one used to create the store.");
    NSDictionary *next = migrate(_rows, snapshot[@"schema"], _schema, model);
    if (!next) {
      apx_gap("Core Data: migration that needs a mapping model");
      return ApxDataError(error, NSMigrationError, @"The change of the model needs a mapping model.");
    }
    if ([self _apxWrite:next history:_history moved:&moved error:error]) return YES;
    if (!moved) return NO;
  }
}
// For its metadata only: neither a model nor a migration.
- (BOOL)_apxPeek:(NSURL *)url error:(NSError **)error {
  _type = NSSQLiteStoreType;
  _URL = [url copy];
  sqlite3_int64 revision = -1;
  NSDictionary *snapshot = sqlite3_open_v2(url.path.fileSystemRepresentation, &_db, SQLITE_OPEN_READONLY, NULL) == SQLITE_OK
      ? [self _apxRead:&revision] : nil;
  if (!snapshot) return ApxDataError(error, NSPersistentStoreOpenError, @"This isn't an apksim Core Data store.");
  [self _apxTake:snapshot revision:revision];
  _schema = snapshot[@"schema"];
  return YES;
}
@end

NSManagedObjectID *ApxObjectID(NSString *key, NSEntityDescription *entity, NSPersistentStore *store) {
  NSManagedObjectID *oid = [NSManagedObjectID new];
  oid._apxKey = key;
  oid.entity = entity;
  oid.persistentStore = store;
  return oid;
}

@implementation NSPersistentStoreCoordinator {
  dispatch_queue_t _queue;
  NSArray<NSDictionary *> *_parts;  // the rows of each store that _merged was made from
  NSDictionary *_merged;
}
- (instancetype)initWithManagedObjectModel:(NSManagedObjectModel *)model {
  if ((self = [super init])) {
    _queue = dispatch_queue_create("NSPersistentStoreCoordinator", NULL);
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
    if ([configuration isEqual:@"PF_DEFAULT_CONFIGURATION_NAME"]) configuration = nil;
    if (configuration && ![_managedObjectModel entitiesForConfiguration:configuration])
      [NSException raise:NSInvalidArgumentException format:@"Unsupported configuration name '%@'.", configuration];
    if (url && [self persistentStoreForURL:url]) {
      ApxDataError(error, NSPersistentStoreOpenError, @"The coordinator has a store at this URL already.");
      return nil;
    }
    NSSet *known = [NSSet setWithArray:@[NSPersistentHistoryTrackingKey, NSPersistentStoreRemoteChangeNotificationPostOptionKey,
        NSMigratePersistentStoresAutomaticallyOption, NSInferMappingModelAutomaticallyOption, NSReadOnlyPersistentStoreOption,
        NSPersistentStoreFileProtectionKey, NSPersistentStoreTimeoutOption, NSSQLiteAnalyzeOption, NSSQLiteManualVacuumOption]];
    for (NSString *key in options) {
      if ([known containsObject:key]) continue;  // protection, analysis and vacuum make no difference to this store
      apx_gap([NSString stringWithFormat:@"Core Data: store option %@", key].UTF8String);
    }
    NSPersistentStore *store = [NSPersistentStore new];
    if (![store _apxOpen:type configuration:configuration url:url model:_managedObjectModel options:options error:error]) return nil;
    store.persistentStoreCoordinator = self;
    _persistentStores = [_persistentStores arrayByAddingObject:store];
    return store;
  }
}
- (void)addPersistentStoreWithDescription:(NSPersistentStoreDescription *)d
                        completionHandler:(void (^)(NSPersistentStoreDescription *, NSError *))block {
  void (^load)(void) = ^{
    NSError *error = nil;
    NSMutableDictionary *options = [d.options mutableCopy];
    if (!options[NSMigratePersistentStoresAutomaticallyOption])
      options[NSMigratePersistentStoresAutomaticallyOption] = @(d.shouldMigrateStoreAutomatically);
    if (!options[NSInferMappingModelAutomaticallyOption])
      options[NSInferMappingModelAutomaticallyOption] = @(d.shouldInferMappingModelAutomatically);
    [self addPersistentStoreWithType:d.type configuration:d.configuration URL:d.URL options:options error:&error];
    block(d, error);
  };
  if (d.shouldAddStoreAsynchronously) dispatch_async(dispatch_get_global_queue(0, 0), load);
  else load();
}
- (BOOL)removePersistentStore:(NSPersistentStore *)store error:(NSError **)error {
  @synchronized (self) {
    if (![_persistentStores containsObject:store]) return ApxDataError(error, NSCoreDataError, @"The store isn't one of this coordinator's.");
    _persistentStores = [self _apxStoresBut:store];
    store.persistentStoreCoordinator = nil;
    return YES;
  }
}
- (NSArray *)_apxStoresBut:(NSPersistentStore *)store {
  NSMutableArray *left = [_persistentStores mutableCopy];
  [left removeObject:store];
  return [left copy];
}
- (NSPersistentStore *)_apxStoreOf:(NSString *)key entity:(NSEntityDescription *)entity {
  NSArray<NSPersistentStore *> *stores = self.persistentStores;
  if (stores.count < 2) return stores.firstObject;
  for (NSPersistentStore *s in stores) if (s._apxRows[key]) return s;
  for (NSPersistentStore *s in stores) if ([s _apxTakes:entity]) return s;  // the first that can have it, as documented
  return nil;
}
- (NSString *)_apxIdentifier { return [[self.persistentStores valueForKey:@"identifier"] componentsJoinedByString:@" "]; }
// The rows of several stores are one dictionary, which is another object only when one of theirs is.
- (NSDictionary *)_apxRows {
  @synchronized (self) {
    if (!_persistentStores.count) return @{};
    if (_persistentStores.count == 1) return ((NSPersistentStore *)_persistentStores.firstObject)._apxRows;
    BOOL same = _parts.count == _persistentStores.count;
    NSMutableArray *parts = [NSMutableArray array];
    for (NSPersistentStore *s in _persistentStores) {
      NSDictionary *rows = s._apxRows;
      same = same && _parts[parts.count] == rows;
      [parts addObject:rows];
    }
    if (same) return _merged;
    NSMutableDictionary *all = [NSMutableDictionary dictionary];
    for (NSDictionary *rows in parts) [all addEntriesFromDictionary:rows];
    _parts = parts;
    return _merged = [all copy];
  }
}
// Each store is written on its own: should somebody else write to the second one in between, the save is built again on what is there
// by then, with the first part saved.
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context
             moved:(BOOL *)moved error:(NSError **)error {
  @synchronized (self) {
    if (_persistentStores.count < 2)
      return [(NSPersistentStore *)_persistentStores.firstObject _apxCommit:rows replacing:old context:context moved:moved error:error];
    if (moved) *moved = NO;
    if (self._apxRows != old) {
      if (moved) *moved = YES;
      return ApxDataError(error, NSManagedObjectMergeError, @"The store changed during the save.");
    }
    NSArray<NSPersistentStore *> *stores = _persistentStores;
    NSArray<NSDictionary *> *was = _parts;
    NSMutableArray<NSMutableDictionary *> *next = [NSMutableArray array];
    for (NSUInteger i = 0; i < stores.count; i++) [next addObject:[NSMutableDictionary dictionary]];
    for (NSString *key in rows) {
      NSUInteger i = 0;
      while (i < stores.count && !was[i][key]) i++;
      if (i == stores.count) {
        NSEntityDescription *entity = _managedObjectModel.entitiesByName[rows[key][@"entity"]];
        NSPersistentStore *s = [context objectRegisteredForID:ApxObjectID(key, entity, nil)].objectID.persistentStore;
        for (i = 0; i < stores.count && (s ? stores[i] != s : ![stores[i] _apxTakes:entity]);) i++;
        if (i == stores.count)
          return ApxDataError(error, NSPersistentStoreSaveError, [NSString stringWithFormat:@"No store has the entity %@.", entity.name]);
      }
      next[i][key] = rows[key];
    }
    for (NSUInteger i = 0; i < stores.count; i++)
      if (![next[i] isEqual:was[i]] && ![stores[i] _apxCommit:next[i] replacing:was[i] context:context moved:moved error:error]) return NO;
    return YES;
  }
}
- (NSPersistentStore *)persistentStoreForURL:(NSURL *)url {
  for (NSPersistentStore *s in _persistentStores) if ([s.URL.path isEqual:url.path]) return s;
  return nil;
}
- (NSURL *)URLForPersistentStore:(NSPersistentStore *)store { return store.URL; }
- (void)setMetadata:(NSDictionary *)metadata forPersistentStore:(NSPersistentStore *)store { store.metadata = metadata; }
- (NSDictionary *)metadataForPersistentStore:(NSPersistentStore *)store { return store.metadata; }
- (NSManagedObjectID *)managedObjectIDForURIRepresentation:(NSURL *)url {
  NSArray *parts = url.path.pathComponents;  // "/", the entity, "p" and the key
  NSPersistentStore *store = nil;
  for (NSPersistentStore *s in _persistentStores) if ([url.host caseInsensitiveCompare:s.identifier] == NSOrderedSame) store = s;
  NSEntityDescription *entity = parts.count == 3 ? _managedObjectModel.entitiesByName[parts[1]] : nil;
  if (![url.scheme isEqual:@"x-coredata"] || !entity || !store ||
      ![parts[2] hasPrefix:@"p"]) return nil;
  return ApxObjectID([parts[2] substringFromIndex:1], entity, store);
}
+ (NSPersistentStore *)_apxPeek:(NSURL *)url error:(NSError **)error {
  NSPersistentStore *store = [NSPersistentStore new];
  if (![NSFileManager.defaultManager attributesOfItemAtPath:url.path error:error].fileSize) {
    ApxDataError(error, NSPersistentStoreOpenError, @"There is no store at this URL.");
    return nil;
  }
  return [store _apxPeek:url error:error] ? store : nil;
}
+ (NSDictionary *)metadataForPersistentStoreOfType:(NSString *)type URL:(NSURL *)url options:(NSDictionary *)options error:(NSError **)error {
  return [self _apxPeek:url error:error].metadata;
}
- (BOOL)destroyPersistentStoreAtURL:(NSURL *)url withType:(NSString *)type options:(NSDictionary *)options error:(NSError **)error {
  if (![type isEqual:NSSQLiteStoreType]) return YES;
  // GUESS: a phone may leave an empty file. Adding a store at the URL starts anew either way.
  NSFileManager *files = NSFileManager.defaultManager;
  if (![files fileExistsAtPath:url.path]) return YES;
  for (NSString *suffix in @[@"-wal", @"-shm", @"-journal"]) [files removeItemAtPath:[url.path stringByAppendingString:suffix] error:NULL];
  return [files removeItemAtPath:url.path error:error];
}
- (BOOL)replacePersistentStoreAtURL:(NSURL *)destination destinationOptions:(NSDictionary *)destinationOptions
         withPersistentStoreFromURL:(NSURL *)source sourceOptions:(NSDictionary *)sourceOptions
                          storeType:(NSString *)type error:(NSError **)error {
  if (![NSPersistentStoreCoordinator _apxPeek:source error:error] ||
      ![self destroyPersistentStoreAtURL:destination withType:type options:destinationOptions error:error]) return NO;
  NSFileManager *files = NSFileManager.defaultManager;
  return [files createDirectoryAtURL:destination.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:error] &&
         [files copyItemAtURL:source toURL:destination error:error];
}
- (NSPersistentStore *)migratePersistentStore:(NSPersistentStore *)store toURL:(NSURL *)url options:(NSDictionary *)options
                                     withType:(NSString *)type error:(NSError **)error {
  @synchronized (self) {
    if (![_persistentStores containsObject:store]) { ApxDataError(error, NSCoreDataError, @"The store isn't one of this coordinator's."); return nil; }
    NSArray *all = _persistentStores;
    _persistentStores = [self _apxStoresBut:store];
    NSString *configuration = store.configurationName;
    NSPersistentStore *copy = [self addPersistentStoreWithType:type configuration:configuration URL:url options:options error:error];
    if (copy && ![copy _apxCommit:store._apxRows replacing:copy._apxRows context:nil moved:NULL error:error]) copy = nil;
    if (copy) store.persistentStoreCoordinator = nil;
    else _persistentStores = all;
    return copy;
  }
}
- (void)performBlock:(void (^)(void))block { dispatch_async(_queue, ApxHolding((__bridge void *)_queue, nil, block)); }
- (void)performBlockAndWait:(NS_NOESCAPE void (^)(void))block { ApxEnter((__bridge void *)_queue, _queue, nil, block); }
@end

@implementation NSManagedObjectModel (ApxCompatible)
- (NSDictionary *)_apxSchema:(NSString *)configuration { return schema(self, configuration); }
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
  mapping->__apxSource = schema(source, nil);
  mapping->__apxDestination = schema(destination, nil);
  for (NSEntityDescription *entity in destination.entities) {
    NSString *name = sourceEntity(entity, mapping->__apxSource);
    if (!name) continue;
    NSDictionary *columns = mapping->__apxSource[name];
    for (NSString *field in mapping->__apxDestination[entity.name]) {
      NSPropertyDescription *property = entity.propertiesByName[field];
      NSString *from = sourceField(property, columns);
      if (from ? !converts(columns[from], renamedType(mapping->__apxDestination[entity.name][field], destination, mapping->__apxSource))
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
  if (![mapping._apxSource isEqual:schema(_sourceModel, nil)] || ![mapping._apxDestination isEqual:schema(_destinationModel, nil)]) {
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
  BOOL ok = copy && [copy _apxCommit:rows replacing:copy._apxRows context:nil moved:NULL error:error];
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
