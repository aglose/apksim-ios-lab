#import <AuthenticationServices/AuthenticationServices.h>
#import "ApxSystem_Private.h"

NSErrorDomain const ASWebAuthenticationSessionErrorDomain = @"com.apple.AuthenticationServices.WebAuthenticationSession";
NSErrorDomain const ASAuthorizationErrorDomain = @"com.apple.AuthenticationServices.AuthorizationError";

@implementation ASWebAuthenticationSessionCallback {
  NSString *_scheme, *_host, *_path;
}
+ (instancetype)callbackWithCustomScheme:(NSString *)scheme {
  ASWebAuthenticationSessionCallback *callback = [self new];
  callback->_scheme = [scheme copy];
  return callback;
}
+ (instancetype)callbackWithHTTPSHost:(NSString *)host path:(NSString *)path {
  ASWebAuthenticationSessionCallback *callback = [self callbackWithCustomScheme:@"https"];
  callback->_host = [host copy];
  callback->_path = [path copy];
  return callback;
}
@end

@implementation ASWebAuthenticationSession {
  ASWebAuthenticationSessionCompletionHandler _completion;
}
- (instancetype)initWithURL:(NSURL *)url callbackURLScheme:(NSString *)scheme completionHandler:(ASWebAuthenticationSessionCompletionHandler)handler {
  if ((self = [super init])) _completion = [handler copy];
  return self;
}
- (instancetype)initWithURL:(NSURL *)url callback:(ASWebAuthenticationSessionCallback *)callback completionHandler:(ASWebAuthenticationSessionCompletionHandler)handler {
  return [self initWithURL:url callbackURLScheme:nil completionHandler:handler];
}
- (BOOL)canStart { return NO; }
- (BOOL)start {
  apx_gap("AuthenticationServices: no browser session");
  [self cancel];
  return NO;
}
- (void)cancel {
  ASWebAuthenticationSessionCompletionHandler handler;
  @synchronized (self) { handler = _completion; _completion = nil; }
  if (handler) ApxOnMain(^{ handler(nil, [NSError errorWithDomain:ASWebAuthenticationSessionErrorDomain
                                                            code:ASWebAuthenticationSessionErrorCodeCanceledLogin userInfo:nil]); });
}
@end

@implementation ASPasswordCredential
- (instancetype)initWithUser:(NSString *)user password:(NSString *)password {
  if ((self = [super init])) { _user = [user copy]; _password = [password copy]; }
  return self;
}
+ (instancetype)credentialWithUser:(NSString *)user password:(NSString *)password {
  return [[self alloc] initWithUser:user password:password];
}
@end
@implementation ASAuthorizationRequest @end
@implementation ASAuthorizationPasswordRequest @end
@implementation ASAuthorizationPasswordProvider
- (ASAuthorizationPasswordRequest *)createRequest { return [ASAuthorizationPasswordRequest new]; }
@end
@implementation ASAuthorizationController {
  NSUInteger _generation;
}
- (instancetype)initWithAuthorizationRequests:(NSArray *)requests {
  if ((self = [super init])) _authorizationRequests = [requests copy];
  return self;
}
- (void)performRequests { [self performRequestsWithOptions:0]; }
- (void)performRequestsWithOptions:(NSUInteger)options {
  apx_gap("AuthenticationServices: no credential providers");
  NSUInteger current;
  @synchronized (self) { current = ++_generation; }
  ApxOnMain(^{
    @synchronized (self) { if (current != _generation) return; }
    id<ASAuthorizationControllerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(authorizationController:didCompleteWithError:)])
      [delegate authorizationController:self didCompleteWithError:[NSError errorWithDomain:ASAuthorizationErrorDomain
                                                                                      code:ASAuthorizationErrorNotHandled userInfo:nil]];
  });
}
- (void)cancel { @synchronized (self) { ++_generation; } }
@end
