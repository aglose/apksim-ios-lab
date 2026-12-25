#import "MediaSource.h"
#import "AVPlayer_Private.h"
#import "ResourceLoader_Private.h"

static NSError *networkError(NSInteger code, NSString *text, NSURL *url, NSError *cause) {
  NSMutableDictionary *info = [@{NSLocalizedDescriptionKey : text} mutableCopy];
  info[NSURLErrorFailingURLErrorKey] = url;
  info[NSUnderlyingErrorKey] = cause;
  return [NSError errorWithDomain:NSURLErrorDomain code:code userInfo:info];
}
NSError *ApxMediaMissing(NSURL *url) {
  return networkError(NSURLErrorFileDoesNotExist, @"The requested URL was not found on this server.", url, nil);
}
// UNDOCUMENTED: which errors a player has for a server's answers. These are what apps report of iOS.
static NSError *errorOfStatus(NSInteger status, NSURL *url) {
  if (status == 401 || status == 403)
    return networkError(NSURLErrorNoPermissionsToReadFile, @"You do not have permission to access the requested resource.", url, nil);
  if (status == 404 || status == 410) return ApxMediaMissing(url);
  return networkError(NSURLErrorBadServerResponse, @"There was a bad response from the server.", url, nil);
}

@implementation ApxMediaSource
- (instancetype)initWithURL:(NSURL *)url {
  if ((self = [super init])) _url = url;
  return self;
}
- (BOOL)open { return NO; }
- (int64_t)readAt:(int64_t)at into:(void *)to length:(size_t)n { return -1; }
- (void)cancel { _cancelled = YES; }
- (void)close {}
- (NSData *)whole {
  if (_length > INT32_MAX) return nil;
  NSMutableData *d = [NSMutableData dataWithLength:(NSUInteger)_length];
  int64_t got = [self readAt:0 into:d.mutableBytes length:d.length];
  if (got < 0) return nil;
  d.length = (NSUInteger)got;
  return d;
}
@end

// ---- A file, or what was downloaded into one ----
@interface ApxFileSource : ApxMediaSource {
 @package
  NSData *_data;
}
@end
@implementation ApxFileSource
- (BOOL)take:(NSURL *)file {
  NSError *error;
  _data = [NSData dataWithContentsOfURL:file options:NSDataReadingMappedIfSafe error:&error];
  _length = _data.length;
  if (!_data) _error = error.code == NSFileReadNoPermissionError ? errorOfStatus(403, _url) : ApxMediaMissing(_url);
  return _data != nil;
}
- (BOOL)open { return [self take:_url]; }
- (int64_t)readAt:(int64_t)at into:(void *)to length:(size_t)n {
  if (at < 0 || (NSUInteger)at >= _data.length) return 0;
  n = MIN(n, _data.length - (NSUInteger)at);
  memcpy(to, (const uint8_t *)_data.bytes + at, n);
  return n;
}
- (NSData *)whole { return _data; }
@end

// ---- Blocks of a megabyte, which are asked for as they are needed and kept for a while ----
enum { BLOCK = 1 << 20, KEPT = 16 };
@interface ApxBlockSource : ApxFileSource {  // when all of it is there at once, it is _data that is read
  NSMutableDictionary<NSNumber *, NSData *> *_blocks;
  NSMutableArray<NSNumber *> *_order;
}
- (NSData *)fetch:(int64_t)at length:(int64_t)n;  // nil: see _error. When _data is there afterwards, that counts.
@end
@implementation ApxBlockSource
- (void)keep:(NSData *)block at:(int64_t)number {
  if (!_blocks) {
    _blocks = [NSMutableDictionary dictionary];
    _order = [NSMutableArray array];
  }
  if (_order.count >= KEPT) {
    [_blocks removeObjectForKey:_order[0]];
    [_order removeObjectAtIndex:0];
  }
  _blocks[@(number)] = block;
  [_order addObject:@(number)];
}
- (NSData *)fetch:(int64_t)at length:(int64_t)n { return nil; }
- (int64_t)readAt:(int64_t)at into:(void *)to length:(size_t)n {
  int64_t done = 0;
  while (!_data && done < (int64_t)n && at >= 0 && at < _length) {
    int64_t number = at / BLOCK, inside = at % BLOCK;
    NSData *block = _blocks[@(number)];
    if (!block) {
      int64_t whole = MIN(BLOCK, _length - number * BLOCK);
      block = _cancelled ? nil : [self fetch:number * BLOCK length:whole];
      if (_data) break;  // it came as a whole
      if (!block) return -1;
      if ((int64_t)block.length < whole) return -1;
      [self keep:block at:number];
    }
    size_t part = (size_t)MIN((int64_t)n - done, (int64_t)block.length - inside);
    memcpy((uint8_t *)to + done, (const uint8_t *)block.bytes + inside, part);
    done += part;
    at += part;
  }
  if (!_data) return done;
  int64_t more = [super readAt:at into:(uint8_t *)to + done length:n - (size_t)done];
  return more < 0 ? more : done + more;
}
- (NSData *)whole {
  if (_data || _length > INT32_MAX) return _data;
  NSMutableData *d = [NSMutableData dataWithLength:(NSUInteger)_length];
  return [self readAt:0 into:d.mutableBytes length:d.length] == _length ? _data ?: d : nil;
}
@end

