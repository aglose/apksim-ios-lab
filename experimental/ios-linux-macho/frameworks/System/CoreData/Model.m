#import "Managed_Private.h"
#import "Net_Private.h" // __APXArchiverUID

@interface NSPropertyDescription ()
@property (readwrite, weak) NSEntityDescription *entity;
@end
@implementation NSPropertyDescription
- (instancetype)init {
  if ((self = [super init])) _optional = YES;
  return self;
}
@end
@implementation NSAttributeDescription
@end
@implementation NSRelationshipDescription
- (BOOL)isToMany { return _maxCount != 1; }
@end

@implementation NSEntityDescription
- (instancetype)init {
  if ((self = [super init])) {
    _managedObjectClassName = @"NSManagedObject";
    self.properties = @[];
  }
  return self;
}
@synthesize properties = _properties;
- (void)setProperties:(NSArray *)properties {
  _properties = [properties copy];
  NSMutableDictionary *attrs = [NSMutableDictionary dictionary], *rels = [NSMutableDictionary dictionary];
  NSMutableDictionary *all = [NSMutableDictionary dictionary];
  for (NSPropertyDescription *p in _properties) {
    p.entity = self;
    all[p.name] = p;
    if ([p isKindOfClass:NSAttributeDescription.class]) attrs[p.name] = p;
    if ([p isKindOfClass:NSRelationshipDescription.class]) rels[p.name] = p;
  }
  _propertiesByName = [all copy];
  _attributesByName = [attrs copy];
  _relationshipsByName = [rels copy];
}
- (Class)_apxClass {
  Class cls = NSClassFromString(self.managedObjectClassName ?: @"NSManagedObject");
  if (![cls isSubclassOfClass:NSManagedObject.class]) {
    apx_gap("Core Data: model class not found, using NSManagedObject");
    return NSManagedObject.class;
  }
  return cls;
}
- (NSDictionary *)_apxDefaults {
  NSMutableDictionary *values = [NSMutableDictionary dictionary];
  for (NSAttributeDescription *p in _attributesByName.allValues)
    if (!p.transient && p.defaultValue) values[p.name] = ApxStoredValue(p, p.defaultValue);
  return values;
}
+ (NSEntityDescription *)entityForName:(NSString *)name inManagedObjectContext:(NSManagedObjectContext *)context {
  return context._apxModel.entitiesByName[name];
}
+ (NSManagedObject *)insertNewObjectForEntityForName:(NSString *)name
                              inManagedObjectContext:(NSManagedObjectContext *)context {
  NSEntityDescription *entity = [self entityForName:name inManagedObjectContext:context];
  if (!entity) [NSException raise:NSInvalidArgumentException format:@"No entity named '%@' in this model.", name];
  return [[entity._apxClass alloc] initWithEntity:entity insertIntoManagedObjectContext:context];
}
@end

