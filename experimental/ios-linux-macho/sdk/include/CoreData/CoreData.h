#ifndef APX_COREDATA_H
#define APX_COREDATA_H
#import <Foundation/Foundation.h>
// Core Data is not implemented: these are its names, stores fail to load with an error, and the runner reports a gap.
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSString *const NSSQLiteStoreType, *const NSBinaryStoreType, *const NSInMemoryStoreType;
FOUNDATION_EXPORT NSString *const NSMigratePersistentStoresAutomaticallyOption,
    *const NSInferMappingModelAutomaticallyOption;
FOUNDATION_EXPORT NSNotificationName const NSManagedObjectContextDidSaveNotification,
    NSManagedObjectContextWillSaveNotification, NSManagedObjectContextObjectsDidChangeNotification;
FOUNDATION_EXPORT NSString *const NSInsertedObjectsKey, *const NSUpdatedObjectsKey, *const NSDeletedObjectsKey,
    *const NSRefreshedObjectsKey;
FOUNDATION_EXPORT NSString *const NSValidationObjectErrorKey, *const NSValidationKeyErrorKey,
    *const NSValidationPredicateErrorKey, *const NSValidationValueErrorKey,
    *const NSAffectedStoresErrorKey, *const NSAffectedObjectsErrorKey,
    *const NSPersistentStoreSaveConflictsErrorKey, *const NSDetailedErrorsKey;
enum {
  NSCoreDataError = 134060,
  NSPersistentStoreIncompatibleVersionHashError = 134100,
  NSPersistentStoreOpenError = 134080,
  NSManagedObjectValidationError = 1550,
};
@class NSEntityDescription, NSManagedObject, NSManagedObjectContext, NSManagedObjectModel, NSPersistentStoreCoordinator;
@interface NSEntityDescription : NSObject
+ (nullable NSEntityDescription *)entityForName:(NSString *)entityName
                         inManagedObjectContext:(NSManagedObjectContext *)context;
+ (__kindof NSManagedObject *)insertNewObjectForEntityForName:(NSString *)entityName
                                       inManagedObjectContext:(NSManagedObjectContext *)context;
@property (nullable, copy) NSString *name;
@end
// What a fetch hands out: objects, their ids, dictionaries or a count.
@protocol NSFetchRequestResult <NSObject>
@end
@interface NSNumber (NSFetchedResultSupport) <NSFetchRequestResult>
@end
@interface NSDictionary (NSFetchedResultSupport) <NSFetchRequestResult>
@end
@interface NSManagedObjectID : NSObject <NSCopying, NSFetchRequestResult>
@end
@interface NSManagedObject : NSObject <NSFetchRequestResult>
- (instancetype)initWithContext:(NSManagedObjectContext *)moc;
@property (nullable, nonatomic, readonly, assign) NSManagedObjectContext *managedObjectContext;
@property (nonatomic, readonly) NSManagedObjectID *objectID;
@property (nonatomic, readonly, strong) NSEntityDescription *entity;
@end
@interface NSFetchRequest<__covariant ResultType : id<NSFetchRequestResult>> : NSObject <NSCopying>
+ (instancetype)fetchRequestWithEntityName:(NSString *)entityName;
- (instancetype)initWithEntityName:(NSString *)entityName;
@property (nullable, nonatomic) NSEntityDescription *entity;
@property (nullable, nonatomic, readonly) NSString *entityName;
@property (nullable, nonatomic) NSPredicate *predicate;
@property (nullable, nonatomic) NSArray<NSSortDescriptor *> *sortDescriptors;
@property (nonatomic) NSUInteger fetchLimit, fetchOffset, fetchBatchSize;
@end
@interface NSManagedObjectModel : NSObject
+ (nullable NSManagedObjectModel *)mergedModelFromBundles:(nullable NSArray<NSBundle *> *)bundles;
- (nullable instancetype)initWithContentsOfURL:(NSURL *)url;
@property (readonly, copy) NSDictionary<NSString *, NSEntityDescription *> *entitiesByName;
@end
@interface NSPersistentStore : NSObject
@end
@interface NSPersistentStoreCoordinator : NSObject
- (instancetype)initWithManagedObjectModel:(NSManagedObjectModel *)model;
@property (readonly) NSManagedObjectModel *managedObjectModel;
@property (readonly) NSArray<__kindof NSPersistentStore *> *persistentStores;
- (nullable __kindof NSPersistentStore *)addPersistentStoreWithType:(NSString *)storeType
                                                      configuration:(nullable NSString *)configuration
                                                                URL:(nullable NSURL *)storeURL
                                                            options:(nullable NSDictionary *)options
                                                              error:(NSError **)error;
@end
typedef NS_ENUM(NSUInteger, NSManagedObjectContextConcurrencyType) {
  NSPrivateQueueConcurrencyType NS_SWIFT_NAME(privateQueueConcurrencyType) = 0x01,
  NSMainQueueConcurrencyType NS_SWIFT_NAME(mainQueueConcurrencyType) = 0x02,
};
@interface NSManagedObjectContext : NSObject
- (instancetype)initWithConcurrencyType:(NSManagedObjectContextConcurrencyType)ct;
@property (nonatomic, readonly) NSManagedObjectContextConcurrencyType concurrencyType;
@property (nullable) NSPersistentStoreCoordinator *persistentStoreCoordinator;
@property (nullable) NSManagedObjectContext *parentContext;
@property (nullable, copy) NSString *name;
@property (nullable) NSUndoManager *undoManager;
@property (nonatomic, readonly) BOOL hasChanges;
@property (nonatomic) BOOL automaticallyMergesChangesFromParent;
@property id mergePolicy;
- (void)performBlock:(void (^)(void))block NS_SWIFT_NAME(perform(_:));
- (void)performBlockAndWait:(NS_NOESCAPE void (^)(void))block;
- (nullable NSArray *)executeFetchRequest:(NSFetchRequest *)request error:(NSError **)error;
- (NSUInteger)countForFetchRequest:(NSFetchRequest *)request error:(NSError **)error
    __attribute__((swift_error(nonnull_error)));
