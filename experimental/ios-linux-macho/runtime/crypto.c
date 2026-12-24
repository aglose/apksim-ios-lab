// CryptoKit's operations stay in libcrypto. Buffers belong to the caller and never outlive the call.
#include "../sdk/include/CryptoKit/Bridge.h"
#include <limits.h>
#include <openssl/evp.h>
#include <openssl/ec.h>
#include <openssl/kdf.h>
#include <openssl/rand.h>

void *apx_hash_new(const char *name) {
  EVP_MD_CTX *ctx = EVP_MD_CTX_new();
  if (ctx && EVP_DigestInit_ex(ctx, EVP_get_digestbyname(name), NULL) == 1) return ctx;
  EVP_MD_CTX_free(ctx);
  return NULL;
}

void *apx_hash_copy(void *ctx) {
  EVP_MD_CTX *copy = EVP_MD_CTX_new();
  if (copy && EVP_MD_CTX_copy_ex(copy, ctx) == 1) return copy;
  EVP_MD_CTX_free(copy);
  return NULL;
}

void apx_hash_free(void *ctx) { EVP_MD_CTX_free(ctx); }
int apx_hash_update(void *ctx, ApxBytes data) { return EVP_DigestUpdate(ctx, data.bytes, data.len); }
int apx_hash_final(void *ctx, void *out, size_t len) {
  unsigned int n;
  return EVP_MD_CTX_get_size(ctx) == (int)len && EVP_DigestFinal_ex(ctx, out, &n) == 1 && n == len;
}

static const void *bytes(ApxBytes b) { return b.len ? b.bytes : ""; }

int apx_hmac(const char *name, ApxBytes key, ApxBytes data, void *out, size_t len) {
  size_t n;
  return EVP_Q_mac(NULL, "HMAC", NULL, name, NULL, bytes(key), key.len, bytes(data), data.len, out, len, &n) && n == len;
}

int apx_hkdf(const char *name, ApxBytes key, ApxBytes salt, ApxBytes info, void *out, size_t len) {
  if (key.len > INT_MAX || salt.len > INT_MAX || info.len > INT_MAX) return 0;
  EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_id(EVP_PKEY_HKDF, NULL);
  size_t n = len;
  int ok = ctx && EVP_PKEY_derive_init(ctx) == 1 &&
           EVP_PKEY_CTX_set_hkdf_md(ctx, EVP_get_digestbyname(name)) == 1 &&
           EVP_PKEY_CTX_set1_hkdf_key(ctx, bytes(key), key.len) == 1 &&
           EVP_PKEY_CTX_set1_hkdf_salt(ctx, bytes(salt), salt.len) == 1 &&
           EVP_PKEY_CTX_add1_hkdf_info(ctx, bytes(info), info.len) == 1 &&
           EVP_PKEY_derive(ctx, out, &n) == 1 && n == len;
  EVP_PKEY_CTX_free(ctx);
  return ok;
}

int apx_random_bytes(void *out, size_t len) { return RAND_bytes_ex(NULL, out, len, 0); }
int apx_equal_bytes(ApxBytes a, ApxBytes b) {
  return a.len == b.len && !CRYPTO_memcmp(bytes(a), bytes(b), a.len);
}

