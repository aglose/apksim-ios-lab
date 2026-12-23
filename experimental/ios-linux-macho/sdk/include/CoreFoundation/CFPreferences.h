#ifndef APX_CFPREFERENCES_H
#define APX_CFPREFERENCES_H
#include <CoreFoundation/CFString.h>
CF_EXTERN_C_BEGIN
extern const CFStringRef kCFPreferencesCurrentApplication, kCFPreferencesAnyApplication;
CFPropertyListRef CFPreferencesCopyAppValue(CFStringRef key, CFStringRef applicationID);
void CFPreferencesSetAppValue(CFStringRef key, CFPropertyListRef value, CFStringRef applicationID);
Boolean CFPreferencesAppSynchronize(CFStringRef applicationID);
Boolean CFPreferencesGetAppBooleanValue(CFStringRef key, CFStringRef applicationID, Boolean *keyExistsAndHasValidFormat);
CFIndex CFPreferencesGetAppIntegerValue(CFStringRef key, CFStringRef applicationID, Boolean *keyExistsAndHasValidFormat);
CF_EXTERN_C_END
#endif
