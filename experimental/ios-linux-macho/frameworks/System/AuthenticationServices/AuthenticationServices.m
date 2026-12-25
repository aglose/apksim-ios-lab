#import <AuthenticationServices/AuthenticationServices.h>
#import "ApxSystem_Private.h"
#import "Passkeys_Private.h"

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
ASAuthorizationScope const ASAuthorizationScopeFullName = @"full_name", ASAuthorizationScopeEmail = @"email";
ASAuthorizationOpenIDOperation const ASAuthorizationOperationImplicit = @"implicit", ASAuthorizationOperationLogin = @"login",
                                     ASAuthorizationOperationRefresh = @"refresh", ASAuthorizationOperationLogout = @"logout";
NSNotificationName const ASAuthorizationAppleIDProviderCredentialRevokedNotification = @"ASAuthorizationAppleIDCredentialRevokedNotification";
@implementation ASAuthorization
- (instancetype)_initApx:(id)provider credential:(id)credential {
  if ((self = [super init])) _provider = provider, _credential = credential;
  return self;
}
@end
@implementation ASAuthorizationOpenIDRequest
- (instancetype)init {
  if ((self = [super init])) _requestedOperation = ASAuthorizationOperationImplicit;
  return self;
}
@end
@implementation ASAuthorizationAppleIDRequest
@end
@implementation ASAuthorizationAppleIDCredential
@end
@implementation ASAuthorizationAppleIDProvider
- (ASAuthorizationAppleIDRequest *)createRequest { return [ASAuthorizationAppleIDRequest new]; }
- (void)getCredentialStateForUserID:(NSString *)userID completion:(void (^)(ASAuthorizationAppleIDProviderCredentialState, NSError *))completion {
  completion = [completion copy];
  dispatch_async(dispatch_get_global_queue(QOS_CLASS_DEFAULT, 0), ^{
    completion(ASAuthorizationAppleIDProviderCredentialNotFound, nil);  // nobody is signed in on this device
  });
}
@end
@implementation ASAuthorizationAppleIDButton {
  UILabel *_label;
}
+ (instancetype)buttonWithType:(ASAuthorizationAppleIDButtonType)type style:(ASAuthorizationAppleIDButtonStyle)style {
  return [[self alloc] initWithAuthorizationButtonType:type authorizationButtonStyle:style];
}
- (instancetype)initWithFrame:(CGRect)frame {
  return [self initWithAuthorizationButtonType:ASAuthorizationAppleIDButtonTypeDefault authorizationButtonStyle:ASAuthorizationAppleIDButtonStyleBlack];
}
- (instancetype)initWithAuthorizationButtonType:(ASAuthorizationAppleIDButtonType)type authorizationButtonStyle:(ASAuthorizationAppleIDButtonStyle)style {
  if (!(self = [super initWithFrame:CGRectMake(0, 0, 140, 30)])) return nil;
  BOOL black = style == ASAuthorizationAppleIDButtonStyleBlack;
  self.backgroundColor = black ? UIColor.blackColor : UIColor.whiteColor;
  self.clipsToBounds = YES;
  self.cornerRadius = 6;
  if (style == ASAuthorizationAppleIDButtonStyleWhiteOutline) {
    self.layer.borderWidth = 1;
    self.layer.borderColor = UIColor.blackColor.CGColor;
  }
  _label = [UILabel new];
  _label.text = type == ASAuthorizationAppleIDButtonTypeContinue ? @"Continue with Apple" :
                type == ASAuthorizationAppleIDButtonTypeSignUp ? @"Sign up with Apple" : @"Sign in with Apple";
  _label.textColor = black ? UIColor.whiteColor : UIColor.blackColor;
  _label.textAlignment = NSTextAlignmentCenter;
  _label.adjustsFontSizeToFitWidth = YES;
  _label.minimumScaleFactor = 0.3;
  [self addSubview:_label];
  self.isAccessibilityElement = YES;
  self.accessibilityLabel = _label.text;
  self.accessibilityTraits = UIAccessibilityTraitButton;
  return self;
}
- (void)setCornerRadius:(CGFloat)radius {
  _cornerRadius = radius;
  self.layer.cornerRadius = radius;
}
- (CGSize)intrinsicContentSize { return CGSizeMake(140, 30); }
- (void)layoutSubviews {
  [super layoutSubviews];
  _label.frame = CGRectInset(self.bounds, 8, 0);
  _label.font = [UIFont systemFontOfSize:MIN(self.bounds.size.height * 0.43, 24) weight:UIFontWeightMedium];
}
- (void)setHighlighted:(BOOL)highlighted {
  super.highlighted = highlighted;
  self.alpha = highlighted ? 0.7 : 1;
}
@end
@implementation ASAuthorizationController {
  NSUInteger _generation;
  void (^_withdraw)(void);  // what runs: the passkeys' sheet, or nothing that is seen
}
- (instancetype)initWithAuthorizationRequests:(NSArray *)requests {
  if ((self = [super init])) _authorizationRequests = [requests copy];
  return self;
}
- (void)performRequests { [self performRequestsWithOptions:0]; }
- (void)performRequestsWithOptions:(ASAuthorizationControllerRequestOptions)options {
  BOOL passkeys = ApxPasskeyWanted(_authorizationRequests);
  if (!passkeys) apx_gap("AuthenticationServices: no credential providers");
  NSUInteger current;
  @synchronized (self) { current = ++_generation; }
  void (^done)(id, id, NSError *) = ^(id provider, id credential, NSError *error) {  // it keeps the controller, which apps do not
    @synchronized (self) { if (current != _generation) return; }
    _withdraw = nil;
    id<ASAuthorizationControllerDelegate> delegate = self.delegate;
    if (credential && [delegate respondsToSelector:@selector(authorizationController:didCompleteWithAuthorization:)])
      [delegate authorizationController:self didCompleteWithAuthorization:[[ASAuthorization alloc] _initApx:provider credential:credential]];
    if (error && [delegate respondsToSelector:@selector(authorizationController:didCompleteWithError:)]) [delegate authorizationController:self didCompleteWithError:error];
  };
  if (passkeys) _withdraw = ApxPasskeyPerform(_authorizationRequests, options & ASAuthorizationControllerRequestOptionPreferImmediatelyAvailableCredentials, done);
  else ApxOnMain(^{ done(nil, nil, [NSError errorWithDomain:ASAuthorizationErrorDomain code:ASAuthorizationErrorNotHandled userInfo:nil]); });
}
// A device offers what it has above the keyboard and says nothing when it has nothing. The request is there until it is cancelled.
- (void)performAutoFillAssistedRequests {
  apx_gap("AuthenticationServices: passkeys above the keyboard");
  if (!_withdraw) _withdraw = ^{};
}
- (void)cancel {
  void (^withdraw)(void) = _withdraw;
  if (!withdraw) return;
  _withdraw = nil;
  @synchronized (self) { ++_generation; }
  withdraw();
  // UNDOCUMENTED: that the delegate hears of it
  ApxOnMain(^{
    id<ASAuthorizationControllerDelegate> delegate = self.delegate;
    if ([delegate respondsToSelector:@selector(authorizationController:didCompleteWithError:)])
      [delegate authorizationController:self didCompleteWithError:[NSError errorWithDomain:ASAuthorizationErrorDomain code:ASAuthorizationErrorCanceled userInfo:nil]];
  });
}
@end
