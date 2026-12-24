#import "Managed_Private.h"

@implementation NSExpressionDescription
@end
@implementation NSFetchedPropertyDescription
- (instancetype)init {
  if ((self = [super init])) self.transient = YES;
  return self;
}
@end
@implementation NSConstraintConflict
- (instancetype)initWithConstraint:(NSArray *)constraint databaseObject:(NSManagedObject *)object
                 databaseSnapshot:(NSDictionary *)snapshot conflictingObjects:(NSArray *)objects
             conflictingSnapshots:(NSArray *)snapshots {
  if ((self = [super init])) {
    _constraint = [constraint copy];
    _databaseObject = object;
    _databaseSnapshot = [snapshot copy];
    _conflictingObjects = [objects copy];
    _conflictingSnapshots = [snapshots copy];
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (NSString *key in constraint) {
      id source = snapshot ?: object ?: snapshots.firstObject ?: objects.firstObject;
      values[key] = [source valueForKey:key] ?: NSNull.null;
    }
    _constraintValues = [values copy];
  }
  return self;
}
@end

static BOOL aggregate(id property) {
  if (![property isKindOfClass:NSExpressionDescription.class]) return NO;
  NSExpression *expression = [property expression];
  return expression.expressionType == NSFunctionExpressionType &&
         [@[@"sum:", @"count:", @"average:", @"max:", @"min:"] containsObject:expression.function];
}

NSArray *ApxDictionaries(NSFetchRequest *request, NSArray *objects, NSError **error) {
  NSArray *fields = request.propertiesToFetch ?: request.entity.attributesByName.allKeys;
  BOOL reduce = NO;
  for (id field in fields) if (aggregate(field)) reduce = YES;
  NSMutableArray *results = [NSMutableArray array];
  for (id object in reduce ? @[objects] : objects) {
    NSMutableDictionary *values = [NSMutableDictionary dictionary];
    for (id field in fields) {
      NSString *key = [field isKindOfClass:NSString.class] ? field : [field name];
      if (!key.length || (reduce && !aggregate(field))) {
        ApxDataError(error, NSCoreDataError, @"An aggregate fetch needs only named aggregate expressions.");
        return nil;
      }
      if ([field isKindOfClass:NSExpressionDescription.class]) {
        NSExpression *expr = [field expression];
        if (!expr) { ApxDataError(error, NSCoreDataError, @"Missing expression."); return nil; }
        values[key] = [expr expressionValueWithObject:object context:nil] ?: NSNull.null;
      } else values[key] = [object valueForKey:key];
    }
    [results addObject:[values copy]];
  }
  return results;
}
