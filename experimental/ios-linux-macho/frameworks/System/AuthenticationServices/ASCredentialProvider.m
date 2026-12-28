// The values of a password manager's extension, single sign-on without anybody who would do it, and a browser's questions.
#import <AuthenticationServices/AuthenticationServices.h>
#import "ApxSystem_Private.h"

NSErrorDomain const ASExtensionErrorDomain = @"ASExtensionErrorDomain";

// ---- Requests ----
#define REQUEST(Class, Identity, kind)                                                                              \
  @implementation Class {                                                                                          \
    Identity *_identity;                                                                                           \
  }                                                                                                                \
  +(BOOL)supportsSecureCoding { return YES; }                                                                      \
  -(instancetype)initWithCredentialIdentity : (Identity *)identity {                                               \
    if ((self = [super init])) _identity = [identity copy];                                                        \
    return self;                                                                                                   \
  }                                                                                                                \
  -(instancetype)initWithCoder : (NSCoder *)c { return [self initWithCredentialIdentity:[c decodeObjectOfClass:[Identity class] forKey:@"identity"]]; } \
  -(void)encodeWithCoder : (NSCoder *)c { [c encodeObject:_identity forKey:@"identity"]; }                         \
  -(id)copyWithZone : (NSZone *)zone { return self; }                                                              \
  -(ASCredentialRequestType)type { return kind; }                                                                  \
  -(id<ASCredentialIdentity>)credentialIdentity { return (id)_identity; }                                          \
  @end
REQUEST(ASPasswordCredentialRequest, ASPasswordCredentialIdentity, ASCredentialRequestTypePassword)
REQUEST(ASOneTimeCodeCredentialRequest, ASOneTimeCodeCredentialIdentity, ASCredentialRequestTypeOneTimeCode)
@implementation ASPasskeyCredentialRequest {
  ASPasskeyCredentialIdentity *_identity;
}
+ (BOOL)supportsSecureCoding { return YES; }
+ (instancetype)requestWithCredentialIdentity:(ASPasskeyCredentialIdentity *)identity clientDataHash:(NSData *)hash
                   userVerificationPreference:(NSString *)preference supportedAlgorithms:(NSArray<NSNumber *> *)algorithms {
  ASPasskeyCredentialRequest *r = [self new];
  r->_identity = [identity copy], r->_clientDataHash = [hash copy], r->_supportedAlgorithms = [algorithms copy];
  r.userVerificationPreference = preference;
  return r;
}
- (instancetype)initWithCoder:(NSCoder *)c {
  return (id)[ASPasskeyCredentialRequest requestWithCredentialIdentity:[c decodeObjectOfClass:[ASPasskeyCredentialIdentity class] forKey:@"identity"]
                                                        clientDataHash:[c decodeObjectOfClass:[NSData class] forKey:@"hash"]
                                            userVerificationPreference:[c decodeObjectOfClass:[NSString class] forKey:@"preference"]
                                                   supportedAlgorithms:[c decodeObjectOfClasses:[NSSet setWithObjects:[NSArray class], [NSNumber class], nil]
                                                                                         forKey:@"algorithms"]];
}
- (void)encodeWithCoder:(NSCoder *)c {
  [c encodeObject:_identity forKey:@"identity"];
  [c encodeObject:_clientDataHash forKey:@"hash"];
  [c encodeObject:_userVerificationPreference forKey:@"preference"];
  [c encodeObject:_supportedAlgorithms forKey:@"algorithms"];
}
- (id)copyWithZone:(NSZone *)zone {
  return [ASPasskeyCredentialRequest requestWithCredentialIdentity:_identity clientDataHash:_clientDataHash
                                        userVerificationPreference:_userVerificationPreference supportedAlgorithms:_supportedAlgorithms];
}
// UNDOCUMENTED: how one that an extension makes itself tells the two apart. An account to be made has no credential yet.
- (ASCredentialRequestType)type {
  return _identity.credentialID.length ? ASCredentialRequestTypePasskeyAssertion : ASCredentialRequestTypePasskeyRegistration;
}
- (id<ASCredentialIdentity>)credentialIdentity { return (id)_identity; }
@end
@implementation ASPasskeyCredentialRequestParameters
- (id)copyWithZone:(NSZone *)zone { return self; }
@end

