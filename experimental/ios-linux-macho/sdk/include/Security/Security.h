// The part of Security.framework that certificate pinning uses. There is no keychain.
#ifndef APX_SECURITY_H
#define APX_SECURITY_H
#include <CoreFoundation/CoreFoundation.h>
#include <CoreFoundation/CFData.h>
#include <CoreFoundation/CFError.h>
typedef int32_t OSStatus;
typedef struct __SecTrust *SecTrustRef;
typedef struct __SecCertificate *SecCertificateRef;
typedef const struct CF_BRIDGED_TYPE(id) __SecPolicy *SecPolicyRef;
typedef struct __SecKey *SecKeyRef;
typedef uint32_t SecTrustResultType;
enum {
  kSecTrustResultInvalid = 0,
  kSecTrustResultProceed = 1,
  kSecTrustResultDeny = 3,
  kSecTrustResultUnspecified = 4,
  kSecTrustResultRecoverableTrustFailure = 5,
  kSecTrustResultFatalTrustFailure = 6,
  kSecTrustResultOtherError = 7
};
enum { errSecSuccess = 0, errSecUnimplemented = -4, errSecParam = -50 };
CF_EXTERN_C_BEGIN
bool SecTrustEvaluateWithError(SecTrustRef trust, CFErrorRef *error);
OSStatus SecTrustEvaluate(SecTrustRef trust, SecTrustResultType *result);
OSStatus SecTrustGetTrustResult(SecTrustRef trust, SecTrustResultType *result);
OSStatus SecTrustSetPolicies(SecTrustRef trust, CFTypeRef policies);
OSStatus SecTrustSetAnchorCertificates(SecTrustRef trust, CFArrayRef anchorCertificates);
CFIndex SecTrustGetCertificateCount(SecTrustRef trust);
SecCertificateRef SecTrustGetCertificateAtIndex(SecTrustRef trust, CFIndex ix);
CFArrayRef SecTrustCopyCertificateChain(SecTrustRef trust);
SecPolicyRef SecPolicyCreateSSL(Boolean server, CFStringRef hostname);
SecPolicyRef SecPolicyCreateBasicX509(void);
SecCertificateRef SecCertificateCreateWithData(CFAllocatorRef allocator, CFDataRef data);
CFDataRef SecCertificateCopyData(SecCertificateRef certificate);
CF_EXTERN_C_END
#endif
