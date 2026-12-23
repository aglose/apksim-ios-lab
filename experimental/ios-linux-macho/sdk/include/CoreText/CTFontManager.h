#ifndef CTFONTMANAGER_H
#define CTFONTMANAGER_H
#include <CoreText/CTFontDescriptor.h>
typedef enum CTFontManagerScope : uint32_t {
  kCTFontManagerScopeNone = 0,
  kCTFontManagerScopeProcess = 1,
  kCTFontManagerScopePersistent = 2,
} CTFontManagerScope;
typedef enum CTFontManagerError : CFIndex {
  kCTFontManagerErrorFileNotFound = 101,
  kCTFontManagerErrorUnrecognizedFormat = 103,
  kCTFontManagerErrorAlreadyRegistered = 105,
  kCTFontManagerErrorNotRegistered = 201,
} CTFontManagerError;
CG_BEGIN_AUDITED
CG_EXTERN const CFStringRef kCTFontManagerErrorDomain;
CG_EXTERN CFArrayRef CTFontManagerCopyAvailablePostScriptNames(void);
CG_EXTERN CFArrayRef CTFontManagerCopyAvailableFontFamilyNames(void);
CG_EXTERN CFArrayRef CTFontManagerCreateFontDescriptorsFromURL(CFURLRef fileURL);
CG_EXTERN CTFontDescriptorRef CTFontManagerCreateFontDescriptorFromData(CFDataRef data);
CG_EXTERN bool CTFontManagerRegisterFontsForURL(CFURLRef fontURL, CTFontManagerScope scope, CFErrorRef *error);
CG_EXTERN bool CTFontManagerUnregisterFontsForURL(CFURLRef fontURL, CTFontManagerScope scope, CFErrorRef *error);
CG_EXTERN bool CTFontManagerRegisterGraphicsFont(CGFontRef font, CFErrorRef *error);
CG_EXTERN bool CTFontManagerUnregisterGraphicsFont(CGFontRef font, CFErrorRef *error);
CG_END_AUDITED
#endif