// ---- Answers ----
@implementation ASPasskeyAssertionCredential
- (instancetype)initWithUserHandle:(NSData *)user relyingParty:(NSString *)party signature:(NSData *)signature clientDataHash:(NSData *)hash
                 authenticatorData:(NSData *)data credentialID:(NSData *)credential {
  if (!(self = [super init])) return nil;
  _userHandle = [user copy], _relyingParty = [party copy], _signature = [signature copy], _clientDataHash = [hash copy];
  _authenticatorData = [data copy], _credentialID = [credential copy];
  return self;
}
@end
@implementation ASPasskeyRegistrationCredential
- (instancetype)initWithRelyingParty:(NSString *)party clientDataHash:(NSData *)hash credentialID:(NSData *)credential attestationObject:(NSData *)attestation {
  if ((self = [super init])) _relyingParty = [party copy], _clientDataHash = [hash copy], _credentialID = [credential copy], _attestationObject = [attestation copy];
  return self;
}
@end
@implementation ASOneTimeCodeCredential
- (instancetype)initWithCode:(NSString *)code {
  if ((self = [super init])) _code = [code copy];
  return self;
}
@end

// ---- The extension ----
@implementation ASCredentialProviderExtensionContext
- (void)_apxAnswer:(void (^)(BOOL))completion {
  apx_gap("AuthenticationServices: the answer of a credential provider goes nowhere, as no keyboard asked");
  if (completion) ApxOnMain(^{ completion(YES); });  // "expired": nobody took it
}
- (void)completeRequestWithSelectedCredential:(ASPasswordCredential *)c completionHandler:(void (^)(BOOL))done { [self _apxAnswer:done]; }
- (void)completeAssertionRequestWithSelectedPasskeyCredential:(ASPasskeyAssertionCredential *)c completionHandler:(void (^)(BOOL))done { [self _apxAnswer:done]; }
- (void)completeRegistrationRequestWithSelectedPasskeyCredential:(ASPasskeyRegistrationCredential *)c completionHandler:(void (^)(BOOL))done { [self _apxAnswer:done]; }
- (void)completeOneTimeCodeRequestWithSelectedCredential:(ASOneTimeCodeCredential *)c completionHandler:(void (^)(BOOL))done { [self _apxAnswer:done]; }
- (void)completeRequestWithTextToInsert:(NSString *)text completionHandler:(void (^)(BOOL))done { [self _apxAnswer:done]; }
- (void)completeExtensionConfigurationRequest { [self _apxAnswer:nil]; }
- (void)cancelRequestWithError:(NSError *)error { [self _apxAnswer:nil]; }
@end
// Each method is for a subclass to take over: those that must answer without showing anything say that they need the user, the rest do nothing.
@implementation ASCredentialProviderViewController {
  ASCredentialProviderExtensionContext *_context;
}
- (ASCredentialProviderExtensionContext *)extensionContext { return _context ?: (_context = [ASCredentialProviderExtensionContext new]); }
- (void)_apxNeedsUser {
  [self.extensionContext cancelRequestWithError:[NSError errorWithDomain:ASExtensionErrorDomain code:ASExtensionErrorCodeUserInteractionRequired userInfo:nil]];
}
- (void)prepareCredentialListForServiceIdentifiers:(NSArray *)services {}
- (void)prepareCredentialListForServiceIdentifiers:(NSArray *)services requestParameters:(ASPasskeyCredentialRequestParameters *)parameters {}
- (void)prepareOneTimeCodeCredentialListForServiceIdentifiers:(NSArray *)services {}
- (void)provideCredentialWithoutUserInteractionForIdentity:(ASPasswordCredentialIdentity *)identity { [self _apxNeedsUser]; }
- (void)provideCredentialWithoutUserInteractionForRequest:(id<ASCredentialRequest>)request {
  if (request.type == ASCredentialRequestTypePassword) [self provideCredentialWithoutUserInteractionForIdentity:(id)request.credentialIdentity];  // as it was before there were requests
  else [self _apxNeedsUser];
}
- (void)prepareInterfaceToProvideCredentialForIdentity:(ASPasswordCredentialIdentity *)identity {}
- (void)prepareInterfaceToProvideCredentialForRequest:(id<ASCredentialRequest>)request {
  if (request.type == ASCredentialRequestTypePassword) [self prepareInterfaceToProvideCredentialForIdentity:(id)request.credentialIdentity];
}
- (void)prepareInterfaceForExtensionConfiguration {}
- (void)prepareInterfaceForPasskeyRegistration:(id<ASCredentialRequest>)request {}
- (void)performPasskeyRegistrationWithoutUserInteractionIfPossible:(ASPasskeyCredentialRequest *)request { [self _apxNeedsUser]; }
- (void)prepareInterfaceForUserChoosingTextToInsert {}
- (void)reportUnknownPublicKeyCredentialForRelyingParty:(NSString *)party credentialID:(NSData *)credential {}
- (void)reportPublicKeyCredentialUpdateForRelyingParty:(NSString *)party userHandle:(NSData *)user newName:(NSString *)name {}
- (void)reportAllAcceptedPublicKeyCredentialsForRelyingParty:(NSString *)party userHandle:(NSData *)user acceptedCredentialIDs:(NSArray *)credentials {}
- (void)reportUnusedPasswordCredentialForDomain:(NSString *)domain userName:(NSString *)user {}
@end

