#import <CoreData/CoreData.h>
#import "ApxSystem_Private.h"

// A snapshot is UUID -> { entity: name, values: property list }. Relationships hold
// UUIDs, never pointers into another context. Snapshots cross queues unchanged.
BOOL ApxDataError(NSError **error, NSInteger code, NSString *message);
@interface NSPersistentStore (ApxData)
- (NSDictionary *)_apxRows;
- (NSArray *)_apxHistory;
- (BOOL)_apxPrune:(NSArray *)records replacing:(NSArray *)previous error:(NSError **)error;
- (BOOL)_apxCommit:(NSDictionary *)rows replacing:(NSDictionary *)old context:(NSManagedObjectContext *)context error:(NSError **)error;
@end
@interface NSManagedObjectContext (ApxData)
- (NSManagedObjectModel *)_apxModel;
- (NSManagedObject *)_apxObject:(NSString *)key;
- (void)_apxChanged:(NSManagedObject *)object;
@end
@interface NSEntityDescription (ApxData)
- (Class)_apxClass;
- (NSDictionary *)_apxDefaults;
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
@end
void ApxRegisterEntity(NSEntityDescription *entity);
id ApxStoredValue(NSAttributeDescription *attribute, id value);

NSDictionary *ApxTransaction(NSDictionary *old, NSDictionary *rows, int64_t revision, NSManagedObjectContext *context);
BOOL ApxValidHistory(NSArray *history, int64_t revision);
NSPersistentHistoryResult *ApxExecuteHistory(NSManagedObjectContext *context, NSPersistentHistoryChangeRequest *request, NSError **error);
NSArray *ApxDictionaries(NSFetchRequest *request, NSArray *objects, NSError **error);
