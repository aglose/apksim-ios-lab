// WKDownload: runner-side download over NSURLSession so the untrusted web helper never touches the app's destination files.
#import "WebEngine_Private.h"

@interface WKDownload () <NSURLSessionDataDelegate>
@end

@implementation WKDownload {
  NSURLSession *_session;
  NSURLSessionDataTask *_task;
  NSURL *_destination;
  NSFileHandle *_file;
  BOOL _ended, _cancelled;
  void (^_cancelDone)(NSData *);
}
- (instancetype)_initApxWithRequest:(NSURLRequest *)request webView:(WKWebView *)webView frame:(WKFrameInfo *)frame {
  if ((self = [super init])) {
    _originalRequest = [request copy];
    _webView = webView;
    _originatingFrame = frame ?: [webView _apxWebFrame];
    _progress = [NSProgress progressWithTotalUnitCount:-1];
  }
  return self;
}
- (void)_apxStart {
  if (_ended || _cancelled || _task) return;
  NSURL *url = _originalRequest.URL;
  NSString *scheme = url.scheme.lowercaseString;
  if (!url || (![scheme isEqual:@"http"] && ![scheme isEqual:@"https"])) {
    NSError *err = [NSError errorWithDomain:NSURLErrorDomain code:NSURLErrorUnsupportedURL
                                   userInfo:@{NSLocalizedDescriptionKey : @"Unsupported download URL scheme"}];
    ApxOnMain(^{ [self _apxFinish:err]; });
    return;
  }
  NSURLSessionConfiguration *cfg = [NSURLSessionConfiguration ephemeralSessionConfiguration];
  _session = [NSURLSession sessionWithConfiguration:cfg delegate:self delegateQueue:nil];
  _task = [_session dataTaskWithRequest:_originalRequest];
  [_task resume];
}
- (void)cancel:(void (^)(NSData *))completionHandler {
  void (^cb)(NSData *) = [completionHandler copy];
  ApxOnMain(^{
    if (self->_ended) {
      if (cb) cb(nil);
      return;
    }
    self->_cancelled = YES;
    self->_cancelDone = cb;
    [self->_task cancel];
  });
}
- (void)_apxCloseFile {
  @synchronized(self) {
    [_file closeFile];
    _file = nil;
  }
}
- (void)_apxFinish:(NSError *)error {
  if (_ended) return;
  _ended = YES;
  [self _apxCloseFile];
  [_session finishTasksAndInvalidate];
  _session = nil;
  _task = nil;
  void (^cancelDone)(NSData *) = _cancelDone;
  _cancelDone = nil;
  if (_cancelled) {
    if (cancelDone) cancelDone(nil);
    return;
  }
  id<WKDownloadDelegate> d = _delegate;
  if (error) {
    if ([d respondsToSelector:@selector(download:didFailWithError:resumeData:)]) [d download:self didFailWithError:error resumeData:nil];
  } else {
    if ([d respondsToSelector:@selector(downloadDidFinish:)]) [d downloadDidFinish:self];
  }
}

- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    willPerformHTTPRedirection:(NSHTTPURLResponse *)response newRequest:(NSURLRequest *)request
             completionHandler:(void (^)(NSURLRequest *))completionHandler {
  ApxOnMain(^{
    id<WKDownloadDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(download:willPerformHTTPRedirection:newRequest:decisionHandler:)]) {
      [d download:self willPerformHTTPRedirection:response newRequest:request decisionHandler:^(WKDownloadRedirectPolicy policy) {
        completionHandler(policy == WKDownloadRedirectPolicyAllow ? request : nil);
      }];
    } else {
      completionHandler(request);
    }
  });
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task
    didReceiveChallenge:(NSURLAuthenticationChallenge *)challenge
      completionHandler:(void (^)(NSURLSessionAuthChallengeDisposition, NSURLCredential *))completionHandler {
  ApxOnMain(^{
    id<WKDownloadDelegate> d = self.delegate;
    if ([d respondsToSelector:@selector(download:didReceiveAuthenticationChallenge:completionHandler:)]) {
      [d download:self didReceiveAuthenticationChallenge:challenge completionHandler:completionHandler];
    } else {
      completionHandler(NSURLSessionAuthChallengePerformDefaultHandling, nil);
    }
  });
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask
    didReceiveResponse:(NSURLResponse *)response
     completionHandler:(void (^)(NSURLSessionResponseDisposition))completionHandler {
  NSString *suggested = response.suggestedFilename;
  if (!suggested.length) suggested = response.URL.lastPathComponent.length ? response.URL.lastPathComponent : @"download";
  if (response.expectedContentLength > 0) _progress.totalUnitCount = response.expectedContentLength;
  ApxOnMain(^{
    id<WKDownloadDelegate> d = self.delegate;
    if (!d) {
      completionHandler(NSURLSessionResponseCancel);
      return;
    }
    __block BOOL answered = NO;
    [d download:self decideDestinationUsingResponse:response suggestedFilename:suggested completionHandler:^(NSURL *dest) {
      if (answered) return;
      answered = YES;
      if (!dest || !dest.isFileURL) {
        completionHandler(NSURLSessionResponseCancel);
        return;
      }
      NSError *e = nil;
      NSFileManager *fm = NSFileManager.defaultManager;
      [fm createDirectoryAtURL:dest.URLByDeletingLastPathComponent withIntermediateDirectories:YES attributes:nil error:nil];
      if ([fm fileExistsAtPath:dest.path]) [fm removeItemAtURL:dest error:nil];
      if (![fm createFileAtPath:dest.path contents:nil attributes:nil]) {
        completionHandler(NSURLSessionResponseCancel);
        return;
      }
      BOOL ok = NO;
      @synchronized(self) {
        self->_destination = [dest copy];
        self->_file = [NSFileHandle fileHandleForWritingToURL:dest error:&e];
        ok = self->_file != nil;
      }
      completionHandler(ok ? NSURLSessionResponseAllow : NSURLSessionResponseCancel);
    }];
  });
}
- (void)URLSession:(NSURLSession *)session dataTask:(NSURLSessionDataTask *)dataTask didReceiveData:(NSData *)data {
  if (!data.length) return;
  @synchronized(self) {
    if (_file) {
      [_file writeData:data];
      _progress.completedUnitCount += (int64_t)data.length;
    }
  }
}
- (void)URLSession:(NSURLSession *)session task:(NSURLSessionTask *)task didCompleteWithError:(NSError *)error {
  ApxOnMain(^{ [self _apxFinish:error]; });
}
@end
