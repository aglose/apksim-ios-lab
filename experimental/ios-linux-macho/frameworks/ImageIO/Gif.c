#include "Gif.h"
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

// ---- Writing ----

typedef struct { uint8_t *bytes; size_t n, room; } Out;
static void put(Out *o, int v) {
  if (o->n == o->room) {
    o->room = o->room ? o->room * 2 : 4096;
    o->bytes = realloc(o->bytes, o->room);
    if (!o->bytes) abort();
  }
  o->bytes[o->n++] = (uint8_t)v;
}
static void put_word(Out *o, int v) { put(o, v & 255), put(o, v >> 8 & 255); }

static uint32_t straight(uint32_t c) {  // opaque: a GIF has no other
  uint32_t a = c >> 24, out = 0;
  if (a == 255) return c & 0xFFFFFF;
  for (int s = 0; s < 24; s += 8) {
    uint32_t v = ((c >> s & 255) * 255 + a / 2) / a;
    out |= (v > 255 ? 255 : v) << s;
  }
  return out;
}

enum { CLEAR = 255, BINS = 1 << 15 };
static int bin(uint32_t c) { return (int)(c >> 9 & 0x7C00) | (int)(c >> 6 & 0x3E0) | (int)(c >> 3 & 0x1F); }
typedef struct { int from, to; size_t weight; } Box;
static _Thread_local int axis;
static int along(const void *a, const void *b) { return (*(const int *)a >> axis & 31) - (*(const int *)b >> axis & 31); }

// The palette of a picture and its indexes: its own colours when there are at most 255, else the middles of as many boxes (median cut).
static int quantize(const uint32_t *pixels, size_t n, uint32_t *palette, uint8_t *indexes) {
  int count = 0;
  int16_t table[1024];
  memset(table, -1, sizeof table);
  for (size_t i = 0; i < n; i++) {
    if (pixels[i] >> 24 < 128) {
      indexes[i] = CLEAR;
      continue;
    }
    uint32_t c = straight(pixels[i]), at = c * 2654435761u >> 22;
    while (table[at] >= 0 && palette[table[at]] != c) at = (at + 1) & 1023;
    if (table[at] < 0) {
      if (count == CLEAR) goto many;
      palette[count] = c, table[at] = (int16_t)count++;
    }
    indexes[i] = (uint8_t)table[at];
  }
  return count;
many:;
  size_t *seen = calloc(BINS, sizeof *seen), *sums = calloc(BINS * 3, sizeof *sums);
  int *used = malloc(BINS * sizeof *used), bins = 0;
  uint8_t *place = malloc(BINS);
  if (!seen || !sums || !used || !place) abort();
  for (size_t i = 0; i < n; i++) {
    if (pixels[i] >> 24 < 128) continue;
    uint32_t c = straight(pixels[i]);
    int b = bin(c);
    if (!seen[b]++) used[bins++] = b;
    for (int k = 0; k < 3; k++) sums[b * 3 + k] += c >> k * 8 & 255;
  }
  Box boxes[CLEAR] = {{0, bins, n}};
  for (count = 1; count < CLEAR; count++) {
    int best = -1, way = 0;
    size_t most = 0;
    for (int i = 0; i < count; i++)
      for (int k = 0; k < 15 && boxes[i].to - boxes[i].from > 1; k += 5) {
        int low = 31, high = 0;
        for (int j = boxes[i].from; j < boxes[i].to; j++) {
          int v = used[j] >> k & 31;
          low = v < low ? v : low, high = v > high ? v : high;
        }
        if ((size_t)(high - low) * boxes[i].weight > most) most = (size_t)(high - low) * boxes[i].weight, best = i, way = k;
      }
    if (best < 0) break;
    Box *b = &boxes[best];
    axis = way;
    qsort(used + b->from, (size_t)(b->to - b->from), sizeof *used, along);
    size_t half = 0;
    int cut = b->from;
    while (cut < b->to - 1 && (cut == b->from || half + seen[used[cut]] <= b->weight / 2)) half += seen[used[cut++]];
    boxes[count] = (Box){cut, b->to, b->weight - half};
    b->to = cut, b->weight = half;
  }
  for (int i = 0; i < count; i++) {
    size_t all = 0, sum[3] = {0};
    for (int j = boxes[i].from; j < boxes[i].to; j++) {
      place[used[j]] = (uint8_t)i, all += seen[used[j]];
      for (int k = 0; k < 3; k++) sum[k] += sums[used[j] * 3 + k];
    }
    palette[i] = all ? (uint32_t)(sum[2] / all << 16 | sum[1] / all << 8 | sum[0] / all) : 0;
  }
  for (size_t i = 0; i < n; i++) indexes[i] = pixels[i] >> 24 < 128 ? CLEAR : place[bin(straight(pixels[i]))];
  free(seen), free(sums), free(used), free(place);
  return count;
}

