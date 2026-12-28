// Two stores that an app writes itself: an atomic one that keeps its objects in a property list, and an incremental one in front of a
// "server", which is a dictionary here and counts what it is asked.
#import <CoreData/CoreData.h>
#import "more.h"

static NSAttributeDescription *column(NSString *name, NSAttributeType type) {
  NSAttributeDescription *a = [NSAttributeDescription new];
  a.name = name, a.attributeType = type, a.optional = YES;
  return a;
}
static NSManagedObjectModel *library(void) {  // authors with books
  NSEntityDescription *author = [NSEntityDescription new], *book = [NSEntityDescription new];
  author.name = @"Author", book.name = @"Book";
  NSRelationshipDescription *books = [NSRelationshipDescription new], *by = [NSRelationshipDescription new];
  books.name = @"books", books.destinationEntity = book, books.minCount = books.maxCount = 0, books.optional = YES, books.deleteRule = NSCascadeDeleteRule;
  by.name = @"author", by.destinationEntity = author, by.minCount = 0, by.maxCount = 1, by.optional = YES, by.deleteRule = NSNullifyDeleteRule;
  books.inverseRelationship = by, by.inverseRelationship = books;
  author.properties = @[column(@"name", NSStringAttributeType), column(@"born", NSDateAttributeType), books];
  book.properties = @[column(@"title", NSStringAttributeType), column(@"pages", NSInteger64AttributeType), by];
  NSManagedObjectModel *model = [NSManagedObjectModel new];
  model.entities = @[author, book];
  return model;
}
static NSURL *newURL(void) { return [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:NSUUID.UUID.UUIDString]]; }
static NSManagedObject *add(NSManagedObjectContext *c, NSString *entity, NSDictionary *values) {
  NSManagedObject *o = [NSEntityDescription insertNewObjectForEntityForName:entity inManagedObjectContext:c];
  [o setValuesForKeysWithDictionary:values];
  return o;
}
static NSArray *fetch(NSManagedObjectContext *c, NSString *entity, NSString *format, NSString *sort) {
  NSFetchRequest *r = [NSFetchRequest fetchRequestWithEntityName:entity];
  if (format) r.predicate = [NSPredicate predicateWithFormat:format];
  if (sort) r.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:sort ascending:YES]];
  NSError *e = nil;
  NSArray *all = [c executeFetchRequest:r error:&e];
  if (!all) NSLog(@"fetch: %@", e);
  return all;
}

