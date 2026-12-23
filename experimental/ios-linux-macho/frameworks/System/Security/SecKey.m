// What can be read out of a certificate (X.509, RFC 5280) and its public key: summary, serial number, and the key in
// the form that pinning hashes. Nothing here computes with keys.
#import <Security/Security.h>
#import "../../Foundation/net/URLLoading_Private.h"
#include "apx.h"

// ---- DER ----
typedef struct { const uint8_t *p, *end; } Der;
typedef struct { uint8_t tag; Der body; const uint8_t *start; } Element;
static BOOL next(Der *d, Element *e) {
  const uint8_t *p = d->p;
  if (!p || d->end - p < 2) return NO;
  e->start = p;
  e->tag = *p++;
  size_t n = *p++;
  if (n & 0x80) {
    int count = n & 0x7f;
    if (count < 1 || count > 4 || d->end - p < count) return NO;
    for (n = 0; count--;) n = n << 8 | *p++;
  }
  if ((size_t)(d->end - p) < n) return NO;
  e->body = (Der){p, p + n};
  d->p = p + n;
  return YES;
}
static Der whole(NSData *d) { return (Der){d.bytes, (const uint8_t *)d.bytes + d.length}; }
static NSData *bytes(Der d) { return [NSData dataWithBytes:d.p length:d.end - d.p]; }

typedef struct { Der serial, subject, key; } Fields;
static BOOL fields(NSData *certificate, Fields *f) {
  Der d = whole(certificate);
  Element e;
  if (!next(&d, &e) || e.tag != 0x30) return NO;
  d = e.body;
  if (!next(&d, &e) || e.tag != 0x30) return NO;
  d = e.body;
  if (!next(&d, &e)) return NO;
  if (e.tag == 0xa0 && !next(&d, &e)) return NO;  // the version
  if (e.tag != 0x02) return NO;
  f->serial = e.body;
  for (int i = 0; i < 3; i++) if (!next(&d, &e)) return NO;  // signature algorithm, issuer, validity
  if (!next(&d, &e) || e.tag != 0x30) return NO;
  f->subject = e.body;
  if (!next(&d, &e) || e.tag != 0x30) return NO;
  f->key = e.body;
  return YES;
}
static NSString *nameOf(Der subject, uint8_t kind) {  // an attribute 2.5.4.kind
  Element set, pair, oid, value;
  NSString *found = nil;
  while (next(&subject, &set)) {
    while (next(&set.body, &pair)) {
      if (!next(&pair.body, &oid) || !next(&pair.body, &value)) continue;
      if (oid.body.end - oid.body.p != 3 || memcmp(oid.body.p, (uint8_t[]){0x55, 0x04, kind}, 3)) continue;
      NSStringEncoding encoding = value.tag == 0x1e ? NSUTF16BigEndianStringEncoding
          : value.tag == 0x14 ? NSISOLatin1StringEncoding : NSUTF8StringEncoding;
      found = [[NSString alloc] initWithData:bytes(value.body) encoding:encoding];
    }
  }
  return found;
}

