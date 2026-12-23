// The cache is in memory only: a run starts without one, as a test expects. Both capacities together limit it.
#import "URLLoading_Private.h"

@implementation NSCachedURLResponse {
  NSURLResponse *_response;
  NSData *_data;
  NSDictionary *_userInfo;
  NSURLCacheStoragePolicy _policy;
}
+ (BOOL)supportsSecureCoding { return YES; }
- (instancetype)initWithResponse:(NSURLResponse *)r data:(NSData *)d userInfo:(NSDictionary *)u storagePolicy:(NSURLCacheStoragePolicy)p {
  if ((self = [super init])) {
    _response = [r copy];
    _data = [d copy];
    _userInfo = [u copy];
    _policy = p;
  }
  return self;
}
- (instancetype)initWithResponse:(NSURLResponse *)r data:(NSData *)d {
  return [self initWithResponse:r data:d userInfo:nil storagePolicy:NSURLCacheStorageAllowed];
}
- (NSURLResponse *)response { return _response; }
- (NSData *)data { return _data; }
- (NSDictionary *)userInfo { return _userInfo; }
- (NSURLCacheStoragePolicy)storagePolicy { return _policy; }
- (id)copyWithZone:(NSZone *)zone { return self; }
- (void)encodeWithCoder:(NSCoder *)c {
  [c encodeObject:_response forKey:@"response"];
  [c encodeObject:_data forKey:@"data"];
  [c encodeInteger:_policy forKey:@"storagePolicy"];
}
- (instancetype)initWithCoder:(NSCoder *)c {
  return [self initWithResponse:[c decodeObjectOfClass:[NSURLResponse class] forKey:@"response"]
                           data:[c decodeObjectOfClass:[NSData class] forKey:@"data"] userInfo:nil
                  storagePolicy:[c decodeIntegerForKey:@"storagePolicy"]];
}
@end

@interface __APXCacheEntry : NSObject {
 @public
  NSCachedURLResponse *_cached;
  NSURLRequest *_request;
  double _date;
  NSUInteger _size, _used;
}
@end
@implementation __APXCacheEntry
@end

@implementation NSURLCache {
  NSMutableDictionary<NSString *, __APXCacheEntry *> *_entries;
  NSUInteger _memory, _disk, _size, _clock;
}
static NSURLCache *shared;
+ (NSURLCache *)sharedURLCache {
  @synchronized(self) {
    if (!shared) shared = [[NSURLCache alloc] initWithMemoryCapacity:512000 diskCapacity:10000000 diskPath:nil];
    return shared;
  }
}
+ (void)setSharedURLCache:(NSURLCache *)c { @synchronized(self) { shared = c; } }
- (instancetype)initWithMemoryCapacity:(NSUInteger)m diskCapacity:(NSUInteger)d diskPath:(NSString *)path {
  if ((self = [super init])) {
    _entries = [NSMutableDictionary dictionary];
    _memory = m;
    _disk = d;
  }
  return self;
}
- (instancetype)initWithMemoryCapacity:(NSUInteger)m diskCapacity:(NSUInteger)d directoryURL:(NSURL *)url {
  return [self initWithMemoryCapacity:m diskCapacity:d diskPath:url.path];
}
- (instancetype)init { return [self initWithMemoryCapacity:512000 diskCapacity:10000000 diskPath:nil]; }

