#import "WebKit_Private.h"

// Lists are kept as the text the app gave, one file for each, and are not applied: they are about what a page loads beside
// itself, and here it loads nothing. UNDOCUMENTED: what the errors say.
@implementation WKContentRuleList
- (instancetype)initApxNamed:(NSString *)name text:(NSString *)text {
  if ((self = [super init])) {
    _identifier = [name copy];
    __apxText = [text copy];
  }
  return self;
}
@end
@implementation WKContentRuleListStore {
  NSURL *_folder;
}
+ (instancetype)storeWithURL:(NSURL *)url {
  WKContentRuleListStore *store = [self new];
  store->_folder = [url copy];
  return store;
}
+ (instancetype)defaultStore {
  static WKContentRuleListStore *store;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSURL *library = [NSFileManager.defaultManager URLsForDirectory:NSLibraryDirectory inDomains:NSUserDomainMask].firstObject;
    store = [WKContentRuleListStore storeWithURL:[library URLByAppendingPathComponent:@"WebKit/ContentRuleLists" isDirectory:YES]];
  });
  return store;
}
static NSString *const Extension = @"rules";
- (NSURL *)_apxFileOf:(NSString *)identifier {
  NSString *name = [identifier stringByAddingPercentEncodingWithAllowedCharacters:NSCharacterSet.alphanumericCharacterSet];
  return [_folder URLByAppendingPathComponent:[name stringByAppendingPathExtension:Extension]];
}
static NSError *failure(WKErrorCode code, NSString *why) {
  return [NSError errorWithDomain:WKErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : why}];
}
// What the documentation asks of a list: an array of rules, each with a trigger that has a filter for addresses, and an action.
static NSString *fault(NSString *text) {
  NSError *e;
  NSArray *rules = [NSJSONSerialization JSONObjectWithData:[text dataUsingEncoding:NSUTF8StringEncoding] ?: NSData.data options:0 error:&e];
  if (!rules) return @"The rule list is not JSON.";
  if (![rules isKindOfClass:NSArray.class]) return @"The rule list is not an array.";
  for (NSDictionary *rule in rules) {
    if (![rule isKindOfClass:NSDictionary.class]) return @"A rule is not a dictionary.";
    NSDictionary *trigger = rule[@"trigger"], *action = rule[@"action"];
    if (![trigger isKindOfClass:NSDictionary.class] || ![trigger[@"url-filter"] isKindOfClass:NSString.class])
      return @"The trigger of a rule has no url-filter.";
    if (![action isKindOfClass:NSDictionary.class] || ![action[@"type"] isKindOfClass:NSString.class])
      return @"The action of a rule has no type.";
  }
  return nil;
}
- (void)compileContentRuleListForIdentifier:(NSString *)identifier
                     encodedContentRuleList:(NSString *)text
                          completionHandler:(void (^)(WKContentRuleList *, NSError *))done {
  NSURL *folder = _folder, *file = [self _apxFileOf:identifier];
  text = [text copy];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
    NSString *why = fault(text);
    NSError *e;
    if (!why && (![NSFileManager.defaultManager createDirectoryAtURL:folder withIntermediateDirectories:YES attributes:nil error:&e] ||
                 ![text writeToURL:file atomically:YES encoding:NSUTF8StringEncoding error:&e]))
      why = e.localizedDescription ?: @"The rule list cannot be kept.";
    dispatch_async(dispatch_get_main_queue(), ^{
      if (why) done(nil, failure(WKErrorContentRuleListStoreCompileFailed, why));
      else done([[WKContentRuleList alloc] initApxNamed:identifier text:text], nil);
    });
  });
}
- (void)lookUpContentRuleListForIdentifier:(NSString *)identifier completionHandler:(void (^)(WKContentRuleList *, NSError *))done {
  NSString *text = [NSString stringWithContentsOfURL:[self _apxFileOf:identifier] encoding:NSUTF8StringEncoding error:NULL];
  dispatch_async(dispatch_get_main_queue(), ^{
    if (text) done([[WKContentRuleList alloc] initApxNamed:identifier text:text], nil);
    else done(nil, failure(WKErrorContentRuleListStoreLookUpFailed, @"There is no such rule list."));
  });
}
- (void)removeContentRuleListForIdentifier:(NSString *)identifier completionHandler:(void (^)(NSError *))done {
  BOOL gone = [NSFileManager.defaultManager removeItemAtURL:[self _apxFileOf:identifier] error:NULL];
  dispatch_async(dispatch_get_main_queue(), ^{
    done(gone ? nil : failure(WKErrorContentRuleListStoreRemoveFailed, @"There is no such rule list."));
  });
}
- (void)getAvailableContentRuleListIdentifiers:(void (^)(NSArray<NSString *> *))done {
  NSMutableArray *names = [NSMutableArray array];
  for (NSString *file in [NSFileManager.defaultManager contentsOfDirectoryAtPath:_folder.path error:NULL])
    if ([file.pathExtension isEqual:Extension]) [names addObject:file.stringByDeletingPathExtension.stringByRemovingPercentEncoding];
  dispatch_async(dispatch_get_main_queue(), ^{ done(names); });
}
@end
