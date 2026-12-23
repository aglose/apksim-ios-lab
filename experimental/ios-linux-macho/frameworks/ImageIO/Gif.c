#include "Gif.h"
#include <stdbool.h>
#include <stdlib.h>
#include <string.h>

typedef struct { const uint8_t *p, *end; } In;
static int byte(In *in) { return in->p < in->end ? *in->p++ : -1; }
static int word(In *in) {
  int a = byte(in), b = byte(in);
  return b < 0 ? -1 : a | b << 8;
}

// The data sub-blocks of an image as one bit stream.
typedef struct { In *in; int left; uint32_t bits; int count; bool ended; } Bits;
static int take(Bits *b, int n) {
  while (b->count < n) {
    if (b->left == 0) {
      b->left = byte(b->in);
      if (b->left <= 0) {
        b->ended = true;
        return -1;
      }
    }
    int v = byte(b->in);
    if (v < 0) {
      b->ended = true;
      return -1;
    }
    b->left--;
    b->bits |= (uint32_t)v << b->count;
    b->count += 8;
  }
  int v = b->bits & ((1u << n) - 1);
  b->bits >>= n;
  b->count -= n;
  return v;
}
static void skip_blocks(In *in) {
  for (int n; (n = byte(in)) > 0;) in->p = in->end - in->p < n ? in->end : in->p + n;
}

// LZW to n indexes; what is missing stays 0. Returns how many there were.
static size_t unpack(In *in, uint8_t *out, size_t n) {
  int least = byte(in);
  if (least < 1 || least > 8) return 0;
  static const int MAX = 4096;
  uint16_t *prefix = malloc(MAX * sizeof *prefix);
  uint8_t *suffix = malloc(MAX), *stack = malloc(MAX + 1);
  if (!prefix || !suffix || !stack) abort();
  int clear = 1 << least, stop = clear + 1, size = least + 1, next = stop + 1, old = -1, first = 0;
  for (int i = 0; i < clear; i++) prefix[i] = 0, suffix[i] = (uint8_t)i;
  Bits bits = {in, 0, 0, 0, false};
  size_t at = 0;
  while (at < n) {
    int code = take(&bits, size);
    if (code < 0 || code == stop) break;
    if (code == clear) {
      size = least + 1, next = stop + 1, old = -1;
      continue;
    }
    if (code > next || (old < 0 && code >= clear)) break;  // damaged
    int c = code, depth = 0;
    if (code == next) {
      if (old < 0) break;
      stack[depth++] = (uint8_t)first;
      c = old;
    }
    while (c >= clear && depth < MAX) stack[depth++] = suffix[c], c = prefix[c];
    first = suffix[c];
    stack[depth++] = (uint8_t)first;
    while (depth && at < n) out[at++] = stack[--depth];
    if (old >= 0 && next < MAX) {
      prefix[next] = (uint16_t)old, suffix[next] = (uint8_t)first;
      if (++next == 1 << size && size < 12) size++;
    }
    old = code;
  }
  if (!bits.ended) {
    in->p = in->end - in->p < bits.left ? in->end : in->p + bits.left;
    skip_blocks(in);
  }
  free(prefix), free(suffix), free(stack);
  return at;
}

static void read_table(In *in, uint32_t *table, int bits) {
  for (int i = 0; i < 256; i++) table[i] = 0xFF000000;
  for (int i = 0; i < 2 << bits; i++) {
    int r = byte(in), g = byte(in), b = byte(in);
    if (b < 0) return;
    table[i] = 0xFF000000 | (uint32_t)r << 16 | (uint32_t)g << 8 | (uint32_t)b;
  }
}

