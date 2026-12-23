// A PNG decoder for what the host's does not do: animations (APNG), whose frames are composed over the ones before, and files that are not all there.
#include <stdlib.h>
#include <string.h>
#include <zlib.h>
#include "Gif.h"

static uint32_t be32(const uint8_t *p) { return (uint32_t)p[0] << 24 | (uint32_t)p[1] << 16 | (uint32_t)p[2] << 8 | p[3]; }
static uint32_t be16(const uint8_t *p) { return (uint32_t)p[0] << 8 | p[1]; }

typedef struct {
  int depth, kind, channels;  // kind: 0 gray, 2 RGB, 3 palette, 4 gray and alpha, 6 RGBA
  bool interlaced;
  uint32_t palette[256];  // straight ARGB
  int entries;
  int clear[3];  // the colour that is transparent; -1 = none
} Format;

static uint32_t premultiplied(uint32_t c) {
  uint32_t a = c >> 24, out = a << 24;
  if (a == 255) return c;
  for (int s = 0; s < 24; s += 8) out |= ((c >> s & 255) * a + 127) / 255 << s;
  return out;
}

static uint32_t colour(const Format *f, const uint8_t *row, size_t x) {
  int v[4];
  for (int i = 0; i < f->channels; i++) {
    size_t at = x * f->channels + i;
    if (f->depth == 16) v[i] = (int)be16(row + at * 2);
    else if (f->depth == 8) v[i] = row[at];
    else v[i] = row[at * f->depth / 8] >> (8 - f->depth - at * f->depth % 8) & ((1 << f->depth) - 1);
  }
  if (f->kind == 3) return v[0] < f->entries ? premultiplied(f->palette[v[0]]) : 0xFF000000;
  bool rgb = f->kind & 2, alpha = f->kind & 4;
  if (!alpha && f->clear[0] == v[0] && (!rgb || (f->clear[1] == v[1] && f->clear[2] == v[2]))) return 0;
  for (int i = 0; i < f->channels; i++) v[i] = f->depth == 16 ? v[i] >> 8 : v[i] * 255 / ((1 << f->depth) - 1);
  uint32_t r = (uint32_t)v[0], g = rgb ? (uint32_t)v[1] : r, b = rgb ? (uint32_t)v[2] : r, a = alpha ? (uint32_t)v[f->channels - 1] : 255;
  return premultiplied(a << 24 | r << 16 | g << 8 | b);
}

static bool unfilter(uint8_t *row, const uint8_t *up, size_t n, size_t step, int filter) {
  if (filter > 4) return false;
  for (size_t i = 0; filter && i < n; i++) {
    int a = i >= step ? row[i - step] : 0, b = up ? up[i] : 0, c = up && i >= step ? up[i - step] : 0, add = a;
    if (filter == 2) add = b;
    if (filter == 3) add = (a + b) / 2;
    if (filter == 4) {
      int p = a + b - c, pa = abs(p - a), pb = abs(p - b), pc = abs(p - c);
      add = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
    }
    row[i] = (uint8_t)(row[i] + add);
  }
  return true;
}

