// Several contexts, coordinators and queues on one store.
#import <CoreData/CoreData.h>
#import <UIKit/UIKit.h>
#import "stores.h"

static int failures;
#define EXPECT(expr) do { if (!(expr)) { failures++; fprintf(stderr, "stores failed at %d: %s\n", __LINE__, #expr); } } while (0)

static NSAttributeDescription *column(NSString *name, NSAttributeType type, id value) {
  NSAttributeDescription *a = [NSAttributeDescription new];
  a.name = name;
  a.attributeType = type;
  a.defaultValue = value;
  return a;
}
static NSEntityDescription *entityNamed(NSString *name, NSArray *properties) {
  NSEntityDescription *e = [NSEntityDescription new];
  e.name = name;
  e.properties = properties;
  return e;
}
static NSManagedObjectModel *modelWith(NSArray *entities) {
  NSManagedObjectModel *model = [NSManagedObjectModel new];
  model.entities = entities;
  return model;
}
static NSManagedObjectModel *people(void) {
  return modelWith(@[entityNamed(@"Person", @[column(@"name", NSStringAttributeType, @"?"), column(@"age", NSInteger64AttributeType, @0),
                                             column(@"city", NSStringAttributeType, nil)])]);
}
static NSURL *newURL(void) {
  return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]];
}
static NSPersistentContainer *openStore(NSManagedObjectModel *model, NSURL *url, NSError **error) {
  NSPersistentContainer *c = [NSPersistentContainer persistentContainerWithName:@"Stores" managedObjectModel:model];
  c.persistentStoreDescriptions = @[[NSPersistentStoreDescription persistentStoreDescriptionWithURL:url]];
  __block NSError *failure;
  [c loadPersistentStoresWithCompletionHandler:^(NSPersistentStoreDescription *d, NSError *e) { failure = e; }];
  if (error) *error = failure;
  return failure ? nil : c;
}
static NSManagedObject *add(NSManagedObjectContext *ctx, NSString *entity, NSString *name) {
  NSManagedObject *o = [NSEntityDescription insertNewObjectForEntityForName:entity inManagedObjectContext:ctx];
  [o setValue:name forKey:@"name"];
  return o;
}
static NSUInteger count(NSManagedObjectContext *ctx, NSString *entity) {
  return [ctx countForFetchRequest:[NSFetchRequest fetchRequestWithEntityName:entity] error:NULL];
}

// Saves of different objects at the same time all succeed.
static void parallelSaves(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  __block int32_t failed = 0;
  dispatch_group_t group = dispatch_group_create();
  for (int i = 0; i < 4; i++) {
    NSManagedObjectContext *ctx = [c newBackgroundContext];
    dispatch_group_enter(group);
    [ctx performBlock:^{
      for (int n = 0; n < 15; n++) {
        add(ctx, @"Person", [NSString stringWithFormat:@"%d-%d", i, n]);
        NSError *error;
        if (![ctx save:&error]) { @synchronized (c) { if (!failed++) NSLog(@"parallel save: %@", error); } }
      }
      dispatch_group_leave(group);
    }];
  }
  dispatch_group_enter(group);
  dispatch_async(dispatch_get_global_queue(0, 0), ^{
    NSManagedObjectContext *ctx = [c newBackgroundContext];
    for (int n = 0; n < 15; n++) {
      [ctx performBlockAndWait:^{
        NSBatchInsertRequest *insert = [[NSBatchInsertRequest alloc] initWithEntityName:@"Person" objects:@[@{@"name":@"batch"}]];
        if (![ctx executeRequest:insert error:NULL]) { @synchronized (c) { failed++; } }
      }];
    }
    dispatch_group_leave(group);
  });
  dispatch_group_wait(group, DISPATCH_TIME_FOREVER);
  EXPECT(failed == 0);
  EXPECT(count(c.viewContext, @"Person") == 75);
}

