#ifndef APX_LOCALAUTHENTICATION_H
#define APX_LOCALAUTHENTICATION_H
#import <Foundation/Foundation.h>
#include <Security/SecAccessControl.h>
NS_ASSUME_NONNULL_BEGIN
FOUNDATION_EXPORT NSErrorDomain const LAErrorDomain;
#define kLAErrorDomain "com.apple.LocalAuthentication"
typedef NS_ERROR_ENUM(LAErrorDomain, LAError) {
  LAErrorAuthenticationFailed = -1,
  LAErrorUserCancel = -2,
  LAErrorUserFallback = -3,
  LAErrorSystemCancel = -4,
  LAErrorPasscodeNotSet = -5,
  LAErrorBiometryNotAvailable = -6,
  LAErrorTouchIDNotAvailable = -6,
  LAErrorBiometryNotEnrolled = -7,
  LAErrorTouchIDNotEnrolled = -7,
  LAErrorBiometryLockout = -8,
  LAErrorTouchIDLockout = -8,
  LAErrorAppCancel = -9,
  LAErrorInvalidContext = -10,
  LAErrorCompanionNotAvailable = -11,
  LAErrorNotInteractive = -1004,
};
typedef NS_ENUM(NSInteger, LAPolicy) {
  LAPolicyDeviceOwnerAuthenticationWithBiometrics = 1,
  LAPolicyDeviceOwnerAuthentication = 2,
};
typedef NS_ENUM(NSInteger, LABiometryType) {
  LABiometryTypeNone NS_SWIFT_NAME(none) = 0,
  LABiometryNone NS_SWIFT_UNAVAILABLE("Use LABiometryType.none") = 0,
  LABiometryTypeTouchID NS_SWIFT_NAME(touchID) = 1,
  LABiometryTypeFaceID NS_SWIFT_NAME(faceID) = 2,
  LABiometryTypeOpticID NS_SWIFT_NAME(opticID) = 4,
};
typedef NS_ENUM(NSInteger, LACredentialType) { LACredentialTypeApplicationPassword = 0 };
typedef NS_ENUM(NSInteger, LAAccessControlOperation) {
  LAAccessControlOperationCreateItem,
  LAAccessControlOperationUseItem,
  LAAccessControlOperationCreateKey,
  LAAccessControlOperationUseKeySign,
  LAAccessControlOperationUseKeyDecrypt,
  LAAccessControlOperationUseKeyKeyExchange,
};
FOUNDATION_EXPORT const NSTimeInterval LATouchIDAuthenticationMaximumAllowableReuseDuration;
@interface LAContext : NSObject
@property (nonatomic, nullable, copy) NSString *localizedFallbackTitle;
@property (nonatomic, nullable, copy) NSString *localizedCancelTitle;
@property (nonatomic, copy) NSString *localizedReason;
@property (nonatomic) BOOL interactionNotAllowed;
@property (nonatomic) NSTimeInterval touchIDAuthenticationAllowableReuseDuration;
@property (nonatomic, readonly) LABiometryType biometryType;
@property (nonatomic, nullable, readonly) NSData *evaluatedPolicyDomainState;
@property (nonatomic, nullable) NSNumber *maxBiometryFailures;
- (BOOL)canEvaluatePolicy:(LAPolicy)policy error:(NSError *__autoreleasing *_Nullable)error __attribute__((swift_error(none)));
- (void)evaluatePolicy:(LAPolicy)policy
       localizedReason:(NSString *)localizedReason
                 reply:(void (^)(BOOL success, NSError *_Nullable error))reply;
- (void)evaluateAccessControl:(SecAccessControlRef)accessControl
                    operation:(LAAccessControlOperation)operation
              localizedReason:(NSString *)localizedReason
                        reply:(void (^)(BOOL success, NSError *_Nullable error))reply;
- (void)invalidate;
- (BOOL)setCredential:(nullable NSData *)credential type:(LACredentialType)type;
- (BOOL)isCredentialSet:(LACredentialType)type;
@end
NS_ASSUME_NONNULL_END
#endif
