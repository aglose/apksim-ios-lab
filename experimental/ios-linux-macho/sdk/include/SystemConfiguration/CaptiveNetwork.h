#ifndef APX_CAPTIVENETWORK_H
#define APX_CAPTIVENETWORK_H
#include <CoreFoundation/CoreFoundation.h>
CF_EXTERN_C_BEGIN
extern const CFStringRef kCNNetworkInfoKeySSIDData, kCNNetworkInfoKeySSID, kCNNetworkInfoKeyBSSID;
CFArrayRef CNCopySupportedInterfaces(void);
CFDictionaryRef CNCopyCurrentNetworkInfo(CFStringRef interfaceName);
CF_EXTERN_C_END
#endif