// ---- A server: ranges, or the whole when it does not know them ----
static const double LIVE_SECONDS = 3;
@interface ApxServerSource : ApxBlockSource <NSURLSessionDataDelegate> {
  NSURLSession *_session;
  NSDictionary *_options;
  NSCondition *_change;  // guards what follows: the answer to one request
  NSHTTPURLResponse *_answer;
  NSFileHandle *_file;
  NSURL *_place;
  NSError *_wrong;
  BOOL _over;
  int64_t _came;
}
@end
@implementation ApxServerSource
- (instancetype)initWithURL:(NSURL *)url options:(NSDictionary *)options {
  if ((self = [super initWithURL:url])) {
    _options = options;
    _change = [NSCondition new];
  }
  return self;
}
- (NSURLRequest *)request:(NSString *)range {
  NSMutableURLRequest *r = [NSMutableURLRequest requestWithURL:_url];
  NSDictionary *own = _options[@"AVURLAssetHTTPHeaderFieldsKey"];  // not in Apple's documentation, but in many apps
  if ([own isKindOfClass:NSDictionary.class])
    [own enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) { [r setValue:[value description] forHTTPHeaderField:[key description]]; }];
  NSArray *cookies = _options[AVURLAssetHTTPCookiesKey];
  if ([cookies isKindOfClass:NSArray.class] && cookies.count)
    [[NSHTTPCookie requestHeaderFieldsWithCookies:cookies] enumerateKeysAndObjectsUsingBlock:^(id key, id value, BOOL *stop) { [r setValue:value forHTTPHeaderField:key]; }];
  if (_options[AVURLAssetHTTPUserAgentKey]) [r setValue:[_options[AVURLAssetHTTPUserAgentKey] description] forHTTPHeaderField:@"User-Agent"];
  if ([_options[AVURLAssetAllowsCellularAccessKey] isEqual:@NO]) r.allowsCellularAccess = NO;
  [r setValue:range forHTTPHeaderField:@"Range"];
  return r;
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)task didReceiveResponse:(NSURLResponse *)response
    completionHandler:(void (^)(NSURLSessionResponseDisposition))go {
  [_change lock];
  _answer = [response isKindOfClass:NSHTTPURLResponse.class] ? (NSHTTPURLResponse *)response : nil;
  [_change signal];
  [_change unlock];
  go(NSURLSessionResponseAllow);
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)task didReceiveData:(NSData *)data {
  NSError *error;
  BOOL fine = [_file writeData:data error:&error];
  [_change lock];
  _came += data.length;
  if (!fine) _wrong = error;
  [_change unlock];
  if (!fine) [task cancel];
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
  [_change lock];
  if (!_wrong) _wrong = error;
  _over = YES;
  [_change signal];
  [_change unlock];
}
// The answer is in _answer and _place afterwards; NO: see _error. A sound that never ends counts as live.
- (BOOL)ask:(NSString *)range {
  @synchronized(self) {
    if (!_session && !_cancelled) {  // of its own: classes that the app has registered for its requests do not see those of players
      NSOperationQueue *queue = [NSOperationQueue new];
      queue.maxConcurrentOperationCount = 1;
      _session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.defaultSessionConfiguration delegate:self delegateQueue:queue];
    }
  }
  _answer = nil;
  _wrong = nil;
  _over = NO;
  _came = 0;
  _place = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[@"apksim-media-" stringByAppendingString:NSUUID.UUID.UUIDString]]];
  [NSData.data writeToURL:_place atomically:NO];
  _file = [NSFileHandle fileHandleForWritingAtPath:_place.path];
  NSURLSessionTask *task = [_session dataTaskWithRequest:[self request:range]];
  _requests++;
  [task resume];
  [_change lock];
  NSDate *began = nil;
  while (!_over && task) {
    BOOL endless = _answer && _answer.expectedContentLength < 0 && [_answer.MIMEType hasPrefix:@"audio/"];
    if (!endless) {
      [_change wait];
      continue;
    }
    if (!began) began = [NSDate date];
    // UNDOCUMENTED: how iOS tells a radio station from a slow file. It goes on for longer than a file would.
    if (![_change waitUntilDate:[began dateByAddingTimeInterval:LIVE_SECONDS]] && !_over) {
      _live = YES;
      break;
    }
  }
  NSError *wrong = _wrong;
  _transferred += _came;
  [_change unlock];
  if (_live) [task cancel];
  [_file closeFile];
  _status = _answer.statusCode;
  if (_answer.MIMEType) _type = _answer.MIMEType;
  if (_live) return YES;
  if (_cancelled || !task) wrong = networkError(NSURLErrorCancelled, @"cancelled", _url, nil);
  if (!wrong && _status >= 400 && _status != 416) wrong = errorOfStatus(_status, _url);
  if (wrong) _error = wrong;
  return !wrong;
}
- (void)forget {
  if (_place) [[NSFileManager defaultManager] removeItemAtURL:_place error:NULL];  // what is mapped stays
}
- (BOOL)all {
  BOOL fine = [self ask:nil] && (_live || [self take:_place]);
  [self forget];
  return fine;
}
- (BOOL)open {
  BOOL fine = [self ask:[NSString stringWithFormat:@"bytes=0-%d", BLOCK - 1]];
  if (!fine || _live) {
    [self forget];
    return fine;
  }
  if (_status == 206) {  // "bytes 0-1048575/7340032"
    NSString *range = [_answer valueForHTTPHeaderField:@"Content-Range"];
    long long from = -1, to = -1, whole = -1;
    int n = range ? sscanf(range.lowercaseString.UTF8String, "bytes %lld-%lld/%lld", &from, &to, &whole) : 0;
    NSData *block = [NSData dataWithContentsOfURL:_place];
    [self forget];
    if (n != 3 || from != 0 || whole <= 0 || (int64_t)block.length != MIN(whole, BLOCK)) return [self all];
    _length = whole;
    [self keep:block at:0];
    return YES;
  }
  if (_status == 416) {  // an empty file has no ranges
    [self forget];
    return [self all];
  }
  fine = [self take:_place];
  [self forget];
  return fine;
}
- (NSData *)fetch:(int64_t)at length:(int64_t)n {
  BOOL fine = [self ask:[NSString stringWithFormat:@"bytes=%lld-%lld", (long long)at, (long long)(at + n - 1)]];
  NSData *block = nil;
  if (fine && _status == 206) block = [NSData dataWithContentsOfURL:_place];
  else if (fine) fine = [self take:_place];  // it has changed its mind
  [self forget];
  if (fine && !_data && (int64_t)block.length != n) {
    _error = networkError(NSURLErrorCannotParseResponse, @"cannot parse response", _url, nil);
    return nil;
  }
  return block;
}
- (void)close {
  @synchronized(self) {
    [_session finishTasksAndInvalidate];  // a session holds its delegate until then
    _session = nil;
  }
}
- (void)cancel {
  @synchronized(self) {
    [super cancel];
    [_session invalidateAndCancel];
  }
}
@end

