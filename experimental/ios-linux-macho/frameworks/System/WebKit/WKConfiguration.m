#import "WebKit_Private.h"

NSErrorDomain const WKErrorDomain = @"WKErrorDomain";
NSString *const WKWebsiteDataTypeDiskCache = @"WKWebsiteDataTypeDiskCache",
                *const WKWebsiteDataTypeMemoryCache = @"WKWebsiteDataTypeMemoryCache",
                *const WKWebsiteDataTypeCookies = @"WKWebsiteDataTypeCookies",
                *const WKWebsiteDataTypeLocalStorage = @"WKWebsiteDataTypeLocalStorage",
                *const WKWebsiteDataTypeSessionStorage = @"WKWebsiteDataTypeSessionStorage";
NSString *const WKWebsiteDataTypeFetchCache = @"WKWebsiteDataTypeFetchCache",
                *const WKWebsiteDataTypeFileSystem = @"WKWebsiteDataTypeFileSystem",
                *const WKWebsiteDataTypeHashSalt = @"WKWebsiteDataTypeHashSalt",
                *const WKWebsiteDataTypeIndexedDBDatabases = @"WKWebsiteDataTypeIndexedDBDatabases",
                *const WKWebsiteDataTypeMediaKeys = @"WKWebsiteDataTypeMediaKeys",
                *const WKWebsiteDataTypeOfflineWebApplicationCache = @"WKWebsiteDataTypeOfflineWebApplicationCache",
                *const WKWebsiteDataTypeSearchFieldRecentSearches = @"WKWebsiteDataTypeSearchFieldRecentSearches",
                *const WKWebsiteDataTypeServiceWorkerRegistrations = @"WKWebsiteDataTypeServiceWorkerRegistrations",
                *const WKWebsiteDataTypeWebSQLDatabases = @"WKWebsiteDataTypeWebSQLDatabases";

// Private on iOS too, and set by many apps with setValue:forKey:. No script runs here that could make use of them.
@interface WKPreferences ()
@property(nonatomic) BOOL allowFileAccessFromFileURLs, developerExtrasEnabled;
@end
@interface WKWebViewConfiguration ()
@property(nonatomic) BOOL allowUniversalAccessFromFileURLs;
@end

