#ifndef APX_CFERROR_H
#define APX_CFERROR_H
#include <CoreFoundation/CFDictionary.h>
typedef struct CF_BRIDGED_TYPE(NSError) __CFError *CFErrorRef;
typedef CFStringRef CFErrorDomain;
CF_EXTERN_C_BEGIN
CFErrorRef CFErrorCreate(CFAllocatorRef allocator, CFErrorDomain domain, CFIndex code, CFDictionaryRef userInfo);
CFErrorDomain CFErrorGetDomain(CFErrorRef err);
CFIndex CFErrorGetCode(CFErrorRef err);
CFDictionaryRef CFErrorCopyUserInfo(CFErrorRef err);
CFStringRef CFErrorCopyDescription(CFErrorRef err);
CF_EXTERN_C_END
#endif
