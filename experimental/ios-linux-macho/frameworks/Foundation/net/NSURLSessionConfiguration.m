#import "URLSession_Private.h"

@implementation NSURLSessionConfiguration {
  NSString *_identifier;
}
- (instancetype)_initApx {
  if ((self = [super init])) {
    _timeoutIntervalForRequest = 60;
    _timeoutIntervalForResource = 604800;
    _allowsCellularAccess = _allowsExpensiveNetworkAccess = _allowsConstrainedNetworkAccess = _HTTPShouldSetCookies = YES;
    _HTTPCookieAcceptPolicy = NSHTTPCookieAcceptPolicyOnlyFromMainDocumentDomain;
    _HTTPMaximumConnectionsPerHost = 6;
    _HTTPCookieStorage = NSHTTPCookieStorage.sharedHTTPCookieStorage;
    _URLCredentialStorage = NSURLCredentialStorage.sharedCredentialStorage;
    _URLCache = NSURLCache.sharedURLCache;
    _protocolClasses = APXBuiltinProtocols();
  }
  return self;
}
- (instancetype)init { return [self _initApx]; }
+ (NSURLSessionConfiguration *)defaultSessionConfiguration { return [[self alloc] _initApx]; }
+ (NSURLSessionConfiguration *)ephemeralSessionConfiguration {
  NSURLSessionConfiguration *c = [[self alloc] _initApx];
  c.HTTPCookieStorage = [[NSHTTPCookieStorage alloc] _initApxInMemory];
  c.URLCredentialStorage = [[NSURLCredentialStorage alloc] _initApxInMemory];
  c.URLCache = [[NSURLCache alloc] initWithMemoryCapacity:512000 diskCapacity:0 diskPath:nil];
  return c;
}
// An ordinary session: what it loads ends with the process.
+ (NSURLSessionConfiguration *)backgroundSessionConfigurationWithIdentifier:(NSString *)identifier {
  NSURLSessionConfiguration *c = [[self alloc] _initApx];
  c->_identifier = [identifier copy];
  c.URLCache = nil;
  c.sessionSendsLaunchEvents = YES;
  c.waitsForConnectivity = YES;
  return c;
}
- (NSString *)identifier { return _identifier; }
- (id)copyWithZone:(NSZone *)zone {
  NSURLSessionConfiguration *c = [[[self class] alloc] _initApx];
  c->_identifier = _identifier;
  c->_requestCachePolicy = _requestCachePolicy;
  c->_timeoutIntervalForRequest = _timeoutIntervalForRequest;
  c->_timeoutIntervalForResource = _timeoutIntervalForResource;
  c->_networkServiceType = _networkServiceType;
  c->_allowsCellularAccess = _allowsCellularAccess;
  c->_allowsExpensiveNetworkAccess = _allowsExpensiveNetworkAccess;
  c->_allowsConstrainedNetworkAccess = _allowsConstrainedNetworkAccess;
  c->_waitsForConnectivity = _waitsForConnectivity;
  c->_discretionary = _discretionary;
  c->_sharedContainerIdentifier = _sharedContainerIdentifier;
  c->_sessionSendsLaunchEvents = _sessionSendsLaunchEvents;
  c->_connectionProxyDictionary = _connectionProxyDictionary;
  c->_HTTPShouldUsePipelining = _HTTPShouldUsePipelining;
  c->_HTTPShouldSetCookies = _HTTPShouldSetCookies;
  c->_HTTPCookieAcceptPolicy = _HTTPCookieAcceptPolicy;
  c->_HTTPAdditionalHeaders = _HTTPAdditionalHeaders;
  c->_HTTPMaximumConnectionsPerHost = _HTTPMaximumConnectionsPerHost;
  c->_HTTPCookieStorage = _HTTPCookieStorage;
  c->_URLCredentialStorage = _URLCredentialStorage;
  c->_URLCache = _URLCache;
  c->_protocolClasses = _protocolClasses;
  c->_shouldUseExtendedBackgroundIdleMode = _shouldUseExtendedBackgroundIdleMode;
  return c;
}
@end
