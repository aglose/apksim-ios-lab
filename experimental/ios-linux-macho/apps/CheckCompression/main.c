#include <compression.h>
#include <assert.h>
#include <stdio.h>
#include <string.h>

// Each call gets one more source byte and just three bytes of output space.
static size_t stream(uint8_t *out, size_t cap, const uint8_t *in, size_t n, compression_stream_operation op) {
  compression_stream s;
  assert(compression_stream_init(&s, op, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK);
  assert(!s.src_size && !s.dst_size);
  s.src_ptr = in;
  s.dst_ptr = out;
  size_t provided = 0;
  for (size_t steps = 0; steps <= n + cap; steps++) {
    if (!s.src_size && provided < n) { s.src_size = 1; provided++; }
    size_t remaining = cap - (s.dst_ptr - out);
    assert(remaining > 0);
    s.dst_size = remaining > 3 ? 3 : remaining;
    uint8_t *end = s.dst_ptr + s.dst_size;
    compression_status status = compression_stream_process(&s, provided == n ? COMPRESSION_STREAM_FINALIZE : 0);
    assert(s.src_ptr + s.src_size == in + provided && s.dst_ptr + s.dst_size == end);
    assert(status != COMPRESSION_STATUS_ERROR);
    if (status == COMPRESSION_STATUS_END) {
      assert(!s.src_size && provided == n);
      size_t count = s.dst_ptr - out;
      assert(compression_stream_destroy(&s) == COMPRESSION_STATUS_OK);
      return count;
    }
  }
  assert(0);
}

int main(void) {
  assert(COMPRESSION_LZ4 == 0x100 && COMPRESSION_LZ4_RAW == 0x101 && COMPRESSION_ZLIB == 0x205);
  assert(COMPRESSION_LZMA == 0x306 && COMPRESSION_LZFSE == 0x801);
  assert(COMPRESSION_STREAM_ENCODE == 0 && COMPRESSION_STREAM_DECODE == 1 && COMPRESSION_STREAM_FINALIZE == 1);
  assert(COMPRESSION_STATUS_ERROR == -1 && COMPRESSION_STATUS_OK == 0 && COMPRESSION_STATUS_END == 1);
  uint8_t raw[] = {0x01, 5, 0, 0xfa, 0xff, 'h', 'e', 'l', 'l', 'o'};
  uint8_t text[] = "one two three one two three one two three";
  uint8_t packed[128], unpacked[128];
  assert(compression_decode_buffer(unpacked, sizeof unpacked, raw, sizeof raw, NULL, COMPRESSION_ZLIB) == 5);
  assert(!memcmp(unpacked, "hello", 5));
  assert(compression_decode_buffer(unpacked, 2, raw, sizeof raw, NULL, COMPRESSION_ZLIB) == 2);
  assert(!memcmp(unpacked, "he", 2));
  size_t len = compression_encode_buffer(packed, sizeof packed, text, sizeof text, NULL, COMPRESSION_ZLIB);
  assert(len && len < sizeof text);
  assert(!compression_encode_buffer(packed, 2, text, sizeof text, NULL, COMPRESSION_ZLIB));
  assert(!compression_encode_buffer(packed, len, text, sizeof text, NULL, COMPRESSION_ZLIB));
  assert(compression_encode_buffer(packed, len + 1, text, sizeof text, NULL, COMPRESSION_ZLIB) == len);
  assert(stream(unpacked, sizeof unpacked, packed, len, COMPRESSION_STREAM_DECODE) == sizeof text);
  assert(!memcmp(unpacked, text, sizeof text));
  len = stream(packed, sizeof packed, text, sizeof text, COMPRESSION_STREAM_ENCODE);
  memset(unpacked, 0, sizeof unpacked);
  assert(compression_decode_buffer(unpacked, sizeof unpacked, packed, len, NULL, COMPRESSION_ZLIB) == sizeof text);
  assert(!memcmp(unpacked, text, sizeof text));
  raw[0] = 7; // reserved block type
  assert(!compression_decode_buffer(unpacked, sizeof unpacked, raw, sizeof raw, NULL, COMPRESSION_ZLIB));
  puts("Compression OK");
  return 0;
}
