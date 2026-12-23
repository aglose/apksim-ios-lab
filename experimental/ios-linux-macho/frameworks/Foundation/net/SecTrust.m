// Trust in a chain of certificates: a server's, for an authentication challenge, or one that the app has put together. runtime/trust.c checks it.
// A challenge comes only after the connection was verified (runtime/net.c), so what fails here is what the app adds: anchors, a host name, a date.
#import "URLLoading_Private.h"
#import <Security/Security.h>
#include "apx.h"

@interface __APXCertificate : NSObject {
 @public
  NSData *_der;
}
@end
@implementation __APXCertificate
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[__APXCertificate class]] && [_der isEqual:((__APXCertificate *)o)->_der]; }
- (NSUInteger)hash { return _der.hash; }
@end
@interface __APXPolicy : NSObject {
 @public
  BOOL _tls;
  NSString *_host;
}
@end
@implementation __APXPolicy
@end
@interface __APXTrust : NSObject {
 @public
  NSArray<__APXCertificate *> *_given, *_path;  // what the peer sent, which may be anything, and the path that was built from its own certificate
  NSMutableArray *_older;  // paths: SecTrustGetCertificateAtIndex gives what the trust keeps
  NSArray *_anchors, *_policies;
  BOOL _anchorsOnly, _connected;
  NSDate *_date;
  NSNumber *_result;  // an error code, 0 for trusted; nil until it is evaluated
  NSData *_accepted;  // SecTrustSetExceptions
}
@end
@implementation __APXTrust
@end

static __APXCertificate *certificate(NSData *der) {
  __APXCertificate *c = [__APXCertificate new];
  c->_der = [der copy];
  return c;
}
static __APXPolicy *policy(BOOL tls, NSString *host) {
  __APXPolicy *p = [__APXPolicy new];
  p->_tls = tls;
  p->_host = [host copy];
  return p;
}
static __APXTrust *trustIn(NSArray *certificates, id policies) {
  __APXTrust *t = [__APXTrust new];
  t->_given = certificates;
  t->_older = [NSMutableArray array];
  t->_policies = !policies || [policies isKindOfClass:[NSArray class]] ? policies : @[ policies ];
  return t;
}
CFTypeRef APXTrustCreate(NSArray<NSData *> *certificates, NSString *host, BOOL verified) {
  if ([host hasSuffix:@"."]) host = [host substringToIndex:host.length - 1];
  NSMutableArray *chain = [NSMutableArray array];
  for (NSData *d in certificates) [chain addObject:certificate(d)];
  __APXTrust *t = trustIn(chain, policy(YES, host));
  t->_connected = verified;
  return CFBridgingRetain(t);
}
OSStatus SecTrustCreateWithCertificates(CFTypeRef certificates, CFTypeRef policies, SecTrustRef *trust) {
  id all = (__bridge id)certificates;
  if (all && ![all isKindOfClass:[NSArray class]]) all = @[ all ];
  if (![all count] || !trust) return errSecParam;
  *trust = (SecTrustRef)CFBridgingRetain(trustIn([all copy], (__bridge id)policies));
  return errSecSuccess;
}
#define T(ref) ((__bridge __APXTrust *)(ref))

