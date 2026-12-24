#pragma once
#import <UIKit/UIKit.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const ASWebAuthenticationSessionErrorDomain, ASAuthorizationErrorDomain;
typedef NS_ERROR_ENUM(ASWebAuthenticationSessionErrorDomain, ASWebAuthenticationSessionErrorCode) {
  ASWebAuthenticationSessionErrorCodeCanceledLogin = 1, ASWebAuthenticationSessionErrorCodePresentationContextNotProvided,
  ASWebAuthenticationSessionErrorCodePresentationContextInvalid
};
typedef NS_ERROR_ENUM(ASAuthorizationErrorDomain, ASAuthorizationError) {
  ASAuthorizationErrorUnknown = 1000, ASAuthorizationErrorCanceled, ASAuthorizationErrorInvalidResponse,
  ASAuthorizationErrorNotHandled, ASAuthorizationErrorFailed
};
@class ASWebAuthenticationSession;
NS_SWIFT_NAME(ASWebAuthenticationSession.Callback)
@interface ASWebAuthenticationSessionCallback : NSObject
+ (instancetype)callbackWithCustomScheme:(NSString *)scheme;
+ (instancetype)callbackWithHTTPSHost:(NSString *)host path:(NSString *)path;
@end
typedef void (^ASWebAuthenticationSessionCompletionHandler)(NSURL *_Nullable, NSError *_Nullable);
@interface ASWebAuthenticationSession : NSObject
- (instancetype)initWithURL:(NSURL *)URL callbackURLScheme:(nullable NSString *)scheme
          completionHandler:(ASWebAuthenticationSessionCompletionHandler)handler;
- (instancetype)initWithURL:(NSURL *)URL callback:(ASWebAuthenticationSessionCallback *)callback
          completionHandler:(ASWebAuthenticationSessionCompletionHandler)handler;
@property (nullable, weak) id presentationContextProvider;
@property BOOL prefersEphemeralWebBrowserSession;
@property (readonly) BOOL canStart;
- (BOOL)start;
- (void)cancel;
@end
@interface ASPasswordCredential : NSObject
@property (readonly, copy) NSString *user, *password;
- (instancetype)initWithUser:(NSString *)user password:(NSString *)password;
+ (instancetype)credentialWithUser:(NSString *)user password:(NSString *)password;
@end
@interface ASAuthorizationRequest : NSObject @end
@interface ASAuthorizationPasswordRequest : ASAuthorizationRequest @end
@interface ASAuthorizationPasswordProvider : NSObject
- (ASAuthorizationPasswordRequest *)createRequest;
@end
@class ASAuthorizationController;
@protocol ASAuthorizationControllerDelegate <NSObject>
@optional
- (void)authorizationController:(ASAuthorizationController *)controller didCompleteWithError:(NSError *)error;
@end
@interface ASAuthorizationController : NSObject
@property (readonly, copy) NSArray<ASAuthorizationRequest *> *authorizationRequests;
@property (weak, nullable) id<ASAuthorizationControllerDelegate> delegate;
@property (weak, nullable) id presentationContextProvider;
- (instancetype)initWithAuthorizationRequests:(NSArray<ASAuthorizationRequest *> *)requests;
- (void)performRequests;
- (void)performRequestsWithOptions:(NSUInteger)options;
- (void)cancel;
@end
NS_ASSUME_NONNULL_END