// Merging another context's save moves the snapshot under local edits and keeps those.
static void mergeUnderEdits(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  NSManagedObjectContext *ctx = c.viewContext, *other = [c newBackgroundContext];
  NSManagedObject *ann = add(ctx, @"Person", @"Ann"), *bob = add(ctx, @"Person", @"Bob"), *cid = add(ctx, @"Person", @"Cid");
  EXPECT([ctx save:NULL]);
  __block NSNotification *note;
  id token = [NSNotificationCenter.defaultCenter addObserverForName:NSManagedObjectContextDidSaveNotification object:other queue:nil
                                                         usingBlock:^(NSNotification *n) { note = n; }];
  [ann setValue:@30 forKey:@"age"];
  [bob setValue:@"Oslo" forKey:@"city"];
  [cid setValue:@"Rome" forKey:@"city"];
  NSArray *ids = @[ann.objectID, bob.objectID, cid.objectID];
  [other performBlockAndWait:^{
    [[other objectWithID:ids[0]] setValue:@"Anna" forKey:@"name"];
    [[other objectWithID:ids[1]] setValue:@"Oslo" forKey:@"city"];
    [other deleteObject:[other objectWithID:ids[2]]];
    [other save:NULL];
  }];
  [NSNotificationCenter.defaultCenter removeObserver:token];
  [ctx mergeChangesFromContextDidSaveNotification:note];
  EXPECT([[ann valueForKey:@"name"] isEqual:@"Anna"] && [[ann valueForKey:@"age"] isEqual:@30] && ann.isUpdated);
  EXPECT(([[ann.changedValues allKeys] isEqual:@[@"age"]]));
  EXPECT(!bob.hasChanges);
  EXPECT(!cid.managedObjectContext);
  NSError *error = nil;
  EXPECT([ctx save:&error] && !error);
  NSManagedObjectContext *reader = [c newBackgroundContext];
  [reader performBlockAndWait:^{
    NSManagedObject *copy = [reader objectWithID:ids[0]];
    EXPECT([[copy valueForKey:@"name"] isEqual:@"Anna"] && [[copy valueForKey:@"age"] isEqual:@30]);
  }];
  EXPECT(count(ctx, @"Person") == 2);
}

// Two coordinators on one file see each other's saves, and only the same object conflicts.
static void twoCoordinators(void) {
  NSURL *url = newURL();
  NSPersistentContainer *one = openStore(people(), url, NULL), *two = openStore(people(), url, NULL);
  add(one.viewContext, @"Person", @"Ann");
  EXPECT([one.viewContext save:NULL]);
  EXPECT(count(two.viewContext, @"Person") == 1);
  add(two.viewContext, @"Person", @"Bob");
  EXPECT([two.viewContext save:NULL]);
  add(one.viewContext, @"Person", @"Cid");
  EXPECT([one.viewContext save:NULL]);
  EXPECT(count(two.viewContext, @"Person") == 3);
}

// A context on whose queue the caller waits is entered again from below.
static void nestedQueues(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  NSManagedObjectContext *parent = [c newBackgroundContext];
  __block BOOL saved = NO, seen = NO;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [parent performBlock:^{
    NSManagedObjectContext *child = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
    child.parentContext = parent;
    [child performBlockAndWait:^{
      add(child, @"Person", @"Dan");
      saved = [child save:NULL];
      [parent performBlockAndWait:^{ seen = parent.insertedObjects.count == 1; }];
    }];
    dispatch_semaphore_signal(done);
  }];
  EXPECT(!dispatch_semaphore_wait(done, dispatch_time(DISPATCH_TIME_NOW, 60 * NSEC_PER_SEC)));
  EXPECT(saved && seen);
  // The same with the main queue between them.
  NSManagedObjectContext *child = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSPrivateQueueConcurrencyType];
  child.parentContext = c.viewContext;
  [child performBlockAndWait:^{ add(child, @"Person", @"Eve"); saved = [child save:NULL]; }];
  EXPECT(saved && c.viewContext.insertedObjects.count == 1);
}

static void manyInserts(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  NSManagedObjectContext *ctx = c.viewContext;
  NSDate *start = NSDate.date;
  NSManagedObject *last;
  for (int i = 0; i < 10000; i++) {
    @autoreleasepool {
      last = add(ctx, @"Person", @"x");
      [last setValue:@(i) forKey:@"age"];
      if (!last.isInserted || last.isDeleted) failures++;
    }
  }
  NSTimeInterval inserted = -start.timeIntervalSinceNow;
  EXPECT([ctx save:NULL]);
  NSLog(@"10,000 inserts: %.1f s, with the save %.1f s", inserted, -start.timeIntervalSinceNow);
  EXPECT(-start.timeIntervalSinceNow < 60);  // seconds under emulation, a fraction of one on arm64
  EXPECT(count(ctx, @"Person") == 10000);
}

