// Core Data's names, so that an app that links them starts and gets the error that it handles.
#import <CoreData/CoreData.h>
#import "ApxSystem_Private.h"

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
id NSErrorMergePolicy = @"error", NSMergeByPropertyObjectTrumpMergePolicy = @"mergeByPropertyObjectTrump",
   NSMergeByPropertyStoreTrumpMergePolicy = @"mergeByPropertyStoreTrump", NSOverwriteMergePolicy = @"overwrite",
   NSRollbackMergePolicy = @"rollback";

static NSError *missing(void) {
  apx_gap("Core Data (stores do not load, fetches and saves fail)");
  return [NSError errorWithDomain:NSCocoaErrorDomain
                             code:NSPersistentStoreOpenError
                         userInfo:@{NSLocalizedDescriptionKey : @"Core Data is not implemented by this runner."}];
}
static BOOL refuse(NSError **error) {
  NSError *e = missing();
  if (error) *error = e;
  return NO;
}
@implementation NSEntityDescription
+ (NSEntityDescription *)entityForName:(NSString *)name inManagedObjectContext:(NSManagedObjectContext *)context {
  missing();
  return nil;
}
+ (NSManagedObject *)insertNewObjectForEntityForName:(NSString *)name
                              inManagedObjectContext:(NSManagedObjectContext *)context {
  missing();
  [NSException raise:NSInternalInconsistencyException
              format:@"+entityForName: could not locate an entity named '%@' in this model.", name];
  return nil;
}
@end
@implementation NSManagedObjectID
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@implementation NSManagedObject
- (instancetype)initWithContext:(NSManagedObjectContext *)context {
  missing();
  if ((self = [super init])) {
    _managedObjectContext = context;
    _objectID = [NSManagedObjectID new];
  }
  return self;
}
@end
@implementation NSFetchRequest
+ (instancetype)fetchRequestWithEntityName:(NSString *)name { return [[self alloc] initWithEntityName:name]; }
- (instancetype)initWithEntityName:(NSString *)name {
  if ((self = [super init])) _entityName = [name copy];
  return self;
}
- (id)copyWithZone:(NSZone *)zone {
  NSFetchRequest *r = [[NSFetchRequest alloc] initWithEntityName:_entityName];
  r.entity = _entity;
  r.predicate = _predicate;
  r.sortDescriptors = _sortDescriptors;
  r.fetchLimit = _fetchLimit;
  r.fetchOffset = _fetchOffset;
  r.fetchBatchSize = _fetchBatchSize;
  return r;
}
@end
@implementation NSManagedObjectModel
+ (NSManagedObjectModel *)mergedModelFromBundles:(NSArray *)bundles { return [self new]; }
- (instancetype)initWithContentsOfURL:(NSURL *)url {
  return [NSFileManager.defaultManager fileExistsAtPath:url.path ?: @""] ? [super init] : nil;
}
- (NSDictionary *)entitiesByName { return @{}; }
@end
@implementation NSPersistentStore
@end
@implementation NSPersistentStoreCoordinator
- (instancetype)initWithManagedObjectModel:(NSManagedObjectModel *)model {
  if ((self = [super init])) _managedObjectModel = model;
  return self;
}
- (NSArray *)persistentStores { return @[]; }
- (NSPersistentStore *)addPersistentStoreWithType:(NSString *)type
                                    configuration:(NSString *)configuration
                                              URL:(NSURL *)url
                                          options:(NSDictionary *)options
                                            error:(NSError **)error {
  refuse(error);
  return nil;
}
@end
@implementation NSManagedObjectContext {
  dispatch_queue_t _queue;
}
- (instancetype)initWithConcurrencyType:(NSManagedObjectContextConcurrencyType)type {
  if ((self = [super init])) {
    _mergePolicy = NSErrorMergePolicy;
    _concurrencyType = type;
    if (type != NSMainQueueConcurrencyType) _queue = dispatch_queue_create("NSManagedObjectContext", NULL);
  }
  return self;
}
- (instancetype)init { return [self initWithConcurrencyType:NSPrivateQueueConcurrencyType]; }
- (BOOL)hasChanges { return NO; }
- (void)performBlock:(void (^)(void))block { dispatch_async(_queue ?: dispatch_get_main_queue(), block); }
- (void)performBlockAndWait:(NS_NOESCAPE void (^)(void))block { block(); }  // nothing is kept, so there is nothing to protect
- (NSArray *)executeFetchRequest:(NSFetchRequest *)request error:(NSError **)error {
  refuse(error);
  return nil;
}
- (NSUInteger)countForFetchRequest:(NSFetchRequest *)request error:(NSError **)error {
  refuse(error);
  return NSNotFound;
}
- (void)insertObject:(NSManagedObject *)object { missing(); }
- (void)deleteObject:(NSManagedObject *)object { missing(); }
- (void)reset {}
- (void)rollback {}
- (BOOL)save:(NSError **)error { return refuse(error); }
@end
@implementation NSPersistentStoreDescription
+ (instancetype)persistentStoreDescriptionWithURL:(NSURL *)url { return [[self alloc] initWithURL:url]; }
- (instancetype)initWithURL:(NSURL *)url {
  if ((self = [super init])) {
    _URL = [url copy];
    _type = NSSQLiteStoreType;
    _shouldMigrateStoreAutomatically = _shouldInferMappingModelAutomatically = YES;
  }
  return self;
}
- (void)setOption:(NSObject *)option forKey:(NSString *)key {}  // no store reads it
- (id)copyWithZone:(NSZone *)zone {
  NSPersistentStoreDescription *d = [[NSPersistentStoreDescription alloc] initWithURL:_URL];
  d.type = _type;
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
  NSURL *url = [NSBundle.mainBundle URLForResource:name withExtension:@"momd"];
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
    NSError *error = missing();
    if (d.shouldAddStoreAsynchronously) dispatch_async(dispatch_get_main_queue(), ^{ block(d, error); });
    else block(d, error);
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
@implementation NSFetchedResultsController
- (instancetype)initWithFetchRequest:(NSFetchRequest *)request
                managedObjectContext:(NSManagedObjectContext *)context
                  sectionNameKeyPath:(NSString *)path
                           cacheName:(NSString *)name {
  if ((self = [super init])) {
    _fetchRequest = request;
    _managedObjectContext = context;
  }
  return self;
}
- (BOOL)performFetch:(NSError **)error { return refuse(error); }
- (NSArray *)fetchedObjects { return nil; }
- (id)objectAtIndexPath:(NSIndexPath *)path {
  [NSException raise:NSInvalidArgumentException
              format:@"no object at index %ld in section at index %ld", (long)path.row, (long)path.section];
  return nil;
}
- (NSIndexPath *)indexPathForObject:(id)object { return nil; }
- (NSArray *)sections { return nil; }
@end
