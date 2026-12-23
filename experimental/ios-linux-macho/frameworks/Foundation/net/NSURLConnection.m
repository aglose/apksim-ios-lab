// The old interface, on NSURLSession.
#import "URLSession_Private.h"

@interface NSURLConnection () <NSURLSessionDataDelegate>
@end

@implementation NSURLConnection {
  NSURLRequest *_original;
  NSURLSession *_session;
  NSURLSessionDataTask *_task;
  id _delegate;  // until the connection ends
  NSOperationQueue *_queue;
  NSRunLoop *_loop;
  NSMutableArray<NSRunLoopMode> *_modes;
  BOOL _cancelled;
}
+ (NSURLSessionConfiguration *)configuration {
  NSURLSessionConfiguration *c = NSURLSessionConfiguration.defaultSessionConfiguration;
  c.protocolClasses = [APXRegisteredProtocols() arrayByAddingObjectsFromArray:c.protocolClasses];
  return c;
}
+ (NSURLSession *)_apxCommon {
  static NSURLSession *session;
  static dispatch_once_t once;
  dispatch_once(&once, ^{
    NSOperationQueue *q = [[NSOperationQueue alloc] init];
    q.name = @"NSURLConnection";
    session = [NSURLSession sessionWithConfiguration:self.configuration delegate:nil delegateQueue:q];
  });
  // The registered protocols are those of the moment.
  [session _apxConfig].protocolClasses = self.configuration.protocolClasses;
  return session;
}
- (instancetype)initWithRequest:(NSURLRequest *)request delegate:(id)delegate startImmediately:(BOOL)start {
  if ((self = [super init])) {
    _original = [request copy];
    _delegate = delegate;
    _loop = NSRunLoop.currentRunLoop;
    _modes = [NSMutableArray arrayWithObject:NSDefaultRunLoopMode];
    NSOperationQueue *q = [[NSOperationQueue alloc] init];
    q.maxConcurrentOperationCount = 1;
    _session = [NSURLSession sessionWithConfiguration:[NSURLConnection configuration] delegate:self delegateQueue:q];
    _task = [_session dataTaskWithRequest:request];
    if (start) [self start];
  }
  return self;
}
- (instancetype)initWithRequest:(NSURLRequest *)request delegate:(id)delegate {
  return [self initWithRequest:request delegate:delegate startImmediately:YES];
}
+ (NSURLConnection *)connectionWithRequest:(NSURLRequest *)request delegate:(id)delegate {
  return [[self alloc] initWithRequest:request delegate:delegate];
}
- (NSURLRequest *)originalRequest { return _original; }
- (NSURLRequest *)currentRequest { return _task.currentRequest; }
- (void)start { [_task resume]; }
- (void)cancel {
  _cancelled = YES;
  [_session invalidateAndCancel];
}
- (void)scheduleInRunLoop:(NSRunLoop *)loop forMode:(NSRunLoopMode)mode {
  if (loop != _loop) [_modes removeAllObjects];
  _loop = loop;
  if (![_modes containsObject:mode]) [_modes addObject:mode];
}
- (void)setDelegateQueue:(NSOperationQueue *)queue { _queue = queue; }
+ (BOOL)canHandleRequest:(NSURLRequest *)request {
  for (Class c in [APXRegisteredProtocols() arrayByAddingObjectsFromArray:APXBuiltinProtocols()]) if ([c canInitWithRequest:request]) return YES;
  return NO;
}
- (void)_apxTell:(void (^)(id delegate))block {
  dispatch_block_t b = ^{
    if (!self->_cancelled && self->_delegate) block(self->_delegate);
  };
  if (_queue) [_queue addOperationWithBlock:b];
  else [_loop performInModes:_modes block:b];
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveResponse:(NSURLResponse *)r
    completionHandler:(void (^)(NSURLSessionResponseDisposition))done {
  [self _apxTell:^(id d) { if ([d respondsToSelector:@selector(connection:didReceiveResponse:)]) [d connection:self didReceiveResponse:r]; }];
  done(NSURLSessionResponseAllow);
}
- (void)URLSession:(NSURLSession *)s dataTask:(NSURLSessionDataTask *)t didReceiveData:(NSData *)data {
  [self _apxTell:^(id d) { if ([d respondsToSelector:@selector(connection:didReceiveData:)]) [d connection:self didReceiveData:data]; }];
}
- (void)URLSession:(NSURLSession *)s task:(NSURLSessionTask *)t didCompleteWithError:(NSError *)error {
  [self _apxTell:^(id d) {
    self->_delegate = nil;
    if (error && [d respondsToSelector:@selector(connection:didFailWithError:)]) [d connection:self didFailWithError:error];
    if (!error && [d respondsToSelector:@selector(connectionDidFinishLoading:)]) [d connectionDidFinishLoading:self];
  }];
  [_session finishTasksAndInvalidate];
}

+ (NSData *)sendSynchronousRequest:(NSURLRequest *)request returningResponse:(NSURLResponse **)response error:(NSError **)error {
  __block NSData *data = nil;
  __block NSURLResponse *r = nil;
  __block NSError *e = nil;
  dispatch_semaphore_t done = dispatch_semaphore_create(0);
  [[self._apxCommon dataTaskWithRequest:request completionHandler:^(NSData *d, NSURLResponse *answer, NSError *failed) {
    data = d;
    r = answer;
    e = failed;
    dispatch_semaphore_signal(done);
  }] resume];
  dispatch_semaphore_wait(done, DISPATCH_TIME_FOREVER);
  if (response) *response = r;
  if (e) APXSetError(error, e);
  return e ? nil : data;
}
+ (void)sendAsynchronousRequest:(NSURLRequest *)request queue:(NSOperationQueue *)queue
              completionHandler:(void (^)(NSURLResponse *, NSData *, NSError *))handler {
  [[self._apxCommon dataTaskWithRequest:request completionHandler:^(NSData *d, NSURLResponse *r, NSError *e) {
    [queue addOperationWithBlock:^{ handler(r, d, e); }];
  }] resume];
}
@end
