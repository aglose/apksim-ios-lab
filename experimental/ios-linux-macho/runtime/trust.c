// Certificate chains for SecTrust (frameworks/Foundation/net/SecTrust.m), checked by libcrypto, which libcurl brings along: found at run time,
// so that nothing here needs its headers.
#include <arpa/inet.h>
#include <curl/curl.h>
#include <dlfcn.h>
#include <pthread.h>
#include <time.h>

#include "host.h"

static void *lib;
static void open_lib(void) {
  lib = dlopen("libcrypto.so.3", RTLD_NOW | RTLD_LOCAL);
  if (!lib) lib = dlopen("libcrypto.so.1.1", RTLD_NOW | RTLD_LOCAL);
}
#define C(result, name, ...) ((result (*)(__VA_ARGS__))dlsym(lib, #name))

enum { SERVER = 2, PARTIAL_CHAIN = 0x80000, TRUSTED_FIRST = 0x8000, NEVER_CHECK_SUBJECT = 0x20 };

static void *read_certificate(const uint8_t *bytes, size_t length) {
  const unsigned char *p = bytes;
  return C(void *, d2i_X509, void **, const unsigned char **, long)(NULL, &p, (long)length);
}

int apx_trust_check(const ApxTrust *t, uint8_t **chain, size_t *lengths, int *count) {
  static pthread_once_t once = PTHREAD_ONCE_INIT;
  pthread_once(&once, open_lib);
  *chain = NULL, *count = 0;
  if (!lib) return -1;
  int error = 1;  // unspecified
  void *leaf = NULL, *others = C(void *, OPENSSL_sk_new_null, void)(), *store = C(void *, X509_STORE_new, void)(), *ctx = C(void *, X509_STORE_CTX_new, void)();
  void (*drop)(void *) = C(void, X509_free, void *);
  const uint8_t *p = t->certificates;
  for (int i = 0; i < t->count; p += t->lengths[i++]) {
    void *c = read_certificate(p, t->lengths[i]);
    if (!c && !i) goto done;
    if (!i) leaf = c;
    else if (c) C(int, OPENSSL_sk_push, void *, const void *)(others, c);
  }
  p = t->anchors;
  for (int i = 0; i < t->anchor_count; p += t->anchor_lengths[i++]) {
    void *c = read_certificate(p, t->anchor_lengths[i]);
    if (c) C(int, X509_STORE_add_cert, void *, void *)(store, c), drop(c);
  }
  if (t->system) {
    const curl_version_info_data *built = curl_version_info(CURLVERSION_NOW);
    C(int, X509_STORE_load_locations, void *, const char *, const char *)(store, apx_param("caCert"), built->capath ? built->capath : "/etc/ssl/certs");
  }
  if (!leaf || !C(int, X509_STORE_CTX_init, void *, void *, void *, void *)(ctx, store, leaf, others)) goto done;
  void *param = C(void *, X509_STORE_CTX_get0_param, void *)(ctx);
  C(int, X509_VERIFY_PARAM_set_flags, void *, unsigned long)(param, PARTIAL_CHAIN | TRUSTED_FIRST);  // an anchor need not be a root
  C(void, X509_VERIFY_PARAM_set_time, void *, time_t)(param, (time_t)t->when);
  if (t->tls) C(int, X509_VERIFY_PARAM_set_purpose, void *, int)(param, SERVER);
  if (t->host && *t->host) {
    uint8_t address[16];
    if (inet_pton(AF_INET, t->host, address) == 1 || inet_pton(AF_INET6, t->host, address) == 1) C(int, X509_VERIFY_PARAM_set1_ip_asc, void *, const char *)(param, t->host);
    else {
      C(int, X509_VERIFY_PARAM_set1_host, void *, const char *, size_t)(param, t->host, 0);
      C(void, X509_VERIFY_PARAM_set_hostflags, void *, unsigned)(param, NEVER_CHECK_SUBJECT);  // since iOS 13 the name must be an alternative name
    }
  }
  int ok = C(int, X509_verify_cert, void *)(ctx);
  error = ok == 1 ? 0 : C(int, X509_STORE_CTX_get_error, void *)(ctx);
  if (ok != 1 && !error) error = 1;
  void *built = C(void *, X509_STORE_CTX_get0_chain, void *)(ctx);
  int n = built ? C(int, OPENSSL_sk_num, const void *)(built) : 0;
  int (*write)(const void *, unsigned char **) = C(int, i2d_X509, const void *, unsigned char **);
  size_t total = 0;
  bool anchored = false;
  void *last = NULL;
  for (int i = 0; i < n && i < APX_TRUST_CHAIN && !anchored; i++) {  // an anchor ends the path: what the peer sent beyond it was not needed
    void *c = C(void *, OPENSSL_sk_value, const void *, int)(built, i);
    // A path that failed was put together by names: it goes as far as the signatures do.
    void *key = C(void *, X509_get0_pubkey, const void *)(c);
    if (error && last && C(int, X509_verify, void *, void *)(last, key) != 1) break;
    last = c;
    int size = write(c, NULL);
    uint8_t *bigger = size > 0 ? realloc(*chain, total + (size_t)size) : NULL;
    if (!bigger) break;
    unsigned char *to = bigger + total;
    write(c, &to);
    *chain = bigger, lengths[(*count)++] = (size_t)size, total += (size_t)size;
    p = t->anchors;
    for (int k = 0; k < t->anchor_count; p += t->anchor_lengths[k++])
      anchored = anchored || (t->anchor_lengths[k] == (size_t)size && !memcmp(p, bigger + total - size, (size_t)size));
  }
  if (!error && !anchored && !t->system) error = 1;
done:
  C(void, X509_STORE_CTX_free, void *)(ctx);
  C(void, X509_STORE_free, void *)(store);
  C(void, OPENSSL_sk_pop_free, void *, void (*)(void *))(others, drop);
  if (leaf) drop(leaf);
  C(void, ERR_clear_error, void)();
  return error;
}