typedef struct { Out *out; size_t block; uint32_t bits; int count; } Sink;  // block: where the length of the open sub-block is
static void give(Sink *s, int v, int n) {
  s->bits |= (uint32_t)v << s->count;
  for (s->count += n; s->count >= 8; s->count -= 8, s->bits >>= 8) {
    if (s->out->n - s->block == 256) s->block = s->out->n, put(s->out, 0);
    put(s->out, (int)(s->bits & 255));
    s->out->bytes[s->block]++;
  }
}

static void pack(Out *o, const uint8_t *indexes, size_t n) {
  enum { SLOTS = 8192 };
  int32_t *keys = malloc(SLOTS * sizeof *keys);
  int16_t *codes = malloc(SLOTS * sizeof *codes);
  if (!keys || !codes) abort();
  put(o, 8);
  Sink s = {o, o->n, 0, 0};
  put(o, 0);
  int size = 9, next = 258, old = indexes[0];
  memset(keys, -1, SLOTS * sizeof *keys);
  give(&s, 256, size);
  for (size_t i = 1; i < n; i++) {
    int32_t key = old << 8 | indexes[i];
    uint32_t at = (uint32_t)key * 2654435761u >> 19;
    while (keys[at] >= 0 && keys[at] != key) at = (at + 1) & (SLOTS - 1);
    if (keys[at] == key) {
      old = codes[at];
      continue;
    }
    give(&s, old, size);
    if (next < 4096) {
      if (next == 1 << size) size++;
      keys[at] = key, codes[at] = (int16_t)next++;
    } else {
      give(&s, 256, size);
      memset(keys, -1, SLOTS * sizeof *keys);
      size = 9, next = 258;
    }
    old = indexes[i];
  }
  give(&s, old, size);
  if (next == 1 << size && size < 12) size++;
  give(&s, 257, size);
  if (s.count) give(&s, 0, 8 - s.count);
  put(o, 0);
  free(keys), free(codes);
}

uint8_t *ApxGifEncode(const ApxGif *g, size_t *length) {
  *length = 0;
  if (g->width > 65535 || g->height > 65535 || !g->count) return NULL;
  size_t area = (size_t)g->width * g->height;
  uint8_t *indexes = malloc(area);
  if (!indexes) return NULL;
  Out o = {0};
  for (const char *c = "GIF89a"; *c; c++) put(&o, *c);
  put_word(&o, g->width), put_word(&o, g->height);
  put(&o, 0x70), put(&o, 0), put(&o, 0);
  if (g->loops >= 0) {
    put(&o, 0x21), put(&o, 0xFF), put(&o, 11);
    for (const char *c = "NETSCAPE2.0"; *c; c++) put(&o, *c);
    put(&o, 3), put(&o, 1), put_word(&o, g->loops > 65535 ? 65535 : g->loops), put(&o, 0);
  }
  for (int i = 0; i < g->count; i++) {
    uint32_t palette[256] = {0};
    quantize(g->frames[i].pixels, area, palette, indexes);
    double delay = g->frames[i].delay * 100 + 0.5;
    put(&o, 0x21), put(&o, 0xF9), put(&o, 4), put(&o, 2 << 2 | 1);  // every frame starts from an empty picture
    put_word(&o, delay < 0 ? 0 : delay > 65535 ? 65535 : (int)delay), put(&o, CLEAR), put(&o, 0);
    put(&o, 0x2C), put_word(&o, 0), put_word(&o, 0), put_word(&o, g->width), put_word(&o, g->height), put(&o, 0x80 | 7);
    for (int k = 0; k < 256; k++) put(&o, (int)(palette[k] >> 16 & 255)), put(&o, (int)(palette[k] >> 8 & 255)), put(&o, (int)(palette[k] & 255));
    pack(&o, indexes, area);
  }
  put(&o, 0x3B);
  free(indexes);
  *length = o.n;
  return o.bytes;
}