- (void)insertObject:(NSManagedObject *)object;
- (void)deleteObject:(NSManagedObject *)object;
- (void)reset;
- (void)rollback;
- (BOOL)save:(NSError **)error;
@end
FOUNDATION_EXPORT id NSErrorMergePolicy, NSMergeByPropertyObjectTrumpMergePolicy,
    NSMergeByPropertyStoreTrumpMergePolicy, NSOverwriteMergePolicy, NSRollbackMergePolicy;
@interface NSPersistentStoreDescription : NSObject <NSCopying>
+ (instancetype)persistentStoreDescriptionWithURL:(NSURL *)URL;
- (instancetype)initWithURL:(NSURL *)url;
@property (nonatomic, copy) NSString *type;
@property (nonatomic, copy, nullable) NSURL *URL;
@property (nonatomic) BOOL shouldAddStoreAsynchronously;
@property (nonatomic) BOOL shouldMigrateStoreAutomatically;
@property (nonatomic) BOOL shouldInferMappingModelAutomatically;
- (void)setOption:(nullable NSObject *)option forKey:(NSString *)key;
@end
@interface NSPersistentContainer : NSObject
+ (instancetype)persistentContainerWithName:(NSString *)name;
+ (instancetype)persistentContainerWithName:(NSString *)name managedObjectModel:(NSManagedObjectModel *)model;
+ (NSURL *)defaultDirectoryURL;
- (instancetype)initWithName:(NSString *)name;
- (instancetype)initWithName:(NSString *)name managedObjectModel:(NSManagedObjectModel *)model;
@property (copy, readonly) NSString *name;
@property (readonly) NSManagedObjectContext *viewContext;
@property (readonly) NSManagedObjectModel *managedObjectModel;
@property (readonly) NSPersistentStoreCoordinator *persistentStoreCoordinator;
@property (copy) NSArray<NSPersistentStoreDescription *> *persistentStoreDescriptions;
- (void)loadPersistentStoresWithCompletionHandler:(void (^)(NSPersistentStoreDescription *, NSError *_Nullable))block;
- (NSManagedObjectContext *)newBackgroundContext NS_RETURNS_RETAINED;
- (void)performBackgroundTask:(void (^)(NSManagedObjectContext *))block;
@end
@protocol NSFetchedResultsSectionInfo
@property (nonatomic, readonly) NSString *name;
@property (nullable, nonatomic, readonly) NSString *indexTitle;
@property (nonatomic, readonly) NSUInteger numberOfObjects;
@property (nullable, nonatomic, readonly) NSArray *objects;
@end
typedef NS_ENUM(NSUInteger, NSFetchedResultsChangeType) {
  NSFetchedResultsChangeInsert = 1,
  NSFetchedResultsChangeDelete = 2,
  NSFetchedResultsChangeMove = 3,
  NSFetchedResultsChangeUpdate = 4,
} NS_SWIFT_NAME(NSFetchedResultsChangeType);
@class NSFetchedResultsController;
@protocol NSFetchedResultsControllerDelegate <NSObject>
@optional
- (void)controllerWillChangeContent:(NSFetchedResultsController *)controller;
- (void)controllerDidChangeContent:(NSFetchedResultsController *)controller;
- (void)controller:(NSFetchedResultsController *)controller
    didChangeObject:(id)anObject
        atIndexPath:(nullable NSIndexPath *)indexPath
      forChangeType:(NSFetchedResultsChangeType)type
       newIndexPath:(nullable NSIndexPath *)newIndexPath;
- (void)controller:(NSFetchedResultsController *)controller
    didChangeSection:(id<NSFetchedResultsSectionInfo>)sectionInfo
             atIndex:(NSUInteger)sectionIndex
       forChangeType:(NSFetchedResultsChangeType)type;
@end
@interface NSFetchedResultsController<ResultType : id<NSFetchRequestResult>> : NSObject
- (instancetype)initWithFetchRequest:(NSFetchRequest<ResultType> *)fetchRequest
                managedObjectContext:(NSManagedObjectContext *)context
                  sectionNameKeyPath:(nullable NSString *)sectionNameKeyPath
                           cacheName:(nullable NSString *)name;
- (BOOL)performFetch:(NSError **)error;
@property (nonatomic, readonly) NSFetchRequest<ResultType> *fetchRequest;
@property (nonatomic, readonly) NSManagedObjectContext *managedObjectContext;
@property (nullable, nonatomic, weak) id<NSFetchedResultsControllerDelegate> delegate;
@property (nullable, nonatomic, readonly) NSArray<ResultType> *fetchedObjects;
- (ResultType)objectAtIndexPath:(NSIndexPath *)indexPath;
- (nullable NSIndexPath *)indexPathForObject:(ResultType)object;
@property (nullable, nonatomic, readonly) NSArray<id<NSFetchedResultsSectionInfo>> *sections;
@end
NS_ASSUME_NONNULL_END
#endif
