#import "Managed_Private.h"

@interface ApxFetchedSection : NSObject <NSFetchedResultsSectionInfo>
@property (nonatomic, strong) NSString *name;
@property (nonatomic, strong) NSArray *objects;
@end
@implementation ApxFetchedSection
- (NSUInteger)numberOfObjects { return _objects.count; }
- (NSString *)indexTitle { return _name.length ? [_name substringToIndex:1].uppercaseString : nil; }
@end

static NSIndexPath *pathFor(NSArray *sections, id object) {
  NSUInteger index = 0;
  for (ApxFetchedSection *section in sections) {
    NSUInteger row = [section.objects indexOfObject:object];
    if (row != NSNotFound) return [NSIndexPath indexPathForRow:row inSection:index];
    ++index;
  }
  return nil;
}

@implementation NSFetchedResultsController
- (instancetype)initWithFetchRequest:(NSFetchRequest *)request managedObjectContext:(NSManagedObjectContext *)context
                 sectionNameKeyPath:(NSString *)path cacheName:(NSString *)name {
  if ((self = [super init])) {
    _fetchRequest = request;
    _managedObjectContext = context;
    _sectionNameKeyPath = [path copy];
    _cacheName = [name copy];
    if (name) apx_gap("Core Data: NSFetchedResultsController uses no disk cache");
    [NSNotificationCenter.defaultCenter addObserver:self selector:@selector(_apxChanges:)
                                               name:NSManagedObjectContextObjectsDidChangeNotification object:context];
  }
  return self;
}
- (void)dealloc { [NSNotificationCenter.defaultCenter removeObserver:self]; }
- (BOOL)performFetch:(NSError **)error {
  NSArray *result = [_managedObjectContext executeFetchRequest:_fetchRequest error:error];
  if (!result) return NO;
  _fetchedObjects = [result copy];
  NSMutableArray *groups = [NSMutableArray array];
  NSUInteger start = 0;
  while (start < result.count) {
    ApxFetchedSection *section = [ApxFetchedSection new];
    section.name = _sectionNameKeyPath ? [[result[start] valueForKeyPath:_sectionNameKeyPath] description] ?: @"" : @"";
    NSUInteger end = start + 1;
    while (end < result.count && (!_sectionNameKeyPath ||
           [section.name isEqual:([[result[end] valueForKeyPath:_sectionNameKeyPath] description] ?: @"")])) ++end;
    section.objects = [result subarrayWithRange:NSMakeRange(start, end - start)];
    [groups addObject:section];
    start = end;
  }
  _sections = [groups copy];
  return YES;
}
- (id)objectAtIndexPath:(NSIndexPath *)path { return _sections[path.section].objects[path.row]; }
- (NSIndexPath *)indexPathForObject:(id)object { return pathFor(_sections, object); }
- (void)_apxChanges:(NSNotification *)notification {
  if (!_fetchedObjects) return;
  NSArray *previous = _fetchedObjects, *before = _sections;
  if (![self performFetch:NULL]) { apx_gap("Core Data: results controller refetch failed"); return; }
  id<NSFetchedResultsControllerDelegate> delegate = self.delegate;
  if (!delegate) return;
  NSMutableSet *changed = [NSMutableSet set];
  for (NSString *field in @[NSUpdatedObjectsKey, NSRefreshedObjectsKey])
    if (notification.userInfo[field]) [changed unionSet:notification.userInfo[field]];
  [changed intersectSet:[NSSet setWithArray:_fetchedObjects]];
  if (!changed.count && [previous isEqual:_fetchedObjects]) return;
  if ([delegate respondsToSelector:@selector(controllerWillChangeContent:)]) [delegate controllerWillChangeContent:self];
  if (_sectionNameKeyPath && [delegate respondsToSelector:@selector(controller:didChangeSection:atIndex:forChangeType:)]) {
    NSArray *oldNames = [before valueForKey:@"name"], *newNames = [_sections valueForKey:@"name"];
    for (NSUInteger i = 0; i < before.count; ++i)
      if (![newNames containsObject:oldNames[i]]) [delegate controller:self didChangeSection:before[i] atIndex:i forChangeType:NSFetchedResultsChangeDelete];
    for (NSUInteger i = 0; i < _sections.count; ++i)
      if (![oldNames containsObject:newNames[i]]) [delegate controller:self didChangeSection:_sections[i] atIndex:i forChangeType:NSFetchedResultsChangeInsert];
  }
  if ([delegate respondsToSelector:@selector(controller:didChangeObject:atIndexPath:forChangeType:newIndexPath:)]) {
    for (id o in previous) if (![_fetchedObjects containsObject:o])
      [delegate controller:self didChangeObject:o atIndexPath:pathFor(before, o) forChangeType:NSFetchedResultsChangeDelete newIndexPath:nil];
    for (id o in _fetchedObjects) {
      NSIndexPath *old = pathFor(before, o), *new = pathFor(_sections, o);
      if (!old) [delegate controller:self didChangeObject:o atIndexPath:nil forChangeType:NSFetchedResultsChangeInsert newIndexPath:new];
      else if ([changed containsObject:o]) {
        BOOL moved = ![old isEqual:new];
        [delegate controller:self didChangeObject:o atIndexPath:old
               forChangeType:moved ? NSFetchedResultsChangeMove : NSFetchedResultsChangeUpdate newIndexPath:moved ? new : nil];
      }
    }
  }
  if ([delegate respondsToSelector:@selector(controllerDidChangeContent:)]) [delegate controllerDidChangeContent:self];
}
@end
