#ifndef APX_NSURLAUTHENTICATIONCHALLENGE_H
#define APX_NSURLAUTHENTICATIONCHALLENGE_H
#include <Foundation/NSError.h>
@class NSURLResponse;
typedef struct __SecTrust *SecTrustRef;
NS_ASSUME_NONNULL_BEGIN
typedef NS_ENUM(NSUInteger, NSURLCredentialPersistence) {
  NSURLCredentialPersistenceNone,
  NSURLCredentialPersistenceForSession,
  NSURLCredentialPersistencePermanent,
  NSURLCredentialPersistenceSynchronizable
};
@interface NSURLCredential : NSObject <NSCopying>
+ (NSURLCredential *)credentialWithUser:(NSString *)user
                               password:(NSString *)password
                            persistence:(NSURLCredentialPersistence)persistence;
- (instancetype)initWithUser:(NSString *)user
                    password:(NSString *)password
                 persistence:(NSURLCredentialPersistence)persistence;
+ (NSURLCredential *)credentialForTrust:(SecTrustRef)trust;
- (instancetype)initWithTrust:(SecTrustRef)trust;
@property(readonly) NSURLCredentialPersistence persistence;
@property(nullable, readonly, copy) NSString *user;
@property(nullable, readonly, copy) NSString *password;
@property(readonly) BOOL hasPassword;
@end
FOUNDATION_EXPORT NSString *const NSURLAuthenticationMethodDefault, *const NSURLAuthenticationMethodHTTPBasic,
    *const NSURLAuthenticationMethodHTTPDigest, *const NSURLAuthenticationMethodServerTrust,
    *const NSURLAuthenticationMethodClientCertificate;
@interface NSURLProtectionSpace : NSObject <NSCopying>
- (instancetype)initWithHost:(NSString *)host
                        port:(NSInteger)port
                    protocol:(nullable NSString *)protocol
                       realm:(nullable NSString *)realm
        authenticationMethod:(nullable NSString *)authenticationMethod;
@property(nullable, readonly, copy) NSString *realm;
@property(readonly, copy) NSString *host;
@property(readonly) NSInteger port;
@property(nullable, readonly, copy) NSString *protocol;
@property(readonly, copy) NSString *authenticationMethod;
@property(nullable, readonly) SecTrustRef serverTrust;
@end
@interface NSURLAuthenticationChallenge : NSObject
@property(readonly, copy) NSURLProtectionSpace *protectionSpace;
@property(nullable, readonly, copy) NSURLCredential *proposedCredential;
@property(readonly) NSInteger previousFailureCount;
@property(nullable, readonly, copy) NSURLResponse *failureResponse;
@property(nullable, readonly, copy) NSError *error;
@end
@interface NSURLCredentialStorage : NSObject
@property(class, readonly, strong) NSURLCredentialStorage *sharedCredentialStorage;
- (void)setDefaultCredential:(NSURLCredential *)credential forProtectionSpace:(NSURLProtectionSpace *)space;
- (nullable NSURLCredential *)defaultCredentialForProtectionSpace:(NSURLProtectionSpace *)space;
@end
NS_ASSUME_NONNULL_END
#endif