// The keys below are those of CheckCoreData's own Inventory.xcdatamodel,
// compiled with momc. Read only the records we understand, never instantiate
// the classes named by an archive. Two passes for cyclic relationships.
static id ref(NSArray *objects, __APXArchiverUID *uid) {
  return [uid isKindOfClass:__APXArchiverUID.class] && uid->_value && uid->_value < objects.count
      ? objects[uid->_value] : nil;
}
static NSArray *readModel(NSData *data) {
  NSDictionary *archive = [NSPropertyListSerialization propertyListWithData:data options:0 format:NULL error:NULL];
  NSArray *objects = archive[@"$objects"];
  NSDictionary *root = ref(objects, archive[@"$top"][@"root"]);
  NSArray *records = ref(objects, root[@"NSEntities"])[@"NS.objects"];
  NSMutableDictionary *entities = [NSMutableDictionary dictionary];
  NSMutableDictionary *relations = [NSMutableDictionary dictionary];
  for (id record in records) {
    NSDictionary *info = ref(objects, record);
    NSEntityDescription *entity = [NSEntityDescription new];
    entity.name = ref(objects, info[@"NSEntityName"]);
    if (!entity.name.length || ref(objects, info[@"NSSuperentity"])) return nil;
    entity.managedObjectClassName = ref(objects, info[@"NSClassNameForEntity"]) ?: @"NSManagedObject";
    entities[entity.name] = entity;
    NSMutableArray *properties = [NSMutableArray array];
    for (__APXArchiverUID *uid in ref(objects, info[@"NSProperties"])[@"NS.objects"]) {
      NSDictionary *p = ref(objects, uid);
      NSString *kind = ref(objects, p[@"$class"])[@"$classname"];
      NSPropertyDescription *property;
      if ([kind isEqual:@"NSAttributeDescription"]) {
        NSAttributeDescription *a = [NSAttributeDescription new];
        a.attributeType = [p[@"NSAttributeType"] unsignedIntegerValue];
        a.defaultValue = ref(objects, p[@"NSDefaultValue"]);
        if ([a.defaultValue isKindOfClass:NSDictionary.class]) return nil;
        property = a;
      } else if ([kind isEqual:@"NSRelationshipDescription"]) {
        NSRelationshipDescription *r = [NSRelationshipDescription new];
        r.ordered = [p[@"NSIsOrdered"] boolValue];
        r.minCount = [p[@"NSMinCount"] unsignedIntegerValue];
        r.maxCount = [p[@"NSMaxCount"] unsignedIntegerValue];
        r.deleteRule = [p[@"NSDeleteRule"] unsignedIntegerValue];
        relations[@(uid->_value)] = r;
        property = r;
      } else return nil;
      property.name = ref(objects, p[@"NSPropertyName"]);
      if (!property.name.length) return nil;
      property.optional = [p[@"NSIsOptional"] boolValue];
      property.transient = [p[@"NSIsTransient"] boolValue];
      property.renamingIdentifier = ref(objects, p[@"NSRenamingIdentifier"]);
      [properties addObject:property];
    }
    entity.properties = properties;
  }
  for (NSNumber *i in relations) {
    NSDictionary *p = objects[i.unsignedIntegerValue];
    NSRelationshipDescription *r = relations[i];
    r.destinationEntity = entities[ref(objects, p[@"_NSDestinationEntityName"])];
    if (!r.destinationEntity) return nil;
    NSString *inverse = ref(objects, p[@"_NSInverseRelationshipName"]);
    if (inverse) r.inverseRelationship = r.destinationEntity.relationshipsByName[inverse];
  }
  return entities.count ? entities.allValues : nil;
}

@implementation NSManagedObjectModel
- (instancetype)init {
  if ((self = [super init])) self.entities = @[];
  return self;
}
@synthesize entities = _entities;
- (void)setEntities:(NSArray *)entities {
  _entities = [entities copy];
  NSMutableDictionary *byName = [NSMutableDictionary dictionary];
  for (NSEntityDescription *e in _entities) {
    byName[e.name] = e;
    ApxRegisterEntity(e);
  }
  _entitiesByName = [byName copy];
}
+ (NSManagedObjectModel *)mergedModelFromBundles:(NSArray *)bundles {
  NSMutableArray *entities = [NSMutableArray array];
  for (NSBundle *bundle in bundles ?: @[NSBundle.mainBundle])
    for (NSString *ext in @[@"momd", @"mom"])
      for (NSURL *url in [bundle URLsForResourcesWithExtension:ext subdirectory:nil]) {
        NSManagedObjectModel *m = [[self alloc] initWithContentsOfURL:url];
        if (!m) return nil;
        [entities addObjectsFromArray:m.entities];
      }
  if (!entities.count) return nil;
  NSManagedObjectModel *model = [self new];
  model.entities = entities;
  return model;
}
- (instancetype)initWithContentsOfURL:(NSURL *)url {
  if (!(self = [self init])) return nil;
  @try {
    if ([url.pathExtension isEqual:@"momd"]) {
      NSDictionary *info = [NSDictionary dictionaryWithContentsOfURL:[url URLByAppendingPathComponent:@"VersionInfo.plist"]];
      NSString *version = info[@"NSManagedObjectModel_CurrentVersionName"];
      if (version) url = [url URLByAppendingPathComponent:[version stringByAppendingPathExtension:@"mom"]];
      else {
        NSArray *files = [NSFileManager.defaultManager contentsOfDirectoryAtPath:url.path error:NULL];
        NSMutableArray *models = [NSMutableArray array];
        for (NSString *file in files) if ([file.pathExtension isEqual:@"mom"]) [models addObject:file];
        if (models.count != 1) return nil;
        url = [url URLByAppendingPathComponent:models.firstObject];
      }
    }
    NSData *data = [NSData dataWithContentsOfURL:url];
    NSArray *entities = data ? readModel(data) : nil;
    if (entities) {
      self.entities = entities;
      return self;
    }
  } @catch (NSException *e) { /* invalid model */ }
  apx_gap("Core Data: unreadable or unsupported compiled model");
  return nil;
}
@end
