#import "MediaSource.h"
#import "ApxSystem_Private.h"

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

// ---- A server ----
@interface ApxServerSource : ApxFileSource {
  NSURLSession *_session;
}
@end
@implementation ApxServerSource
- (BOOL)open {
  // A session of its own: classes that the app has registered for its requests do not see those of players.
  @synchronized(self) {
    if (!_cancelled) _session = [NSURLSession sessionWithConfiguration:NSURLSessionConfiguration.defaultSessionConfiguration];
  }
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  NSURL *kept = [NSURL fileURLWithPath:[NSTemporaryDirectory() stringByAppendingPathComponent:[@"apksim-media-" stringByAppendingString:NSUUID.UUID.UUIDString]]];
  __block NSError *error;
  __block NSURLResponse *response;
  [[_session downloadTaskWithRequest:[NSURLRequest requestWithURL:_url] completionHandler:^(NSURL *file, NSURLResponse *r, NSError *e) {
    response = r;
    if (e || ![[NSFileManager defaultManager] moveItemAtURL:file toURL:kept error:&e]) error = e;
    dispatch_semaphore_signal(done);
  }] resume];
  if (_session) dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
  [_session finishTasksAndInvalidate];
  NSInteger status = [response isKindOfClass:NSHTTPURLResponse.class] ? ((NSHTTPURLResponse *)response).statusCode : 200;
  _type = response.MIMEType;
  if (error || !response) _error = error ?: networkError(NSURLErrorCancelled, @"cancelled", _url, nil);
  else if (status >= 400) _error = errorOfStatus(status, _url);
  BOOL fine = !_error && [self take:kept];
  [[NSFileManager defaultManager] removeItemAtURL:kept error:NULL];  // what is mapped stays
  return fine;
}
- (void)cancel {
  @synchronized(self) {
    [super cancel];
    [_session invalidateAndCancel];
  }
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

ApxMediaSource *ApxMediaSourceOf(NSURL *url, NSDictionary *options) {
  NSString *scheme = url.scheme.lowercaseString;
  Class kind = url.isFileURL ? ApxFileSource.class
               : [scheme isEqual:@"http"] || [scheme isEqual:@"https"] ? ApxServerSource.class : ApxNoSource.class;
  return [[kind alloc] initWithURL:url];
}