// ---- Atomic: {id: "...", rows: [{entity, ref, values, books or author}]} ----
static BOOL refuses;
@interface ListStore : NSAtomicStore
@end
@implementation ListStore {
  NSUInteger _next;
}
- (NSString *)type { return @"ListStore"; }
+ (NSDictionary *)metadataForPersistentStoreWithURL:(NSURL *)url error:(NSError **)error { return [NSDictionary dictionaryWithContentsOfURL:url][@"metadata"]; }
- (BOOL)load:(NSError **)error {
  NSDictionary *file = [NSDictionary dictionaryWithContentsOfURL:self.URL];
  if (file) self.metadata = file[@"metadata"];
  NSDictionary *entities = self.persistentStoreCoordinator.managedObjectModel.entitiesByName;
  NSMutableDictionary *nodes = [NSMutableDictionary dictionary];
  for (NSDictionary *row in file[@"rows"]) {
    NSManagedObjectID *oid = [self objectIDForEntity:entities[row[@"entity"]] referenceObject:row[@"ref"]];
    NSAtomicStoreCacheNode *n = [[NSAtomicStoreCacheNode alloc] initWithObjectID:oid];
    for (NSString *key in row[@"values"]) [n setValue:row[@"values"][key] forKey:key];
    nodes[row[@"ref"]] = n;
    _next = MAX(_next, [row[@"ref"] unsignedIntegerValue]);
  }
  [self addCacheNodes:[NSSet setWithArray:nodes.allValues]];
  for (NSDictionary *row in file[@"rows"]) {  // the nodes know each other, after they were added
    if (!row[@"author"]) continue;
    NSAtomicStoreCacheNode *book = nodes[row[@"ref"]], *author = nodes[row[@"author"]];
    [book setValue:author forKey:@"author"];
    [author setValue:[[NSSet setWithSet:[author valueForKey:@"books"] ?: [NSSet set]] setByAddingObject:book] forKey:@"books"];
  }
  return YES;
}
- (id)newReferenceObjectForManagedObject:(NSManagedObject *)o {
  CHECK(o.objectID.temporaryID, "a new object has a temporary ID when its reference is asked for");
  return @(++_next);
}
- (NSAtomicStoreCacheNode *)newCacheNodeForManagedObject:(NSManagedObject *)o {
  CHECK(!o.objectID.temporaryID, "a new object has its permanent ID when its node is made");
  NSAtomicStoreCacheNode *n = [[NSAtomicStoreCacheNode alloc] initWithObjectID:o.objectID];
  [self updateCacheNode:n fromManagedObject:o];
  return n;
}
- (void)updateCacheNode:(NSAtomicStoreCacheNode *)n fromManagedObject:(NSManagedObject *)o {
  for (NSString *key in o.entity.attributesByName) [n setValue:[o valueForKey:key] forKey:key];
  for (NSString *key in o.entity.relationshipsByName) {
    id value = [o valueForKey:key];
    if (![value isKindOfClass:NSSet.class]) { [n setValue:value ? [self cacheNodeForObjectID:[value objectID]] : nil forKey:key]; continue; }
    NSMutableSet *all = [NSMutableSet set];
    for (NSManagedObject *one in value) if ([self cacheNodeForObjectID:one.objectID]) [all addObject:[self cacheNodeForObjectID:one.objectID]];
    [n setValue:all forKey:key];
  }
}
- (BOOL)save:(NSError **)error {
  if (refuses) {
    *error = [NSError errorWithDomain:@"ListStore" code:7 userInfo:nil];
    return NO;
  }
  NSMutableArray *rows = [NSMutableArray array];
  for (NSAtomicStoreCacheNode *n in self.cacheNodes) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary], *row;
    for (NSString *key in n.objectID.entity.attributesByName) values[key] = [n valueForKey:key];
    row = [@{@"entity":n.objectID.entity.name, @"ref":[self referenceObjectForObjectID:n.objectID], @"values":values} mutableCopy];
    if (n.objectID.entity.relationshipsByName[@"author"] && [n valueForKey:@"author"]) row[@"author"] = [self referenceObjectForObjectID:[[n valueForKey:@"author"] objectID]];
    [rows addObject:row];
  }
  return [@{@"metadata":self.metadata, @"rows":rows} writeToURL:self.URL error:error];
}
@end

