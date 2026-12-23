#ifndef APX_SECKEY_H
#define APX_SECKEY_H
#include <Security/SecBase.h>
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
typedef CFStringRef SecKeyAlgorithm;
CF_EXTERN_C_BEGIN
extern const SecKeyAlgorithm kSecKeyAlgorithmRSASignatureMessagePKCS1v15SHA256,
    kSecKeyAlgorithmRSASignatureDigestPKCS1v15SHA256, kSecKeyAlgorithmRSAEncryptionPKCS1,
    kSecKeyAlgorithmRSAEncryptionOAEPSHA1, kSecKeyAlgorithmRSAEncryptionOAEPSHA256,
    kSecKeyAlgorithmECDSASignatureMessageX962SHA256, kSecKeyAlgorithmECDSASignatureDigestX962SHA256,
    kSecKeyAlgorithmECIESEncryptionCofactorX963SHA256AESGCM;
extern const CFStringRef kSecPrivateKeyAttrs, kSecPublicKeyAttrs;
CFTypeID SecKeyGetTypeID(void);
SecKeyRef SecKeyCreateWithData(CFDataRef keyData, CFDictionaryRef attributes, CFErrorRef *error);
CFDataRef SecKeyCopyExternalRepresentation(SecKeyRef key, CFErrorRef *error);
CFDictionaryRef SecKeyCopyAttributes(SecKeyRef key);
size_t SecKeyGetBlockSize(SecKeyRef key);
SecKeyRef SecKeyCopyPublicKey(SecKeyRef key);
SecKeyRef SecKeyCreateRandomKey(CFDictionaryRef parameters, CFErrorRef *error);
OSStatus SecKeyGeneratePair(CFDictionaryRef parameters, SecKeyRef *publicKey, SecKeyRef *privateKey);
CFDataRef SecKeyCreateSignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef dataToSign, CFErrorRef *error);
Boolean SecKeyVerifySignature(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef signedData, CFDataRef signature,
                              CFErrorRef *error);
CFDataRef SecKeyCreateEncryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef plaintext, CFErrorRef *error);
CFDataRef SecKeyCreateDecryptedData(SecKeyRef key, SecKeyAlgorithm algorithm, CFDataRef ciphertext, CFErrorRef *error);
Boolean SecKeyIsAlgorithmSupported(SecKeyRef key, SecKeyOperationType operation, SecKeyAlgorithm algorithm);
CF_EXTERN_C_END
#endif
