// The URL loading classes' view of each other.
#ifndef APX_URLLOADING_PRIVATE_H
#define APX_URLLOADING_PRIVATE_H
#import "Net_Private.h"

// Header fields: found whatever their case, kept as they were written.
@interface __APXHeaders : NSDictionary
+ (__APXHeaders *)headersWithDictionary:(NSDictionary *)d;
@end
NSString *APXCanonicalHeader(NSString *name);  // "content-type" of HTTP/2 to "Content-Type"

@interface NSURLRequest ()
- (BOOL)_timeoutWasSet;
- (NSMutableDictionary *)_protocolProperties;
@end

@interface NSHTTPURLResponse ()
// From header lines ("\n"-separated, the status line first).
+ (NSHTTPURLResponse *)_responseWithURL:(NSURL *)url status:(NSInteger)status lines:(const char *)lines;
@end

// An RFC 1123, RFC 850 or asctime date, as headers and cookies carry them.
NSDate *APXHTTPDate(NSString *s);

@interface NSHTTPCookieStorage ()
- (instancetype)_initInMemory;
@end
@interface NSURLCredentialStorage ()
- (instancetype)_initInMemory;
@end
@interface NSURLAuthenticationChallenge ()
- (NSString *)_authorizationWith:(NSURLCredential *)credential;
@end

@interface NSURLProtectionSpace ()
- (instancetype)_initWithTrust:(NSArray<NSData *> *)certificates host:(NSString *)host port:(NSInteger)port;
@end

CFTypeRef APXTrustCreate(NSArray<NSData *> *certificates, NSString *host) CF_RETURNS_RETAINED;  // DER, the server's first

// Fresh: usable as it is. Stale: only after the server agreed.
typedef NS_ENUM(int, APXFreshness) { APXStale, APXFresh };
APXFreshness APXCacheFreshness(NSCachedURLResponse *cached, NSURLRequest *request);
BOOL APXMayCache(NSURLRequest *request, NSHTTPURLResponse *response);

NSError *APXURLError(NSInteger code, NSURL *url);  // NSURLErrorDomain, with iOS's text and keys
NSArray<Class> *APXRegisteredProtocols(void);      // +[NSURLProtocol registerClass:], the newest first
NSArray<Class> *APXBuiltinProtocols(void);         // HTTP, data, file and about, in this order
#endif
