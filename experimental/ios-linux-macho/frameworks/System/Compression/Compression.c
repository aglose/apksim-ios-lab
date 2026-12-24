// Apple's COMPRESSION_ZLIB documentation specifies raw DEFLATE with level 5 and a 32 KiB window.
// Keep zlib's state between calls, including when only the output buffer changes.
#include <compression.h>
#include <limits.h>
#include <stdlib.h>
#include <zlib.h>
#include "apx.h"

typedef struct {
  z_stream z;
  int encode;
} Stream;

static int supported(compression_algorithm algorithm) {
  if (algorithm == COMPRESSION_ZLIB) return 1;
  apx_gap("Compression: only COMPRESSION_ZLIB is supported");
  return 0;
}

// zlib allocates its own working storage.
size_t compression_encode_scratch_buffer_size(compression_algorithm algorithm) { supported(algorithm); return 0; }
size_t compression_decode_scratch_buffer_size(compression_algorithm algorithm) { supported(algorithm); return 0; }

compression_status compression_stream_init(compression_stream *s, compression_stream_operation op, compression_algorithm algorithm) {
  if (!s || !supported(algorithm) || (op != COMPRESSION_STREAM_ENCODE && op != COMPRESSION_STREAM_DECODE))
    return COMPRESSION_STATUS_ERROR;
  Stream *st = calloc(1, sizeof *st);
  if (!st) return COMPRESSION_STATUS_ERROR;
  st->encode = op == COMPRESSION_STREAM_ENCODE;
  int status = st->encode ? deflateInit2(&st->z, 5, Z_DEFLATED, -15, 8, Z_DEFAULT_STRATEGY) : inflateInit2(&st->z, -15);
  if (status != Z_OK) {
    free(st);
    return COMPRESSION_STATUS_ERROR;
  }
  *s = (compression_stream){.state = st};
  return COMPRESSION_STATUS_OK;
}

compression_status compression_stream_destroy(compression_stream *s) {
  if (!s || !s->state) return COMPRESSION_STATUS_ERROR;
  Stream *st = s->state;
  if (st->encode) deflateEnd(&st->z);
  else inflateEnd(&st->z);
  free(st);
  s->state = NULL;
  return COMPRESSION_STATUS_OK;
}

compression_status compression_stream_process(compression_stream *s, int flags) {
  if (!s || !s->state || (!s->src_ptr && s->src_size) || !s->dst_ptr || (flags & ~COMPRESSION_STREAM_FINALIZE))
    return COMPRESSION_STATUS_ERROR;
  Stream *st = s->state;
  z_stream *z = &st->z;
  while (s->dst_size) {
    // zlib's counters are narrower than the application's.
    uInt input = s->src_size > UINT_MAX ? UINT_MAX : (uInt)s->src_size;
    uInt output = s->dst_size > UINT_MAX ? UINT_MAX : (uInt)s->dst_size;
    z->next_in = (Bytef *)s->src_ptr;
    z->avail_in = input;
    z->next_out = s->dst_ptr;
    z->avail_out = output;
    int flush = flags && input == s->src_size ? Z_FINISH : Z_NO_FLUSH;
    int status = st->encode ? deflate(z, flush) : inflate(z, flush);
    if (input != z->avail_in) s->src_ptr += input - z->avail_in;
    s->src_size -= input - z->avail_in;
    s->dst_ptr += output - z->avail_out;
    s->dst_size -= output - z->avail_out;
    if (status == Z_STREAM_END) return COMPRESSION_STATUS_END;
    if (status != Z_OK && status != Z_BUF_ERROR) return COMPRESSION_STATUS_ERROR;
    if (!s->src_size && !flags) break;
    if (input == z->avail_in && output == z->avail_out) return COMPRESSION_STATUS_ERROR;
  }
  return COMPRESSION_STATUS_OK;
}

static size_t buffer(uint8_t *dst, size_t cap, const uint8_t *src, size_t n, compression_algorithm a, compression_stream_operation op) {
  compression_stream s;
  if (compression_stream_init(&s, op, a) != COMPRESSION_STATUS_OK) return 0;
  s.src_ptr = src;
  s.src_size = n;
  s.dst_ptr = dst;
  s.dst_size = cap;
  compression_status status = compression_stream_process(&s, COMPRESSION_STREAM_FINALIZE);
  // CheckCompression on macOS needs one byte of headroom to finish encoding.
  if (op == COMPRESSION_STREAM_ENCODE && !s.dst_size) status = COMPRESSION_STATUS_ERROR;
  compression_stream_destroy(&s);
  if (status == COMPRESSION_STATUS_ERROR || (op == COMPRESSION_STREAM_ENCODE && status != COMPRESSION_STATUS_END)) return 0;
  return cap - s.dst_size;
}

size_t compression_encode_buffer(uint8_t *dst, size_t cap, const uint8_t *src, size_t n, void *scratch, compression_algorithm a) {
  return buffer(dst, cap, src, n, a, COMPRESSION_STREAM_ENCODE);
}
size_t compression_decode_buffer(uint8_t *dst, size_t cap, const uint8_t *src, size_t n, void *scratch, compression_algorithm a) {
  return buffer(dst, cap, src, n, a, COMPRESSION_STREAM_DECODE);
}
