#ifndef APX_URLSESSION_PRIVATE_H
#define APX_URLSESSION_PRIVATE_H
#import "URLLoading_Private.h"

@interface NSURLSession ()
- (BOOL)_isShared;
- (Class)_protocolClassForTask:(NSURLSessionTask *)task;
// Runs the task on a thread of its own once its host has a connection free.
- (void)_start:(NSURLSessionTask *)task;
- (void)_connectionFreed:(NSURLSessionTask *)task;
- (void)_taskFinished:(NSURLSessionTask *)task;
- (void)_adopt:(NSURLSessionTask *)task;  // gives it the next identifier
- (void)_enqueue:(dispatch_block_t)block;  // on the delegate queue
- (NSURLSessionConfiguration *)_config;    // the session's own, not a copy
// The Authorization header that a protection space on this origin accepted before.
- (int64_t)_connections;
- (NSURLCredential *)_credentialForOrigin:(NSString *)origin;
- (void)_setCredential:(NSURLCredential *)credential forOrigin:(NSString *)origin;
@end

enum { APXTaskData, APXTaskUpload, APXTaskDownload };

@interface NSURLSessionTask () {
 @package
  NSUInteger _identifier;
  NSString *_hostKey;  // while it holds a connection or waits for one
}
- (instancetype)_initWithSession:(NSURLSession *)session request:(NSURLRequest *)request handler:(id)handler;
- (void)_setUploadData:(NSData *)data file:(NSURL *)file streamed:(BOOL)streamed;
- (void)_setResume:(NSDictionary *)info;
- (void)_run;  // on a worker thread
@end

@interface NSURLSessionTaskTransactionMetrics () {
 @package
  NSURLRequest *_request;
  NSURLResponse *_response;
  NSDate *_start, *_firstByte, *_end;
  BOOL _fromCache;
  int64_t _sent, _received;
}
@end
@interface NSURLSessionTaskMetrics () {
 @package
  NSMutableArray<NSURLSessionTaskTransactionMetrics *> *_all;
  NSDate *_created;
}
@end
#endif