static NSManagedObjectContext *opened(NSString *type, NSURL *url, NSManagedObjectModel *model, NSError **error) {
  NSPersistentStoreCoordinator *p = [[NSPersistentStoreCoordinator alloc] initWithManagedObjectModel:model];
  if (![p addPersistentStoreWithType:type configuration:nil URL:url options:nil error:error]) return nil;
  NSManagedObjectContext *c = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
  c.persistentStoreCoordinator = p;
  return c;
}
static void atomic(void) {
  NSError *e = nil;
  NSURL *url = newURL();
  CHECK(!opened(@"ListStore", url, library(), &e) && e, "a type that nobody registered is refused");
  [NSPersistentStoreCoordinator registerStoreClass:ListStore.class forStoreType:@"ListStore"];
  CHECK(NSPersistentStoreCoordinator.registeredStoreTypes[@"ListStore"].nonretainedObjectValue == ListStore.class, "it is registered");
  e = nil;
  NSManagedObjectContext *c = opened(@"ListStore", url, library(), &e);
  CHECK(c && !e, "the store opens: %@", e);
  NSManagedObject *anna = add(c, @"Author", @{@"name":@"Anna", @"born":[NSDate dateWithTimeIntervalSinceReferenceDate:1000]});
  NSManagedObject *one = add(c, @"Book", @{@"title":@"One", @"pages":@100, @"author":anna}), *two = add(c, @"Book", @{@"title":@"Two", @"pages":@200, @"author":anna});
  CHECK([c save:&e], "it saves: %@", e);
  NSURL *name = one.objectID.URIRepresentation;
  CHECK([name.scheme isEqual:@"x-coredata"] && !one.objectID.temporaryID, "%@", name);
  // Another coordinator reads the file.
  NSManagedObjectContext *d = opened(@"ListStore", url, library(), &e);
  NSManagedObject *again = fetch(d, @"Author", nil, nil).firstObject;
  CHECK([[again valueForKey:@"name"] isEqual:@"Anna"] && [[again valueForKey:@"born"] timeIntervalSinceReferenceDate] == 1000, "the author is read: %@", [again valueForKey:@"name"]);
  CHECK([[[again valueForKeyPath:@"books.title"] allObjects] count] == 2, "with both books: %@", [again valueForKeyPath:@"books.title"]);
  CHECK(fetch(d, @"Book", @"pages > 150 AND author.name == 'Anna'", nil).count == 1, "a predicate over a relationship");
  NSManagedObjectID *found = [d.persistentStoreCoordinator managedObjectIDForURIRepresentation:name];
  CHECK([[[d existingObjectWithID:found error:&e] valueForKey:@"title"] isEqual:@"One"], "the URI of an ID leads to the object: %@ %@", found, e);
  CHECK([[NSPersistentStoreCoordinator metadataForPersistentStoreOfType:@"ListStore" URL:url options:nil error:NULL][NSStoreTypeKey] isEqual:@"ListStore"], "its metadata");
  // A save that the store refuses changes nothing there.
  refuses = YES;
  [one setValue:@"Changed" forKey:@"title"];
  [c deleteObject:two];
  CHECK(![c save:&e] && e.code == 7, "the store's error arrives: %@", e);
  ListStore *store = (ListStore *)c.persistentStoreCoordinator.persistentStores.firstObject;
  CHECK(store.cacheNodes.count == 3 && [[[store cacheNodeForObjectID:one.objectID] valueForKey:@"title"] isEqual:@"One"], "a save that fails leaves the nodes");
  refuses = NO;
  CHECK([c save:&e] && store.cacheNodes.count == 2, "the same save works later: %@, %lu nodes", e, store.cacheNodes.count);
  d = opened(@"ListStore", url, library(), &e);
  CHECK([[fetch(d, @"Book", nil, nil) valueForKey:@"title"] isEqual:@[@"Changed"]], "what is left");
  NSManagedObject *new = add(d, @"Book", @{@"title":@"Three"});
  CHECK([d save:&e] && new.objectID.URIRepresentation && ![new.objectID isEqual:[fetch(d, @"Book", @"title == 'Changed'", nil).firstObject objectID]], "a new one gets a new reference");
}

