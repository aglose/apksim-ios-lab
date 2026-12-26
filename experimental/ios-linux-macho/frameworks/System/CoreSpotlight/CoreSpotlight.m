#import <CoreSpotlight/CoreSpotlight.h>
#import "ApxSystem_Private.h"

NSString *const CSSearchableItemActionType = @"com.apple.corespotlightitem";
NSString *const CSSearchableItemActivityIdentifier = @"kCSSearchableItemActivityIdentifier";
@implementation CSSearchableItemAttributeSet {
  id _type;
}
- (instancetype)initWithContentType:(id)type { if ((self = [super init])) _type = type; return self; }
- (instancetype)initWithItemContentType:(NSString *)type { return [self initWithContentType:type]; }
@end
@implementation CSSearchableItem
- (instancetype)initWithUniqueIdentifier:(NSString *)identifier domainIdentifier:(NSString *)domain
                           attributeSet:(CSSearchableItemAttributeSet *)attributes {
  if ((self = [super init])) {
    _uniqueIdentifier = [identifier copy] ?: NSUUID.UUID.UUIDString;
    _domainIdentifier = [domain copy];
    _attributeSet = attributes;
  }
  return self;
}
@end

static void noIndex(ApxIndexCompletion done) {
  apx_gap("CoreSpotlight: no search index");
  if (done) ApxOnMain(^{ done([NSError errorWithDomain:@"CSIndexErrorDomain" code:-1000 userInfo:nil]); });
}

@implementation CSSearchableIndex
+ (instancetype)defaultSearchableIndex {
  static CSSearchableIndex *index;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ index = [self new]; });
  return index;
}
+ (BOOL)isIndexingAvailable { apx_gap("CoreSpotlight: no search index"); return NO; }
- (void)indexSearchableItems:(NSArray *)items completionHandler:(ApxIndexCompletion)done { noIndex(done); }
- (void)deleteSearchableItemsWithIdentifiers:(NSArray *)identifiers completionHandler:(ApxIndexCompletion)done { noIndex(done); }
- (void)deleteSearchableItemsWithDomainIdentifiers:(NSArray *)domains completionHandler:(ApxIndexCompletion)done { noIndex(done); }
- (void)deleteAllSearchableItemsWithCompletionHandler:(ApxIndexCompletion)done { noIndex(done); }
@end
