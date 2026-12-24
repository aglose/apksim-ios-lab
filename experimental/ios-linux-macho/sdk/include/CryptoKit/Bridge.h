// The Linux host owns the OpenSSL objects. No OpenSSL headers or ABI on the Mach-O side.
#pragma once
#include <stddef.h>
typedef struct { const void *bytes; size_t len; } ApxBytes;
void *apx_hash_new(const char *name);
void *apx_hash_copy(void *ctx);
void apx_hash_free(void *ctx);
int apx_hash_update(void *ctx, ApxBytes data);
int apx_hash_final(void *ctx, void *out, size_t len);
int apx_hmac(const char *name, ApxBytes key, ApxBytes data, void *out, size_t len);
int apx_hkdf(const char *name, ApxBytes key, ApxBytes salt, ApxBytes info, void *out, size_t len);
int apx_random_bytes(void *out, size_t len);
int apx_equal_bytes(ApxBytes a, ApxBytes b);
int apx_aead(int seal, int chacha, ApxBytes key, ApxBytes nonce, ApxBytes aad, ApxBytes data, void *out, void *tag);
int apx_ed25519_verify(ApxBytes key, ApxBytes signature, ApxBytes data);
int apx_ed25519_sign(ApxBytes key, ApxBytes data, void *signature);
int apx_ed25519_public(ApxBytes key, void *out);
int apx_ec_public(ApxBytes key, void *out);
int apx_p256_validate(ApxBytes point);
int apx_p256_sign(ApxBytes key, ApxBytes message, void *signature);
int apx_p256_verify(ApxBytes point, ApxBytes message, ApxBytes signature);
