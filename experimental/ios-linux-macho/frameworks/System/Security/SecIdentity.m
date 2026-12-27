#import <Foundation/Foundation.h>
#include <Security/Security.h>
#include "apx.h"

const CFStringRef kSecImportExportPassphrase = CFSTR("passphrase"), kSecImportItemLabel = CFSTR("label"), kSecImportItemKeyID = CFSTR("keyid"), kSecImportItemTrust = CFSTR("trust"),
                  kSecImportItemCertChain = CFSTR("chain"), kSecImportItemIdentity = CFSTR("identity"), kSecSharedPassword = CFSTR("spwd");

OSStatus SecPKCS12Import(CFDataRef data, CFDictionaryRef options, CFArrayRef *items) {
  apx_gap("SecPKCS12Import");
  if (items) *items = NULL;
  return errSecUnimplemented;
}
// No identity can come from this library.
OSStatus SecIdentityCopyCertificate(SecIdentityRef identity, SecCertificateRef *certificate) { return errSecParam; }
OSStatus SecIdentityCopyPrivateKey(SecIdentityRef identity, SecKeyRef *key) { return errSecParam; }

static NSError *none(void) {
  apx_gap("Security: shared web credentials");
  return [NSError errorWithDomain:NSOSStatusErrorDomain code:errSecUnimplemented userInfo:nil];
}
void SecAddSharedWebCredential(CFStringRef domain, CFStringRef account, CFStringRef password, void (^completion)(CFErrorRef)) {
  NSError *error = none();
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ completion((__bridge CFErrorRef)error); });
}
void SecRequestSharedWebCredential(CFStringRef domain, CFStringRef account, void (^completion)(CFArrayRef, CFErrorRef)) {
  NSError *error = none();
  dispatch_async(dispatch_get_global_queue(0, 0), ^{ completion(NULL, (__bridge CFErrorRef)error); });
}
CFStringRef SecCreateSharedWebCredentialPassword(void) {  // as documented: four groups of three, parted by dashes
  static const char letters[] = "abcdefghkmnopqrstuvwxyABCDEFGHJKLMNPQRSTUVWXYZ23456789";
  char out[16];
  for (int i = 0; i < 15; i++) out[i] = i % 4 == 3 ? '-' : letters[arc4random_uniform(sizeof letters - 1)];
  out[15] = 0;
  return CFStringCreateWithCString(NULL, out, kCFStringEncodingASCII);
}
