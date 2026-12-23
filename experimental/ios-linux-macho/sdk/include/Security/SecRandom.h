#ifndef APX_SECRANDOM_H
#define APX_SECRANDOM_H
#include <Security/SecBase.h>
typedef const struct __SecRandom *SecRandomRef;
CF_EXTERN_C_BEGIN
extern const SecRandomRef kSecRandomDefault;
int SecRandomCopyBytes(SecRandomRef rnd, size_t count, void *bytes) __attribute__((warn_unused_result));
CF_EXTERN_C_END
#endif
