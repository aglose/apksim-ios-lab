// The server's certificates for an authentication challenge. The TLS connection was verified before anybody asks here
// (runtime/net.c), so an evaluation succeeds; pinning compares SecCertificateCopyData. Keys are a gap.
#import "URLLoading_Private.h"
#import <Security/Security.h>

@interface __APXCertificate : NSObject {
 @public
  NSData *_der;
}
@end
@implementation __APXCertificate
- (BOOL)isEqual:(id)o { return [o isKindOfClass:[__APXCertificate class]] && [_der isEqual:((__APXCertificate *)o)->_der]; }
- (NSUInteger)hash { return _der.hash; }
@end
@interface __APXTrust : NSObject {
 @public
  NSArray<__APXCertificate *> *_chain;
  NSArray *_anchors;
  NSString *_host;
}
@end
@implementation __APXTrust
@end
@interface __APXPolicy : NSObject
@end
@implementation __APXPolicy
@end

static __APXCertificate *certificate(NSData *der) {
  __APXCertificate *c = [__APXCertificate new];
  c->_der = [der copy];
  return c;
}
CFTypeRef APXTrustCreate(NSArray<NSData *> *certificates, NSString *host) {
  __APXTrust *t = [__APXTrust new];
  NSMutableArray *chain = [NSMutableArray array];
  for (NSData *d in certificates) [chain addObject:certificate(d)];
  t->_chain = chain;
  t->_host = host;
  return CFBridgingRetain(t);
}
#define T(ref) ((__bridge __APXTrust *)(ref))
bool SecTrustEvaluateWithError(SecTrustRef trust, CFErrorRef *error) {
  if (error) *error = NULL;
  __APXTrust *t = T(trust);
  BOOL ok = t->_chain.count > 0;
  if (ok && t->_anchors) {  // the app's own list of roots: one of them must be in the chain
    ok = NO;
    for (id c in t->_chain) ok = ok || [t->_anchors containsObject:c];
  }
  if (!ok && error)
    *error = (CFErrorRef)CFBridgingRetain([NSError errorWithDomain:NSOSStatusErrorDomain code:-67843 userInfo:nil]);  // not trusted
  return ok;
}
OSStatus SecTrustEvaluate(SecTrustRef trust, SecTrustResultType *result) {
  if (result) *result = SecTrustEvaluateWithError(trust, NULL) ? kSecTrustResultUnspecified : kSecTrustResultRecoverableTrustFailure;
  return errSecSuccess;
}
OSStatus SecTrustGetTrustResult(SecTrustRef trust, SecTrustResultType *result) { return SecTrustEvaluate(trust, result); }
OSStatus SecTrustSetPolicies(SecTrustRef trust, CFTypeRef policies) { return errSecSuccess; }
OSStatus SecTrustSetAnchorCertificates(SecTrustRef trust, CFArrayRef anchors) {
  T(trust)->_anchors = [(__bridge NSArray *)anchors copy];
  return errSecSuccess;
}
CFIndex SecTrustGetCertificateCount(SecTrustRef trust) { return T(trust)->_chain.count; }
SecCertificateRef SecTrustGetCertificateAtIndex(SecTrustRef trust, CFIndex i) {
  return i >= 0 && (NSUInteger)i < T(trust)->_chain.count ? (__bridge SecCertificateRef)T(trust)->_chain[i] : NULL;
}
CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust) { return (CFArrayRef)CFBridgingRetain(T(trust)->_chain); }
SecPolicyRef SecPolicyCreateSSL(Boolean server, CFStringRef host) { return (SecPolicyRef)CFBridgingRetain([__APXPolicy new]); }
SecPolicyRef SecPolicyCreateBasicX509(void) { return (SecPolicyRef)CFBridgingRetain([__APXPolicy new]); }
SecCertificateRef SecCertificateCreateWithData(CFAllocatorRef a, CFDataRef data) {
  NSData *d = (__bridge NSData *)data;
  return d.length && *(const uint8_t *)d.bytes == 0x30 ? (SecCertificateRef)CFBridgingRetain(certificate(d)) : NULL;  // a SEQUENCE
}
CFDataRef SecCertificateCopyData(SecCertificateRef c) { return (CFDataRef)CFBridgingRetain(((__bridge __APXCertificate *)c)->_der); }