// One picture from its compressed data, as far as that goes; the pixels after that stay as they are. Whether there was a row of it.
static bool unpack(const Format *f, const uint8_t *data, size_t length, int w, int h, uint32_t *out) {
  static const int x0[] = {0, 4, 0, 2, 0, 1, 0, 0}, y0[] = {0, 0, 4, 0, 2, 0, 1, 0}, dx[] = {8, 8, 4, 4, 2, 2, 1, 1}, dy[] = {8, 8, 8, 4, 4, 2, 2, 1};
  size_t bits = (size_t)f->channels * f->depth, step = (bits + 7) / 8, need = 0;
  int first = f->interlaced ? 0 : 7, last = f->interlaced ? 6 : 7;
  for (int p = first; p <= last; p++)
    if (w > x0[p] && h > y0[p]) need += (size_t)((h - y0[p] + dy[p] - 1) / dy[p]) * (1 + ((size_t)((w - x0[p] + dx[p] - 1) / dx[p]) * bits + 7) / 8);
  uint8_t *raw = need < 0x7fffffff && length < 0x7fffffff ? malloc(need) : NULL;
  if (!raw) return false;
  z_stream z = {.next_in = (Bytef *)data, .avail_in = (uInt)length, .next_out = raw, .avail_out = (uInt)need};
  if (inflateInit(&z) != Z_OK) {
    free(raw);
    return false;
  }
  inflate(&z, Z_SYNC_FLUSH);
  size_t got = need - z.avail_out, at = 0;
  inflateEnd(&z);
  bool more = true;
  for (int p = first; p <= last && more; p++) {
    if (w <= x0[p] || h <= y0[p]) continue;
    size_t cols = (size_t)((w - x0[p] + dx[p] - 1) / dx[p]), stride = (cols * bits + 7) / 8;
    uint8_t *up = NULL;
    for (int y = y0[p]; y < h; y += dy[p]) {
      uint8_t *row = raw + at + 1;
      more = at + 1 + stride <= got && unfilter(row, up, stride, step, raw[at]);
      if (!more) break;
      for (size_t x = 0; x < cols; x++) out[(size_t)y * w + x0[p] + x * dx[p]] = colour(f, row, x);
      up = row, at += 1 + stride;
    }
  }
  free(raw);
  return at > 0;
}

typedef struct { uint8_t *bytes; size_t n, room; } Pack;
static void append(Pack *p, const uint8_t *bytes, size_t n) {
  if (p->n + n > p->room) {
    p->room = (p->n + n) * 2;
    p->bytes = realloc(p->bytes, p->room);
    if (!p->bytes) abort();
  }
  memcpy(p->bytes + p->n, bytes, n);
  p->n += n;
}

typedef struct { int w, h, x, y, dispose, blend; double delay; bool wanted; } Place;

static void compose(ApxGif *g, uint32_t *canvas, const Place *f, const uint32_t *pixels) {
  size_t area = (size_t)g->width * g->height;
  uint32_t *before = NULL;
  if (f->dispose == 2 && g->count) {  // for the first frame "as before" is the same as clear
    before = malloc(area * 4);
    if (!before) abort();
    memcpy(before, canvas, area * 4);
  }
  for (int y = 0; y < f->h; y++)
    for (int x = 0; x < f->w; x++) {
      uint32_t c = pixels[(size_t)y * f->w + x], *to = &canvas[(size_t)(f->y + y) * g->width + f->x + x], left = 255 - (c >> 24), sum = 0;
      for (int s = 0; s < 32 && f->blend && left; s += 8) {
        uint32_t v = (c >> s & 255) + ((*to >> s & 255) * left + 127) / 255;
        sum |= (v > 255 ? 255 : v) << s;
      }
      *to = f->blend && left ? sum : c;
    }
  g->frames = realloc(g->frames, (size_t)(g->count + 1) * sizeof *g->frames);
  if (!g->frames) abort();
  ApxGifFrame *frame = &g->frames[g->count++];
  frame->delay = f->delay;
  frame->pixels = malloc(area * 4);
  if (!frame->pixels) abort();
  memcpy(frame->pixels, canvas, area * 4);
  if (before) memcpy(canvas, before, area * 4);
  else if (f->dispose)
    for (int y = 0; y < f->h; y++) memset(&canvas[(size_t)(f->y + y) * g->width + f->x], 0, (size_t)f->w * 4);
  free(before);
}

bool ApxPngIsAnimated(const uint8_t *data, size_t length) {
  for (size_t p = 8; p + 16 <= length;) {
    size_t n = be32(data + p);
    if (!memcmp(data + p + 4, "acTL", 4)) return n >= 8 && be32(data + p + 8) > 1;
    if (!memcmp(data + p + 4, "IDAT", 4) || n > length - p - 12) return false;
    p += 12 + n;
  }
  return false;
}

