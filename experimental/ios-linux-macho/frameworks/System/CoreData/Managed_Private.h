#import <CoreData/CoreData.h>
#import "ApxSystem_Private.h"

// A snapshot is UUID -> { entity: name, values: property list }. Relationships hold
// UUIDs, never pointers into another context. Snapshots cross queues unchanged.
BOOL ApxDataError(NSError **error, NSInteger code, NSString *message);
NSDictionary *ApxEntitySchema(NSEntityDescription *entity);
NSDictionary *ApxVersionHashes(NSDictionary *schema);
// What an inferred migration takes an entity or a property from, by its name or its renaming identifier; and whether it can.
NSString *ApxSourceEntity(NSEntityDescription *e, NSDictionary *old);
NSString *ApxSourceField(NSPropertyDescription *p, NSDictionary *columns);
BOOL ApxInfers(NSEntityDescription *e, NSString *field, NSString *from, NSDictionary *columns, NSManagedObjectModel *model, NSDictionary *old);
@interface NSManagedObjectModel (ApxCompatible)
- (NSDictionary *)_apxSchema:(NSString *)configuration;
@end
@interface NSPersistentStore (ApxData)
- (NSDictionary *)_apxRows;
- (BOOL)_apxTakes:(NSEntityDescription *)entity;  // is it in the store's configuration?
- (NSArray *)_apxHistory;
- (BOOL)_apxPeek:(NSURL *)url error:(NSError **)error;
- (BOOL)_apxPrune:(NSArray *)records replacing:(NSArray *)previous error:(NSError **)error;
// `moved` says that the store went on since `old` was read: build the change again on what is there now.
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context
             moved:(BOOL *)moved error:(NSError **)error;
@end
// The stores of a coordinator, taken as one. The first two are what a single store has.
@interface NSPersistentStoreCoordinator (ApxData)
- (NSDictionary *)_apxRows;
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context
             moved:(BOOL *)moved error:(NSError **)error;
- (NSString *)_apxIdentifier;
- (NSPersistentStore *)_apxStoreOf:(NSString *)key entity:(NSEntityDescription *)entity;  // where an object is, or will be
@end
typedef NS_ENUM(int, ApxChange) { ApxInserted, ApxUpdated, ApxDeleted };
@interface NSManagedObjectContext (ApxData)
- (NSManagedObjectModel *)_apxModel;
@property (nonatomic) BOOL _apxPlain;  // objects are NSManagedObject, whatever class their entity names: a migration's contexts
- (void)_apxInaccessible:(NSManagedObject *)object;  // a fault that the store has nothing for
- (NSManagedObject *)_apxObject:(NSString *)key;
- (NSDictionary *)_apxStored:(NSString *)key;  // the row of one object as the parent or the store has it
- (BOOL)_apxHas:(NSManagedObject *)object in:(ApxChange)change;
- (NSMergePolicyType)_apxPolicy;
- (void)_apxChanged:(NSManagedObject *)object;
- (void)_apxDrop:(NSManagedObject *)object;
- (void)_apxRevert:(NSManagedObject *)object keys:(NSArray *)keys;
@end
@interface NSEntityDescription (ApxData)
- (Class)_apxClass;
- (NSDictionary *)_apxDefaults;
- (void)_apxInherit;  // gives the entities below this one its properties
@property (nonatomic, readonly) NSArray<NSArray<NSString *> *> *_apxUnique;  // names of the attributes that are unique together
@end
@interface NSManagedObjectID ()
@property (nonatomic, copy) NSString *_apxKey;
@property (readwrite) NSEntityDescription *entity;
@property (readwrite) NSPersistentStore *persistentStore;
@property (readwrite, getter=isTemporaryID) BOOL temporaryID;
@end
@interface NSManagedObject ()
@property (nonatomic, weak, readwrite) NSManagedObjectContext *managedObjectContext;
@property (nonatomic, readwrite, getter=isFault) BOOL fault;
@property (nonatomic, copy) NSDictionary *_apxCommitted;
@property (nonatomic, copy) NSDictionary *_apxValues;
- (void)_apxWillChange;
- (void)_apxWake;  // a fault gets its values
- (void)_apxForget;  // the cached answers of its fetched properties
- (NSError *)_apxInvalid:(NSArray<NSError *> *)errors;
- (void)_apxEventOver;
@end
NSString *ApxNewKey(void);  // object keys sort in the order the objects were made
void ApxRegisterEntity(NSEntityDescription *entity);
id ApxStoredValue(NSAttributeDescription *attribute, id value);
id ApxLiveValue(NSAttributeDescription *attribute, id stored);

NSDictionary *ApxTransaction(NSDictionary *old, NSDictionary *rows, int64_t revision, NSManagedObjectContext *context);
NSManagedObjectID *ApxObjectID(NSString *key, NSEntityDescription *entity, NSPersistentStore *store);  // a permanent one
NSPersistentHistoryToken *ApxHistoryToken(NSString *store, int64_t number);  // nil for 0
NSPersistentHistoryToken *ApxHistoryTokenOf(NSDictionary<NSString *, NSNumber *> *numbers);  // of several stores; nil for none
BOOL ApxValidHistory(NSArray *history, int64_t revision);
NSPersistentHistoryResult *ApxExecuteHistory(NSManagedObjectContext *context, NSPersistentHistoryChangeRequest *request, NSError **error);
NSArray *ApxDictionaries(NSFetchRequest *request, NSArray *objects, NSError **error);

// What a thread holds: the queues whose blocks wait for the running one. Core Data enters those again in place, so that a
// child can save into the parent whose block waits for it. `context` is the one that a fetch request's -execute: uses.
void ApxEnter(void *queue, dispatch_queue_t run, NSManagedObjectContext *context, NS_NOESCAPE void (^block)(void));
void (^ApxHolding(void *queue, NSManagedObjectContext *context, void (^block)(void)))(void);
NSManagedObjectContext *ApxCurrentContext(void);
BOOL ApxUniqueRows(NSMutableDictionary *rows, NSMutableArray<NSManagedObjectID *> *inserted, NSEntityDescription *entity,
                   NSMergePolicyType policy, NSError **error);

// Takes the store at the URL through the stages; YES as well when there is nothing to do, or no such store.
@interface NSStagedMigrationManager (ApxData)
- (BOOL)_apxRun:(NSManagedObjectModel *)model type:(NSString *)type configuration:(NSString *)configuration URL:(NSURL *)url
        options:(NSDictionary *)options error:(NSError **)error;
@end
NSString *ApxModelChecksum(NSURL *file);  // what a compiled model's VersionInfo.plist says of that version, or nil
NSPersistentStoreResult *ApxLater(NSManagedObjectContext *context, NSAsynchronousFetchRequest *request);
NSPersistentStoreResult *ApxCloudEvents(NSPersistentCloudKitContainerEventRequest *request);
void ApxDerive(NSSet<NSManagedObject *> *objects);  // the derived attributes before a save