// ---- Incremental ----
@interface RemoteStore : NSIncrementalStore
@property (class) NSMutableDictionary<NSString *, NSMutableDictionary *> *server;  // reference: {entity, values, author}
@end
static int reads, fetches, saves;
static long uses;
static BOOL offline;
@implementation RemoteStore
static NSMutableDictionary *gServer;
+ (NSMutableDictionary *)server { return gServer; }
+ (void)setServer:(NSMutableDictionary *)s { gServer = s; }
- (NSString *)type { return @"RemoteStore"; }
- (BOOL)loadMetadata:(NSError **)error {
  self.metadata = @{NSStoreTypeKey:@"RemoteStore", NSStoreUUIDKey:@"remote-1"};
  return YES;
}
- (NSManagedObjectID *)idOf:(NSString *)ref {
  return [self newObjectIDForEntity:self.persistentStoreCoordinator.managedObjectModel.entitiesByName[gServer[ref][@"entity"]] referenceObject:ref];
}
- (id)executeRequest:(NSPersistentStoreRequest *)request withContext:(NSManagedObjectContext *)context error:(NSError **)error {
  if (offline) {
    *error = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorNotConnectedToInternet userInfo:nil];
    return nil;
  }
  if (request.requestType == NSSaveRequestType) {
    saves++;
    NSSaveChangesRequest *save = (id)request;
    for (NSManagedObject *o in [save.insertedObjects setByAddingObjectsFromSet:save.updatedObjects]) {
      NSMutableDictionary *row = [@{@"entity":o.entity.name, @"values":[NSMutableDictionary dictionary]} mutableCopy];
      for (NSString *key in o.entity.attributesByName) row[@"values"][key] = [o valueForKey:key];
      if (o.entity.relationshipsByName[@"author"] && [o valueForKey:@"author"]) row[@"author"] = [self referenceObjectForObjectID:[[o valueForKey:@"author"] objectID]];
      gServer[[self referenceObjectForObjectID:o.objectID]] = row;
    }
    for (NSManagedObject *o in save.deletedObjects) [gServer removeObjectForKey:[self referenceObjectForObjectID:o.objectID]];
    return @[];
  }
  fetches++;
  NSFetchRequest *fetch = (id)request;
  NSMutableArray *found = [NSMutableArray array];
  for (NSString *ref in [gServer.allKeys sortedArrayUsingSelector:@selector(compare:)]) {
    if (![gServer[ref][@"entity"] isEqual:fetch.entity.name]) continue;
    if (!fetch.predicate || [fetch.predicate evaluateWithObject:gServer[ref][@"values"]]) [found addObject:ref];
  }
  if (fetch.sortDescriptors.count) {
    NSString *key = fetch.sortDescriptors.firstObject.key;
    [found sortUsingComparator:^(NSString *a, NSString *b) { return [gServer[a][@"values"][key] compare:gServer[b][@"values"][key]]; }];
  }
  if (fetch.fetchLimit && found.count > fetch.fetchLimit) [found removeObjectsInRange:NSMakeRange(fetch.fetchLimit, found.count - fetch.fetchLimit)];
  if (fetch.resultType == NSCountResultType) return @[@(found.count)];
  NSMutableArray *objects = [NSMutableArray array];
  for (NSString *ref in found) [objects addObject:fetch.resultType == NSManagedObjectIDResultType ? [self idOf:ref] : [context objectWithID:[self idOf:ref]]];
  return objects;
}
- (NSIncrementalStoreNode *)newValuesForObjectWithID:(NSManagedObjectID *)oid withContext:(NSManagedObjectContext *)context error:(NSError **)error {
  reads++;
  NSDictionary *row = gServer[[self referenceObjectForObjectID:oid]];
  if (!row) return nil;
  NSMutableDictionary *values = [row[@"values"] mutableCopy];
  if (oid.entity.relationshipsByName[@"author"]) values[@"author"] = row[@"author"] ? [self idOf:row[@"author"]] : NSNull.null;
  return [[NSIncrementalStoreNode alloc] initWithObjectID:oid withValues:values version:1];
}
- (id)newValueForRelationship:(NSRelationshipDescription *)r forObjectWithID:(NSManagedObjectID *)oid withContext:(NSManagedObjectContext *)context error:(NSError **)error {
  NSMutableArray *ids = [NSMutableArray array];
  for (NSString *ref in gServer) if ([gServer[ref][@"author"] isEqual:[self referenceObjectForObjectID:oid]]) [ids addObject:[self idOf:ref]];
  return ids;
}
- (NSArray *)obtainPermanentIDsForObjects:(NSArray<NSManagedObject *> *)objects error:(NSError **)error {
  NSMutableArray *ids = [NSMutableArray array];
  for (NSManagedObject *o in objects) [ids addObject:[self newObjectIDForEntity:o.entity referenceObject:[NSString stringWithFormat:@"new/%@ ü", NSUUID.UUID.UUIDString]]];
  return ids;
}
- (void)managedObjectContextDidRegisterObjectsWithIDs:(NSArray *)ids { uses += ids.count; }
- (void)managedObjectContextDidUnregisterObjectsWithIDs:(NSArray *)ids { uses -= ids.count; }
@end