ApxGif *ApxPngDecode(const uint8_t *data, size_t length, int maxFrames) {
  if (length < 33 || memcmp(data, "\x89PNG\r\n\x1a\n", 8) || memcmp(data + 12, "IHDR", 4)) return NULL;
  uint32_t width = be32(data + 16), height = be32(data + 20);
  static const int channels[] = {1, 0, 3, 1, 2, 0, 4};
  Format f = {.depth = data[24], .kind = data[25], .interlaced = data[28] == 1, .clear = {-1, -1, -1}};
  if (!width || !height || width > 65535 || height > 65535 || (size_t)width * height > 100000000 || f.kind > 6 || !channels[f.kind]) return NULL;
  bool small = f.depth == 1 || f.depth == 2 || f.depth == 4;
  if (!(f.depth == 8 || (f.depth == 16 && f.kind != 3) || (small && (f.kind == 0 || f.kind == 3)))) return NULL;
  f.channels = channels[f.kind];
  bool animated = ApxPngIsAnimated(data, length);
  size_t area = (size_t)width * height, total = 0;
  uint32_t *canvas = calloc(area, 4), *pixels = malloc(area * 4);
  ApxGif *g = calloc(1, sizeof *g);
  if (!canvas || !pixels || !g) abort();
  g->width = (int)width, g->height = (int)height, g->loops = -1;
  Pack pack = {0};
  // In an animation a picture before the first frame's place is for readers that do not know animations.
  Place place = {.w = g->width, .h = g->height, .wanted = !animated};
  for (size_t p = 33;;) {
    size_t left = p < length ? length - p : 0, n = left >= 8 ? be32(data + p) : 0;
    const uint8_t *name = left >= 8 ? data + p + 4 : (const uint8_t *)"IEND", *body = data + p + 8;
    bool cut = left >= 8 && n > left - 8, picture = !memcmp(name, "IDAT", 4) || !memcmp(name, "fdAT", 4), end = !memcmp(name, "IEND", 4) || (cut && !picture);
    if (cut) n = left - 8;
    if ((end || !memcmp(name, "fcTL", 4)) && pack.n) {
      if (place.wanted) {
        memset(pixels, 0, area * 4);
        if (unpack(&f, pack.bytes, pack.n, place.w, place.h, pixels)) compose(g, canvas, &place, pixels);
        total += area;
        if (g->count >= maxFrames || total > 200000000) break;
      }
      pack.n = 0;
    }
    if (end) break;
    if (!memcmp(name, "PLTE", 4)) {
      for (f.entries = 0; f.entries < 256 && (size_t)f.entries * 3 + 3 <= n; f.entries++)
        f.palette[f.entries] = 0xFF000000 | be32(body + f.entries * 3 - 1) << 8 >> 8;
    } else if (!memcmp(name, "tRNS", 4)) {
      for (size_t i = 0; f.kind == 3 && i < n && i < 256; i++) f.palette[i] = (f.palette[i] & 0xFFFFFF) | (uint32_t)body[i] << 24;
      for (size_t i = 0; f.kind != 3 && i < 3 && i * 2 + 2 <= n; i++) f.clear[i] = (int)be16(body + i * 2);
    } else if (!memcmp(name, "acTL", 4) && n >= 8 && animated) {
      g->loops = (int)be32(body + 4);
    } else if (!memcmp(name, "fcTL", 4) && n >= 26 && animated) {
      uint32_t w = be32(body + 4), h = be32(body + 8), x = be32(body + 12), y = be32(body + 16), over = be16(body + 20), under = be16(body + 22);
      if (!w || !h || w > width || h > height || x > width - w || y > height - h) break;
      place = (Place){(int)w, (int)h, (int)x, (int)y, body[24], body[25], (double)over / (under ? under : 100), true};
    } else if (!memcmp(name, "IDAT", 4)) {
      append(&pack, body, n);
    } else if (!memcmp(name, "fdAT", 4) && n > 4) {
      append(&pack, body + 4, n - 4);
    }
    p = cut ? length : p + 12 + n;
  }
  free(canvas), free(pixels), free(pack.bytes);
  if (!g->count) {
    ApxGifFree(g);
    return NULL;
  }
  return g;
}