// Both AEADs output one byte per input byte. Never hand unauthenticated plaintext back to the app.
int apx_aead(int seal, int chacha, ApxBytes key, ApxBytes nonce, ApxBytes aad, ApxBytes data, void *out, void *tag) {
  if (nonce.len > INT_MAX || data.len > INT_MAX || aad.len > INT_MAX) return 0;
  const EVP_CIPHER *cipher = chacha ? EVP_chacha20_poly1305() :
                             key.len == 16 ? EVP_aes_128_gcm() : key.len == 24 ? EVP_aes_192_gcm() : EVP_aes_256_gcm();
  if (!cipher || (size_t)EVP_CIPHER_get_key_length(cipher) != key.len) return 0;
  EVP_CIPHER_CTX *ctx = EVP_CIPHER_CTX_new();
  int n = 0;
  unsigned char last[EVP_MAX_BLOCK_LENGTH];
  int ok = ctx && EVP_CipherInit_ex(ctx, cipher, NULL, NULL, NULL, seal) == 1 &&
           EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_SET_IVLEN, nonce.len, NULL) == 1 &&
           EVP_CipherInit_ex(ctx, NULL, NULL, key.bytes, nonce.bytes, seal) == 1 &&
           (seal || EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_SET_TAG, 16, tag) == 1) &&
           (!aad.len || EVP_CipherUpdate(ctx, NULL, &n, aad.bytes, aad.len) == 1) &&
           (!data.len || (EVP_CipherUpdate(ctx, out, &n, data.bytes, data.len) == 1 && n == (int)data.len)) &&
           EVP_CipherFinal_ex(ctx, last, &n) == 1 && n == 0 &&
           (!seal || EVP_CIPHER_CTX_ctrl(ctx, EVP_CTRL_AEAD_GET_TAG, 16, tag) == 1);
  EVP_CIPHER_CTX_free(ctx);
  if (!ok && data.len) OPENSSL_cleanse(out, data.len);
  return ok;
}

int apx_ed25519_verify(ApxBytes key, ApxBytes signature, ApxBytes data) {
  EVP_PKEY *p = EVP_PKEY_new_raw_public_key(EVP_PKEY_ED25519, NULL, key.bytes, key.len);
  EVP_MD_CTX *ctx = EVP_MD_CTX_new();
  int ok = ctx && p && EVP_DigestVerifyInit(ctx, NULL, NULL, NULL, p) == 1 &&
           EVP_DigestVerify(ctx, bytes(signature), signature.len, bytes(data), data.len) == 1;
  EVP_MD_CTX_free(ctx);
  EVP_PKEY_free(p);
  return ok;
}

int apx_ed25519_sign(ApxBytes key, ApxBytes data, void *signature) {
  EVP_PKEY *p = EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519, NULL, key.bytes, key.len);
  EVP_MD_CTX *ctx = EVP_MD_CTX_new();
  size_t n = 64;
  int ok = ctx && p && EVP_DigestSignInit(ctx, NULL, NULL, NULL, p) == 1 &&
           EVP_DigestSign(ctx, signature, &n, bytes(data), data.len) == 1 && n == 64;
  EVP_MD_CTX_free(ctx);
  EVP_PKEY_free(p);
  return ok;
}

int apx_ed25519_public(ApxBytes key, void *out) {
  EVP_PKEY *p = EVP_PKEY_new_raw_private_key(EVP_PKEY_ED25519, NULL, key.bytes, key.len);
  size_t n = 32;
  int ok = p && EVP_PKEY_get_raw_public_key(p, out, &n) == 1 && n == 32;
  EVP_PKEY_free(p);
  return ok;
}

// X9.63 uncompressed point for a fixed-width raw signing key.
int apx_ec_public(ApxBytes key, void *out) {
  int curve = key.len == 32 ? NID_X9_62_prime256v1 : key.len == 48 ? NID_secp384r1 : key.len == 66 ? NID_secp521r1 : 0;
  if (!curve) return 0;
  EC_GROUP *g = EC_GROUP_new_by_curve_name(curve);
  EC_POINT *p = g ? EC_POINT_new(g) : NULL;
  BIGNUM *d = BN_bin2bn(key.bytes, key.len, NULL);
  size_t n = 1 + 2 * key.len;
  int ok = p && d && !BN_is_zero(d) && BN_cmp(d, EC_GROUP_get0_order(g)) < 0 &&
           EC_POINT_mul(g, p, d, NULL, NULL, NULL) == 1 &&
           EC_POINT_point2oct(g, p, POINT_CONVERSION_UNCOMPRESSED, out, n, NULL) == n;
  BN_clear_free(d);
  EC_POINT_free(p);
  EC_GROUP_free(g);
  return ok;
}

// CryptoKit presents fixed-width r || s. EVP signs and verifies DER.
#include <openssl/core_names.h>
#include <openssl/param_build.h>

