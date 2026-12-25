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
@implementation WKContentWorld
+ (WKContentWorld *)worldWithName:(NSString *)name {
  static NSMutableDictionary *worlds;
  @synchronized(self) {
    if (!worlds) worlds = [NSMutableDictionary dictionary];
    WKContentWorld *world = worlds[name ?: @""];
    if (!world) {
      world = worlds[name ?: @""] = [self new];
      world->_name = [name copy];
    }
    return world;
  }
}
+ (WKContentWorld *)pageWorld {
  static WKContentWorld *world;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ world = [self new]; });
  return world;
}
+ (WKContentWorld *)defaultClientWorld {
  static WKContentWorld *world;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ world = [self new]; });
  return world;
}
@end
@implementation WKUserScript
- (instancetype)initWithSource:(NSString *)source
                 injectionTime:(WKUserScriptInjectionTime)time
              forMainFrameOnly:(BOOL)main {
  return [self initWithSource:source injectionTime:time forMainFrameOnly:main inContentWorld:WKContentWorld.pageWorld];
}
- (instancetype)initWithSource:(NSString *)source
                 injectionTime:(WKUserScriptInjectionTime)time
              forMainFrameOnly:(BOOL)main
                inContentWorld:(WKContentWorld *)world {
  if ((self = [super init])) {
    __apxWorld = world;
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
- (void)addUserScript:(WKUserScript *)script { [_scripts addObject:script]; }
- (void)removeAllUserScripts { [_scripts removeAllObjects]; }
static id handler_key(NSString *name, WKContentWorld *world) { return @[[NSValue valueWithNonretainedObject:world], name]; }
- (id)_apxHandler:(NSString *)name world:(WKContentWorld *)world replies:(BOOL *)replies {
  NSArray *handler = _handlers[handler_key(name, world)];
  if (replies) *replies = [handler[1] boolValue];
  return handler[0];
}
- (void)_apxAdd:(id)handler replies:(BOOL)replies world:(WKContentWorld *)world name:(NSString *)name {
  id key = handler_key(name, world);
  if (_handlers[key])
    [NSException raise:NSInvalidArgumentException
                format:@"Attempt to add script message handler with name '%@' when one already exists.", name];
  _handlers[key] = @[handler, @(replies)];
}
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)handler name:(NSString *)name {
  [self _apxAdd:handler replies:NO world:WKContentWorld.pageWorld name:name];
}
- (void)addScriptMessageHandler:(id<WKScriptMessageHandler>)handler contentWorld:(WKContentWorld *)world name:(NSString *)name {
  [self _apxAdd:handler replies:NO world:world name:name];
}
- (void)addScriptMessageHandlerWithReply:(id<WKScriptMessageHandlerWithReply>)handler contentWorld:(WKContentWorld *)world name:(NSString *)name {
  [self _apxAdd:handler replies:YES world:world name:name];
}
- (void)removeScriptMessageHandlerForName:(NSString *)name { [self removeScriptMessageHandlerForName:name contentWorld:WKContentWorld.pageWorld]; }
- (void)removeScriptMessageHandlerForName:(NSString *)name contentWorld:(WKContentWorld *)world { [_handlers removeObjectForKey:handler_key(name, world)]; }
- (void)removeAllScriptMessageHandlersFromContentWorld:(WKContentWorld *)world {
  for (NSArray *key in _handlers.allKeys) if ([key[0] nonretainedObjectValue] == world) [_handlers removeObjectForKey:key];
}
- (void)removeAllScriptMessageHandlers { [_handlers removeAllObjects]; }
- (void)addContentRuleList:(WKContentRuleList *)list { [_ruleLists addObject:list]; }
- (void)removeContentRuleList:(WKContentRuleList *)list { [_ruleLists removeObject:list]; }
- (void)removeAllContentRuleLists { [_ruleLists removeAllObjects]; }
@end
@implementation APXSchemeTask {
  void (^_finished)(NSURLResponse *, NSData *, NSError *);
  NSURLResponse *_response;
  NSMutableData *_data;
  enum { ApxTaskRuns, ApxTaskDone, ApxTaskStopped, ApxTaskAbandoned } _state;
}
@synthesize request = _request;
- (instancetype)initWithRequest:(NSURLRequest *)request finished:(void (^)(NSURLResponse *, NSData *, NSError *))finished {
  if ((self = [super init])) {
    _request = [request copy];
    _finished = [finished copy];
    _data = [NSMutableData data];
  }
  return self;
}
// UNDOCUMENTED which exception it is.
- (BOOL)_apxRuns:(BOOL)needsResponse {
  if (_state == ApxTaskAbandoned) return NO;
  if (_state != ApxTaskRuns)
    [NSException raise:NSInternalInconsistencyException format:_state == ApxTaskDone ? @"This task has already completed" : @"This task has already been stopped"];
  if (needsResponse && !_response) [NSException raise:NSInternalInconsistencyException format:@"This task has not been sent a response"];
  return YES;
}
- (void)_apxEnd:(NSError *)error {
  _state = ApxTaskDone;
  void (^finished)(NSURLResponse *, NSData *, NSError *) = _finished;
  _finished = nil;
  NSURLResponse *response = _response;
  NSData *data = _data;
  ApxOnMain(^{ finished(error ? nil : response, data, error); });
}
- (void)didReceiveResponse:(NSURLResponse *)response { @synchronized(self) { if ([self _apxRuns:NO]) _response = [response copy]; } }
- (void)didReceiveData:(NSData *)data { @synchronized(self) { if ([self _apxRuns:YES] && data) [_data appendData:data]; } }
- (void)didFinish { @synchronized(self) { if ([self _apxRuns:YES]) [self _apxEnd:nil]; } }
- (void)didFailWithError:(NSError *)error {
  @synchronized(self) {
    if ([self _apxRuns:NO]) [self _apxEnd:error ?: [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorUnknown userInfo:nil]];
  }
}
- (BOOL)stop {
  @synchronized(self) {
    if (_state != ApxTaskRuns) return NO;
    _state = ApxTaskStopped;
    _finished = nil;
    return YES;
  }
}
- (void)abandon {
  @synchronized(self) {
    if (_state == ApxTaskRuns) _state = ApxTaskAbandoned;
    _finished = nil;
  }
}
@end
@implementation WKWebViewConfiguration {
  NSMutableDictionary<NSString *, id<WKURLSchemeHandler>> *_schemes;
}
static BOOL is_scheme(NSString *s) { return [s rangeOfString:@"^[A-Za-z][A-Za-z0-9+.-]*$" options:NSRegularExpressionSearch].length == s.length && s.length; }
- (void)setURLSchemeHandler:(id<WKURLSchemeHandler>)handler forURLScheme:(NSString *)scheme {
  if (!is_scheme(scheme)) [NSException raise:NSInvalidArgumentException format:@"'%@' is not a valid URL scheme", scheme];
  if ([WKWebView handlesURLScheme:scheme]) [NSException raise:NSInvalidArgumentException format:@"'%@' is a URL scheme that WKWebView handles natively", scheme];
  // "It is a programmer error to call this method more than once for the same scheme." UNDOCUMENTED what `nil` is for: nothing is registered.
  if (_schemes[scheme]) [NSException raise:NSInvalidArgumentException format:@"URL scheme '%@' already has a registered URL scheme handler", scheme];
  if (!_schemes) _schemes = [NSMutableDictionary dictionary];
  _schemes[scheme] = handler;
}
- (id<WKURLSchemeHandler>)urlSchemeHandlerForURLScheme:(NSString *)scheme { return scheme ? _schemes[scheme] : nil; }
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
  c->_schemes = [_schemes mutableCopy];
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
