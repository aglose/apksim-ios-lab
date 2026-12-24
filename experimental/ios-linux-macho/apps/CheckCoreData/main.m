#import <CoreData/CoreData.h>
#import <stdio.h>

#define CHECK(expr) do { if (!(expr)) { fprintf(stderr, "failed at %d: %s\n", __LINE__, #expr); return 1; } } while (0)

@interface Entry : NSManagedObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic) int64_t cents;
@property (nonatomic) NSDate *date;
@end
@implementation Entry
@dynamic title, cents, date;
@end

@interface Observer : NSObject <NSFetchedResultsControllerDelegate>
@property NSInteger changes;
@end
@implementation Observer
- (void)controllerDidChangeContent:(NSFetchedResultsController *)controller { self.changes++; }
@end

static NSAttributeDescription *attribute(NSString *key, NSAttributeType type, id value) {
  NSAttributeDescription *a = [NSAttributeDescription new];
  a.name = key;
  a.attributeType = type;
  a.defaultValue = value;
  a.optional = NO;
  return a;
}
static NSPersistentContainer *ledger(BOOL migrate) {
  NSEntityDescription *e = [NSEntityDescription new];
  e.name = @"Entry";
  e.managedObjectClassName = NSStringFromClass(Entry.class);
  e.properties = @[attribute(@"title", NSStringAttributeType, nil), attribute(@"cents", NSInteger64AttributeType, @0),
                   attribute(@"date", NSDateAttributeType, [NSDate dateWithTimeIntervalSince1970:0])];
  if (migrate) e.properties = [e.properties arrayByAddingObject:attribute(@"category", NSStringAttributeType, @"other")];
  NSManagedObjectModel *model = [NSManagedObjectModel new];
  model.entities = @[e];
  return [NSPersistentContainer persistentContainerWithName:@"Ledger" managedObjectModel:model];
}
static BOOL load(NSPersistentContainer *container) {
  __block BOOL loaded = NO;
  [container loadPersistentStoresWithCompletionHandler:^(NSPersistentStoreDescription *d, NSError *e) {
    if (e) NSLog(@"%@", e);
    loaded = e == nil;
  }];
  return loaded;
}