static EVP_PKEY *p256_key(ApxBytes key, int private_key) {
  if (key.len != (private_key ? 97 : 65) || *(const unsigned char *)key.bytes != 4) return NULL;
  OSSL_PARAM_BLD *builder = OSSL_PARAM_BLD_new();
  EVP_PKEY_CTX *ctx = EVP_PKEY_CTX_new_from_name(NULL, "EC", NULL);
  BIGNUM *d = private_key ? BN_bin2bn((const unsigned char *)key.bytes + 65, 32, NULL) : NULL;
  OSSL_PARAM *params = NULL;
  EVP_PKEY *p = NULL;
  if (builder && ctx && OSSL_PARAM_BLD_push_utf8_string(builder, OSSL_PKEY_PARAM_GROUP_NAME, "prime256v1", 0) &&
      OSSL_PARAM_BLD_push_octet_string(builder, OSSL_PKEY_PARAM_PUB_KEY, key.bytes, 65) &&
      (!private_key || (d && OSSL_PARAM_BLD_push_BN(builder, OSSL_PKEY_PARAM_PRIV_KEY, d))) &&
      (params = OSSL_PARAM_BLD_to_param(builder)) && EVP_PKEY_fromdata_init(ctx) == 1) {
    if (EVP_PKEY_fromdata(ctx, &p, private_key ? EVP_PKEY_KEYPAIR : EVP_PKEY_PUBLIC_KEY, params) != 1) {
      EVP_PKEY_free(p);
      p = NULL;
    }
  }
  OSSL_PARAM_free(params);
  OSSL_PARAM_BLD_free(builder);
  EVP_PKEY_CTX_free(ctx);
  BN_clear_free(d);
  return p;
}

int apx_p256_validate(ApxBytes point) {
  EVP_PKEY *p = p256_key(point, 0);
  EVP_PKEY_CTX *ctx = p ? EVP_PKEY_CTX_new(p, NULL) : NULL;
  int ok = ctx && EVP_PKEY_public_check(ctx) == 1;
  EVP_PKEY_CTX_free(ctx);
  EVP_PKEY_free(p);
  return ok;
}

int apx_p256_sign(ApxBytes key, ApxBytes message, void *signature) {
  EVP_PKEY *p = p256_key(key, 1);
  EVP_MD_CTX *ctx = EVP_MD_CTX_new();
  unsigned char der[80];
  const unsigned char *cursor = der;
  size_t n = sizeof der;
  ECDSA_SIG *sig = NULL;
  int ok = ctx && p && EVP_DigestSignInit(ctx, NULL, EVP_sha256(), NULL, p) == 1 &&
           EVP_DigestSign(ctx, der, &n, bytes(message), message.len) == 1 &&
           (sig = d2i_ECDSA_SIG(NULL, &cursor, n)) &&
           BN_bn2binpad(ECDSA_SIG_get0_r(sig), signature, 32) == 32 &&
           BN_bn2binpad(ECDSA_SIG_get0_s(sig), (unsigned char *)signature + 32, 32) == 32;
  ECDSA_SIG_free(sig);
  EVP_MD_CTX_free(ctx);
  EVP_PKEY_free(p);
  return ok;
}

int apx_p256_verify(ApxBytes point, ApxBytes message, ApxBytes signature) {
  if (signature.len != 64) return 0;
  EVP_PKEY *p = p256_key(point, 0);
  EVP_MD_CTX *ctx = EVP_MD_CTX_new();
  ECDSA_SIG *sig = ECDSA_SIG_new();
  BIGNUM *r = BN_bin2bn(signature.bytes, 32, NULL);
  BIGNUM *s = BN_bin2bn((const unsigned char *)signature.bytes + 32, 32, NULL);
  int ok = 0;
  if (sig && r && s && ECDSA_SIG_set0(sig, r, s)) {
    unsigned char *der = NULL;
    int n = i2d_ECDSA_SIG(sig, &der);
    ok = n > 0 && ctx && p && EVP_DigestVerifyInit(ctx, NULL, EVP_sha256(), NULL, p) == 1 &&
         EVP_DigestVerify(ctx, der, n, bytes(message), message.len) == 1;
    OPENSSL_free(der);
  } else {
    BN_free(r);
    BN_free(s);
  }
  ECDSA_SIG_free(sig);
  EVP_MD_CTX_free(ctx);
  EVP_PKEY_free(p);
  return ok;
}