ApxGif *ApxGifDecode(const uint8_t *data, size_t length, int maxFrames) {
  if (length < 13 || memcmp(data, "GIF8", 4)) return NULL;
  In in = {data + 6, data + length};
  int width = word(&in), height = word(&in), flags = byte(&in);
  byte(&in), byte(&in);
  if (width <= 0 || height <= 0 || (size_t)width * height > 100000000) return NULL;
  size_t area = (size_t)width * height, total = 0;
  uint32_t global[256], local[256];
  memset(global, 0, sizeof global);
  if (flags & 0x80) read_table(&in, global, flags & 7);
  uint32_t *canvas = calloc(area, 4), *before = NULL;
  ApxGif *gif = calloc(1, sizeof *gif);
  if (!canvas || !gif) abort();
  gif->width = width, gif->height = height, gif->loops = -1;
  int transparent = -1, disposal = 0, delay = 0;
  for (int kind; (kind = byte(&in)) == 0x21 || kind == 0x2C || kind == 0;) {
    if (kind == 0) continue;
    if (kind == 0x21) {
      int label = byte(&in);
      if (label == 0xF9 && in.end - in.p >= 6 && in.p[0] == 4) {
        disposal = in.p[1] >> 2 & 7;
        delay = in.p[2] | in.p[3] << 8;
        transparent = in.p[1] & 1 ? in.p[4] : -1;
      } else if (label == 0xFF && in.end - in.p >= 16 && in.p[0] == 11 && !memcmp(in.p + 1, "NETSCAPE2.0", 11) &&
                 in.p[12] == 3) {
        gif->loops = in.p[14] | in.p[15] << 8;
      }
      skip_blocks(&in);
      continue;
    }
    int x0 = word(&in), y0 = word(&in), w = word(&in), h = word(&in), f = byte(&in);
    if (f < 0 || w <= 0 || h <= 0 || (size_t)w * h > 100000000) break;
    const uint32_t *table = global;
    if (f & 0x80) read_table(&in, local, f & 7), table = local;
    if (disposal == 3) {
      if (!before) before = malloc(area * 4);
      if (!before) abort();
      memcpy(before, canvas, area * 4);
    }
    uint8_t *indexes = calloc((size_t)w * h, 1);
    if (!indexes) abort();
    size_t got = unpack(&in, indexes, (size_t)w * h);
    if (!got) {
      free(indexes);
      break;
    }
    static const int starts[] = {0, 4, 2, 1}, steps[] = {8, 8, 4, 2};
    for (int pass = f & 0x40 ? 0 : 4, row = 0; pass < 5; pass++) {
      for (int y = pass < 4 ? starts[pass] : 0; y < h; y += pass < 4 ? steps[pass] : 1, row++) {
        if (y0 + y >= height) continue;
        for (int x = 0; x < w && x0 + x < width; x++) {
          size_t i = (size_t)row * w + x;
          if (i < got && indexes[i] != transparent) canvas[(size_t)(y0 + y) * width + x0 + x] = table[indexes[i]];
        }
      }
      if (pass == 3) break;
    }
    free(indexes);
    gif->frames = realloc(gif->frames, (gif->count + 1) * sizeof *gif->frames);
    if (!gif->frames) abort();
    ApxGifFrame *frame = &gif->frames[gif->count++];
    frame->delay = delay / 100.0;
    frame->pixels = malloc(area * 4);
    if (!frame->pixels) abort();
    memcpy(frame->pixels, canvas, area * 4);
    total += area;
    if (gif->count >= maxFrames || total > 200000000) break;
    if (disposal == 2) {
      for (int y = y0; y < y0 + h && y < height; y++)
        for (int x = x0; x < x0 + w && x < width; x++) canvas[(size_t)y * width + x] = 0;
    } else if (disposal == 3) {
      memcpy(canvas, before, area * 4);
    }
    transparent = -1, disposal = delay = 0;
  }
  free(canvas), free(before);
  if (!gif->count) {
    ApxGifFree(gif);
    return NULL;
  }
  return gif;
}

void ApxGifFree(ApxGif *gif) {
  if (!gif) return;
  for (int i = 0; i < gif->count; i++) free(gif->frames[i].pixels);
  free(gif->frames);
  free(gif);
}
