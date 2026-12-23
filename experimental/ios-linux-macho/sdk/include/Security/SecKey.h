#ifndef APX_SECKEY_H
#define APX_SECKEY_H
#include <Security/SecBase.h>
CF_ASSUME_NONNULL_BEGIN
CF_IMPLICIT_BRIDGING_ENABLED
// Public keys of certificates and their external form (what pinning compares). Making keys, signing and encrypting are
// reported as gaps.
typedef uint32_t SecPadding;
enum {
  kSecPaddingNone = 0,
  kSecPaddingPKCS1 = 1,
  kSecPaddingOAEP = 2,
  kSecPaddingPKCS1SHA1 = 0x8002,
  kSecPaddingPKCS1SHA256 = 0x8004,
};
typedef CFIndex SecKeyOperationType;
enum {
  kSecKeyOperationTypeSign = 0,
  kSecKeyOperationTypeVerify = 1,
  kSecKeyOperationTypeEncrypt = 2,
  kSecKeyOperationTypeDecrypt = 3,
  kSecKeyOperationTypeKeyExchange = 4,
};
typedef CFStringRef SecKeyAlgorithm CF_TYPED_ENUM;
CF_EXTERN_C_BEGIN
extern const SecKeyAlgorithm kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256,
    kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA256, kSecKeyAlgorithmRSAEncryptionPKCS1,
    kSecKeyAlgorithmRSAEncryptionOAEPSHA1, kSecKeyAlgorithmRSAEncryptionOAEPSHA256,
    kSecKeyAlgorithmECDSASignatureMessageX962SHA256, kSecKeyAlgorithmECDSASignatureDigestX962SHA256,
    kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM;
extern const CFStringRef kSecPrivateKeyAttrs, kSecPublicKeyAttrs;
CFTypeID SecKeyGetTypeID(void);
SecKeyRef _Nullable SecKeyCreateWithData(CFDataRef keyData, CFDictionaryRef attributes, CFErrorRef *error);
CFDataRef _Nullable SecKeyCopyExternalRepresentation(SecKeyRef key, CFErrorRef *error);
CFDictionaryRef _Nullable SecKeyCopyAttributes(SecKeyRef key);
size_t SecKeyGetBlockSize(SecKeyRef key);
SecKeyRef _Nullable SecKeyCopyPublicKey(SecKeyRef key);
SecKeyRef _Nullable SecKeyCreateRandomKey(CFDictionaryRef parameters, CFErrorRef *error);
OSStatus SecKeyGeneratePair(CFDictionaryRef parameters, SecKeyRef _Nullable *_Nullable CF_RETURNS_RETAINED publicKey, SecKeyRef _Nullable *_Nullable CF_RETURNS_RETAINED privateKey);
CFDataRef _Nullable SecKeyCreateSignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef dataToSign, CFErrorRef *error);
Boolean SecKeyVerifySignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef signedData, CFDataRef signature,
                              CFErrorRef *error);
CFDataRef _Nullable SecKeyCreateEncryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef plaintext, CFErrorRef *error);
CFDataRef _Nullable SecKeyCreateDecryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef ciphertext, CFErrorRef *error);
Boolean SecKeyIsAlgorithmSupported(SecKeyRef key, SecKeyOperationType operation, SecKeyAlgorithm algorithm);
CF_EXTERN_C_END
CF_IMPLICIT_BRIDGING_DISABLED
CF_ASSUME_NONNULL_END
#endif