static NSData *joined(NSArray<__APXCertificate *> *certificates, size_t *lengths) {
  NSMutableData *all = [NSMutableData data];
  for (__APXCertificate *c in certificates) {
    *lengths++ = c->_der.length;
    [all appendData:c->_der];
  }
  return all;
}
static OSStatus check(__APXTrust *t) {
  if (!t->_given.count) return errSecNotTrusted;
  size_t *lengths = calloc(t->_given.count + t->_anchors.count, sizeof *lengths), built[APX_TRUST_CHAIN], *more = lengths + t->_given.count;
  NSData *given = joined(t->_given, lengths), *anchors = joined(t->_anchors, more);
  OSStatus status = errSecSuccess;
  t->_path = @[ t->_given[0] ];
  for (__APXPolicy *p in t->_policies.count ? t->_policies : @[ policy(NO, nil) ]) {
    ApxTrust in = {given.bytes, anchors.bytes, lengths, more, (int)t->_given.count, (int)t->_anchors.count,
                   !t->_anchorsOnly, p->_tls, p->_host.UTF8String, (t->_date ?: [NSDate date]).timeIntervalSince1970};
    uint8_t *bytes = NULL, *at;
    int count = 0, error = apx_trust_check(&in, &bytes, built, &count);
    if (error < 0) {
      apx_gap("SecTrust: without libcrypto.so.3 no chain is checked: only a connection's own certificate is trusted");
      error = t->_connected && !t->_anchorsOnly ? 0 : 1;
    }
    if (count) {
      NSMutableArray *path = [NSMutableArray array];
      at = bytes;
      for (int i = 0; i < count; at += built[i++]) [path addObject:certificate([NSData dataWithBytes:at length:built[i]])];
      t->_path = path;
    }
    free(bytes);
    enum { NOT_YET = 9, EXPIRED = 10, OTHER_HOST = 62, OTHER_ADDRESS = 64 };  // X509_V_ERR_*
    if (error)
      status = error == EXPIRED ? errSecCertificateExpired : error == NOT_YET ? errSecCertificateNotValidYet
               : error == OTHER_HOST || error == OTHER_ADDRESS ? errSecHostNameMismatch : errSecNotTrusted;
    if (error) break;
  }
  free(lengths);
  [t->_older addObject:t->_path];
  return status;
}
static NSData *exception(__APXTrust *t, OSStatus status) {  // this error of this certificate
  NSMutableData *d = [NSMutableData dataWithBytes:&status length:sizeof status];
  [d appendData:t->_given[0]->_der];
  return d;
}
static OSStatus evaluated(__APXTrust *t) {
  @synchronized(t) {
    if (!t->_result) t->_result = @(check(t));
    OSStatus status = t->_result.intValue;
    return status && t->_accepted && [t->_accepted isEqual:exception(t, status)] ? errSecSuccess : status;
  }
}
static NSArray<__APXCertificate *> *path(SecTrustRef trust) {
  __APXTrust *t = T(trust);
  evaluated(t);
  @synchronized(t) { return t->_path; }
}
bool SecTrustEvaluateWithError(SecTrustRef trust, CFErrorRef *error) {
  if (error) *error = NULL;
  if (!trust) return false;
  OSStatus status = evaluated(T(trust));
  if (status && error) {
    NSString *what = status == errSecCertificateExpired ? @"is expired" : status == errSecCertificateNotValidYet ? @"is not valid yet"
                     : status == errSecHostNameMismatch ? @"name does not match input" : @"is not trusted";
    SecCertificateRef own = SecTrustGetCertificateAtIndex(trust, 0);
    NSString *name = own ? CFBridgingRelease(SecCertificateCopySubjectSummary(own)) : nil;
    NSDictionary *info = @{NSLocalizedDescriptionKey : [NSString stringWithFormat:@"“%@” certificate %@", name, what]};
    *error = (CFErrorRef)CFBridgingRetain([NSError errorWithDomain:NSOSStatusErrorDomain code:status userInfo:info]);
  }
  return !status;
}
OSStatus SecTrustEvaluate(SecTrustRef trust, SecTrustResultType *result) {
  if (!trust) return errSecParam;
  bool ok = SecTrustEvaluateWithError(trust, NULL);
  if (result) *result = !ok ? kSecTrustResultRecoverableTrustFailure : T(trust)->_result.intValue ? kSecTrustResultProceed : kSecTrustResultUnspecified;
  return errSecSuccess;
}
OSStatus SecTrustEvaluateAsyncWithError(SecTrustRef trust, dispatch_queue_t queue, SecTrustWithErrorCallback result) {
  id t = (__bridge id)trust;
  dispatch_async(queue, ^{
    CFErrorRef error = NULL;
    bool ok = SecTrustEvaluateWithError((__bridge SecTrustRef)t, &error);
    result((__bridge SecTrustRef)t, ok, error);
    if (error) CFRelease(error);
  });
  return errSecSuccess;
}
OSStatus SecTrustGetTrustResult(SecTrustRef trust, SecTrustResultType *result) {
  if (!trust || !result) return errSecParam;
  if (T(trust)->_result) return SecTrustEvaluate(trust, result);
  *result = kSecTrustResultInvalid;
  return errSecSuccess;
}
#define CHANGE(field, value) \
  if (!trust) return errSecParam; \
  @synchronized(T(trust)) { \
    T(trust)->field = (value); \
    T(trust)->_result = nil; \
  } \
  return errSecSuccess