// ---- Single sign-on ----
@implementation ASAuthorizationSingleSignOnRequest
- (instancetype)init {
  if ((self = [super init])) _authorizationOptions = @[], _userInterfaceEnabled = YES;
  return self;
}
@end
@implementation ASAuthorizationSingleSignOnProvider
+ (instancetype)authorizationProviderWithIdentityProviderURL:(NSURL *)url {
  ASAuthorizationSingleSignOnProvider *p = [self new];
  p->_url = [url copy];
  return p;
}
- (ASAuthorizationSingleSignOnRequest *)createRequest { return [ASAuthorizationSingleSignOnRequest new]; }
- (BOOL)canPerformAuthorization { return NO; }  // nobody manages this device
@end
@implementation ASAuthorizationSingleSignOnCredential
@end

// ---- For a browser ----
@implementation ASAuthorizationWebBrowserPublicKeyCredentialManager
+ (BOOL)isDeviceConfiguredForPasskeys { return YES; }
- (ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationState)authorizationStateForPlatformCredentials {
  NSInteger a = ApxPermission(@"passkeys");
  return a > 0 ? ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateAuthorized
         : a   ? ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateDenied
               : ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationStateNotDetermined;
}
- (void)requestAuthorizationForPublicKeyCredentials:(void (^)(ASAuthorizationWebBrowserPublicKeyCredentialManagerAuthorizationState))completion {
  ApxPermissionAskSimple(@"passkeys", nil, @"Use Your Passkeys", ^(NSInteger answer) { completion(self.authorizationStateForPlatformCredentials); });
}
@end
@implementation ASWebAuthenticationSessionRequest
- (void)cancelWithError:(NSError *)error {
  id<ASWebAuthenticationSessionRequestDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(authenticationSessionRequest:didCancelWithError:)]) [d authenticationSessionRequest:self didCancelWithError:error];
}
- (void)completeWithCallbackURL:(NSURL *)url {
  id<ASWebAuthenticationSessionRequestDelegate> d = _delegate;
  if ([d respondsToSelector:@selector(authenticationSessionRequest:didCompleteWithCallbackURL:)]) [d authenticationSessionRequest:self didCompleteWithCallbackURL:url];
}
@end
@implementation ASWebAuthenticationSessionWebBrowserSessionManager
+ (ASWebAuthenticationSessionWebBrowserSessionManager *)sharedManager {
  static ASWebAuthenticationSessionWebBrowserSessionManager *manager;
  static dispatch_once_t once;
  dispatch_once(&once, ^{ manager = [self new]; });
  return manager;
}
- (BOOL)wasLaunchedByAuthenticationServices { return NO; }
@end