static void failingBatch(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  add(c.viewContext, @"Person", @"Ann");
  EXPECT([c.viewContext save:NULL]);
  NSBatchUpdateRequest *update = [NSBatchUpdateRequest batchUpdateRequestWithEntityName:@"Person"];
  update.propertiesToUpdate = @{@"nothing":@1};
  NSError *error = nil;
  EXPECT(![c.viewContext executeRequest:update error:&error] && error);
}

@interface SnapshotObserver : NSObject <NSFetchedResultsControllerDelegate>
@property NSDiffableDataSourceSnapshot *snapshot;
@property NSInteger calls, others;
@end
@implementation SnapshotObserver
- (void)controller:(NSFetchedResultsController *)controller didChangeContentWithSnapshot:(NSDiffableDataSourceSnapshot *)snapshot {
  self.snapshot = snapshot;
  self.calls++;
}
- (void)controllerDidChangeContent:(NSFetchedResultsController *)controller { self.others++; }
@end
@interface DifferenceObserver : NSObject <NSFetchedResultsControllerDelegate>
@property NSOrderedCollectionDifference *difference;
@end
@implementation DifferenceObserver
- (void)controller:(NSFetchedResultsController *)controller didChangeContentWithDifference:(NSOrderedCollectionDifference *)difference {
  self.difference = difference;
}
@end

static void snapshots(void) {
  NSPersistentContainer *c = openStore(people(), newURL(), NULL);
  NSManagedObjectContext *ctx = c.viewContext;
  NSManagedObject *ann = add(ctx, @"Person", @"Ann"), *bob = add(ctx, @"Person", @"Bob");
  [ann setValue:@"Oslo" forKey:@"city"];
  [bob setValue:@"Rome" forKey:@"city"];
  EXPECT([ctx save:NULL]);
  NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:@"Person"];
  fetch.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"city" ascending:YES], [NSSortDescriptor sortDescriptorWithKey:@"name" ascending:YES]];
  NSFetchedResultsController *sectioned = [[NSFetchedResultsController alloc] initWithFetchRequest:fetch managedObjectContext:ctx
                                                                               sectionNameKeyPath:@"city" cacheName:nil];
  NSFetchedResultsController *flat = [[NSFetchedResultsController alloc] initWithFetchRequest:fetch managedObjectContext:ctx
                                                                          sectionNameKeyPath:nil cacheName:nil];
  SnapshotObserver *observer = [SnapshotObserver new];
  DifferenceObserver *differences = [DifferenceObserver new];
  sectioned.delegate = observer;
  flat.delegate = differences;
  EXPECT([sectioned performFetch:NULL] && [flat performFetch:NULL]);
  EXPECT(observer.calls == 1 && ([observer.snapshot.sectionIdentifiers isEqual:@[@"Oslo", @"Rome"]]));
  NSManagedObject *cid = add(ctx, @"Person", @"Cid");
  [cid setValue:@"Oslo" forKey:@"city"];
  [ctx deleteObject:bob];
  [ann setValue:@4 forKey:@"age"];
  EXPECT([ctx save:NULL]);
  EXPECT(observer.calls == 2 && !observer.others);
  EXPECT(([observer.snapshot.sectionIdentifiers isEqual:@[@"Oslo"]]));
  EXPECT(([observer.snapshot.itemIdentifiers isEqual:@[ann.objectID, cid.objectID]]));
  EXPECT(([observer.snapshot.reloadedItemIdentifiers isEqual:@[ann.objectID]]));
  EXPECT(differences.difference.insertions.count == 1 && differences.difference.removals.count == 1);
  EXPECT([[differences.difference.insertions.firstObject object] isEqual:cid.objectID]);
}

int stores(void) {
  parallelSaves();
  mergeUnderEdits();
  twoCoordinators();
  manyInserts();
  failingBatch();
  snapshots();
  nestedQueues();
  return failures;
}