// ---- The app itself, through the delegate of AVAssetResourceLoader ----
// UNDOCUMENTED: the ranges that iOS asks for. As apps report of it, the first request wants the kind of content and two bytes.
@interface ApxLoaderSource : ApxBlockSource {
  AVAssetResourceLoader *_loader;
  AVAssetResourceLoadingRequest *_now;
  BOOL _ranges;
}
@end
@implementation ApxLoaderSource
- (instancetype)initWithURL:(NSURL *)url loader:(AVAssetResourceLoader *)loader {
  if ((self = [super initWithURL:url])) _loader = loader;
  return self;
}
- (AVAssetResourceLoadingRequest *)ask:(int64_t)at length:(int64_t)n toEnd:(BOOL)toEnd info:(BOOL)info {  // nil: see _error
  AVAssetResourceLoadingRequest *r = [[AVAssetResourceLoadingRequest alloc] _initApxWithURL:_url at:at length:n toEnd:toEnd info:info];
  @synchronized(self) {
    if (_cancelled) {
      _error = networkError(NSURLErrorCancelled, @"cancelled", _url, nil);
      return nil;
    }
    _now = r;
  }
  _requests++;
  NSError *wrong = [_loader _apxLoad:r];
  @synchronized(self) {
    _now = nil;
  }
  _transferred += r->_apxData.length;
  if (r->_apxRedirect) {
    _error = nil;
    return r;
  }
  if (wrong) _error = wrong;
  return wrong ? nil : r;
}
- (BOOL)open {
  AVAssetResourceLoadingRequest *r = [self ask:0 length:2 toEnd:NO info:YES];
  if (!r) return NO;
  if (r->_apxRedirect) return [self follow:r->_apxRedirect];
  _type = r.contentInformationRequest.contentType;
  _length = r.contentInformationRequest.contentLength;
  _ranges = r.contentInformationRequest.byteRangeAccessSupported;
  if (_ranges && _length > 0) return YES;
  r = [self ask:0 length:_length > 0 ? _length : INT32_MAX toEnd:YES info:NO];
  if (!r) return NO;
  if (r->_apxRedirect) return [self follow:r->_apxRedirect];
  _data = r->_apxData;
  _length = _data.length;
  return YES;
}
- (BOOL)follow:(NSURLRequest *)to {
  ApxMediaSource *other = ApxMediaSourceOf(to.URL, @{@"AVURLAssetHTTPHeaderFieldsKey" : to.allHTTPHeaderFields ?: @{}}, nil);
  BOOL fine = [other open];
  if (fine) _data = [other whole];
  _length = _data.length;
  _type = other->_type;
  _error = _data ? nil : other->_error ?: networkError(NSURLErrorDataLengthExceedsMaximum, @"resource exceeds maximum size", _url, nil);
  [other close];
  return _data != nil;
}
- (NSData *)fetch:(int64_t)at length:(int64_t)n {
  AVAssetResourceLoadingRequest *r = [self ask:at length:n toEnd:NO info:NO];
  if (!r) return nil;
  if (r->_apxRedirect && ![self follow:r->_apxRedirect]) return nil;
  if (!_data && (int64_t)r->_apxData.length < n) _error = networkError(NSURLErrorNetworkConnectionLost, @"The network connection was lost.", _url, nil);
  return r->_apxData;
}
- (void)cancel {
  AVAssetResourceLoadingRequest *r;
  @synchronized(self) {
    [super cancel];
    r = _now;
  }
  if (r) [_loader _apxCancel:r];
}
@end

@interface ApxNoSource : ApxMediaSource
@end
@implementation ApxNoSource
- (BOOL)open {
  apx_gap([NSString stringWithFormat:@"AVFoundation: media with the scheme '%@'", _url.scheme].UTF8String);
  _error = networkError(NSURLErrorUnsupportedURL, @"unsupported URL", _url, nil);
  return NO;
}
@end

ApxMediaSource *ApxMediaSourceOf(NSURL *url, NSDictionary *options, AVAssetResourceLoader *loader) {
  NSString *scheme = url.scheme.lowercaseString;
  if (url.isFileURL) return [[ApxFileSource alloc] initWithURL:url];
  if ([scheme isEqual:@"http"] || [scheme isEqual:@"https"]) return [[ApxServerSource alloc] initWithURL:url options:options];
  if (loader.delegate) return [[ApxLoaderSource alloc] initWithURL:url loader:loader];
  return [[ApxNoSource alloc] initWithURL:url];
}