@implementation WKPreferences
- (instancetype)init {
  if ((self = [super init])) _javaScriptEnabled = YES;
  return self;
}
@end
@implementation WKWebpagePreferences
- (instancetype)init {
  if ((self = [super init])) _allowsContentJavaScript = YES;
  return self;
}
@end
@implementation WKProcessPool
@end
@implementation WKHTTPCookieStore  // pages are loaded with NSURLSession, so its cookies are theirs
- (void)getAllCookies:(void (^)(NSArray<NSHTTPCookie *> *))completion {
  NSArray *all = NSHTTPCookieStorage.sharedHTTPCookieStorage.cookies ?: @[];
  ApxOnMain(^{ completion(all); });
}
- (void)setCookie:(NSHTTPCookie *)cookie completionHandler:(void (^)(void))completion {
  [NSHTTPCookieStorage.sharedHTTPCookieStorage setCookie:cookie];
  if (completion) ApxOnMain(completion);
}
- (void)deleteCookie:(NSHTTPCookie *)cookie completionHandler:(void (^)(void))completion {
  [NSHTTPCookieStorage.sharedHTTPCookieStorage deleteCookie:cookie];
  if (completion) ApxOnMain(completion);
}
@end
@implementation WKWebsiteDataRecord
@end
@implementation WKWebsiteDataStore
+ (WKWebsiteDataStore *)defaultDataStore {
  static WKWebsiteDataStore *shared;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    shared = [self new];
    shared->_persistent = YES;
  });
  return shared;
}
+ (WKWebsiteDataStore *)nonPersistentDataStore { return [self new]; }
- (instancetype)init {
  if ((self = [super init])) _httpCookieStore = [WKHTTPCookieStore new];
  return self;
}
+ (NSSet *)allWebsiteDataTypes {
  return [NSSet setWithObjects:WKWebsiteDataTypeDiskCache, WKWebsiteDataTypeMemoryCache, WKWebsiteDataTypeCookies,
                               WKWebsiteDataTypeLocalStorage, WKWebsiteDataTypeSessionStorage,
                               WKWebsiteDataTypeFetchCache, WKWebsiteDataTypeFileSystem, WKWebsiteDataTypeHashSalt,
                               WKWebsiteDataTypeIndexedDBDatabases, WKWebsiteDataTypeMediaKeys,
                               WKWebsiteDataTypeOfflineWebApplicationCache, WKWebsiteDataTypeSearchFieldRecentSearches,
                               WKWebsiteDataTypeServiceWorkerRegistrations, WKWebsiteDataTypeWebSQLDatabases, nil];
}
- (void)fetchDataRecordsOfTypes:(NSSet *)types
              completionHandler:(void (^)(NSArray<WKWebsiteDataRecord *> *))completion {
  ApxOnMain(^{ completion(@[]); });
}
- (void)removeDataOfTypes:(NSSet *)types
           forDataRecords:(NSArray *)records
        completionHandler:(void (^)(void))completion {
  ApxOnMain(completion);
}
- (void)removeDataOfTypes:(NSSet *)types modifiedSince:(NSDate *)date completionHandler:(void (^)(void))completion {
  if ([types containsObject:WKWebsiteDataTypeCookies])
    [NSHTTPCookieStorage.sharedHTTPCookieStorage removeCookiesSinceDate:date];
  ApxOnMain(completion);
}
@end
@implementation WKUserScript
- (instancetype)initWithSource:(NSString *)source
                 injectionTime:(WKUserScriptInjectionTime)time
              forMainFrameOnly:(BOOL)main {
  if ((self = [super init])) {
    _source = [source copy];
    _injectionTime = time;
    _forMainFrameOnly = main;
  }
  return self;
}
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@implementation WKScriptMessage
@end
@implementation WKUserContentController {
  NSMutableSet *_ruleLists;
  NSMutableArray *_scripts;
  NSMutableDictionary *_handlers;
}
- (instancetype)init {
  if ((self = [super init])) {
    _scripts = [NSMutableArray array];
    _handlers = [NSMutableDictionary dictionary];
    _ruleLists = [NSMutableSet set];
  }
  return self;
}
- (NSArray *)userScripts { return [_scripts copy]; }
- (void)addUserScript:(WKUserScript *)script {
  apx_gap("WKWebView: scripts of the app (WKUserScript, they do not run)");
  [_scripts addObject:script];
}
- (void)removeAllUserScripts { [_scripts removeAllObjects]; }
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)handler name:(NSString *)name {
  if (_handlers[name])
    [NSException raise:NSInvalidArgumentException
                format:@"Attempt to add script message handler with name '%@' when one already exists.", name];
  _handlers[name] = handler;
}
- (void)removeScriptMessageHandlerForName:(NSString *)name { [_handlers removeObjectForKey:name]; }
- (void)addContentRuleList:(WKContentRuleList *)list { [_ruleLists addObject:list]; }
- (void)removeContentRuleList:(WKContentRuleList *)list { [_ruleLists removeObject:list]; }
- (void)removeAllContentRuleLists { [_ruleLists removeAllObjects]; }
@end
@implementation WKWebViewConfiguration
- (instancetype)init {
  if ((self = [super init])) {
    _processPool = [WKProcessPool new];
    _preferences = [WKPreferences new];
    _userContentController = [WKUserContentController new];
    _websiteDataStore = [WKWebsiteDataStore defaultDataStore];
    _defaultWebpagePreferences = [WKWebpagePreferences new];
    _allowsAirPlayForMediaPlayback = _allowsPictureInPictureMediaPlayback = YES;
    _mediaTypesRequiringUserActionForPlayback = WKAudiovisualMediaTypeAll;
  }
  return self;
}
- (void)setDefaultWebpagePreferences:(WKWebpagePreferences *)p { _defaultWebpagePreferences = p; }
- (id)copyWithZone:(NSZone *)zone {
  WKWebViewConfiguration *c = [WKWebViewConfiguration new];
  c.processPool = _processPool;
  c.preferences = _preferences;
  c.userContentController = _userContentController;
  c.websiteDataStore = _websiteDataStore;
  c.defaultWebpagePreferences = _defaultWebpagePreferences;
  c.applicationNameForUserAgent = _applicationNameForUserAgent;
  c.suppressesIncrementalRendering = _suppressesIncrementalRendering;
  c.allowsInlineMediaPlayback = _allowsInlineMediaPlayback;
  c.allowsAirPlayForMediaPlayback = _allowsAirPlayForMediaPlayback;
  c.allowsPictureInPictureMediaPlayback = _allowsPictureInPictureMediaPlayback;
  c.mediaTypesRequiringUserActionForPlayback = _mediaTypesRequiringUserActionForPlayback;
  c.dataDetectorTypes = _dataDetectorTypes;
  return c;
}
@end

@implementation WKFrameInfo
- (id)copyWithZone:(NSZone *)zone { return self; }
@end
@implementation WKNavigation
@end
@implementation WKNavigationAction
@end
@implementation WKNavigationResponse
@end
@implementation WKWindowFeatures
@end
@implementation WKBackForwardListItem
@end
@implementation WKBackForwardList
- (instancetype)init {
  if ((self = [super init])) {
    _items = [NSMutableArray array];
    _index = -1;
  }
  return self;
}
- (WKBackForwardListItem *)itemAtIndex:(NSInteger)i {
  i += _index;
  return i >= 0 && i < (NSInteger)_items.count ? _items[i] : nil;
}
- (WKBackForwardListItem *)currentItem { return [self itemAtIndex:0]; }
- (WKBackForwardListItem *)backItem { return [self itemAtIndex:-1]; }
- (WKBackForwardListItem *)forwardItem { return [self itemAtIndex:1]; }
- (NSArray *)backList { return _index > 0 ? [_items subarrayWithRange:NSMakeRange(0, _index)] : @[]; }
- (NSArray *)forwardList {
  NSUInteger from = _index + 1;
  return from < _items.count ? [_items subarrayWithRange:NSMakeRange(from, _items.count - from)] : @[];
}
@end
