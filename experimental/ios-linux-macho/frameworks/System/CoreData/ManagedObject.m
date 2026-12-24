#import "Managed_Private.h"
#import <objc/runtime.h>

@implementation NSManagedObjectID
- (id)copyWithZone:(NSZone *)zone { return self; }
- (NSUInteger)hash { return self._apxKey.hash; }
- (BOOL)isEqual:(NSManagedObjectID *)other {
  return self == other || ([other isKindOfClass:NSManagedObjectID.class] && [self._apxKey isEqual:other._apxKey]);
}
- (NSURL *)URIRepresentation {
  return [NSURL URLWithString:[NSString stringWithFormat:@"x-coredata://%@/%@/%@",
          _temporaryID ? @"temporary" : _persistentStore.identifier, _entity.name, self._apxKey]];
}
@end

// @NSManaged and @dynamic both leave these selectors for the framework to
// supply. Use the class's property encoding when available: an integer column
// can be exposed as NSNumber as well as a scalar. Float arguments use FP registers.
static NSString *accessor(NSString *prefix, NSString *key, NSString *suffix) {
  return [NSString stringWithFormat:@"%@%@%@%@:", prefix, [key substringToIndex:1].uppercaseString,
          [key substringFromIndex:1], suffix];
}
static NSString *setter(NSString *key) { return accessor(@"set", key, @""); }

// Generated to-many accessors all go through the same setter, including
// inverse maintenance, context ownership checks and change notifications.
static void changeMembers(NSManagedObject *o, SEL sel, id value) {
  NSString *name = NSStringFromSelector(sel);
  BOOL adding = [name hasPrefix:@"add"];
  NSString *prefix = adding ? @"add" : @"remove";
  for (NSRelationshipDescription *r in o.entity.relationshipsByName.allValues) {
    if (!r.toMany) continue;
    BOOL single = [name isEqual:accessor(prefix, r.name, @"Object")];
    if (!single && ![name isEqual:accessor(prefix, r.name, @"")]) continue;
    id changed = [[o valueForKey:r.name] mutableCopy];
    for (id item in single ? @[value] : value) {
      if (adding) [changed addObject:item]; else [changed removeObject:item];
    }
    [o setValue:changed forKey:r.name];
    return;
  }
  [o doesNotRecognizeSelector:sel];
}
// Keep the scalar index and object arguments in the order of the public
// indexed KVC selectors. Bulk replacement may swap two existing members.
typedef NS_ENUM(int, IndexedEdit) { InsertOne, RemoveOne, ReplaceOne, InsertMany, RemoveMany, ReplaceMany };
static NSString *indexedName(NSString *key, IndexedEdit edit) {
  switch (edit) {
    case InsertOne: return accessor(@"insertObject:in", key, @"AtIndex");
    case RemoveOne: return accessor(@"removeObjectFrom", key, @"AtIndex");
    case ReplaceOne: return accessor(@"replaceObjectIn", key, @"AtIndex:withObject");
    case InsertMany: return accessor(@"insert", key, @":atIndexes");
    case RemoveMany: return accessor(@"remove", key, @"AtIndexes");
    case ReplaceMany: {
      NSString *stem = [[key substringToIndex:1].uppercaseString stringByAppendingString:[key substringFromIndex:1]];
      return [NSString stringWithFormat:@"replace%@AtIndexes:with%@:", stem, stem];
    }
  }
}
static void indexedEdit(NSManagedObject *o, SEL sel, IndexedEdit edit, NSUInteger index, NSIndexSet *indexes, id value) {
  NSString *name = NSStringFromSelector(sel);
  for (NSRelationshipDescription *r in o.entity.relationshipsByName.allValues) {
    if (!r.ordered || ![name isEqual:indexedName(r.name, edit)]) continue;
    NSMutableOrderedSet *next = [[o valueForKey:r.name] mutableCopy];
    switch (edit) {
      case InsertOne: [next insertObject:value atIndex:index]; break;
      case RemoveOne: [next removeObjectAtIndex:index]; break;
      case ReplaceOne: [next replaceObjectAtIndex:index withObject:value]; break;
      case InsertMany: [next insertObjects:value atIndexes:indexes]; break;
      case RemoveMany: [next removeObjectsAtIndexes:indexes]; break;
      case ReplaceMany: {
        NSMutableArray *items = [next.array mutableCopy];
        [items replaceObjectsAtIndexes:indexes withObjects:value];
        next = [NSMutableOrderedSet orderedSetWithArray:items];
        break;
      }
    }
    [o setValue:next forKey:r.name];
    return;
  }
  [o doesNotRecognizeSelector:sel];
}
static void insertOne(NSManagedObject *o, SEL s, id v, NSUInteger i) { indexedEdit(o, s, InsertOne, i, nil, v); }
static void removeOne(NSManagedObject *o, SEL s, NSUInteger i) { indexedEdit(o, s, RemoveOne, i, nil, nil); }
static void replaceOne(NSManagedObject *o, SEL s, NSUInteger i, id v) { indexedEdit(o, s, ReplaceOne, i, nil, v); }
static void insertMany(NSManagedObject *o, SEL s, NSArray *a, NSIndexSet *i) { indexedEdit(o, s, InsertMany, 0, i, a); }
static void removeMany(NSManagedObject *o, SEL s, NSIndexSet *i) { indexedEdit(o, s, RemoveMany, 0, i, nil); }
static void replaceMany(NSManagedObject *o, SEL s, id first, id second) {
  // The public KVC convention takes indexes first. Our macOS Core Data
  // client also needed to pass them second for the generated method.
  if ([second isKindOfClass:NSIndexSet.class]) indexedEdit(o, s, ReplaceMany, 0, second, first);
  else indexedEdit(o, s, ReplaceMany, 0, first, second);
}