static int inventory(void) {
  NSPersistentContainer *inventory = [NSPersistentContainer persistentContainerWithName:@"Inventory"];
  inventory.persistentStoreDescriptions.firstObject.type = NSInMemoryStoreType;
  CHECK(load(inventory));
  NSManagedObjectContext *ctx = inventory.viewContext;
  NSManagedObject *item = [NSEntityDescription insertNewObjectForEntityForName:@"Item" inManagedObjectContext:ctx];
  NSManagedObject *group = [NSEntityDescription insertNewObjectForEntityForName:@"Group" inManagedObjectContext:ctx];
  CHECK([[item valueForKey:@"quantity"] isEqual:@3]);
  [item setValue:@"not a quantity" forKey:@"quantity"];
  NSError *error = nil;
  CHECK(![ctx save:&error] && error.code == NSManagedObjectValidationError);
  [item setValue:@3 forKey:@"quantity"];
  [item setValue:group forKey:@"group"];
  CHECK([[group valueForKey:@"items"] containsObject:item]);
  CHECK([ctx save:NULL]);
  NSManagedObjectID *oid = group.objectID;
  [ctx reset];
  group = [ctx existingObjectWithID:oid error:NULL];
  CHECK(group.fault);
  CHECK([[group valueForKey:@"items"] count] == 1);
  CHECK(!group.fault);
  [ctx deleteObject:group];
  CHECK(ctx.deletedObjects.count == 2);
  CHECK([ctx save:NULL]);
  CHECK([ctx countForFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Item"] error:NULL] == 0);
  return 0;
}

int main(void) {
  @autoreleasepool {
    CHECK(inventory() == 0);
    BOOL existing = [NSFileManager.defaultManager fileExistsAtPath:ledger(NO).persistentStoreDescriptions.firstObject.URL.path];
    NSPersistentContainer *container = ledger(existing);
    CHECK(load(container));
    NSManagedObjectContext *ctx = container.viewContext;
    NSFetchRequest *fetch = [NSFetchRequest fetchRequestWithEntityName:@"Entry"];
    fetch.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"cents" ascending:NO]];
    if (existing) {
      NSArray *entries = [ctx executeFetchRequest:fetch error:NULL];
      CHECK(entries.count == 2);
      Entry *sale = entries.firstObject;
      CHECK([sale.title isEqual:@"Sale"] && sale.cents == 5000000000LL);
      CHECK([sale.date timeIntervalSince1970] == 1000);
      CHECK([[sale valueForKey:@"category"] isEqual:@"other"]);
      CHECK([[(Entry *)entries.lastObject title] isEqual:@"Bread"]);
      puts("reloaded");
      return 0;
    }

    NSFetchedResultsController *results = [[NSFetchedResultsController alloc] initWithFetchRequest:fetch
        managedObjectContext:ctx sectionNameKeyPath:nil cacheName:nil];
    Observer *observer = [Observer new];
    results.delegate = observer;
    CHECK([results performFetch:NULL]);
    Entry *sale = [[Entry alloc] initWithContext:ctx];
    CHECK(sale.isInserted && sale.objectID.isTemporaryID);
    NSError *error = nil;
    CHECK(![ctx save:&error] && error.code == NSManagedObjectValidationError && ctx.hasChanges);
    sale.title = @"Sale";
    sale.cents = 5000000000LL;
    sale.date = [NSDate dateWithTimeIntervalSince1970:1000];
    Entry *rent = [[Entry alloc] initWithContext:ctx];
    rent.title = @"Rent";
    rent.cents = -90000;
    CHECK([ctx save:NULL] && !ctx.hasChanges && !sale.objectID.isTemporaryID);
    CHECK(observer.changes && results.fetchedObjects.count == 2 && results.sections.firstObject.numberOfObjects == 2);
    CHECK([results objectAtIndexPath:[results indexPathForObject:sale]] == sale);
    NSPersistentContainer *stale = ledger(NO);
    CHECK(load(stale));
    NSManagedObjectContext *mergeTarget = [container newBackgroundContext];
    mergeTarget.automaticallyMergesChangesFromParent = YES;
    NSManagedObjectID *saleID = sale.objectID;
    __block Entry *copy;
    [mergeTarget performBlockAndWait:^{ copy = [mergeTarget existingObjectWithID:saleID error:NULL]; }];
    sale.title = @"Sale pending";
    CHECK([ctx save:NULL]);
    __block BOOL merged = NO;
    [mergeTarget performBlockAndWait:^{ merged = [copy.title isEqual:@"Sale pending"]; }];
    CHECK(merged);
    sale.title = @"Sale";
    CHECK([ctx save:NULL]);
    // A separate coordinator must not replace a newer snapshot with stale values.
    Entry *conflict = [stale.viewContext existingObjectWithID:saleID error:NULL];
    conflict.title = @"Lost";
    CHECK(![stale.viewContext save:&error] && stale.viewContext.hasChanges);
    rent.cents = 3;
    CHECK(rent.isUpdated && [rent.changedValues[@"cents"] isEqual:@3]);
    [ctx rollback];
    CHECK(rent.cents == -90000);
    NSManagedObjectContext *child = [NSManagedObjectContext new];
    child.parentContext = ctx;
    __block BOOL saved = NO;
    [child performBlockAndWait:^{
      [child performBlockAndWait:^{
        Entry *bread = [[Entry alloc] initWithContext:child];
        bread.title = @"Bread";
        bread.cents = -340;
        saved = [child save:NULL];
      }];
    }];
    CHECK(saved && ctx.hasChanges && [ctx save:NULL]);
    NSFetchRequest *expenses = [fetch copy];
    expenses.predicate = [NSPredicate predicateWithFormat:@"cents < %d", 0];
    CHECK([ctx countForFetchRequest:expenses error:NULL] == 2);
    expenses.fetchOffset = 1;
    expenses.fetchLimit = 1;
    CHECK([ctx executeFetchRequest:expenses error:NULL].firstObject == rent);
    NSManagedObjectContext *other = [container newBackgroundContext];
    NSManagedObjectID *rid = rent.objectID;
    [other performBlockAndWait:^{
      Entry *remote = [other existingObjectWithID:rid error:NULL];
      remote.title = @"Monthly rent";
      saved = [other save:NULL];
    }];
    CHECK(saved);
    rent.cents = -80000;
    CHECK(![ctx save:NULL]);
    ctx.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
    CHECK([ctx save:NULL] && rent.cents == -80000 && [rent.title isEqual:@"Monthly rent"]);
    [ctx deleteObject:rent];
    CHECK([ctx save:NULL] && results.fetchedObjects.count == 2);
    puts("created");
    return 0;
  }
}