static void chunk(Pack *p, const char *name, const uint8_t *body, size_t n) {
  uint8_t size[] = {(uint8_t)(n >> 24), (uint8_t)(n >> 16), (uint8_t)(n >> 8), (uint8_t)n};
  append(p, size, 4);
  size_t from = p->n;
  append(p, (const uint8_t *)name, 4);
  if (n) append(p, body, n);
  uint32_t sum = (uint32_t)crc32(0, p->bytes + from, (uInt)(n + 4));
  append(p, (uint8_t[]){(uint8_t)(sum >> 24), (uint8_t)(sum >> 16), (uint8_t)(sum >> 8), (uint8_t)sum}, 4);
}
static void put32(uint8_t *p, uint32_t v) { p[0] = (uint8_t)(v >> 24), p[1] = (uint8_t)(v >> 16), p[2] = (uint8_t)(v >> 8), p[3] = (uint8_t)v; }

// A picture as RGBA, compressed: each row as its difference to the pixel on the left or to the row above, whichever is smaller.
static uint8_t *compressed(const uint32_t *pixels, int w, int h, uLongf *n) {
  size_t stride = (size_t)w * 4 + 1;
  uint8_t *raw = malloc(stride * h), *rows = calloc(stride, 2), *out = NULL;
  if (!raw || !rows) abort();
  for (int y = 0; y < h; y++) {
    uint8_t *row = rows + stride * (y & 1), *up = rows + stride * (~y & 1), *to = raw + stride * y;
    size_t left = 0, above = 0;
    for (int x = 0; x < w; x++) {
      uint32_t c = pixels[(size_t)y * w + x], a = c >> 24;
      for (int k = 0; k < 3; k++) {
        uint32_t v = c >> (16 - k * 8) & 255;
        row[x * 4 + k] = (uint8_t)(!a ? 0 : (v = (v * 255 + a / 2) / a) > 255 ? 255 : v);
      }
      row[x * 4 + 3] = (uint8_t)a;
    }
    for (size_t i = 0; i < stride - 1; i++) {
      left += (size_t)abs((int8_t)(row[i] - (i >= 4 ? row[i - 4] : 0)));
      above += (size_t)abs((int8_t)(row[i] - up[i]));
    }
    to[0] = above <= left ? 2 : 1;
    for (size_t i = 0; i < stride - 1; i++) to[i + 1] = (uint8_t)(row[i] - (above <= left ? up[i] : i >= 4 ? row[i - 4] : 0));
  }
  *n = compressBound(stride * h);
  out = malloc(*n);
  if (!out || compress(out, n, raw, stride * h) != Z_OK) abort();
  free(raw), free(rows);
  return out;
}

uint8_t *ApxPngEncode(const ApxGif *g, size_t *length) {
  Pack out = {0}, body = {0};
  uint8_t header[13] = {0}, control[8], place[26] = {0}, number[4];
  put32(header, (uint32_t)g->width), put32(header + 4, (uint32_t)g->height), header[8] = 8, header[9] = 6;
  put32(control, (uint32_t)g->count), put32(control + 4, (uint32_t)(g->loops < 0 ? 1 : g->loops));
  append(&out, (const uint8_t *)"\x89PNG\r\n\x1a\n", 8);
  chunk(&out, "IHDR", header, 13);
  chunk(&out, "acTL", control, 8);
  uint32_t order = 0;
  for (int i = 0; i < g->count; i++) {
    double delay = g->frames[i].delay;
    int ms = delay < 0 ? 0 : delay > 65 ? 65000 : (int)(delay * 1000 + 0.5);
    put32(place, order++);
    memcpy(place + 4, header, 8);  // each frame is a whole picture that takes the place of the one before
    place[20] = (uint8_t)(ms >> 8), place[21] = (uint8_t)ms, place[22] = 1000 >> 8, place[23] = 1000 & 255;
    chunk(&out, "fcTL", place, 26);
    uLongf n;
    uint8_t *data = compressed(g->frames[i].pixels, g->width, g->height, &n);
    body.n = 0;
    if (i) put32(number, order++), append(&body, number, 4);
    append(&body, data, n);
    chunk(&out, i ? "fdAT" : "IDAT", body.bytes, body.n);
    free(data);
  }
  chunk(&out, "IEND", NULL, 0);
  free(body.bytes);
  *length = out.n;
  return out.bytes;
}
