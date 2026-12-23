#ifndef APX_SECPOLICY_H
#define APX_SECPOLICY_H
#include <Security/SecBase.h>
CF_EXTERN_C_BEGIN
extern const CFStringRef kSecPolicyAppleX509Basic, kSecPolicyAppleSSL, kSecPolicyOid, kSecPolicyName;
SecPolicyRef SecPolicyCreateSSL(Boolean server, CFStringRef hostname);
SecPolicyRef SecPolicyCreateBasicX509(void);
CF_EXTERN_C_END
#endif