static NSString *keyOf(NSURLRequest *r) {
  if ([r.HTTPMethod caseInsensitiveCompare:@"GET"] != NSOrderedSame) return nil;
  return [r.URL.absoluteString componentsSeparatedByString:@"#"].firstObject;
}
// Two requests that differ in a header the response varies with do not share it.
static BOOL variesTo(__APXCacheEntry *e, NSURLRequest *r) {
  NSHTTPURLResponse *h = (NSHTTPURLResponse *)e->_cached.response;
  if (![h isKindOfClass:[NSHTTPURLResponse class]]) return NO;
  for (NSString *part in [h.allHeaderFields[@"Vary"] componentsSeparatedByString:@","]) {
    NSString *name = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    if ([name isEqualToString:@"*"]) return YES;
    NSString *a = [e->_request valueForHTTPHeaderField:name], *b = [r valueForHTTPHeaderField:name];
    if (a != b && ![a isEqualToString:b]) return YES;
  }
  return NO;
}
- (void)_apxTrim {  // under the lock: the least recently used go first
  while (_size > _memory + _disk) {
    NSString *oldest = nil;
    for (NSString *k in _entries) if (!oldest || _entries[k]->_used < _entries[oldest]->_used) oldest = k;
    if (!oldest) break;
    _size -= _entries[oldest]->_size;
    [_entries removeObjectForKey:oldest];
  }
}
- (NSCachedURLResponse *)cachedResponseForRequest:(NSURLRequest *)request {
  NSString *k = keyOf(request);
  if (!k) return nil;
  @synchronized(self) {
    __APXCacheEntry *e = _entries[k];
    if (!e || variesTo(e, request)) return nil;
    e->_used = ++_clock;
    return e->_cached;
  }
}
- (void)storeCachedResponse:(NSCachedURLResponse *)c forRequest:(NSURLRequest *)request {
  NSString *k = keyOf(request);
  if (!k || !c || c.storagePolicy == NSURLCacheStorageNotAllowed) return;
  __APXCacheEntry *e = [__APXCacheEntry new];
  e->_cached = c;
  e->_request = [request copy];
  e->_date = NSDate.timeIntervalSinceReferenceDate;
  e->_size = c.data.length + 512;
  @synchronized(self) {
    if (e->_size > MAX(_memory, _disk)) return;
    _size += e->_size - (_entries[k] ? _entries[k]->_size : 0);
    e->_used = ++_clock;
    _entries[k] = e;
    [self _apxTrim];
  }
}
- (void)removeCachedResponseForRequest:(NSURLRequest *)request {
  NSString *k = keyOf(request);
  if (!k) return;
  @synchronized(self) {
    if (_entries[k]) _size -= _entries[k]->_size;
    [_entries removeObjectForKey:k];
  }
}
- (void)removeAllCachedResponses {
  @synchronized(self) {
    [_entries removeAllObjects];
    _size = 0;
  }
}
- (void)removeCachedResponsesSinceDate:(NSDate *)date {
  @synchronized(self) {
    for (NSString *k in _entries.allKeys) {
      if (_entries[k]->_date < date.timeIntervalSinceReferenceDate) continue;
      _size -= _entries[k]->_size;
      [_entries removeObjectForKey:k];
    }
  }
}
- (NSUInteger)memoryCapacity { return _memory; }
- (void)setMemoryCapacity:(NSUInteger)n { @synchronized(self) { _memory = n; [self _apxTrim]; } }
- (NSUInteger)diskCapacity { return _disk; }
- (void)setDiskCapacity:(NSUInteger)n { @synchronized(self) { _disk = n; [self _apxTrim]; } }
- (NSUInteger)currentMemoryUsage { @synchronized(self) { return _size; } }
- (NSUInteger)currentDiskUsage { return 0; }
- (void)storeCachedResponse:(NSCachedURLResponse *)c forDataTask:(NSURLSessionDataTask *)t { [self storeCachedResponse:c forRequest:t.currentRequest]; }
- (void)getCachedResponseForDataTask:(NSURLSessionDataTask *)t completionHandler:(void (^)(NSCachedURLResponse *))handler {
  handler([self cachedResponseForRequest:t.currentRequest]);
}
- (void)removeCachedResponseForDataTask:(NSURLSessionDataTask *)t { [self removeCachedResponseForRequest:t.currentRequest]; }
@end

// ---- RFC 9111, for a private cache ----
static BOOL directive(NSString *header, NSString *name, NSString **value) {
  for (NSString *part in [header componentsSeparatedByString:@","]) {
    NSString *d = [part stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet].lowercaseString;
    if ([d isEqualToString:name]) return YES;
    if ([d hasPrefix:[name stringByAppendingString:@"="]]) {
      if (value) *value = [[d substringFromIndex:name.length + 1] stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"\""]];
      return YES;
    }
  }
  return NO;
}
APXFreshness APXCacheFreshness(NSCachedURLResponse *cached, NSURLRequest *request) {
  NSHTTPURLResponse *r = (NSHTTPURLResponse *)cached.response;
  if (![r isKindOfClass:[NSHTTPURLResponse class]]) return APXFresh;
  NSString *control = r.allHeaderFields[@"Cache-Control"], *asked = [request valueForHTTPHeaderField:@"Cache-Control"], *v = nil;
  if (directive(control, @"no-cache", NULL) || directive(asked, @"no-cache", NULL)) return APXStale;
  NSDate *date = APXHTTPDate(r.allHeaderFields[@"Date"] ?: @"");
  if (!date) return APXStale;
  double age = MAX(0, -date.timeIntervalSinceNow) + [r.allHeaderFields[@"Age"] doubleValue], lifetime = 0;
  NSDate *changed = APXHTTPDate(r.allHeaderFields[@"Last-Modified"] ?: @"");
  if (directive(control, @"max-age", &v) && v) lifetime = v.doubleValue;
  else if (r.allHeaderFields[@"Expires"]) lifetime = [APXHTTPDate(r.allHeaderFields[@"Expires"]) timeIntervalSinceDate:date];
  else if (changed) lifetime = [date timeIntervalSinceDate:changed] / 10;
  v = nil;
  if (directive(asked, @"max-age", &v) && v) lifetime = MIN(lifetime, v.doubleValue);
  return age < lifetime ? APXFresh : APXStale;
}
BOOL APXMayCache(NSURLRequest *request, NSHTTPURLResponse *r) {
  if ([request.HTTPMethod caseInsensitiveCompare:@"GET"] || [request valueForHTTPHeaderField:@"Range"]) return NO;
  if (r.statusCode != 200 && r.statusCode != 203 && r.statusCode != 300 && r.statusCode != 301 && r.statusCode != 410) return NO;
  NSString *control = r.allHeaderFields[@"Cache-Control"];
  if (directive(control, @"no-store", NULL) || directive([request valueForHTTPHeaderField:@"Cache-Control"], @"no-store", NULL)) return NO;
  // Without a lifetime or a validator it could never be used again.
  return directive(control, @"max-age", NULL) || r.allHeaderFields[@"Expires"] || r.allHeaderFields[@"ETag"] || r.allHeaderFields[@"Last-Modified"];
}