OSStatus SecTrustSetPolicies(SecTrustRef trust, CFTypeRef policies) {
  id p = (__bridge id)policies;
  CHANGE(_policies, !p || [p isKindOfClass:[NSArray class]] ? [p copy] : @[ p ]);
}
OSStatus SecTrustSetAnchorCertificatesOnly(SecTrustRef trust, Boolean only) { CHANGE(_anchorsOnly, only); }
// Anchors of the app's own are the only ones, until it says that the system's count too.
OSStatus SecTrustSetAnchorCertificates(SecTrustRef trust, CFArrayRef anchors) {
  SecTrustSetAnchorCertificatesOnly(trust, anchors != NULL);
  CHANGE(_anchors, [(__bridge NSArray *)anchors copy]);
}
OSStatus SecTrustSetVerifyDate(SecTrustRef trust, CFDateRef date) { CHANGE(_date, (__bridge NSDate *)date); }
CFAbsoluteTime SecTrustGetVerifyTime(SecTrustRef trust) { return trust ? (T(trust)->_date ?: [NSDate date]).timeIntervalSinceReferenceDate : 0; }
OSStatus SecTrustSetNetworkFetchAllowed(SecTrustRef trust, Boolean allowed) { return trust ? errSecSuccess : errSecParam; }  // nothing is ever fetched
OSStatus SecTrustGetNetworkFetchAllowed(SecTrustRef trust, Boolean *allowed) {
  if (!trust || !allowed) return errSecParam;
  *allowed = false;
  return errSecSuccess;
}
OSStatus SecTrustCopyPolicies(SecTrustRef trust, CFArrayRef *policies) {
  if (!trust || !policies) return errSecParam;
  *policies = (CFArrayRef)CFBridgingRetain(T(trust)->_policies ?: @[]);
  return errSecSuccess;
}
OSStatus SecTrustCopyCustomAnchorCertificates(SecTrustRef trust, CFArrayRef *anchors) {
  if (!trust || !anchors) return errSecParam;
  *anchors = (CFArrayRef)CFBridgingRetain(T(trust)->_anchors);
  return errSecSuccess;
}
CFDataRef SecTrustCopyExceptions(SecTrustRef trust) {
  if (!trust || !T(trust)->_given.count) return NULL;
  evaluated(T(trust));
  return (CFDataRef)CFBridgingRetain(exception(T(trust), T(trust)->_result.intValue));
}
bool SecTrustSetExceptions(SecTrustRef trust, CFDataRef exceptions) {
  if (!trust || !T(trust)->_given.count) return false;
  NSData *e = [(__bridge NSData *)exceptions copy], *own = T(trust)->_given[0]->_der;
  bool fits = e.length == own.length + sizeof(OSStatus) && [[e subdataWithRange:NSMakeRange(sizeof(OSStatus), own.length)] isEqual:own];
  T(trust)->_accepted = fits ? e : nil;
  return fits;
}
// The path, never the list that the peer sent: a certificate in there that has nothing to do with the server's would pass for a pinned one.
CFIndex SecTrustGetCertificateCount(SecTrustRef trust) { return trust ? (CFIndex)path(trust).count : 0; }
SecCertificateRef SecTrustGetCertificateAtIndex(SecTrustRef trust, CFIndex i) {
  NSArray *p = trust && i >= 0 ? path(trust) : nil;
  return (NSUInteger)i < p.count ? (__bridge SecCertificateRef)p[(NSUInteger)i] : NULL;
}
CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) { return trust ? (CFArrayRef)CFBridgingRetain(path(trust)) : NULL; }
SecPolicyRef SecPolicyCreateSSL(Boolean server, CFStringRef host) {
  return (SecPolicyRef)CFBridgingRetain(policy(server, (__bridge NSString *)host));
}
SecPolicyRef SecPolicyCreateBasicX509(void) { return (SecPolicyRef)CFBridgingRetain(policy(NO, nil)); }
SecCertificateRef SecCertificateCreateWithData(CFAllocatorRef a, CFDataRef data) {
  NSData *d = (__bridge NSData *)data;
  return d.length && *(const uint8_t *)d.bytes == 0x30 ? (SecCertificateRef)CFBridgingRetain(certificate(d)) : NULL;  // a SEQUENCE
}
CFDataRef SecCertificateCopyData(SecCertificateRef c) { return (CFDataRef)CFBridgingRetain(((__bridge __APXCertificate *)c)->_der); }