// ---- Keys ----
@interface __APXKey : NSObject {
 @public
  NSString *_type, *_kind;  // values of kSecAttrKeyType and kSecAttrKeyClass
  NSData *_data;            // the external representation
  NSUInteger _bits;
}
@end
@implementation __APXKey
- (CFTypeID)_cfTypeID { return SecKeyGetTypeID(); }
- (BOOL)isEqual:(id)o {
  if (![o isKindOfClass:[__APXKey class]]) return NO;
  __APXKey *k = o;
  return [k->_type isEqual:_type] && [k->_kind isEqual:_kind] && [k->_data isEqual:_data];
}
- (NSUInteger)hash { return _data.hash; }
@end
#define KEY(ref) ((__bridge __APXKey *)(ref))
CFTypeID SecKeyGetTypeID(void) { return (CFTypeID)(__bridge void *)[__APXKey class]; }
static __APXKey *key(NSString *type, NSString *kind, NSData *data) {
  __APXKey *k = [__APXKey new];
  k->_type = type;
  k->_kind = kind;
  k->_data = [data copy];
  BOOL public = [kind isEqual:@"0"];
  if ([kind isEqual:@"2"]) {
    k->_bits = data.length * 8;
  } else if ([type isEqual:@"42"]) {  // PKCS#1: a sequence of numbers, the modulus first (a private key's has a version
                                      // before it)
    Der d = whole(data);
    Element e;
    if (!next(&d, &e) || e.tag != 0x30 || d.p != d.end) return nil;
    d = e.body;
    if ((!public && !next(&d, &e)) || !next(&d, &e) || e.tag != 0x02) return nil;
    const uint8_t *p = e.body.p;
    while (p < e.body.end && !*p) p++;
    if (p == e.body.end) return nil;
    k->_bits = (e.body.end - p) * 8 - __builtin_clz(*p) + 24;
  } else if ([type isEqual:@"73"]) {  // X9.63: 4, x, y and the private number
    NSUInteger coordinate = data.length ? (data.length - 1) / (public ? 2 : 3) : 0;
    if (!data.length || *(const uint8_t *)data.bytes != 4 || data.length != 1 + coordinate * (public ? 2 : 3))
      return nil;
    k->_bits = coordinate == 32 ? 256 : coordinate == 48 ? 384 : coordinate == 66 ? 521 : 0;
    if (!k->_bits) return nil;
  } else {
    return nil;
  }
  return k;
}
static SecKeyRef keyOf(NSData *certificate) CF_RETURNS_RETAINED {
  static const uint8_t rsa[] = {0x2a, 0x86, 0x48, 0x86, 0xf7, 0x0d, 0x01, 0x01, 0x01},
                       ec[] = {0x2a, 0x86, 0x48, 0xce, 0x3d, 0x02, 0x01};
  Fields f;
  Element algorithm, oid, bits;
  if (!fields(certificate, &f) || !next(&f.key, &algorithm) || !next(&f.key, &bits) || bits.tag != 0x03) return NULL;
  if (!next(&algorithm.body, &oid) || bits.body.p == bits.body.end) return NULL;
  size_t n = oid.body.end - oid.body.p;
  NSString *type = n == sizeof rsa && !memcmp(oid.body.p, rsa, n) ? @"42"
                   : n == sizeof ec && !memcmp(oid.body.p, ec, n) ? @"73"
                                                                  : nil;
  bits.body.p++;  // how many bits of the last byte are unused: none
  return type ? (SecKeyRef)CFBridgingRetain(key(type, @"0", bytes(bits.body))) : NULL;
}
static NSError *failure(OSStatus code, NSString *text) {
  return [NSError errorWithDomain:NSOSStatusErrorDomain code:code userInfo:@{NSLocalizedDescriptionKey : text}];
}
static void fail(CFErrorRef *error, OSStatus code, NSString *text) {
  if (error) *error = (CFErrorRef)CFBridgingRetain(failure(code, text));
}
SecKeyRef SecKeyCreateWithData(CFDataRef data, CFDictionaryRef attributes, CFErrorRef *error) {
  NSDictionary *a = (__bridge NSDictionary *)attributes;
  if (error) *error = NULL;
  id type = a[(__bridge id)kSecAttrKeyType], kind = a[(__bridge id)kSecAttrKeyClass];
  __APXKey *k = key([type description], [kind description] ?: @"0", (__bridge NSData *)data);
  if (!k) fail(error, errSecParam, @"The data is not a key of the given type and class");
  return (SecKeyRef)CFBridgingRetain(k);
}
CFDataRef SecKeyCopyExternalRepresentation(SecKeyRef k, CFErrorRef *error) {
  if (error) *error = NULL;
  return k ? (CFDataRef)CFBridgingRetain(KEY(k)->_data) : NULL;
}
CFDictionaryRef SecKeyCopyAttributes(SecKeyRef k) {
  if (!k) return NULL;
  return (CFDictionaryRef)CFBridgingRetain(@{
    (__bridge id)kSecAttrKeyType : KEY(k)->_type, (__bridge id)kSecAttrKeyClass : KEY(k)->_kind,
    (__bridge id)kSecAttrKeySizeInBits : @(KEY(k)->_bits), (__bridge id)kSecAttrEffectiveKeySize : @(KEY(k)->_bits),
    (__bridge id)kSecValueData : KEY(k)->_data
  });
}
size_t SecKeyGetBlockSize(SecKeyRef k) { return k ? (KEY(k)->_bits + 7) / 8 : 0; }
SecKeyRef SecKeyCopyPublicKey(SecKeyRef k) {
  if (!k) return NULL;
  if ([KEY(k)->_kind isEqual:@"0"]) return (SecKeyRef)CFRetain(k);
  if ([KEY(k)->_type isEqual:@"73"] && [KEY(k)->_kind isEqual:@"1"])
    return (SecKeyRef)CFBridgingRetain(
        key(@"73", @"0", [KEY(k)->_data subdataWithRange:NSMakeRange(0, KEY(k)->_data.length / 3 * 2 + 1)]));
  apx_gap("SecKeyCopyPublicKey of an RSA private key");
  return NULL;
}
static void *unimplemented(const char *what, CFErrorRef *error) {
  apx_gap(what);
  fail(error, errSecUnimplemented, @"This runner does not compute with keys");
  return NULL;
}
SecKeyRef SecKeyCreateRandomKey(CFDictionaryRef parameters, CFErrorRef *error) {
  return unimplemented("SecKeyCreateRandomKey", error);
}
OSStatus SecKeyGeneratePair(CFDictionaryRef parameters, SecKeyRef *publicKey, SecKeyRef *privateKey) {
  apx_gap("SecKeyGeneratePair");
  return errSecUnimplemented;
}
CFDataRef SecKeyCreateSignature(SecKeyRef k, SecKeyAlgorithm algorithm, CFDataRef data, CFErrorRef *error) {
  return unimplemented("SecKeyCreateSignature", error);
}
Boolean SecKeyVerifySignature(SecKeyRef k, SecKeyAlgorithm algorithm, CFDataRef data, CFDataRef signature,
                              CFErrorRef *error) {
  return unimplemented("SecKeyVerifySignature", error) != NULL;
}
CFDataRef SecKeyCreateEncryptedData(SecKeyRef k, SecKeyAlgorithm algorithm, CFDataRef data, CFErrorRef *error) {
  return unimplemented("SecKeyCreateEncryptedData", error);
}
CFDataRef SecKeyCreateDecryptedData(SecKeyRef k, SecKeyAlgorithm algorithm, CFDataRef data, CFErrorRef *error) {
  return unimplemented("SecKeyCreateDecryptedData", error);
}
Boolean SecKeyIsAlgorithmSupported(SecKeyRef k, SecKeyOperationType operation, SecKeyAlgorithm algorithm) {
  return false;
}