static void setObject(NSManagedObject *o, SEL sel, id v) {
  NSString *name = NSStringFromSelector(sel);
  for (NSString *key in o.entity.propertiesByName)
    if ([name isEqual:setter(key)]) { [o setValue:v forKey:key]; return; }
  [o doesNotRecognizeSelector:sel];
}
static id getObject(NSManagedObject *o, SEL sel) { return [o valueForKey:NSStringFromSelector(sel)]; }
#define SCALAR(T, suffix, accessor) \
  static T get##suffix(NSManagedObject *o, SEL s) { return [getObject(o, s) accessor]; } \
  static void set##suffix(NSManagedObject *o, SEL s, T v) { setObject(o, s, @(v)); }
SCALAR(BOOL, Bool, boolValue)
SCALAR(short, Short, shortValue)
SCALAR(int, Int, intValue)
SCALAR(long long, Long, longLongValue)
SCALAR(double, Double, doubleValue)
SCALAR(float, Float, floatValue)

static NSHashTable *known;
void ApxRegisterEntity(NSEntityDescription *entity) {
  @synchronized (NSManagedObject.class) {
    if (!known) known = [NSHashTable weakObjectsHashTable];
    [known addObject:entity];
  }
}
static void installAccessors(Class cls, NSEntityDescription *entity) {
  if (cls == NSManagedObject.class) return; // different entities share this class and use KVC
  for (NSString *key in entity.propertiesByName) {
    if (!key.length) continue;
    NSRelationshipDescription *r = entity.relationshipsByName[key];
    if (r.toMany && r.ordered) {
      static const struct { IndexedEdit edit; IMP imp; const char *encoding; } methods[] = {
        {InsertOne, (IMP)insertOne, "v@:@Q"}, {RemoveOne, (IMP)removeOne, "v@:Q"},
        {ReplaceOne, (IMP)replaceOne, "v@:Q@"}, {InsertMany, (IMP)insertMany, "v@:@@"},
        {RemoveMany, (IMP)removeMany, "v@:@"}, {ReplaceMany, (IMP)replaceMany, "v@:@@"}
      };
      for (size_t i = 0; i < sizeof methods / sizeof *methods; i++) {
        SEL sel = NSSelectorFromString(indexedName(key, methods[i].edit));
        if (!class_getInstanceMethod(cls, sel)) class_addMethod(cls, sel, methods[i].imp, methods[i].encoding);
      }
    }
    if (r.toMany) {
      for (NSString *prefix in @[@"add", @"remove"]) for (NSString *suffix in @[@"Object", @""]) {
        SEL sel = NSSelectorFromString(accessor(prefix, key, suffix));
        if (!class_getInstanceMethod(cls, sel)) class_addMethod(cls, sel, (IMP)changeMembers, "v@:@");
      }
    }
    SEL read = NSSelectorFromString(key), write = NSSelectorFromString(setter(key));
    if (class_getInstanceMethod(cls, read) && class_getInstanceMethod(cls, write)) continue;
    objc_property_t prop = class_getProperty(cls, key.UTF8String);
    const char *encoding = prop ? property_getAttributes(prop) : NULL;
    char type = encoding && *encoding == 'T' ? encoding[1] : '@';
    if (!encoding) {
      switch (entity.attributesByName[key].attributeType) {
        case NSBooleanAttributeType: type = 'B'; break;
        case NSInteger16AttributeType: type = 's'; break;
        case NSInteger32AttributeType: type = 'i'; break;
        case NSInteger64AttributeType: type = 'q'; break;
        case NSFloatAttributeType: type = 'f'; break;
        case NSDoubleAttributeType: type = 'd'; break;
        default: break;
      }
    }
#define INSTALL(code, suffix) \
    do { if (!class_getInstanceMethod(cls, read)) class_addMethod(cls, read, (IMP)get##suffix, code "@:"); \
         if (!class_getInstanceMethod(cls, write)) class_addMethod(cls, write, (IMP)set##suffix, "v@:" code); } while (0)
    switch (type) {
      case 'B': case 'c': INSTALL("B", Bool); break;
      case 's': INSTALL("s", Short); break;
      case 'i': INSTALL("i", Int); break;
      case 'q': INSTALL("q", Long); break;
      case 'd': INSTALL("d", Double); break;
      case 'f': INSTALL("f", Float); break;
      case '@': INSTALL("@", Object); break;
      default: apx_gap("Core Data: unsupported managed property encoding"); break;
    }
  }
}

id ApxStoredValue(NSAttributeDescription *attribute, id value) {
  if (!value) return nil;
  switch (attribute.attributeType) {
    case NSUUIDAttributeType: return [value UUIDString];
    case NSURIAttributeType: return [value absoluteString];
    case NSDecimalAttributeType: return [value stringValue];
    default: return [value copy];
  }
}
static NSArray *members(NSRelationshipDescription *r, id value) {
  if (!value) return @[];
  return !r.toMany ? @[value] : r.ordered ? [value array] : [value allObjects];
}

@interface NSManagedObject (ApxCombine)
- (void)_apxManagedObjectWillChange;
@end
@implementation NSManagedObject
+ (NSEntityDescription *)entity {
  @synchronized (NSManagedObject.class) {
    for (NSEntityDescription *e in known.allObjects) if (e._apxClass == self) return e;
  }
  [NSException raise:NSInvalidArgumentException format:@"No entity for %@", NSStringFromClass(self)];
  return nil;
}
+ (NSFetchRequest *)fetchRequest { return [NSFetchRequest fetchRequestWithEntityName:self.entity.name]; }
- (instancetype)initWithContext:(NSManagedObjectContext *)context {
  for (NSEntityDescription *entity in context._apxModel.entities)
    if (entity._apxClass == self.class) return [self initWithEntity:entity insertIntoManagedObjectContext:context];
  [NSException raise:NSInvalidArgumentException format:@"No entity for %@", NSStringFromClass(self.class)];
  return nil;
}
- (instancetype)initWithEntity:(NSEntityDescription *)entity insertIntoManagedObjectContext:(NSManagedObjectContext *)context {
  if ((self = [super init])) {
    _entity = entity;
    installAccessors(self.class, entity);
    _objectID = [NSManagedObjectID new];
    _objectID.entity = entity;
    _objectID.temporaryID = YES;
    _objectID._apxKey = NSUUID.UUID.UUIDString;
    NSMutableDictionary *defaults = [entity._apxDefaults mutableCopy];
    for (NSAttributeDescription *a in entity.attributesByName.allValues)
      if (a.transient && a.defaultValue) defaults[a.name] = ApxStoredValue(a, a.defaultValue);
    self._apxValues = defaults;
    if (context) [context insertObject:self];
  }
  return self;
}
- (BOOL)isInserted { return [self.managedObjectContext.insertedObjects containsObject:self]; }
- (BOOL)isDeleted { return [self.managedObjectContext.deletedObjects containsObject:self]; }
- (BOOL)isUpdated { return [self.managedObjectContext.updatedObjects containsObject:self]; }
- (BOOL)hasChanges { return self.inserted || self.updated || self.deleted; }
- (void)awakeFromInsert {}
- (void)awakeFromFetch {}
- (void)prepareForDeletion {}
- (void)willSave {}
- (void)didSave {}
- (void)_apxWillChange {
  if ([self respondsToSelector:@selector(_apxManagedObjectWillChange)]) [self _apxManagedObjectWillChange];
}
- (id)primitiveValueForKey:(NSString *)key {
  if (self.fault) {
    self.fault = NO;
    self._apxValues = self._apxCommitted;
    [self awakeFromFetch];
  }
  NSPropertyDescription *property = _entity.propertiesByName[key];
  if ([property isKindOfClass:NSFetchedPropertyDescription.class]) {
    NSFetchRequest *request = [[(NSFetchedPropertyDescription *)property fetchRequest] copy];
    if (!request || !self.managedObjectContext) return nil;
    request.predicate = [request.predicate predicateWithSubstitutionVariables:@{@"FETCH_SOURCE":self, @"FETCHED_PROPERTY":property}];
    NSArray *result = [self.managedObjectContext executeFetchRequest:request error:NULL];
    if (!result) apx_gap("Core Data: failed to evaluate fetched property");
    return result;
  }
  id v = self._apxValues[key];
  NSRelationshipDescription *r = _entity.relationshipsByName[key];
  if (r) {
    if (!r.toMany) return v ? [self.managedObjectContext _apxObject:v] : nil;
    NSMutableArray *items = [NSMutableArray array];
    for (NSString *uuid in v) {
      id item = [self.managedObjectContext _apxObject:uuid];
      if (item) [items addObject:item];
    }
    return r.ordered ? [NSOrderedSet orderedSetWithArray:items] : [NSSet setWithArray:items];
  }
  if (!v) return nil;
  switch (_entity.attributesByName[key].attributeType) {
    case NSUUIDAttributeType: return [[NSUUID alloc] initWithUUIDString:v];
    case NSURIAttributeType: return [NSURL URLWithString:v];
    case NSDecimalAttributeType: return [NSDecimalNumber decimalNumberWithString:v];
    default: return v;
  }
}
- (void)setPrimitiveValue:(id)value forKey:(NSString *)key {
  if (self.fault) [self primitiveValueForKey:key];
  NSRelationshipDescription *r = _entity.relationshipsByName[key];
  NSMutableDictionary *values = [self._apxValues mutableCopy];
  if (r) {
    NSMutableArray *ids = [NSMutableArray array];
    for (NSManagedObject *item in members(r, value)) {
      if (item.managedObjectContext != self.managedObjectContext || item.entity != r.destinationEntity)
        [NSException raise:NSInvalidArgumentException format:@"Invalid object assigned to relationship %@", key];
      [ids addObject:item.objectID._apxKey];
    }
    if (!r.ordered) [ids sortUsingSelector:@selector(compare:)];
    values[key] = r.toMany ? [ids copy] : ids.firstObject;
  } else values[key] = ApxStoredValue(_entity.attributesByName[key], value);
  self._apxValues = values;
}
- (id)valueForKey:(NSString *)key {
  return _entity.propertiesByName[key] ? [self primitiveValueForKey:key] : [super valueForKey:key];
}
- (void)setValue:(id)v forUndefinedKey:(NSString *)key {
  if (_entity.propertiesByName[key]) [self setValue:v forKey:key];
  else [super setValue:v forUndefinedKey:key];
}
- (void)_apxLink:(NSManagedObject *)other via:(NSRelationshipDescription *)r add:(BOOL)add {
  id old = [self valueForKey:r.name];
  if (r.toMany) {
    if ([old containsObject:other] == add) return;
    id next = [old mutableCopy];
    if (add) [next addObject:other]; else [next removeObject:other];
    [self setValue:next forKey:r.name];
  } else if (add || old == other) [self setValue:add ? other : nil forKey:r.name];
}
- (void)setValue:(id)value forKey:(NSString *)key {
  if (!_entity.propertiesByName[key]) { [super setValue:value forKey:key]; return; }
  if ([_entity.propertiesByName[key] isKindOfClass:NSFetchedPropertyDescription.class])
    [NSException raise:NSInvalidArgumentException format:@"Fetched property %@ is read only.", key];
  id old = [self primitiveValueForKey:key];
  if (old == value || [old isEqual:value]) return;
  [self _apxWillChange];
  [self willChangeValueForKey:key];
  [self setPrimitiveValue:value forKey:key];
  NSRelationshipDescription *r = _entity.relationshipsByName[key];
  if (r.inverseRelationship) {
    NSArray *before = members(r, old), *after = members(r, value);
    for (NSManagedObject *o in before)
      if (![after containsObject:o]) [o _apxLink:self via:r.inverseRelationship add:NO];
    for (NSManagedObject *o in after)
      if (![before containsObject:o]) [o _apxLink:self via:r.inverseRelationship add:YES];
  }
  [self didChangeValueForKey:key];
  [self.managedObjectContext _apxChanged:self];
}
- (NSDictionary *)changedValues {
  NSMutableDictionary *changes = [NSMutableDictionary dictionary];
  if (!self.fault) for (NSString *key in _entity.propertiesByName) {
    id current = self._apxValues[key], old = self._apxCommitted[key];
    if (current != old && ![current isEqual:old]) changes[key] = [self valueForKey:key] ?: NSNull.null;
  }
  return changes;
}
@end