static NSMutableDictionary *remote(NSString *entity, NSDictionary *values, NSString *author) {
  NSMutableDictionary *row = [@{@"entity":entity, @"values":[values mutableCopy]} mutableCopy];
  row[@"author"] = author;
  return row;
}
static void incremental(void) {
  RemoteStore.server = [NSMutableDictionary dictionary];
  RemoteStore.server[@"a1"] = remote(@"Author", @{@"name":@"Berta"}, nil);
  for (int i = 1; i <= 5; i++) RemoteStore.server[[NSString stringWithFormat:@"b%d", i]] = remote(@"Book", @{@"title":[NSString stringWithFormat:@"Book %d", 6 - i], @"pages":@(i * 10)}, i < 4 ? @"a1" : nil);
  [NSPersistentStoreCoordinator registerStoreClass:RemoteStore.class forStoreType:@"RemoteStore"];
  NSError *e = nil;
  NSManagedObjectModel *model = library();
  @autoreleasepool {
  NSManagedObjectContext *c = opened(@"RemoteStore", newURL(), model, &e);
  CHECK(c, "the incremental store opens: %@", e);
  NSArray *books = fetch(c, @"Book", nil, @"title");
  CHECK(books.count == 5 && fetches == 1 && reads == 0, "a fetch reads no values: %lu found, %d reads", books.count, reads);
  CHECK([[books.firstObject valueForKey:@"title"] isEqual:@"Book 1"] && reads == 1, "a value is read when it is needed: %@, %d reads", [books.firstObject valueForKey:@"title"], reads);
  [books.firstObject valueForKey:@"pages"];
  CHECK(reads == 1, "and once: %d reads", reads);
  CHECK(fetch(c, @"Book", @"pages >= 30", nil).count == 3, "the store has the predicate");
  NSManagedObject *berta = fetch(c, @"Author", nil, nil).firstObject;
  CHECK([[berta valueForKey:@"books"] count] == 3, "a relationship to many: %lu", [[berta valueForKey:@"books"] count]);
  CHECK([[[berta valueForKey:@"books"] anyObject] valueForKey:@"author"] == berta, "and back to one");
  NSFetchRequest *limited = [NSFetchRequest fetchRequestWithEntityName:@"Book"];
  limited.fetchLimit = 2, limited.sortDescriptors = @[[NSSortDescriptor sortDescriptorWithKey:@"title" ascending:YES]];
  CHECK([c executeFetchRequest:limited error:NULL].count == 2, "a limit");
  CHECK([c countForFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Book"] error:NULL] == 5, "a count");
  // Changes that are not saved are in the results.
  NSManagedObject *new = add(c, @"Book", @{@"title":@"Book 0", @"pages":@70, @"author":berta});
  [books[1] setValue:@"Book 9" forKey:@"title"];
  [c deleteObject:books[2]];
  NSArray *titles = [fetch(c, @"Book", nil, @"title") valueForKey:@"title"];
  CHECK([titles isEqual:(@[@"Book 0", @"Book 1", @"Book 4", @"Book 5", @"Book 9"])], "pending changes: %@", [titles componentsJoinedByString:@", "]);
  CHECK([[[c executeFetchRequest:limited error:NULL] valueForKey:@"title"] isEqual:(@[@"Book 0", @"Book 1"])], "with a limit");
  CHECK([c countForFetchRequest:[NSFetchRequest fetchRequestWithEntityName:@"Book"] error:NULL] == 5, "and in a count");
  offline = YES;
  CHECK(![c save:&e] && e.code == NSURLErrorNotConnectedToInternet && c.hasChanges, "a save without the server fails: %@", e);
  CHECK(!fetch(c, @"Author", nil, nil), "and so does a fetch");
  offline = NO;
  CHECK([c save:&e] && saves == 1 && !c.hasChanges, "the save works later: %@", e);
  CHECK(RemoteStore.server.count == 6, "the server has them: %lu", RemoteStore.server.count);
  NSString *ref = [(NSIncrementalStore *)c.persistentStoreCoordinator.persistentStores.firstObject referenceObjectForObjectID:new.objectID];
  CHECK([ref hasPrefix:@"new/"] && [ref hasSuffix:@" ü"] && [RemoteStore.server[ref][@"author"] isEqual:@"a1"], "the reference of the new one: %@", ref);
  CHECK([c objectWithID:[c.persistentStoreCoordinator managedObjectIDForURIRepresentation:new.objectID.URIRepresentation]] == new, "its URI leads to it");
  NSUInteger was = [fetch(c, @"Book", @"title == 'Book 0'", nil) indexOfObjectIdenticalTo:new];
  CHECK(was == 0, "the store finds the same object that was inserted");
  // What changes at the server is there after a refresh.
  NSManagedObject *first = books.firstObject;
  RemoteStore.server[@"b5"][@"values"][@"title"] = @"Book 1b";
  CHECK([[first valueForKey:@"title"] isEqual:@"Book 1"], "an object keeps its values");
  [c refreshObject:first mergeChanges:NO];
  CHECK([[first valueForKey:@"title"] isEqual:@"Book 1b"], "until it is refreshed: %@", [first valueForKey:@"title"]);
  // Another one changed what this context changes too.
  [first setValue:@11 forKey:@"pages"];
  NSManagedObjectContext *other = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
  other.persistentStoreCoordinator = c.persistentStoreCoordinator;
  [[other objectWithID:first.objectID] setValue:@12 forKey:@"pages"];
  CHECK([other save:&e], "the other context saves: %@", e);
  CHECK(![c save:&e] && e.code == NSManagedObjectMergeError, "which is a conflict here: %@", e);
  c.mergePolicy = NSMergeByPropertyObjectTrumpMergePolicy;
  CHECK([c save:&e] && [RemoteStore.server[@"b5"][@"values"][@"pages"] intValue] == 11, "that a policy settles: %@", e);
  // A child context asks through its parent.
  NSManagedObjectContext *child = [[NSManagedObjectContext alloc] initWithConcurrencyType:NSMainQueueConcurrencyType];
  child.parentContext = c;
  NSArray *seen = fetch(child, @"Book", @"pages == 11", nil);
  CHECK(seen.count == 1 && [seen.firstObject managedObjectContext] == child && [[seen.firstObject valueForKey:@"title"] isEqual:@"Book 1b"], "a child context: %lu", seen.count);
  [seen.firstObject setValue:@"Child" forKey:@"title"];
  CHECK([child save:&e] && [[first valueForKey:@"title"] isEqual:@"Child"] && [c save:&e] && [RemoteStore.server[@"b5"][@"values"][@"title"] isEqual:@"Child"], "saves through it: %@", e);
  NSManagedObjectID *gone = [(NSIncrementalStore *)c.persistentStoreCoordinator.persistentStores.firstObject newObjectIDForEntity:model.entitiesByName[@"Book"] referenceObject:@"nowhere"];
  CHECK(![c existingObjectWithID:gone error:&e] && e, "an object that the store has not");
  CHECK(uses > 0, "the store knows what is in use: %ld", uses);
  [child reset], [other reset], [c reset];
  CHECK(uses == 0, "and that nothing is any more: %ld", uses);
  // With a second store beside it.
  CHECK([c.persistentStoreCoordinator addPersistentStoreWithType:NSInMemoryStoreType configuration:nil URL:nil options:nil error:&e], "a store in memory");
  NSManagedObject *local = [NSEntityDescription insertNewObjectForEntityForName:@"Book" inManagedObjectContext:c];
  [local setValue:@"Book 2 here" forKey:@"title"];
  [c assignObject:local toPersistentStore:c.persistentStoreCoordinator.persistentStores[1]];
  NSUInteger there = RemoteStore.server.count;
  CHECK([c save:&e] && RemoteStore.server.count == there, "an object of the other store: %@", e);
  CHECK(fetch(c, @"Book", nil, @"title").count == 6, "one fetch over both: %lu", fetch(c, @"Book", nil, @"title").count);
  }
}

@interface StoresPage : Page
@end
@implementation StoresPage
- (void)viewDidAppear:(BOOL)animated {
  [super viewDidAppear:animated];
  uses = reads = fetches = saves = 0;
  atomic();
  incremental();
  [self label:@"stores checked" at:CGRectMake(40, 60, 200, 30)];
  NSLog(@"done Stores");
}
@end