// ---- Certificates ----
// These two classes are in Foundation/net/SecTrust.m.
@interface __APXCertificate : NSObject
@end
@interface __APXTrust : NSObject
@end
@implementation __APXCertificate (TypeID)
- (CFTypeID)_cfTypeID { return SecCertificateGetTypeID(); }
@end
@implementation __APXTrust (TypeID)
- (CFTypeID)_cfTypeID { return SecTrustGetTypeID(); }
@end
CFTypeID SecCertificateGetTypeID(void) { return (CFTypeID)(__bridge void *)[__APXCertificate class]; }
CFTypeID SecTrustGetTypeID(void) { return (CFTypeID)(__bridge void *)[__APXTrust class]; }
CFStringRef SecCertificateCopySubjectSummary(SecCertificateRef certificate) {
  Fields f;
  if (!certificate || !fields(CFBridgingRelease(SecCertificateCopyData(certificate)), &f)) return NULL;
  static const uint8_t order[] = {3, 11, 10};  // common name, organizational unit, organization
  for (size_t i = 0; i < sizeof order; i++) {
    NSString *s = nameOf(f.subject, order[i]);
    if (s.length) return (CFStringRef)CFBridgingRetain(s);
  }
  return NULL;
}
OSStatus SecCertificateCopyCommonName(SecCertificateRef certificate, CFStringRef *name) {
  if (!certificate || !name) return errSecParam;
  Fields f;
  *name = NULL;
  if (!fields(CFBridgingRelease(SecCertificateCopyData(certificate)), &f)) return errSecDecode;
  *name = (CFStringRef)CFBridgingRetain(nameOf(f.subject, 3));
  return *name ? errSecSuccess : errSecInternalError;
}
CFDataRef SecCertificateCopySerialNumberData(SecCertificateRef certificate, CFErrorRef *error) {
  Fields f;
  if (error) *error = NULL;
  if (certificate && fields(CFBridgingRelease(SecCertificateCopyData(certificate)), &f))
    return (CFDataRef)CFBridgingRetain(bytes(f.serial));
  fail(error, errSecDecode, @"The certificate cannot be read");
  return NULL;
}
CFDataRef SecCertificateCopySerialNumber(SecCertificateRef certificate) {
  return SecCertificateCopySerialNumberData(certificate, NULL);
}
SecKeyRef SecCertificateCopyKey(SecCertificateRef certificate) {
  return certificate ? keyOf(CFBridgingRelease(SecCertificateCopyData(certificate))) : NULL;
}
SecKeyRef SecCertificateCopyPublicKey(SecCertificateRef certificate) { return SecCertificateCopyKey(certificate); }
SecKeyRef SecTrustCopyKey(SecTrustRef trust) {
  return trust && SecTrustGetCertificateCount(trust) ? SecCertificateCopyKey(SecTrustGetCertificateAtIndex(trust, 0))
                                                     : NULL;
}
SecKeyRef SecTrustCopyPublicKey(SecTrustRef trust) { return SecTrustCopyKey(trust); }
OSStatus SecTrustCreateWithCertificates(CFTypeRef certificates, CFTypeRef policies, SecTrustRef *trust) {
  if (!certificates || !trust) return errSecParam;
  id all = (__bridge id)certificates;
  if (![all isKindOfClass:[NSArray class]]) all = @[ all ];
  NSMutableArray *ders = [NSMutableArray array];
  for (id c in all) [ders addObject:CFBridgingRelease(SecCertificateCopyData((__bridge SecCertificateRef)c))];
  if (!ders.count) return errSecParam;
  apx_gap("SecTrustCreateWithCertificates: evaluating a chain that did not come from a connection (it is trusted)");
  *trust = (SecTrustRef)APXTrustCreate(ders, @"");
  return errSecSuccess;
}
OSStatus SecTrustSetAnchorCertificatesOnly(SecTrustRef trust, Boolean only) {
  if (!only)
    SecTrustSetAnchorCertificates(trust, NULL);  // the system's roots count again, and those have accepted the chain
  return errSecSuccess;
}
